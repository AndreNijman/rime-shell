#!/usr/bin/env python3
"""A pointer for headless tests: zwlr_virtual_pointer_v1 over the raw Wayland
wire protocol, so nothing beyond python3 is needed.

    vpointer.py <width> <height> <step>...

Steps, run in order on one connection:
    move X Y           put the pointer at X,Y (output pixels)
    down | up          left button
    click X Y          move, down, up
    drag X1 Y1 X2 Y2   move, down, travel in 12 steps, up
    wait MS            sleep

The compositor must offer zwlr_virtual_pointer_manager_v1 (labwc does).
Exit 2 when it does not.
"""
import os
import socket
import struct
import sys
import time

BTN_LEFT = 0x110


class Wl:
    def __init__(self):
        path = os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("WAYLAND_DISPLAY", "wayland-0"))
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.connect(path)
        self.next_id = 2
        self.buf = b""

    def new_id(self):
        i = self.next_id
        self.next_id += 1
        return i

    def send(self, obj, op, payload=b""):
        self.s.sendall(struct.pack("<II", obj, ((8 + len(payload)) << 16) | op) + payload)

    def read_event(self):
        while len(self.buf) < 8:
            self.buf += self.s.recv(65536)
        obj, word = struct.unpack("<II", self.buf[:8])
        size, op = word >> 16, word & 0xFFFF
        while len(self.buf) < size:
            self.buf += self.s.recv(65536)
        body, self.buf = self.buf[8:size], self.buf[size:]
        return obj, op, body

    def roundtrip(self, on_event=None):
        cb = self.new_id()
        self.send(1, 0, struct.pack("<I", cb))          # wl_display.sync
        while True:
            obj, op, body = self.read_event()
            if obj == cb:
                return
            if obj == 1 and op == 0:                     # wl_display.error
                oid, code = struct.unpack("<II", body[:8])
                raise SystemExit("wayland error on object %d: code %d" % (oid, code))
            if on_event:
                on_event(obj, op, body)


def wl_string(s):
    b = s.encode() + b"\0"
    return struct.pack("<I", len(b)) + b + b"\0" * ((4 - len(b) % 4) % 4)


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    width, height = int(sys.argv[1]), int(sys.argv[2])
    steps = sys.argv[3:]
    wl = Wl()
    registry = wl.new_id()
    wl.send(1, 1, struct.pack("<I", registry))           # wl_display.get_registry
    found = {}

    def on_global(obj, op, body):
        if obj != registry or op != 0:
            return
        name, ln = struct.unpack("<II", body[:8])
        iface = body[8:8 + ln - 1].decode()
        ver = struct.unpack("<I", body[8 + ln + ((4 - ln % 4) % 4):][:4])[0]
        found[iface] = (name, ver)

    wl.roundtrip(on_global)
    if "zwlr_virtual_pointer_manager_v1" not in found:
        print("no zwlr_virtual_pointer_manager_v1 here", file=sys.stderr)
        return 2
    name, ver = found["zwlr_virtual_pointer_manager_v1"]
    mgr = wl.new_id()
    wl.send(registry, 0, struct.pack("<I", name) + wl_string("zwlr_virtual_pointer_manager_v1")
            + struct.pack("<II", min(ver, 1), mgr))      # wl_registry.bind
    ptr = wl.new_id()
    wl.send(mgr, 0, struct.pack("<II", 0, ptr))          # create_virtual_pointer(seat: null)
    wl.roundtrip()
    t0 = time.monotonic()

    def now():
        return int((time.monotonic() - t0) * 1000) & 0xFFFFFFFF

    def frame():
        wl.send(ptr, 4)
        wl.roundtrip()

    def move(x, y):
        wl.send(ptr, 1, struct.pack("<IIIII", now(), int(x), int(y), width, height))   # motion_absolute
        frame()

    def button(pressed):
        wl.send(ptr, 2, struct.pack("<III", now(), BTN_LEFT, 1 if pressed else 0))
        frame()

    i = 0
    while i < len(steps):
        s = steps[i]
        if s == "move":
            move(steps[i + 1], steps[i + 2]); i += 3
        elif s == "down":
            button(True); i += 1
        elif s == "up":
            button(False); i += 1
        elif s == "click":
            move(steps[i + 1], steps[i + 2]); time.sleep(0.05)
            button(True); time.sleep(0.05); button(False); i += 3
        elif s == "drag":
            x1, y1, x2, y2 = (float(v) for v in steps[i + 1:i + 5])
            move(x1, y1); time.sleep(0.08)
            button(True); time.sleep(0.08)
            for k in range(1, 13):
                move(x1 + (x2 - x1) * k / 12, y1 + (y2 - y1) * k / 12)
                time.sleep(0.02)
            time.sleep(0.08)
            button(False); i += 5
        elif s == "wait":
            time.sleep(int(steps[i + 1]) / 1000); i += 2
        else:
            print("unknown step " + s, file=sys.stderr)
            return 1
        time.sleep(0.03)
    wl.send(ptr, 8)                                      # destroy
    wl.roundtrip()
    return 0


if __name__ == "__main__":
    sys.exit(main())
