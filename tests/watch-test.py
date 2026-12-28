#!/usr/bin/env python3
"""Plays rime-watch, two apps and the person for tests/run-watch-test.sh.

    watch-test.py <staged qml> <runtime dir>
"""
import json, os, re, socket, subprocess, sys, time

qml, runtime = sys.argv[1:3]
path = f"{runtime}/rime-watch.sock"
passed = failed = 0


def check(what, good, saw=""):
    global passed, failed
    passed, failed = passed + bool(good), failed + (not good)
    print(f"  {'PASS' if good else 'FAIL'}  {what}" + ("" if good else f": {saw}"), flush=True)


def until(get, good, seconds=10):
    end = time.monotonic() + seconds
    while True:
        v = get()
        if good(v) or time.monotonic() > end:
            return v
        time.sleep(0.05)


class Daemon:
    """One client, as the shell is."""

    def __init__(self):
        self.listener = socket.socket(socket.AF_UNIX)
        self.listener.bind(path)
        self.listener.listen()
        self.listener.settimeout(20)

    def accept(self):
        self.s, _ = self.listener.accept()
        self.s.settimeout(10)
        self.f = self.s.makefile("r")

    def heard(self):
        try:
            return json.loads(self.f.readline() or "null")
        except TimeoutError:
            return None

    def quiet(self, seconds=0.7):
        """What else was said, if anything."""
        self.s.settimeout(seconds)
        try:
            return self.s.recv(4096)
        except TimeoutError:
            return b""
        finally:
            self.s.settimeout(10)
            self.f = self.s.makefile("r")

    def say(self, **m):
        self.s.sendall((json.dumps(m) + "\n").encode())

    def close(self):
        # A makefile() still open keeps the connection up.
        self.s.shutdown(socket.SHUT_RDWR)


def status(**changed):
    return {"t": "status", "paired": True, "connected": True, "name": "Galaxy Watch Ultra", "battery": 81,
            "charging": False, "notify": True, "calls": True, "media": True, "finding": False, "ringing": False, **changed}


def person(*args):
    r = subprocess.run(["quickshell", "-p", qml, "ipc", "call", "person", *args], capture_output=True, text=True)
    return r.stdout.strip()


def shell():
    try:
        return json.loads(person("status"))
    except json.JSONDecodeError:
        return {}


def gdbus(method, *args):
    return subprocess.run(["gdbus", "call", "--session", "-d", "org.freedesktop.Notifications", "-o", "/org/freedesktop/Notifications",
                           "-m", f"org.freedesktop.Notifications.{method}", "--", *args], capture_output=True, text=True, check=True).stdout


def notify(app, title, text, actions="[]", replaces=0, urgency=1, hints=""):
    return int(re.search(r"uint32 (\d+)", gdbus("Notify", app, str(replaces), "", title, text, actions,
                                                "{'urgency': <byte %d>%s}" % (urgency, hints), "0"))[1])


signals = open(f"{runtime}/signals", "w+")
monitor = subprocess.Popen(["gdbus", "monitor", "--session", "-d", "org.freedesktop.Notifications"], stdout=signals)


def signalled():
    signals.flush()
    return open(signals.name).read()


