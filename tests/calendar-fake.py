#!/usr/bin/env python3
"""Stands in for rime-calendar (rime-os): two calendars and an account, made-up events around today, kept in memory.

    calendar-fake.py SOCKET LOG

Every request goes into LOG as a line of JSON. A line on stdin is pushed to every client as it is. rime-os tests the real one.
"""
import datetime
import json
import os
import select
import socket
import sys
import time


def at(days, hour=0, minute=0):
    d = datetime.datetime.combine(datetime.date.today() + datetime.timedelta(days=days), datetime.time(hour, minute))
    return int(d.timestamp() * 1000)


HOUR = 3600_000
CALENDARS = [
    {"id": "home", "name": "Home", "shown": True, "kind": "phone", "account": "", "accountName": "", "trouble": "", "writable": True, "removable": False},
    {"id": "club", "name": "Club", "shown": True, "kind": "online", "account": "acc", "accountName": "sam@example.org", "trouble": "", "writable": True, "removable": False},
    {"id": "days", "name": "Public holidays", "shown": True, "kind": "link", "account": "", "accountName": "", "trouble": "", "writable": False, "removable": True},
]
ACCOUNTS = [{"id": "acc", "name": "sam@example.org", "trouble": ""}]
events = {}


def add(title, start, end, calendar="home", **more):
    n = str(len(events) + 1)
    events[n] = {"id": n, "calendar": calendar, "title": title, "place": "", "start": start, "end": end, "allDay": False, "answer": "", "cancelled": False,
                 "notes": "", "repeat": "", "until": "", "repeats": "", "reminders": [10], "otherReminders": 0, "guests": [], "organiser": "", "link": "", "series": False, **more}
    return n


# In an hour's time, whatever the time is, so that there is a next one.
soon = (int(time.time() * 1000) // HOUR + 1) * HOUR
add("Robotics workshop", soon, soon + 2 * HOUR, repeat="weekly", series=True, place="Hall 2", notes="Bring the drill.", reminders=[60, 10])
add("Pick up the drawings", soon + 2 * HOUR + HOUR // 2, soon + 3 * HOUR, "club", place="on the way home")
add("Family dinner", soon + 3 * HOUR, soon + 5 * HOUR, "club", answer="none", organiser="kim@example.org",
    guests=[{"name": "Kim", "address": "kim@example.org", "answer": "yes"}, {"name": "Sam", "address": "sam@example.org", "answer": "none"}])
if os.environ.get("FAKE_MONTH"):        # a month as full as the drawing's
    first = datetime.date.today().replace(day=1)
    off = lambda d: (first - datetime.date.today()).days + d - 1
    for a, b, c in ((3, 5, "club"), (4, 4, "days"), (9, 9, "home"), (10, 12, "days"), (15, 15, "home"), (16, 19, "club"), (18, 18, "home"), (23, 24, "home"), (25, 25, "club")):
        add("Something", at(off(a)), at(off(b) + 1), c, allDay=True)
add("Camp", at(9), at(12), "club", allDay=True)

BRIEF = ("id", "calendar", "title", "place", "start", "end", "allDay", "answer", "cancelled")
brief = lambda e: {k: e[k] for k in BRIEF}
shown = lambda: [e for e in events.values() if next(c for c in CALENDARS if c["id"] == e["calendar"])["shown"]]
within = lambda a, b: sorted((brief(e) for e in shown() if e["start"] < b and e["end"] >= a), key=lambda e: e["start"])

path, log = sys.argv[1:]
try:
    os.unlink(path)
except FileNotFoundError:
    pass
server = socket.socket(socket.AF_UNIX)
server.bind(path)
server.listen()
clients = {}        # socket: [what came so far, its range]
preferred = "home"


def send(c, m):
    try:
        c.sendall(json.dumps(m).encode() + b"\n")
    except OSError:
        pass


def tell(c, what="all"):
    if what != "events":
        send(c, {"t": "calendars", "calendars": CALENDARS, "accounts": ACCOUNTS, "default": preferred})
    send(c, {"t": "soon", "events": [e for e in within(at(0), at(8)) if e["answer"] != "no"]})
    if clients[c][1]:
        a, b = clients[c][1]
        send(c, {"t": "events", "start": a, "end": b, "events": within(a, b)})


def ask(c, m):
    global preferred
    t, more, why = m["t"], {}, ""
    e = events.get(m.get("id"))
    if t == "watch":
        clients[c][1] = (m["start"], m["end"])
        return tell(c, "events")
    if t == "event":
        if e:
            more["event"] = {**e, "writable": e["calendar"] != "days"}
        else:
            why = "That event isn't there any more"
    elif t == "save":
        new = {k: m[k] for k in ("calendar", "title", "place", "notes", "start", "end", "allDay", "repeat", "until")}
        if "reminders" in m:
            new["reminders"] = m["reminders"]
        if e:
            e.update(new)
            more["id"] = e["id"]
        else:
            title, start, end = new.pop("title"), new.pop("start"), new.pop("end")
            more["id"] = add(title, start, end, **new)
    elif t == "remove":
        events.pop(m["id"], None)
    elif t == "answer":
        e["answer"] = m["answer"]
    elif t == "search":
        more["events"] = [brief(e) for e in events.values() if m["text"].lower() in (e["title"] + e["place"] + e["notes"]).lower()]
    elif t == "show":
        next(x for x in CALENDARS if x["id"] == m["id"])["shown"] = m["on"]
    elif t == "prefer":
        preferred = m["id"]
    elif t == "new_calendar":
        CALENDARS.append({**CALENDARS[0], "id": m["name"], "name": m["name"], "removable": True})
        more["id"] = m["name"]
    elif t == "remove_calendar":
        CALENDARS[:] = [x for x in CALENDARS if m["id"] not in (x["id"], x["account"])]
        ACCOUNTS[:] = [x for x in ACCOUNTS if x["id"] != m["id"]]
        for n in [n for n, x in events.items() if not any(x["calendar"] == y["id"] for y in CALENDARS)]:
            del events[n]
    elif t == "caldav":
        why = "" if m["password"] == "secret" else "That name or password isn't right"
        if not why:
            ACCOUNTS.append({"id": "new", "name": m["user"], "trouble": ""})
            CALENDARS.append({**CALENDARS[1], "id": "work", "name": "Work", "account": "new", "accountName": m["user"]})
    elif t == "google_start":
        more["address"] = "about:blank"
    elif t == "take":
        add("From a file", at(1, 12), at(1, 13), m["calendar"])
        more["count"] = 1
    send(c, {"t": "answer", "n": m["n"], "ok": not why, "why": why, **more})
    if t not in ("event", "search", "app", "refresh"):
        for other in clients:
            tell(other)


stdin = [sys.stdin]
while True:
    for s in select.select([server, *stdin, *clients], [], [])[0]:
        if s is server:
            c, _ = server.accept()
            clients[c] = [b"", None]
            tell(c)
        elif s is sys.stdin:
            line = sys.stdin.readline()
            if not line:
                stdin = []
            for c in clients if line.strip() else ():
                send(c, json.loads(line))
        else:
            data = s.recv(65536)
            if not data:
                del clients[s]
                break
            *lines, clients[s][0] = (clients[s][0] + data).split(b"\n")
            for line in lines:
                m = json.loads(line)
                shut = {**m, "password": "(a password)"} if "password" in m else m
                with open(log, "a", encoding="utf-8") as f:
                    f.write(json.dumps(shut) + "\n")
                ask(s, m)
