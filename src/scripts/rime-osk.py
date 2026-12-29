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
    words <0|1>                 whether to say `word`; not until asked
    swap <json [old, new]>      what is before the cursor becomes something else
    wipe <n>                    the word before the cursor goes; n: the
                                Backspaces that this finger pressed before
    unwipe <1|all>              the last of those comes back, or all of them
stdout, one event per line:
    ready <im 0|1> <vk 0|1>     bound; which protocols this compositor has
    active <hint> <purpose>     a text field took focus (text-input-v3 numbers)
    inactive                    it lost it
    word <json string>          the word that ends at the cursor, "" for none.
                                Never of a password, a PIN or a field marked
                                sensitive
    lead <json string>          what comes before that word: the word before it
                                in small letters, "" where a sentence starts,
                                "," after a space behind anything else, or "?".
                                As careful as word
    wiped <n>                   so many words can come back
    unavailable                 another input method owns this seat

What is typed is never written anywhere but the Wayland socket, and those two
words to the shell that started this: not to stderr or a file.
"""
import array
import json
import os
import re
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

# A word from its first letter on: "0" stands for what is not known, and what
# follows it may be the end of a word.
WORD = re.compile(r"(?<![\w'’-])[^\W\d_](?:[^\W\d_]|['’-])*\Z")
# The last word on this line, with the spaces after it, or only spaces.
LAST_WORD = re.compile(r"(?:\S+[^\S\n]*|[^\S\n]+)\Z")
UNKNOWN = ("0", "")
# The word before the one at the cursor, with nothing but spaces between.
LEAD = re.compile(r"(?<![\w'’-])([^\W\d_](?:[^\W\d_]|['’-])*)[^\S\n]+\Z")
STARTS = re.compile(r"(?:\A|\n|[.!?…]['\"’”)]*[^\S\n])\s*\Z")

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
        self.words = False
        self.around = ("", "")          # the text before the cursor, and after it
        self.past = []                  # what it was before what was just typed
        self.heard = None               # the same as the app says it, until `done`
        self.word_told = ""
        self.wiped = []                 # what `wipe` took, the last one last
        self.nibbled = ""               # what the last Backspaces took
        self.typed_at = self.keyed_at = -9.0
        self.unanswered = 0             # what was typed and the app has not answered yet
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
            self.heard, self.word_told = None, ""
            self.around, self.past, self.unanswered = ("", ""), [], 0
            self.nibbled = ""
            self.say_wiped([])
        elif op == 1:
            self.pending = False
        elif op == 2:
            n, = struct.unpack("<I", body[:4])
            text = body[4:4 + max(0, n - 1)]
            cursor, anchor = struct.unpack("<II", body[4 + (n + 3) // 4 * 4:][:8])
            self.heard = (text[:cursor].decode("utf-8", "replace"), text[cursor:].decode("utf-8", "replace")) \
                if cursor == anchor else UNKNOWN
        elif op == 4:
            self.hint, self.purpose = struct.unpack("<II", body[:8])
        elif op == 5:                    # done: the state above takes effect
            self.serial += 1
            self.active = self.pending
            now = "active %d %d" % (self.hint, self.purpose) if self.active else "inactive"
            if now != self.told:
                self.told = now
                say(now)
            self.reconcile()
        elif op == 6:
            self.im, self.active = 0, False
            say("unavailable")

    # ── the word being typed ────────────────────────────────────────────────
    # Kept here as it is typed, because an app does not always tell: Qt says
    # nothing of a field that was empty, and leaves out what it is too busy for.
    # What it does tell is the truth, unless it is only behind.
    def reconcile(self):
        heard, self.heard = self.heard, None
        answer = self.unanswered > 0 and time.monotonic() - self.typed_at < 3
        if answer:
            self.unanswered -= 1
        if heard is not None:
            if not answer or heard not in self.past:
                self.around, self.past = heard, []
        elif not answer:
            # Changed by itself, and not how: a tap in the text, most likely.
            self.around, self.past = UNKNOWN, []
        self.say_word()

    def typed(self, before, between=()):
        """`before` is what is before the cursor now; between: what it was on the way there."""
        now = time.monotonic()
        self.unanswered = (self.unanswered if now - self.typed_at < 3 else 0) + 1 + len(between)
        self.typed_at = now
        after = self.around[1]
        self.past = (self.past + [self.around] + [(b, after) for b in between])[-100:]
        self.around = (before, after)
        self.say_word()

    def word(self):
        if self.secret():
            return ""
        before, after = self.around
        m = WORD.search(before)
        # In the middle of one, a new ending is not what is wanted.
        return m.group() if m and not after[:1].isalpha() else ""

    def lead(self):
        before, after = self.around
        if self.secret() or after[:1].isalpha():
            return "?"
        before = WORD.sub("", before)
        if STARTS.search(before):
            return ""
        m = LEAD.search(before)
        return m.group(1).lower().replace("’", "'") if m else "," if before[-1:] == " " else "?"

    def say_word(self):
        w, lead = self.word(), self.lead()
        if self.words and self.active and lead != self.lead_told:
            self.lead_told = lead
            say("lead " + json.dumps(lead))
        if self.words and self.active and w != self.word_told:
            self.word_told = w
            say("word " + json.dumps(w))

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
        self.nibbled = ""
        self.say_wiped([])
        self.typed(self.around[0] + s)
        # Keys and text reach an app by two roads: right behind a key, text goes
        # as keys too, or it could get there first.
        if self.active and time.monotonic() - self.keyed_at > 0.4:
            # commit_string carries at most 4000 bytes.
            while s:
                part = s[:1000]
                s = s[1000:]
                self.send(self.im, 0, wl_string(part))
                self.send(self.im, 3, struct.pack("<I", self.serial))
            return
        self.keyed(s)

    def keyed(self, s):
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

    def swap(self, old, new):
        """As keys, one after the other. An app can be asked to delete what is
        before its cursor, but Qt counts back from where it last said it was."""
        before = self.around[0]
        if not self.active or not self.vk or not before.endswith(old):
            return
        kept = before[:len(before) - len(old)]
        self.typed(kept + new, [kept + old[:i] for i in range(len(old) - 1, -1 if new else 0, -1)] + [kept + new[:i] for i in range(1, len(new))])
        for _ in old:
            self.press(KEYS["BackSpace"])
        self.keyed(new)
        self.keyed_at = time.monotonic()

    # ── whole words, and back again ─────────────────────────────────────────
    def say_wiped(self, wiped):
        if len(wiped) != len(self.wiped):
            say("wiped %d" % len(wiped))
        self.wiped = wiped

    def wipe(self, n):
        before = self.around[0]
        m = LAST_WORD.search(before) if self.active and not self.secret() else None
        if m is None:
            # Not known, not to be kept, or a new line: typed again it would be
            # Enter, which sends a message. The app finds the word itself.
            newline = before.endswith("\n")
            self.key("BackSpace", [] if newline else ["ctrl"])
            return
        wiped = self.wiped + [m.group() + (self.nibbled[-n:] if n > 0 and "\n" not in self.nibbled[-n:] else "")]
        self.swap(m.group(), "")
        self.nibbled = ""
        self.say_wiped(wiped)

    def unwipe(self, everything):
        if not self.wiped:
            return
        n = len(self.wiped) if everything else 1
        left, back = self.wiped[:-n], self.wiped[-n:]
        self.swap("", "".join(reversed(back)))
        self.say_wiped(left)

    def secret(self):
        return self.purpose in (8, 9) or self.hint & 0xC0

    def key(self, name, mods):
        if not self.vk:
            return
        before = self.around[0]
        self.nibbled = (before[-1:] + self.nibbled)[:100] if name == "BackSpace" and not mods and not self.secret() else ""
        self.say_wiped([])
        self.typed(before[:-1] if name == "BackSpace" and before != UNKNOWN[0] and not mods else
                   before + "\n" if name == "Return" else before + " " if name == "space" else UNKNOWN[0])
        self.keyed_at = time.monotonic()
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
        if verb == "words":
            self.words, self.word_told, self.lead_told = rest == "1", "", None
            self.say_word()
        elif verb in ("text", "swap"):
            try:
                s = json.loads(rest)
            except ValueError:
                return
            if verb == "swap":
                self.say_wiped([])
                if isinstance(s, list) and len(s) == 2 and all(isinstance(x, str) and "\0" not in x and len(x) < 1000 for x in s):
                    self.swap(*s)
                return
            if isinstance(s, str) and "\0" not in s:
                self.text(s)
        elif verb == "wipe":
            self.wipe(int(rest) if rest.isdigit() else 0)
        elif verb == "unwipe":
            self.unwipe(rest == "all")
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
