#!/usr/bin/env python3
"""rime-apps-helper, played by a script, for run-store-app-test.sh.

It says what the real one says (rime-os, nix/mobile/store) about a handful of
apps, installs them without installing anything, and writes every command it
gets to $FAKE_STORE_LOG. The real one is tested against a real Flatpak in
rime-os; this is for the screens.

$FAKE_STORE_START is how the list of apps stands at first (ready). A line
written to the FIFO $FAKE_STORE_SAY is laid over the state and said.
"""
import json
import os
import sys
import threading
import time
import urllib.parse

log = open(os.environ["FAKE_STORE_LOG"], "a", buffering=1)
lock = threading.RLock()


def say(**v):
    with lock:
        sys.stdout.write(json.dumps(v) + "\n")
        sys.stdout.flush()


def app(i, name, summary, fit="phone", kind="flathub", own=""):
    return {"kind": kind, "id": i, "name": name, "summary": summary, "icon": "", "fit": fit, "with": own}


APPS = {a["id"]: a for a in [
    app("org.gnome.Fractal", "Fractal", "Chat on Matrix"),
    app("org.localsend.localsend_app", "LocalSend", "Share files to nearby devices"),
    app("org.gnome.Podcasts", "Podcasts", "Listen to your favourite shows"),
    app("com.github.johnfactotum.Foliate", "Foliate", "Read e-books"),
    app("de.haeckerfelix.Shortwave", "Shortwave", "Listen to internet radio"),
    app("org.example.Wide", "Drafting Table", "Draw plans to scale", "wide"),
    app("org.example.Broken", "Broken", "Never installs", "unknown"),
    app("org.example.Slow", "Slow", "Takes its time", "unknown"),
    app("org.gnome.Clocks", "Clocks", "Keep track of time", own="org.gnome.clocks"),
]}
DROID = {a["id"]: {**a, "from": "F-Droid"} for a in [app("org.example.notes", "Plain Notes", "Notes, and nothing else", kind="android"),
                                                     app("org.example.map", "Pocket Map", "Maps you can take along", kind="android")]}


def opened(path):
    """An app file: what it is goes by its name."""
    name = os.path.basename(path)
    if name == "damaged.apk":
        return None
    out = {**app("org.example.reader", "Pocket Reader", "", kind="android"), "file": "opened-1", "from": name, "version": "2.1", "size": 31_000_000, "signer": "Pocket Reader Makers",
           "fingerprint": "ab" * 32, "listed": "F-Droid", "here": None, "problem": "", "clash": False, "data": 0,
           "reach": [{"what": w} for w in ("The internet", "Photos, music and files", "Notifications", "The camera")]}
    here = state["android"]["installed"].get(out["id"])
    if name == "other-signer.apk":
        out.update(signer="Someone Else", listed="")
        if here:
            out.update(clash=True, problem="The version on this phone was signed by someone else, so this may not be from the same maker. Android won’t put it over that one.")
    if name == "newer-android.apk":
        out.update(listed="", problem="It needs Android 15, and this phone has Android 13.")
    if here:
        out["here"] = {"version": here["version"], "same": here["version"] == out["version"]}
    return out

ABOUT = {
    "description": "Listen to podcasts on your phone, without an account.\n\n• Follow your shows\n• Listen without a connection\n• Pick up where you stopped\n\n"
                   "Everything it knows stays on this phone. Shows can be moved in and out with the file every other podcast app reads, "
                   "so leaving is as easy as arriving.",
    "developer": "The GNOME Project", "verified": True, "licence": "GPL-3.0-or-later", "free": True, "version": "26.1", "date": 1788220800,
    "shots": [], "homepage": "https://example.org", "installs": 9000}


def picture(width, height, ground, ink):
    """A screenshot of nothing in particular: a bar, a few lines and a block, in the app's colours."""
    lines = "".join(f'<rect x="{width * 0.08:.0f}" y="{height * (0.2 + 0.09 * i):.0f}" width="{width * (0.8 - 0.13 * (i % 3)):.0f}" height="{height * 0.03:.0f}"/>' for i in range(5))
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}"><rect width="{width}" height="{height}" fill="{ground}"/><g fill="{ink}">'
           f'<rect width="{width}" height="{height * 0.1:.0f}"/>{lines}<rect x="{width * 0.08:.0f}" y="{height * 0.7:.0f}" width="{width * 0.84:.0f}" height="{height * 0.22:.0f}"/></g></svg>')
    return {"url": "data:image/svg+xml," + urllib.parse.quote(svg), "width": width, "height": height}


