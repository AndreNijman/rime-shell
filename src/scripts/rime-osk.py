#!/usr/bin/env python3
"""rime-osk.py: the phone shell's on-screen keyboard, on the Wayland side.

Quickshell can draw a keyboard but offers no input-method or virtual-keyboard
protocol, so src/mobile/OskService.qml keeps one of these running and talks to
it in lines. It speaks the raw Wayland wire protocol, so python3 is all it
needs, and it sleeps in select() until there is a key or an event.

It is this seat's input method (zwp_input_method_v2): the compositor says when
a text field has focus and what kind it is, and text goes to that field as a
string, in any script. Everything a string cannot be (Backspace, Enter, arrows,
Ctrl+C), and all text for an app that does not speak text-input, goes through a
virtual keyboard (zwp_virtual_keyboard_v1).

stdin, one command per line:
    text <json string>          type it
    key <Name> [ctrl|alt|shift|super ...]
stdout, one event per line:
    ready <im 0|1> <vk 0|1>     bound; which protocols this compositor has
    active <hint> <purpose>     a text field took focus (text-input-v3 numbers)
    inactive                    it lost it
    unavailable                 another input method owns this seat

What is typed is never written anywhere but the Wayland socket: not to stdout,
stderr or a file.
"""
import array
import json
import os
import select
import socket
import struct
import sys
import time

SHIFT, CTRL, ALT, SUPER = 1, 4, 8, 64
MODS = {"shift": (SHIFT, 42), "ctrl": (CTRL, 29), "alt": (ALT, 56), "super": (SUPER, 125)}

# evdev codes. The virtual keyboard carries the plain US layout.
KEYS = {
    "Escape": 1, "BackSpace": 14, "Tab": 15, "Return": 28, "space": 57, "Home": 102,
    "Up": 103, "Prior": 104, "Left": 105, "Right": 106, "End": 107, "Down": 108,
    "Next": 109, "Insert": 110, "Delete": 111, "XF86Back": 158,
}
CHARS = {}
for row, first in (("1234567890-=", 2), ("qwertyuiop[]", 16), ("asdfghjkl;'`", 30), ("\\zxcvbnm,./", 43)):
    for i, c in enumerate(row):
        CHARS[c] = (first + i, False)
for row, first in (("!@#$%^&*()_+", 2), ("QWERTYUIOP{}", 16), ('ASDFGHJKL:"~', 30), ("|ZXCVBNM<>?", 43)):
    for i, c in enumerate(row):
        CHARS[c] = (first + i, True)
CHARS.update({" ": (57, False), "\n": (28, False), "\t": (15, False)})

SPARE = 194      # KEY_F24, <FK24>: carries a character the US layout lacks


def keymap(spare_char=None):
    extra = ""
    if spare_char is not None:
        extra = "key <FK24> { [ U%04X ] };" % ord(spare_char)
    return ("xkb_keymap {\n"
            "xkb_keycodes { include \"evdev+aliases(qwerty)\" };\n"
            "xkb_types { include \"complete\" };\n"
            "xkb_compat { include \"complete\" };\n"
            "xkb_symbols { include \"pc+us+inet(evdev)\" %s };\n"
            "};\n" % extra).encode() + b"\0"


def wl_string(s):
    b = s.encode() + b"\0"
    return struct.pack("<I", len(b)) + b + b"\0" * (-len(b) % 4)


def say(line):
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


