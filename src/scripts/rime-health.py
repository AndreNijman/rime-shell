#!/usr/bin/env python3
"""The health readings on this machine, a day at a time, for app-health.qml.

    rime-health.py [DAYS]      one JSON list on stdout, the oldest day first

Two feeds end in the same folder (rime-os, docs/nixos/watch.md): a watch joined
to this phone writes its own readings as they come, one line each in
<UTC day>.jsonl, and an Android phone sends whole days of its health record to
phone/<device>/<day>.json. The record knows more and is corrected later, so it
leads; the watch fills in what the record does not have yet.
"""
import json
import os
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

HERE = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "rime/health"


def local_day(ms):
    return datetime.fromtimestamp(ms / 1000).date().isoformat()


def record(day):
    """The day as an Android phone sent it: the newest, when two phones did."""
    found = sorted(HERE.glob(f"phone/*/{day}.json"), key=lambda p: p.stat().st_mtime)
    for path in reversed(found):
        try:
            return json.loads(path.read_text())
        except ValueError:
            print(f"rime-health: {path} is damaged", file=sys.stderr)
    return {}


def watch(first):
    """What the watch measured, by local day."""
    out = {}
    asleep = None
    # The files are cut at midnight UTC, the days here are not.
    names = sorted(p for p in HERE.glob("*.jsonl") if p.stem >= (first - timedelta(days=2)).isoformat())
    samples = []
    for path in names:
        for line in path.read_text().splitlines():
            try:
                s = json.loads(line)
                samples.append((s["start"], s["end"], s["kind"], float(s["value"])))
            except (ValueError, KeyError, TypeError):
                print(f"rime-health: a damaged line in {path}", file=sys.stderr)
    # A batch the watch sent twice counts once.
    for start, end, kind, value in sorted(set(samples)):
        if kind == "asleep":
            if value:
                asleep = asleep or start
            elif asleep:
                out.setdefault(local_day(start), {}).setdefault("sleep", []).append({"start": asleep, "end": start, "stages": []})
                asleep = None
            continue
        day = out.setdefault(local_day(start), {})
        if kind == "heart_rate":
            day.setdefault("beats", []).append(value)
        else:
            name = {"steps": "steps", "distance_m": "metres", "calories": "kcal"}.get(kind)
            if name:
                day[name] = day.get(name, 0) + value
    for day in out.values():
        beats = day.pop("beats", None)
        if beats:
            day["heart"] = [round(min(beats)), round(sum(beats) / len(beats)), round(max(beats))]
    return out


def merged(day, sent, seen):
    # Both counted the same walk, and whichever is behind has the smaller number.
    for name in ("steps", "metres"):
        both = [x[name] for x in (sent, seen) if name in x]
        if both:
            sent[name] = round(max(both))
    for name in ("kcal", "sleep"):
        if name not in sent and name in seen:
            sent[name] = seen[name]
    if "heart" in seen:
        low, mean, high = sent.get("heart", seen["heart"])
        sent["heart"] = [min(low, seen["heart"][0]), mean, max(high, seen["heart"][2])]
    return {**sent, "day": day}


def main():
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 30
    today = date.today()
    first = today - timedelta(days=count - 1)
    seen = watch(first)
    days = [(first + timedelta(days=i)).isoformat() for i in range(count)]
    json.dump([merged(d, record(d), seen.get(d, {})) for d in days], sys.stdout, separators=(",", ":"))


main()