try:
    # Before rime-watch is there.
    until(shell, lambda s: "available" in s, 20)
    until(lambda: subprocess.run(["gdbus", "introspect", "--session", "-d", "org.freedesktop.Notifications", "-o", "/"], capture_output=True).returncode, lambda c: c == 0)
    first = notify("Signal", "Mia", "Lunch?", '["default", "Open", "inline-reply", "Reply", "read", "Mark as read"]')
    check("without rime-watch the shell runs and says there is none", shell().get("available") is False, shell())

    d = Daemon()
    d.accept()
    check("rime-watch starting later is found", True)
    check("it is told about Do Not Disturb first", d.heard() == {"t": "dnd", "on": False})
    m = d.heard() or {}
    note = (m.get("list") or [{}])[0]
    check("then what is on the phone already", m.get("t") == "notes" and len(m["list"]) == 1 and note["title"] == "Mia", m)
    check("... with the reply marked as one, and every action",
          sorted((a["id"], a["reply"]) for a in note.get("actions", [])) == [("default", False), ("inline-reply", True), ("read", False)], note)
    check("... and when it came", abs(note.get("time", 0) - time.time() * 1000) < 60_000, note)

    d.say(**status())
    s = until(shell, lambda s: s.get("connected"))
    check("the watch's name and charge are there to show", (s["name"], s["battery"]) == ("Galaxy Watch Ultra", 81), s)

    mail = notify("Mail", "Invoice", "Due Friday", urgency=2)
    m = d.heard() or {}
    check("a new notification goes to the watch", (m.get("t"), m.get("title"), m.get("urgent")) == ("note", "Invoice", True), m)
    key = m.get("key")
    notify("Mail", "Invoice", "Due today", replaces=mail, urgency=2)
    m = d.heard() or {}
    check("a changed one is sent again under its key, once", (m.get("key"), m.get("text")) == (key, "Due today") and not (more := d.quiet()), (m, locals().get("more")))
    gdbus("CloseNotification", str(mail))
    m = d.heard()
    check("one its app takes back leaves the watch", m == {"t": "gone", "key": key}, m)

    d.say(t="act", key=note["key"], action="read")
    got = until(signalled, lambda t: "ActionInvoked" in t)
    check("a button pressed on the watch is pressed here", f"ActionInvoked (uint32 {first}, 'read')" in got, got)
    if (m := d.heard()) != {"t": "gone", "key": note["key"]}:
        check("... and the notification goes", False, m)

    second = notify("Signal", "Mia", "Hello?", '["inline-reply", "Reply"]')
    key = (d.heard() or {}).get("key")
    d.say(t="act", key=key, action="inline-reply", text="on my way, 5 min \u2014 \"soon\"")
    got = until(signalled, lambda t: "NotificationReplied" in t)
    check("a reply typed on the watch reaches the app word for word",
          f"NotificationReplied (uint32 {second}, 'on my way, 5 min \u2014 \"soon\"')" in got, got)
    m = d.heard()
    check("... and the notification goes", m == {"t": "gone", "key": key}, m)

    third = notify("News", "Rain", "Later")
    key = (d.heard() or {}).get("key")
    d.say(t="dismiss", key="another-run-1")
    d.say(t="dismiss", key=key)
    m = d.heard()
    check("swiped away on the watch, gone here", m == {"t": "gone", "key": key} and shell()["cards"] == [], m)

    alarm = notify("Clock", "Work", "", urgency=2, hints=", 'x-rime-key': <'rime-clock'>")
    check("an alarm, which the watch rings itself, does not go to it", not (more := d.quiet()) and shell()["cards"] == ["Work"], more)
    gdbus("CloseNotification", str(alarm))
    more = d.quiet()

    person("calls", "false")
    person("media", "false")
    m = [d.heard(), d.heard()]
    check("calls and media can be kept off the watch", m == [{"t": "calls", "on": False}, {"t": "media", "on": False}], m)
    d.say(**status(calls=False))
    s = until(shell, lambda s: s.get("calls") is False)
    check("... and the switches show what rime-watch says", (s["notify"], s["calls"], s["media"]) == (True, False, True), s)

    faces = {"list": [{"id": "line", "name": "Rime Line"}, {"id": "stack", "name": "Rime Stack"}], "shown": False, "failed": False}
    light = {"name": "brightness", "value": 128, "min": 1, "max": 255}
    check("rime-watch from before faces and settings leaves none", (s["faces"], s["settings"]) == ([], []), s)
    d.say(**status(faces=faces, changing=False, settings=[light]))
    s = until(shell, lambda s: s.get("faces"))
    check("the faces and settings a watch offers are there", (s["faces"], s["face"], s["settings"]) == (["line", "stack"], "", [light]), s)
    person("face", "stack")
    person("set", "brightness", "200")
    m = [d.heard(), d.heard()]
    check("a face and a setting are asked for", m == [{"t": "face", "id": "stack"}, {"t": "set", "name": "brightness", "value": 200}], m)
    d.say(**status(faces={**faces, "current": "stack", "shown": True}, changing=False, settings=[light]))
    s = until(shell, lambda s: s.get("faceShown"))
    check("... and shown as the watch says they are", (s["face"], s["settings"]) == ("stack", [light]), s)

    person("dnd", "true")
    m = d.heard()
    check("Do Not Disturb goes to the watch", m == {"t": "dnd", "on": True}, m)
    d.say(t="dnd", on=False)
    s = until(shell, lambda s: s.get("dnd") is False)
    check("... and comes from it", s.get("dnd") is False, s)
    d.heard()  # The shell's own change, reported back; rime-watch drops what it knows.

    d.say(**status(ringing=True))
    s = until(shell, lambda s: s.get("cards"))
    check("a phone the watch looks for says so", s.get("cards") == ["Your watch is looking for this phone"], s)
    check("... and not to the watch", not (more := d.quiet()), more)
    probe = notify("Probe", "p", "")
    d.heard()
    gdbus("CloseNotification", str(probe - 1))
    m = until(d.heard, lambda m: m is None or m.get("t") == "quiet", 3)
    check("throwing the card away stops the ringing", m == {"t": "quiet"}, m)
    d.say(**status())
    d.say(**status(ringing=True))
    until(shell, lambda s: len(s.get("cards", [])) == 2)
    d.say(**status())
    s = until(shell, lambda s: len(s.get("cards", [])) == 1)
    check("stopped from the watch, the card goes", s.get("cards") == ["p"], s)
    more = d.quiet()
    check("... without another word", b"note" not in more, more)

    person("pair")
    m = d.heard()
    check("pairing is asked for", m == {"t": "pair"}, m)
    d.say(t="pairing", state="confirm", code="012345")
    s = until(shell, lambda s: s.get("pairing") == "confirm")
    check("the six digits keep their leading zero", s.get("code") == "012345", s)
    person("confirm", "true")
    m = d.heard()
    check("the answer goes back", m == {"t": "confirm", "ok": True}, m)

    d.close()
    s = until(shell, lambda s: s.get("available") is False)
    check("with rime-watch gone nothing is claimed about the watch", (s["connected"], s["battery"], s["pairing"]) == (False, -1, ""), s)
    d.accept()
    d.heard()
    m = d.heard() or {}
    check("a restarted rime-watch gets everything again", [n["title"] for n in m.get("list", [])] == ["p"], m)
except Exception as e:
    check("the run", False, repr(e))
finally:
    monitor.kill()
print(f"RESULT: watch: passed={passed} failed={failed}")
sys.exit(failed != 0)
