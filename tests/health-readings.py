#!/usr/bin/env python3
"""Made-up readings for run-health-app-test.sh, as rime-watch and rime-remoted leave them on disk.

    health-readings.py          a month from an Android phone, and today from a watch
    health-readings.py watch    from a watch alone
    health-readings.py peer     what another machine with a watch sent: yesterday whole, and how the watch is
"""
import json
import math
import os
import sys
from datetime import datetime, timedelta
from pathlib import Path

home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "rime/health"
today = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
ms = lambda day, minutes: int((day + timedelta(minutes=minutes)).timestamp() * 1000)


def watch(day):
    lines = [{"kind": "asleep", "start": ms(day, -70), "end": ms(day, -70), "value": 1.0},
             {"kind": "asleep", "start": ms(day, 380), "end": ms(day, 380), "value": 0.0},
             {"kind": "heart_rate", "start": ms(day, 1), "end": ms(day, 1), "value": 44.0},
             {"kind": "heart_rate", "start": ms(day, 2), "end": ms(day, 2), "value": 60.0}]
    lines += [{"kind": "steps", "start": ms(day, 3 + i), "end": ms(day, 4 + i), "value": 1000.0} for i in range(9)]
    for s in lines + lines[-1:]:        # the last batch came twice
        utc = datetime.utcfromtimestamp(s["start"] / 1000).date()
        with open(home / f"{utc}.jsonl", "a") as f:
            f.write(json.dumps(s) + "\n")


def phone(day, n):
    stages, at = [], -65
    for length, stage in [(25, "light"), (55, "deep"), (40, "light"), (22, "rem"), (6, "awake"), (60, "light"), (45, "deep"), (50, "light"), (38, "rem"), (4, "awake"), (44, "light"), (31, "rem")]:
        stages.append([ms(day, at), ms(day, at + length), stage])
        at += length
    out = {"day": day.date().isoformat(), "steps": 3000 + (n * 2731) % 9000, "metres": 6010.5, "kcal": 2210.0, "heart": [48, 71, 162],
           "sleep": [{"start": ms(day, -65), "end": ms(day, at), "stages": stages}],
           "oxygen": [[ms(day, 60), 96.0], [ms(day, 90), 91.0], [ms(day, 120), 97.0]]}
    if n % 2 == 0:
        out["exercise"] = [{"start": ms(day, 420), "end": ms(day, 462), "kind": "running"}]
        out["weight"] = [[ms(day, 400), 70.4]]
        out["fat"] = [[ms(day, 400), 15.2]]
    d = home / "phone/pixel"
    d.mkdir(parents=True, exist_ok=True)
    (d / f"{out['day']}.json").write_text(json.dumps(out))


def peer(day):
    here = home / "peer/0123456789abcdef"
    here.mkdir(parents=True, exist_ok=True)
    lines = [{"kind": "asleep", "start": ms(day, -70), "end": ms(day, -70), "value": 1.0},
             {"kind": "asleep", "start": ms(day, 380), "end": ms(day, 380), "value": 0.0}]
    for m in range(0, 1440, 5):
        if not 780 <= m < 850:          # off the wrist after lunch
            busy = 70 if 420 <= m < 462 else 0
            lines.append({"kind": "heart_rate", "start": ms(day, m), "end": ms(day, m), "value": (50 if m < 380 else 72) + busy + round(6 * math.sin(m / 17))})
    lines += [{"kind": "steps", "start": ms(day, h * 60 + 5), "end": ms(day, h * 60 + 20), "value": n * 100.0} for h, n in enumerate([0] * 7 + [42, 9, 4, 6, 3, 11, 2, 0, 8, 5, 14, 7, 3, 2, 1])]
    for s in lines:
        utc = datetime.utcfromtimestamp(s["start"] / 1000).date()
        with open(here / f"{utc}.jsonl", "a") as f:
            f.write(json.dumps(s) + "\n")
    at = int(datetime.now().timestamp() * 1000) - 3 * 60000 - 5000
    (here / "watch.json").write_text(json.dumps({"name": "Galaxy Watch Ultra", "battery": 81, "charging": False, "at": at}))


home.mkdir(parents=True, exist_ok=True)
if sys.argv[1:] == ["peer"]:
    peer(today - timedelta(days=1))
    sys.exit()
watch(today)
if sys.argv[1:] != ["watch"]:
    for n in range(30):
        if n != 3:                      # a day nothing was worn
            phone(today - timedelta(days=n), n)
