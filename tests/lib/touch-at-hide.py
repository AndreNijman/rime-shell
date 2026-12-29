#!/usr/bin/env python3
"""touch-at-hide.py <protocol log> <touch fifo> <y>: a swipe up from the pill that
begins in the instant the shell takes one of its windows away.

The log is the shell's own (WAYLAND_DEBUG=client): the window goes as it says so,
and the compositor has not heard of it yet. The panel is 1080x2400.
"""
import sys
import time

log, fifo, edge = open(sys.argv[1], "rb"), open(sys.argv[2], "w", buffering=1), float(sys.argv[3])
log.seek(0, 2)
end = time.monotonic() + 4
while b"attach(nil" not in log.read():
    if time.monotonic() > end:
        sys.exit("no window went")
at = lambda verb, y: fifo.write("%s 1 0.5 %.6f\n" % (verb, y / 2400))
at("down", edge)
t0 = time.monotonic()
for k in range(1, 12):
    time.sleep(max(0, t0 + k * 0.008 - time.monotonic()))
    at("move", edge + (1300 - edge) * k / 11)
fifo.write("up 1\n")
