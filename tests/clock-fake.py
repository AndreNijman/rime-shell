#!/usr/bin/env python3
"""Stands in for rime-clock (rime-os nix/mobile/clock) in tests/run-clock-app-test.sh.

    clock-fake.py <socket> <log>      a line on standard input: "ring ID"

Keeps a list, does what it is asked as far as the screen can tell, and writes every request to <log>.
"""
import json
import os
import selectors
import socket
import sys
import time

path, log = sys.argv[1:]
items, ringing, made = {}, [], 0
clients, sel = {}, selectors.DefaultSelector()


def now():
    return int(time.time() * 1000)


def tell(s):
    s.sendall((json.dumps({"t": "clock", "items": list(items.values()), "ringing": ringing}) + "\n").encode())


def asked(m):
    global made
    kind, i = m["t"], items.get(m.get("id"))
    if kind in ("alarm", "timer"):
        if not i:
            made += 1
            i = items[f"p{made}"] = {"id": f"p{made}", "kind": kind, "gone": False, "snoozed": False, "left": 0, "length": 0, "hour": 0, "minute": 0, "days": 0}
        i.update({k: v for k, v in m.items() if k not in ("t", "id")}, next=now() + m.get("length", 8 * 3600_000))
    elif kind == "on" and m["on"]:
        i["next"] = now() + (i["left"] or 8 * 3600_000)
    elif kind == "on":
        i["left"], i["next"] = max(0, i["next"] - now()), 0
    elif kind == "remove":
        i["gone"] = True
    else:
        ringing.clear()
        return
    i["changed"] = now()


server = socket.socket(socket.AF_UNIX)
server.bind(path)
server.listen()
sel.register(server, selectors.EVENT_READ)
sel.register(sys.stdin, selectors.EVENT_READ)
while True:
    for key, _ in sel.select():
        f = key.fileobj
        if f is server:
            s, _ = server.accept()
            clients[s] = b""
            sel.register(s, selectors.EVENT_READ)
            tell(s)
            continue
        if f is sys.stdin:
            line = os.read(0, 4096).decode().split()
            if not line:
                sys.exit()
            ringing[:] = line[1:]
        else:
            got = f.recv(4096)
            if not got:
                sel.unregister(f)
                del clients[f]
                continue
            *lines, clients[f] = (clients[f] + got).split(b"\n")
            for line in lines:
                with open(log, "ab") as out:
                    out.write(line + b"\n")
                asked(json.loads(line))
        for s in clients:
            tell(s)