# Tall ones, wide ones, one that is not there, and most have none.
SHOTS = {
    "com.github.johnfactotum.Foliate": [picture(1600, 1000, "#f4ecd8", "#7a6a4a")],
    "org.gnome.Podcasts": [picture(720, 1440, "#fdf6ee", "#c0623a"), picture(720, 1440, "#c0623a", "#f6dcc4"), picture(720, 1440, "#fdf6ee", "#c0623a")],
    "org.example.Wide": [picture(1600, 1000, "#e8eef4", "#3b6a94"), picture(1600, 1000, "#e8eef4", "#944a3b")],
    "org.localsend.localsend_app": [{"url": "file:///nowhere.png", "width": 720, "height": 1440}]}
CATEGORIES = [("Phone", "Made for phones", 412), ("Chat", "Chat and social", 180), ("Games", "Games", 520), ("Media", "Music and video", 410),
              ("Photos", "Photos and drawing", 300), ("News", "News and reading", 120), ("Learn", "Learning", 210), ("Tools", "Tools", 640)]
state = {
    "catalog": os.environ.get("FAKE_STORE_START", "ready"), "count": 2995, "updates": [], "checked": 0, "jobs": [], "free": 48_000_000_000,
    "installed": {"org.gnome.Fractal": {"name": "Fractal", "version": "12", "size": 61_000_000, "icon": ""}},
    "android": {"there": "setup", "installed": {}, "play": False, "count": 5129, "updates": [], "categories": [], "repos": [
        {"id": "fdroid", "name": "F-Droid", "address": "https://f-droid.org/repo", "on": True, "own": False, "about": "Free, open-source apps that F-Droid builds itself", "size": 26_000_000, "list": "ready", "why": "", "count": 5129},
        {"id": "izzy", "name": "IzzyOnDroid", "address": "https://apt.izzysoft.de/fdroid/repo", "on": False, "own": False, "about": "More open-source apps, as their makers built them", "size": 5_000_000, "list": "off", "why": "", "count": 0}]}}


def push():
    say(ev="state", **state)


def lay(under, over):
    for k, v in over.items():
        if isinstance(v, dict) and isinstance(under.get(k), dict) and v:
            lay(under[k], v)
        else:
            under[k] = v


def say_from_fifo(path):
    while True:
        with open(path) as f:
            for line in f:
                with lock:
                    lay(state, json.loads(line))
                    push()


def end(job, ok=True, cancelled=False):
    with lock:
        if job not in state["jobs"]:
            return
        place = state["android"] if job["kind"] == "android" else state
        if ok and not cancelled:
            if job["act"] == "remove":
                place["installed"].pop(job["id"], None)
            elif job["act"] == "install":
                place["installed"][job["id"]] = {"name": job["name"], "version": "2.1" if job["file"] else "26.1", "size": 8_000_000, "icon": ""}
            else:
                place["updates"] = [u for u in place["updates"] if job["id"] and u["id"] != job["id"]]
        if ok:
            state["jobs"].remove(job)
        else:
            job.update(step="failed", error="Can’t reach Flathub. Check the connection and try again.")
        say(ev="ended", job=job, ok=ok, cancelled=cancelled)
        push()


def work(job):
    steps = [("removing", 0.5)] if job["act"] == "remove" else [("downloading", 0.2), ("downloading", 0.62), ("installing", 0.95)]
    for step, done in steps:
        time.sleep(0.35)
        with lock:
            if job not in state["jobs"]:
                return
            job.update(step=step, done=done, size=0 if step == "removing" else 182_000_000)
            say(ev="job", job=job)
        if job["id"] == "org.example.Broken":
            return end(job, ok=False)
        while job["id"] == "org.example.Slow" and job in state["jobs"]:
            time.sleep(0.05)
    time.sleep(0.35)
    end(job)


