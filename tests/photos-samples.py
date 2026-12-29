#!/usr/bin/env python3
"""photos-samples.py <home>: pictures and films for run-photos-app-test.sh, made up: colours running into each other.

Today: two photos, one with its raw, one of them turned by its Exif note alone, and a film. Yesterday: a screenshot. Then
photos back through three months, one a file no program can read, and one in Downloads.
"""
import os
import struct
import subprocess
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path

home = Path(sys.argv[1])
camera, shots, down = (home / p for p in ("Pictures/Camera", "Pictures/Screenshots", "Downloads"))
for d in (camera, shots, down):
    d.mkdir(parents=True, exist_ok=True)
now = datetime.now().replace(second=0, microsecond=0) - timedelta(minutes=2)
COLOURS = [("f2b28a", "35506b"), ("d9c9a0", "3e5b41"), ("8fb3cf", "2c2f45"), ("e8a0a0", "5a2f3b"), ("c5d3c0", "546a7b"), ("f0d9a8", "a3543d")]


def ff(*a):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, a)], check=True)


def exif(path, taken, turn=1):
    """When it was taken and which way is up, as a camera writes them."""
    date = taken.strftime("%Y:%m:%d %H:%M:%S").encode() + b"\0"
    ifd0 = struct.pack("<H", 2) + struct.pack("<HHIHH", 0x0112, 3, 1, turn, 0) + struct.pack("<HHII", 0x8769, 4, 1, 38) + bytes(4)
    sub = struct.pack("<H", 1) + struct.pack("<HHII", 0x9003, 2, len(date), 56) + bytes(4)
    body = b"Exif\0\0II*\0" + struct.pack("<I", 8) + ifd0 + sub + date
    whole = path.read_bytes()
    path.write_bytes(whole[:2] + b"\xff\xe1" + struct.pack(">H", len(body) + 2) + body + whole[2:])


def stamp(path, when):
    os.utime(path, (when.timestamp(), when.timestamp()))


def photo(path, i, when, size="1600x1200", turn=1):
    a, b = COLOURS[i % len(COLOURS)]
    ff("-f", "lavfi", "-i", f"gradients=s={size}:c0=0x{a}:c1=0x{b}:n=2:seed={i}:d=1:speed=0.00001", "-frames:v", 1, "-q:v", 3, path)
    if path.suffix == ".jpg":
        exif(path, when, turn)
    stamp(path, when)


photo(camera / "one.jpg", 0, now)
(camera / "one.dng").write_bytes(b"II*\0" + bytes(4000))
stamp(camera / "one.dng", now)
photo(camera / "turned.jpg", 1, now - timedelta(minutes=5), turn=6)
ff("-f", "lavfi", "-i", "gradients=s=720x1280:c0=0x8fb3cf:c1=0x2c2f45:n=2:seed=9:d=7:r=10", "-c:v", "mpeg4", "-q:v", 6, camera / "film.mp4")
stamp(camera / "film.mp4", now - timedelta(minutes=10))
photo(shots / "screen.png", 3, now - timedelta(days=1), "540x1200")
for n in range(24):
    photo(camera / f"old {n}.jpg", n, now - timedelta(days=3 + 4 * n), ["1600x1200", "1200x1600", "1600x900", "1200x1200"][n % 4])
(camera / "broken.jpg").write_bytes(b"\xff\xd8 not a picture")
stamp(camera / "broken.jpg", now - timedelta(days=2))
photo(down / "sent.jpg", 5, now - timedelta(days=2, hours=1))
print(int(time.time()))
