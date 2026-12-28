#!/usr/bin/env python3
"""vtouch.py: a finger for the phone suite.

    vtouch.py <fifo> <WxH> <command> [args] [then <command> [args]] ...

Writes to the FIFO that tests/mobile-touch-shim.c reads. Positions are pixels.

    tap X Y                     down, 50 ms, up
    hold X Y MS                 a long press
    swipe X0 Y0 X1 Y1 MS [REST] a drag at even speed; REST ms still before letting go
    press X Y MS                a finger put down and kept there
    drag X0 Y0 X1 Y1 MS         the same, without letting go (a later `up`)
    on X0 Y0 X1 Y1 MS           a finger already down, moved further
    two X0 Y0 X1 Y1             a second finger lands before the first lifts
    up                          lift
    wait MS
"""
import sys
import time

fifo, size, *words = sys.argv[1:]
W, H = (int(n) for n in size.split("x"))
out = open(fifo, "w", buffering=1)


def put(verb, i, x=None, y=None):
    out.write("%s %d" % (verb, i) + ("" if x is None else " %.6f %.6f" % (x / W, y / H)) + "\n")


def nap(ms):
    time.sleep(ms / 1000)


def slide(x0, y0, x1, y1, ms, down=True):
    if down:
        put("down", 1, x0, y0)
    n = max(2, int(ms / 8))
    t0 = time.monotonic()
    for k in range(1, n + 1):
        time.sleep(max(0, t0 + ms / 1000 * k / n - time.monotonic()))
        put("move", 1, x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n)


def run(verb, a):
    if verb == "tap":
        put("down", 1, *a); nap(50); put("up", 1)
    elif verb == "hold":
        put("down", 1, a[0], a[1]); nap(a[2]); put("up", 1)
    elif verb == "swipe":
        slide(*a[:5]); nap(a[5] if len(a) > 5 else 0); put("up", 1)
    elif verb == "press":
        put("down", 1, a[0], a[1]); nap(a[2])
    elif verb == "drag":
        slide(*a[:5])
    elif verb == "on":
        slide(*a[:5], down=False)
    elif verb == "two":
        put("down", 1, a[0], a[1]); nap(40); put("down", 2, a[2], a[3]); nap(40); put("up", 1); nap(40); put("up", 2)
    elif verb == "up":
        put("up", 1)
    elif verb == "wait":
        nap(a[0])
    else:
        sys.exit("vtouch: no such command: " + verb)


part = []
for w in words + ["then"]:
    if w == "then":
        run(part[0], [float(n) for n in part[1:]])
        part = []
    else:
        part.append(w)