class Osk:
    def __init__(self):
        display = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
        path = display if display.startswith("/") else os.path.join(os.environ["XDG_RUNTIME_DIR"], display)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(path)
        self.buf = b""
        self.last_id = 1
        self.im = self.vk = self.seat = 0
        self.serial = 0                 # zwp_input_method_v2.done events so far
        self.active = self.pending = False
        self.told = None                # the last state printed
        self.hint = self.purpose = 0
        self.spare = None
        self.t0 = time.monotonic()

    # ── the wire ────────────────────────────────────────────────────────────
    def new_id(self):
        self.last_id += 1
        return self.last_id

    def send(self, obj, op, payload=b"", fd=None):
        msg = struct.pack("<II", obj, ((8 + len(payload)) << 16) | op) + payload
        if fd is None:
            self.sock.sendall(msg)
        else:
            self.sock.sendmsg([msg], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))])

    def events(self):
        """The complete events already read."""
        while len(self.buf) >= 8:
            obj, word = struct.unpack("<II", self.buf[:8])
            size = word >> 16
            if len(self.buf) < size:
                return
            body, self.buf = self.buf[8:size], self.buf[size:]
            yield obj, word & 0xFFFF, body

    def read(self):
        data = self.sock.recv(65536)
        if not data:
            raise SystemExit(0)          # the compositor is gone
        self.buf += data

    def roundtrip(self, handler):
        cb = self.new_id()
        self.send(1, 0, struct.pack("<I", cb))
        done = False
        while not done:
            self.read()
            for obj, op, body in self.events():
                if obj == cb:
                    done = True
                else:
                    handler(obj, op, body)

    # ── start ───────────────────────────────────────────────────────────────
    def start(self):
        registry = self.new_id()
        self.send(1, 1, struct.pack("<I", registry))
        names = {}

        def on_global(obj, op, body):
            if obj == registry and op == 0:
                name, n = struct.unpack("<II", body[:8])
                names.setdefault(body[8:8 + n - 1].decode(), name)
            else:
                self.on_event(obj, op, body)

        def bind(iface):
            i = self.new_id()
            self.send(registry, 0, struct.pack("<I", names[iface]) + wl_string(iface) + struct.pack("<II", 1, i))
            return i

        self.roundtrip(on_global)
        if "wl_seat" not in names:
            raise SystemExit("rime-osk: this compositor has no seat")
        self.seat = bind("wl_seat")
        if "zwp_virtual_keyboard_manager_v1" in names:
            mgr = bind("zwp_virtual_keyboard_manager_v1")
            self.vk = self.new_id()
            self.send(mgr, 0, struct.pack("<II", self.seat, self.vk))
            self.set_keymap(None)
        if "zwp_input_method_manager_v2" in names:
            mgr = bind("zwp_input_method_manager_v2")
            self.im = self.new_id()
            self.send(mgr, 0, struct.pack("<II", self.seat, self.im))
        say("ready %d %d" % (self.im != 0, self.vk != 0))
        self.roundtrip(self.on_event)

    def on_event(self, obj, op, body):
        if obj == 1 and op == 0:
            oid, code = struct.unpack("<II", body[:8])
            raise SystemExit("rime-osk: Wayland error %d on object %d" % (code, oid))
        if obj != self.im or self.im == 0:
            return
        if op == 0:                      # activate: a fresh field
            self.pending, self.hint, self.purpose = True, 0, 0
            self.told = None
        elif op == 1:
            self.pending = False
        elif op == 4:
            self.hint, self.purpose = struct.unpack("<II", body[:8])
        elif op == 5:                    # done: the state above takes effect
            self.serial += 1
            self.active = self.pending
            now = "active %d %d" % (self.hint, self.purpose) if self.active else "inactive"
            if now != self.told:
                self.told = now
                say(now)
        elif op == 6:
            self.im, self.active = 0, False
            say("unavailable")

    # ── typing ──────────────────────────────────────────────────────────────
    def set_keymap(self, char):
        text = keymap(char)
        fd = os.memfd_create("rime-osk-keymap", os.MFD_CLOEXEC)
        try:
            os.write(fd, text)
            self.send(self.vk, 0, struct.pack("<II", 1, len(text)), fd)
        finally:
            os.close(fd)
        self.spare = char

    def raw(self, code, pressed):
        ms = int((time.monotonic() - self.t0) * 1000) & 0xFFFFFFFF
        self.send(self.vk, 1, struct.pack("<III", ms, code, 1 if pressed else 0))

    def press(self, code, mods=0):
        held = [(bit, c) for bit, c in MODS.values() if mods & bit]
        for _, c in held:
            self.raw(c, True)
        if mods:
            self.send(self.vk, 2, struct.pack("<IIII", mods, 0, 0, 0))
        self.raw(code, True)
        self.raw(code, False)
        for _, c in reversed(held):
            self.raw(c, False)
        if mods:
            self.send(self.vk, 2, struct.pack("<IIII", 0, 0, 0, 0))

    def text(self, s):
        if self.active:
            # commit_string carries at most 4000 bytes.
            while s:
                part = s[:1000]
                s = s[1000:]
                self.send(self.im, 0, wl_string(part))
                self.send(self.im, 3, struct.pack("<I", self.serial))
            return
        if not self.vk:
            return
        for c in s:
            if c in CHARS:
                code, shift = CHARS[c]
                self.press(code, SHIFT if shift else 0)
            elif ord(c) >= 0x20:
                if self.spare != c:
                    self.set_keymap(c)
                self.press(SPARE)

    def key(self, name, mods):
        if not self.vk:
            return
        bits = 0
        for m in mods:
            bits |= MODS[m][0] if m in MODS else 0
        if name in KEYS:
            self.press(KEYS[name], bits)
        elif name in CHARS:
            code, shift = CHARS[name]
            self.press(code, bits | (SHIFT if shift else 0))

    def command(self, line):
        verb, _, rest = line.partition(" ")
        if verb == "text":
            try:
                s = json.loads(rest)
            except ValueError:
                return
            if isinstance(s, str) and "\0" not in s:
                self.text(s)
        elif verb == "key" and rest:
            words = rest.split(" ")
            self.key(words[0], words[1:])

    def run(self):
        self.start()
        pending = b""
        while True:
            ready, _, _ = select.select([self.sock, 0], [], [])
            if self.sock in ready:
                self.read()
                for ev in self.events():
                    self.on_event(*ev)
            if 0 in ready:
                data = os.read(0, 65536)
                if not data:
                    return 0             # the shell is gone
                pending += data
                *lines, pending = pending.split(b"\n")
                for raw in lines:
                    self.command(raw.decode("utf-8", "replace"))


if __name__ == "__main__":
    try:
        sys.exit(Osk().run())
    except (BrokenPipeError, ConnectionError, KeyboardInterrupt):
        sys.exit(0)