if os.environ.get("FAKE_STORE_SAY"):
    threading.Thread(target=say_from_fifo, args=(os.environ["FAKE_STORE_SAY"],), daemon=True).start()

push()
for line in sys.stdin:
    log.write(line)
    q = json.loads(line)
    do = q["do"]
    ok, message, more = True, "", {}
    everything = {**APPS, **DROID}
    if do == "home":
        more = {"shelves": [] if state["catalog"] != "ready" else [
            {"title": "Talk and share", "apps": [APPS["org.gnome.Fractal"], APPS["org.localsend.localsend_app"]]},
            {"title": "Listen and read", "apps": [APPS["org.gnome.Podcasts"], APPS["com.github.johnfactotum.Foliate"], APPS["de.haeckerfelix.Shortwave"]]}],
            "categories": [] if state["catalog"] != "ready" else [{"id": i, "title": t, "count": n} for i, t, n in CATEGORIES]}
    elif do == "search":
        text = q["text"].lower().strip()
        more = {"text": q["text"], "apps": [a for a in everything.values() if any(w.startswith(text) for w in (a["name"] + " " + a["summary"]).lower().split())
                                            and (a["kind"] != "android" or state["android"]["there"] == "ready")]}
    elif do == "list":
        more = {"apps": [a for a in APPS.values() if not a["with"]] + (list(DROID.values()) if state["android"]["there"] == "ready" else [])}
    elif do == "app":
        if q["id"] in everything:
            more = {"app": {**everything[q["id"]], **ABOUT, "shots": SHOTS.get(q["id"], []), **({"download": 4_200_000, "warnings": ["NonFreeNet"], "reach": [{"what": "The camera"}], "developer": "", "verified": False} if q["kind"] == "android" else {})}}
        else:
            ok, message = False, "That app isn’t on Flathub for this phone."
    elif do == "cost":
        more = {"download": 182_000_000 if q["id"] != "de.haeckerfelix.Shortwave" else 24_000_000, "space": 640_000_000 if q["id"] != "org.example.Wide" else 90_000_000_000,
                "reach": [{"what": "The internet", "strong": False}, {"what": "All your files", "strong": True}]}
    elif do == "refresh":
        if state["catalog"] != "ready":
            state["catalog"] = "loading"; push(); time.sleep(0.3); state["catalog"] = "ready"
        push()
    elif do == "repo":
        for r in state["android"]["repos"]:
            if r["id"] == q["id"]:
                r.update(on=q["on"], list="ready" if q["on"] else "off", count=1312 if q["on"] else 0)
        push()
    elif do == "repo_add":
        if "fingerprint" in q["address"] or q["fingerprint"]:
            state["android"]["repos"].append({"id": "mine", "name": "Example Repo", "address": "https://apps.example.org/repo", "on": True, "own": True, "about": "", "size": 0, "list": "ready", "why": "", "count": 12})
            push()
        else:
            ok, message = False, "It needs the fingerprint of its key too. The page you have the address from should show it."
    elif do == "repo_remove":
        state["android"]["repos"] = [r for r in state["android"]["repos"] if r["id"] != q["id"]]
        push()
    elif do == "open":
        found = opened(q["path"])
        ok, message, more = found is not None, "" if found else "The file is damaged or isn’t an Android app.", {"app": found} if found else {}
    elif do in ("install", "remove", "update"):
        with lock:
            state["jobs"] = [j for j in state["jobs"] if (j["id"], j["kind"]) != (q["id"], q["kind"])]
            job = {"id": q["id"], "kind": q["kind"], "act": do, "name": q.get("name", ""), "step": "starting", "done": 0, "size": 0, "error": "", "data": bool(q.get("data")), "file": q.get("file", "")}
            state["jobs"].append(job)
            push()
        threading.Thread(target=work, args=(job,), daemon=True).start()
    elif do == "cancel":
        for job in [j for j in state["jobs"] if (j["id"], j["kind"]) == (q["id"], q["kind"])]:
            if job["step"] == "failed":
                state["jobs"].remove(job); push()
            else:
                end(job, cancelled=True)
    if "tag" in q:
        say(ev="done", tag=q["tag"], ok=ok, message=message, **more)
