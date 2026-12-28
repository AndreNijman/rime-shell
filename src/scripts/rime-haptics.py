#!/usr/bin/env python3
"""rime-haptics.py: the phone's vibration motor, for the shell's short ticks.

Quickshell cannot send force feedback to an input device, so
src/mobile/Haptics.qml keeps one of these running. It sleeps until there is a
line, and python3 is all it needs.

stdin, one pattern per line, in milliseconds and percent of full strength:
    <ms> <percent> [<pause ms> <ms> <percent>] ...
stdout:
    ready                       there is a motor, and it may be used
exit status 3:                  there is none (yet)

It cannot leave the motor on. Every pulse is given to the kernel with its
length, never above LONGEST, and the kernel ends it by its own clock; the
effect goes with the open file, so it also ends when this is killed.
"""
import errno
import fcntl
import glob
import os
import select
import struct
import sys
import time

LONGEST = 60            # ms: a tick, never a buzz
PULSES = 3              # in one pattern
PAUSE = 200             # ms, between two of them
CLOSEST = 0.03          # s: what comes sooner after the last is dropped, not queued

EV_FF, FF_RUMBLE = 0x15, 0x50
# struct ff_effect: type, id, direction, trigger (2), replay length and delay,
# then the union, aligned to 8 and 32 bytes long, with rumble's strong and weak.
EFFECT = struct.Struct("=HhHHHHHxxHH28x")
EVIOCSFF = 0x40000000 | EFFECT.size << 16 | ord("E") << 8 | 0x80
EVENT = struct.Struct("qqHHi")


def bits(text):
    """A capability bitmap as sysfs writes it: 64-bit words, highest first."""
    value = 0
    for word in text.split():
        value = value << 64 | int(word, 16)
    return value


def find(sysfs="/sys/class/input", dev="/dev/input"):
    """The motor's device. One with keys or axes is a game controller."""
    for path in sorted(glob.glob(sysfs + "/event*")):
        try:
            can = {n: bits(open("%s/device/capabilities/%s" % (path, n)).read()) for n in ("ff", "key", "abs")}
        except (OSError, ValueError):
            continue
        if can["ff"] >> FF_RUMBLE & 1 and not can["key"] and not can["abs"]:
            return dev + "/" + os.path.basename(path)
    return None


def parse(line):
    """[(pause before it, length, percent)], within the limits; [] for nonsense."""
    try:
        n = [int(w) for w in line.split()]
    except ValueError:
        return []
    if len(n) % 3 != 2:
        return []
    n = [0] + n
    out = []
    for i in range(0, min(len(n), PULSES * 3), 3):
        pause, ms, percent = n[i:i + 3]
        if ms > 0 and percent > 0:
            out.append((max(0, min(PAUSE, pause)), min(LONGEST, ms), min(100, percent)))
    return out


class Motor:
    def __init__(self, fd):
        self.fd, self.id = fd, -1

    def pulse(self, ms, percent):
        level = 0xffff * percent // 100
        effect = bytearray(EFFECT.pack(FF_RUMBLE, self.id, 0, 0, 0, max(1, ms), 0, level, level))
        fcntl.ioctl(self.fd, EVIOCSFF, effect)          # says which id it got
        self.id = EFFECT.unpack(effect)[1]
        os.write(self.fd, EVENT.pack(0, 0, EV_FF, self.id, 1))


def run(motor, source):
    left, waiting, next_at, last = b"", [], 0.0, 0.0
    while True:
        wait = max(0.0, next_at - time.monotonic()) if waiting else None
        if select.select([source], [], [], wait)[0]:
            data = os.read(source, 4096)
            if not data:
                return
            *lines, left = (left + data).split(b"\n")
            for line in lines[-1:]:                     # what came late is over
                pulses = parse(line.decode("ascii", "replace"))
                if pulses and time.monotonic() - last >= CLOSEST:
                    waiting, next_at = pulses, time.monotonic()
        if waiting and time.monotonic() >= next_at:
            _, ms, percent = waiting.pop(0)
            motor.pulse(ms, percent)
            last = time.monotonic()
            if waiting:
                next_at = last + (ms + waiting[0][0]) / 1000


def main():
    path = find()
    if path is None:
        return 3
    try:
        fd = os.open(path, os.O_RDWR | os.O_CLOEXEC)
    except OSError as e:
        print("rime-haptics: %s: %s" % (path, e.strerror), file=sys.stderr)
        return 3
    print("ready", flush=True)
    try:
        run(Motor(fd), sys.stdin.fileno())
    except OSError as e:
        if e.errno != errno.ENODEV:                     # the driver went away
            print("rime-haptics: %s" % e.strerror, file=sys.stderr)
        return 3
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
