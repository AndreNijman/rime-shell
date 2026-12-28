#!/usr/bin/env python3
"""The phone's vibration helper (src/scripts/rime-haptics.py): which device it
takes, what it lets through, and what it asks of the kernel. No motor needed."""
import importlib.util
import os
import struct
import sys
import tempfile
import threading
import time

sys.dont_write_bytecode = True
here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("haptics", here + "/../src/scripts/rime-haptics.py")
H = importlib.util.module_from_spec(spec)
spec.loader.exec_module(H)
passed = failed = 0


def eq(what, got, want):
    global passed, failed
    good = got == want
    passed, failed = passed + good, failed + (not good)
    print("  %s  %s%s" % ("PASS" if good else "FAIL", what, "" if good else ": %r, not %r" % (got, want)))


print("── which device ──")
with tempfile.TemporaryDirectory() as d:
    def device(n, **can):
        p = "%s/event%d/device/capabilities" % (d, n)
        os.makedirs(p)
        for k in ("ff", "key", "abs"):
            open(p + "/" + k, "w").write(can.get(k, "0") + "\n")
    device(0, key="400 0 0 0 0 0", abs="60000000000000")
    eq("a touchscreen is none", H.find(d), None)
    device(1, ff="107030000 0", key="7fdb000000000000 0 0 0 0", abs="3003f")
    eq("nor is a game controller that rumbles", H.find(d), None)
    device(2, ff="107030000 0")
    eq("the Pixel 7a's motor is", H.find(d), "/dev/input/event2")

print("── what it lets through ──")
eq("a tick", H.parse("16 55"), [(0, 16, 55)])
eq("two with a pause", H.parse("30 50 70 30 50"), [(0, 30, 50), (70, 30, 50)])
eq("never longer than a tick, nor more than there is", H.parse("5000 900"), [(0, H.LONGEST, 100)])
eq("no pulse without a length: the kernel would never end it", H.parse("0 50"), [])
eq("nor a negative one", H.parse("-5 50"), [])
eq("three at most", len(H.parse(" ".join(["10 50"] + ["50 10 50"] * 9))), H.PULSES)
eq("nonsense is nothing", [H.parse(x) for x in ("", "x", "10", "10 50 3", "1e9 5")], [[]] * 5)

print("── what the kernel is asked ──")
asked, written = [], []


def ioctl(fd, request, effect):
    asked.append((request, struct.unpack("=HhHHHHHxxHH28x", effect)))
    struct.pack_into("=h", effect, 2, 7)


H.fcntl.ioctl, real_write = ioctl, os.write
os.write = lambda fd, data: written.append(struct.unpack("qqHHi", data)) or len(data)
motor = H.Motor(99)
motor.pulse(16, 50)
motor.pulse(10, 100)
os.write = real_write
eq("a new effect, with its length", asked[0], (0x40304580, (0x50, -1, 0, 0, 0, 16, 0, 0x7fff, 0x7fff)))
eq("then the same one again, not another", asked[1], (0x40304580, (0x50, 7, 0, 0, 0, 10, 0, 0xffff, 0xffff)))
eq("played once each", written, [(0, 0, 0x15, 7, 1)] * 2)

print("── as it runs ──")


class Fake:
    def __init__(self):
        self.felt = []

    def pulse(self, ms, percent):
        self.felt.append((time.monotonic(), ms, percent))


r, w = os.pipe()
fake = Fake()
runs = threading.Thread(target=H.run, args=(fake, r), daemon=True)
runs.start()
os.write(w, b"30 50 70 30 50\n")
time.sleep(0.3)
eq("a pattern is played to its end", [f[1:] for f in fake.felt], [(30, 50), (30, 50)])
gap = fake.felt[1][0] - fake.felt[0][0] if len(fake.felt) > 1 else 0
eq("with its pause", 0.095 < gap < 0.25, True)
fake.felt.clear()
for _ in range(20):
    os.write(w, b"10 40\n")
    time.sleep(0.01)
time.sleep(0.1)
gaps = [b[0] - a[0] for a, b in zip(fake.felt, fake.felt[1:])]
eq("a fast run is thinned out, not a buzz", (len(fake.felt) > 2, min(gaps, default=0) >= 0.03), (True, True))
fake.felt.clear()
os.write(w, b"10 40\n10 40\n10 40\n")
time.sleep(0.1)
eq("ticks that arrive together are one", len(fake.felt), 1)
os.write(w, b"10 ")
time.sleep(0.05)
os.write(w, b"40\n")
time.sleep(0.05)
eq("a line in two halves is one line", len(fake.felt), 2)
os.close(w)
runs.join(2)
eq("it ends with the shell", runs.is_alive(), False)

print("\nrime-haptics-test: passed=%d failed=%d" % (passed, failed))
sys.exit(1 if failed else 0)
