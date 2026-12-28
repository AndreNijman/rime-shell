#!/usr/bin/env python3
"""rime-computers-link, played by a script, for run-computers-app-test.sh.

It says what the real one says (rime-os, rimed/rime-computers/src/app.rs) about
two made-up computers, answers what it is asked, and writes every command it
gets to $FAKE_LINK_LOG. The real one is tested against the real computer's
service in rime-os; this is for the screens.

A line written to the FIFO $FAKE_LINK_SAY is said as it is, so a test can make
something happen on a computer.
"""
import json
import os
import sys
import threading

log = open(os.environ["FAKE_LINK_LOG"], "a", buffering=1)
lock = threading.Lock()
now = int(os.environ.get("FAKE_LINK_NOW", "0"))


def say(**v):
    with lock:
        sys.stdout.write(json.dumps(v) + "\n")
        sys.stdout.flush()


CAN = {"approve": True, "touchpad": True, "rename": True, "tail": True, "lock": True}
vault = "none"
passcode = None
approvals = [{
    "id": "a1", "fingerprint": "f1", "tool": "run_command", "args": "command: git push origin fix/lid-sleep\ncwd: /home/rime/rime-shell",
    "summary": "Push the finished branch", "scopes": ["process.exec"], "reasons": ["Asks before it runs a command"], "expires": None,
    "session": "s", "native": False, "deciding": None}]
term = None
joined = False


def session(i, name, tone, label, needs=False, live=True, **more):
    return {"id": i, "started": 100 + i, "last": now - i * 60000, "name": name, "sub": "Claude · rime-shell", "own_name": None,
            "agent": "Claude", "place": "rime-shell", "state": "x", "label": label, "tone": tone, "needs": needs, "live": live,
            "paused": False, "detail": None, "model": None, "context": None, "branch": None, "sandbox": None, **more}


SESSIONS = [session(3, "Fix the lid sleep bug", "info", "working"),
            session(4, "Write the release notes", "warning", "waiting for you", True),
            session(2, "Tidy the tests", "subtext", "exited", live=False)]


def state():
    computers = [] if vault != "open" else [
        {"id": "k", "name": "katana", "phase": "up", "detail": "", "relay": False, "known": True, "live": 2, "needs": 1 + len(approvals),
         "can": CAN, "status": {"battery": None, "charging": False, "locked": False, "update": None}, "joined": joined},
        {"id": "l", "name": "L16", "phase": "up", "detail": "", "relay": True, "known": True, "live": 0, "needs": 0,
         "can": CAN, "status": {"battery": 81, "charging": False, "locked": False, "update": None}, "joined": None}]
    say(ev="state", vault=vault, computers=computers, pairing=False, joining=False)
    if vault == "open":
        say(ev="sessions", computer="k", list=SESSIONS)
        say(ev="sessions", computer="l", list=[])
        say(ev="asks", computer="k", approvals=approvals, requests=[
            {"id": 8, "effect": "Install htop", "reason": "to watch the build", "agent": "Claude", "project": "rime-shell"}],
            grants={"/home/rime/rime-shell": ["Bash(git status)"]}, system=[])
        say(ev="start", computer="k", projects=[{"root": "/home/rime/rime-shell", "name": "rime-shell"}, {"root": "/home/rime/notes", "name": "notes"}],
            agents=[{"agent": "claude", "name": "Claude Code", "found": True}, {"agent": "codex", "name": "Codex", "found": True}])


def pad(phase, **more):
    say(**{"ev": "pad", "phase": phase, "message": "", "command": "", "armed": [], "locked": [], "dragging": False, **more})


def screen(whole=True):
    cols, rows = term["cols"], term["rows"]
    text = {0: [[0, 11, "rime-shell ", "#a6e3a1", "", 1], [11, 1, "$", "", "", 0], [13, len(term["typed"]), term["typed"], "", "", 0]],
            1: [[0, 4, " OK ", "#1e1e2e", "#a6e3a1", 1], [5, 9, "82 passed", "", "", 0]]}
    say(ev="term", cols=cols, rows=rows, whole=whole, lines={str(r): text.get(r, []) for r in range(rows)}, row=0, col=13 + len(term["typed"]),
        cursor=True, back=term["back"], history=200, title="rime-shell", bell=False, phase="live", message="")


def say_from_fifo(path):
    while True:
        with open(path) as f:
            for line in f:
                v = json.loads(line)
                if v.get("ev") == "asks":
                    approvals[:] = v["approvals"]
                with lock:
                    sys.stdout.write(line)
                    sys.stdout.flush()


if os.environ.get("FAKE_LINK_SAY"):
    threading.Thread(target=say_from_fifo, args=(os.environ["FAKE_LINK_SAY"],), daemon=True).start()

state()
for line in sys.stdin:
    log.write(line)
    v = json.loads(line)
    do, tag = v["do"], v.get("tag")

    def done(ok=True, message="", **more):
        if tag is not None:
            say(ev="done", tag=tag, ok=ok, message=message, **more)

    if do == "create":
        passcode, vault = v["passcode"], "open"
        done(); state()
    elif do == "unlock":
        if v["passcode"] == passcode:
            vault = "open"
            done(); state()
        else:
            done(False, "That is not the passcode.")
    elif do == "lock":
        vault = "locked"
        say(ev="locked"); state()
    elif do == "watch" and "id" in v:
        say(ev="tail", computer=v["computer"], id=v["id"], lines=[
            "● The lid switch fires twice on this laptop.", "", "  I have moved the check behind the first event and",
            "  added a test for it.", "", "● Running the suite…", "  82 passed"])
    elif do in ("approve", "deny"):
        approvals[:] = [a for a in approvals if a["id"] != v["approval"]]
        done(True, "Allowed." if do == "approve" else "Denied."); state()
    elif do == "pair":
        done(True, "Paired with katana.", computer="k")
    elif do == "join":
        joined = v["code"] == "123456"
        done(joined, "This phone and katana are paired as Rime computers." if joined else "The code did not match, so the two computers did not pair; that code is now used up, so show a new one and try again")
        state()
    elif do == "reply":
        done(True, "Sent.")
    elif do == "start":
        done(True, "Started.", session={"id": 3, "started": 103})
    elif do == "term_open":
        term = {"cols": v["cols"], "rows": v["rows"], "typed": "", "back": 0}
        screen()
    elif do == "term_size" and term:
        term.update(cols=v["cols"], rows=v["rows"]); screen()
    elif do == "term_text" and term:
        term["typed"] += v["text"]; screen()
    elif do == "term_scroll" and term:
        term["back"] = max(0, min(200, term["back"] + v["lines"])); screen()
    elif do == "term_copy":
        say(ev="copy", text="what is on the screen")
    elif do == "pad_open":
        pad("off", command="rime remote devices grant pixel-7a input on")
    elif do == "pad_retry":
        pad("ready")
    elif do == "pad_mod":
        pad("ready", armed=[v["mod"]])
    elif tag is not None:
        done(True, "Done.")
