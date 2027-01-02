"""The checks of run-guard-test.sh, which sets everything up. guard-probe.py <tree> <tests>"""
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time

from gi.repository import GLib

TREE, HERE = sys.argv[1:3]
spec = importlib.util.spec_from_file_location("walk", HERE + "/atspi-walk.py")
walk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(walk)
A = walk.ATSPI
W, BUS = os.environ["HEADLESS_W"], os.environ["AT_SPI_BUS_ADDRESS"]
RAN, RECEIVED = os.environ["GUARD_RAN"], TREE + "/pam.d/received"
tree = walk.Tree(walk.connect())
MARK = "LAB"
WRONG, RIGHT = "qzjxvkwy", "Hq7jxkzWv"
passed = failed = 0


def check(name, good, got=""):
    global passed, failed
    passed, failed = passed + bool(good), failed + (not good)
    print(("  ok   " if good else "  FAIL ") + name + ("" if good else "  -- " + str(got)[:600]), flush=True)


def run(*a):
    return subprocess.run(a, capture_output=True, text=True)


def read(p):
    return open(p, errors="replace").read()


def until(f, t=6.0):
    end = time.time() + t
    while time.time() < end:
        r = f()
        if r:
            return r
        time.sleep(0.05)
    return f()


class App:
    """A quickshell on one of the tree's entry files; the bus address is found, not given."""

    def __init__(self, entry, log, imports=None, wait=True):
        self.entry, self.log = TREE + "/" + entry, W + "/" + log
        env = {k: v for k, v in os.environ.items() if k != "AT_SPI_BUS_ADDRESS"}
        env.update(QT_LOGGING_RULES="qml=true", QT_FORCE_STDERR_LOGGING="1")
        if imports:
            env["QML_IMPORT_PATH"] = imports
        self.p = subprocess.Popen(["quickshell", "-p", self.entry], env=env, stdout=open(self.log, "w"),
                                  stderr=subprocess.STDOUT)
        if wait:
            until(lambda: "Configuration Loaded" in read(self.log), 40)
            time.sleep(3)

    def ipc(self, *a):
        r = run("quickshell", "-p", self.entry, "ipc", "call", *a)
        return r.stdout.strip() if r.returncode == 0 else "ERR " + (r.stderr or r.stdout).strip()

    def stop(self):
        self.p.terminate()
        self.p.wait()


def nodes():
    out = []
    for d, p in tree.apps():
        n = tree.node(d, p, 0, set())
        if n:
            out += walk.flatten(n)
    return out


def words(ns):
    return [n["name"] + "|" + n["description"] + "|" + str(text(n) or "") for n in ns]


def call(n, iface, method, body=None, reply=None):
    return tree.call(n["bus"], n["path"], A + "." + iface, method, body, reply)


def text(n):
    r = call(n, "Text", "GetText", GLib.Variant("(ii)", (0, -1)), GLib.VariantType("(s)"))
    return r[0] if r else None


def number(n, prop):
    r = tree.call(n["bus"], n["path"], walk.PROPS, "Get", GLib.Variant("(ss)", (A + ".Text", prop)),
                  GLib.VariantType("(v)"))
    return r[0] if r else None


def name(n):
    r = tree.call(n["bus"], n["path"], walk.PROPS, "Get", GLib.Variant("(ss)", (A + ".Accessible", "Name")),
                  GLib.VariantType("(v)"))
    return r[0] if r else None


def press(n):
    r = tree.call(n["bus"], n["path"], walk.ACTION, "DoAction", GLib.Variant("(i)", (0,)), GLib.VariantType("(b)"))
    return bool(r and r[0])


def write(n, t):
    r = call(n, "EditableText", "SetTextContents", GLib.Variant("(s)", (t,)), GLib.VariantType("(b)"))
    return bool(r and r[0])


def keys(*a, wait=0.5):
    run("wtype", *a)
    time.sleep(wait)


class Bus:
    """Everything that crosses the accessibility bus until stop()."""

    def __init__(self, label):
        self.f = W + "/" + label + ".bus"
        self.p = subprocess.Popen(["dbus-monitor", "--address", BUS], stdout=open(self.f, "w"),
                                  stderr=subprocess.STDOUT)
        time.sleep(0.6)

    def stop(self):
        time.sleep(0.6)
        self.p.terminate()
        self.p.wait()
        s = read(self.f)
        self.strings = [x for x in re.findall(r'string "((?:[^"\\]|\\.)*)"', s) if x]
        self.keys = s.count("member=NotifyListeners")
        self.events = re.findall(r"path=(\S+); interface=org\.a11y\.atspi\.Event\.\w+; member=(\w+)", s)
        return self


def leaks(bus, secrets):
    """Strings that hold two or more neighbouring characters of a secret, single keys, or its mask."""
    out = []
    for s in bus.strings:
        for sec in secrets:
            if any(sec[i:i + 3] in s for i in range(len(sec) - 2)) or (len(s) < 3 and s in sec):
                out.append(s)
                break
        else:
            if set(s) <= set("*●•"):
                out.append(s)
    return out


def text_events(bus, path=None):
    return [m for p, m in bus.events if m in ("TextChanged", "TextCaretMoved", "TextSelectionChanged")
            and (path is None or p == path)]


def notify():
    run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path",
        "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify", "LABAPP", "0", "",
        "LABTITLE", "LABBODY", "['default','LABOPEN','x','LABACTION']", "{}", "0")


def set_flag(p, v):
    return run("gdbus", "call", "--session", "-d", "org.a11y.Bus", "-o", "/org/a11y/bus", "-m",
               "org.freedesktop.DBus.Properties.Set", "org.a11y.Status", p, "<%s>" % str(bool(v)).lower()).returncode == 0


def flags():
    return run("gdbus", "call", "--session", "-d", "org.a11y.Bus", "-o", "/org/a11y/bus", "-m",
               "org.freedesktop.DBus.Properties.GetAll", "org.a11y.Status").stdout.strip()


def listener():
    p = subprocess.Popen([sys.executable, HERE + "/guard-listener.py"], stdout=open(W + "/listener.log", "a"),
                         stderr=subprocess.STDOUT)
    time.sleep(1.5)
    return p


def heard():
    return len(re.findall(r"^KEY", read(W + "/listener.log"), re.M))


open(W + "/listener.log", "w").close()


def state(sh):
    try:
        return json.loads(sh.ipc("shell", "state"))
    except ValueError:      # not up yet
        return {}


locked = lambda sh: state(sh).get("lockSecure") is True
free = lambda sh: state(sh).get("locked") is False
field = lambda: next((n for n in nodes() if n["role"] == "text" and "focused" in n["states"]), None)


def right(p):
    open(TREE + "/pam.d/right", "w").write(p)


def open_all(sh):
    notify()
    sh.ipc("notepad-toggle", "open")
    time.sleep(0.8)
    keys("LABNOTE some words", wait=0.6)
    sh.ipc("notification-toggle", "toggle")
    time.sleep(1.2)


POWER = ("Suspend", "Shut Down", "Reboot", "Log Out", "Lock", "Logout", "Restart")


right(RIGHT)


def want(section):
    only = os.environ.get("GUARD_ONLY", "").split()
    return not only or section in only


def unlock(sh):
    """A Shell that is stopped while it is locked locks again when it is started."""
    right(RIGHT)
    keys("-k", "Escape")
    keys(RIGHT, "-k", "Return", wait=0)
    return until(lambda: free(sh) and not state(sh).get("lockSecure"))


# ── 1. the flags, before any listener ────────────────────────────────────────
if want("flags"):
    print("── which switch publishes the Shell")
    for en, sr in ((0, 0), (0, 1), (1, 0), (1, 1)):
        a, b = set_flag("IsEnabled", en), set_flag("ScreenReaderEnabled", sr)
        sh = App("shell.qml", "flags.log")
        n0 = len(nodes())
        f0 = flags()
        open_all(sh)
        held = nodes()
        before = [w for w in words(held) if MARK in w]
        sh.ipc("lockscreen", "lock")
        until(lambda: locked(sh))
        time.sleep(1)
        after = [w for w in words(nodes()) if MARK in w]
        print("  note asked IsEnabled=%d ScreenReaderEnabled=%d%s, reads %s: %d nodes, marked %d unlocked, %d locked"
              % (en, sr, "" if b else " (no such property)", f0, n0, len(before), len(after)))
        check("IsEnabled=%d ScreenReaderEnabled=%d: nothing behind the lock is published" % (en, sr), not after, after)
        if not (en or sr):
            set_flag("IsEnabled", 1)
            time.sleep(2)
            ns = nodes()
            after = [w for w in words(ns) if MARK in w]
            check("switched on while locked: nothing behind the lock is published", not after, after)
            check("switched on while locked: the lock screen is", any("unlock" in n["description"] for n in ns), len(ns))
        now = flags()
        clock = [n for n in held if n["name"].startswith("Clock")]
        took = [press(n) for n in clock[:1]]
        ear, h = listener(), heard()
        keys("zq")
        print("  note flags when locked %s; a press behind the lock: %s; keys heard: %d; flags then %s"
              % (now, took, heard() - h, flags()))
        check("and no press is taken, no key heard", not any(took) and heard() == h, (took, heard() - h))
        ear.terminate()
        ear.wait()
        check("and it unlocks", unlock(sh), state(sh))
        sh.stop()
        time.sleep(0.5)

# ── 2. locked ────────────────────────────────────────────────────────────────
if want("lock"):
    set_flag("IsEnabled", 1)
    set_flag("ScreenReaderEnabled", 1)
    print("── locked, with a listener from before the lock")
    sh = App("shell.qml", "shell.log")
    ear = listener()
    sh.ipc("notepad-toggle", "open")
    time.sleep(1)
    h = heard()
    keys("abc")
    check("control: a listener hears what is typed into the notepad", heard() - h >= 3, heard() - h)
    sh.ipc("notepad-toggle", "close")
    sh.ipc("PowerMenu-toggle", "toggle")
    time.sleep(1.5)
    menu = [n for n in nodes() if n["name"] in POWER]
    check("control: the power menu is there to press", len(menu) >= 3, [n["name"] for n in menu])
    down = [n for n in menu if n["name"] == "Shut Down"]
    if down:
        press(down[0])
        time.sleep(1.5)
    sure = [n for n in nodes() if walk.ACTION in n["interfaces"] and n["name"] in ("Shut Down", "Shut down", "Confirm", "Power off")]
    sh.ipc("PowerMenu-toggle", "toggle")
    time.sleep(0.8)
    menu = [n for n in nodes() if n["name"] in POWER]
    open_all(sh)
    held = [n for n in nodes() if n["path"].rsplit("/", 1)[-1] not in ("root",)]
    marked = [n for n in held if MARK in n["name"] or MARK in (text(n) or "")]
    check("control: the marked words are readable before the lock", len(marked) >= 2, words(held)[:20])
    bus = Bus("locking")
    sh.ipc("lockscreen", "lock")
    first = [w for w in words(nodes()) if MARK in w]
    until(lambda: locked(sh))
    check("the session is locked", locked(sh), state(sh))
    time.sleep(1)
    ns = nodes()
    check("nothing behind the lock is published as it arrives", not first, first)
    check("nothing behind the lock is published once it is there", not [w for w in words(ns) if MARK in w],
          [w for w in words(ns) if MARK in w])
    pw = field()
    check("the password field is published and has the focus", pw is not None and "unlock" in pw["description"],
          [(n["role"], n["name"], n["description"], n["states"]) for n in ns][:12])
    print("  note the locked tree:", [(n["role"], n["name"], n["description"]) for n in ns])
    lockpaths = {n["path"] for n in ns}
    old = [n for n in held if n["path"] not in lockpaths]
    check("objects held since before the lock answer nothing", not [n for n in old if name(n) is not None],
          [n["name"] for n in old if name(n) is not None][:10])
    done = [n["name"] for n in old if walk.ACTION in n["interfaces"] and press(n)]
    check("and carry out nothing", not done, done[:12])
    open(W + "/power.log", "w").write(repr([(n["name"], n["path"]) for n in menu + sure]))
    done = [n["name"] for n in menu + sure if press(n)]
    time.sleep(1.5)
    check("no power action runs from outside", not done and read(RAN) == "", (done, read(RAN)))
    check("still locked", locked(sh), state(sh))
    allowed = {("shell", "state"), ("shell", "revision"), ("lockscreen", "unlock")}
    for a in (("notepad-toggle", "open"), ("notepad-toggle", "state"), ("nexus", "open", "about"), ("display", "status"),
              ("agent-help", "open", ""), ("window-switcher", "next"), ("overview-toggle", "open"),
              ("touchpad", "state"), ("focus-toggle", "state"), ("voice-ptt", "toggle")):
        r = sh.ipc(*a)
        check("ipc %s %s says only that it is locked" % a[:2], r in ("locked", ""), r)
    for a in ("PowerMenu-toggle", "dashboard-home", "clipboard-toggle", "context-menu", "screenrec-on", "wifi-toggle",
              "notification-toggle", "cheatsheet-toggle", "wallpaper-toggle"):
        sh.ipc(a, "toggle")
    time.sleep(1)
    log = read(sh.log)
    check("ipc opens no dashboard behind the lock", "dashboard mapped=true" not in log)
    bus.stop()
    check("the bus carried none of the marked words while it locked", not [s for s in bus.strings if MARK in s],
          [s for s in bus.strings if MARK in s][:8])

    # ── 3. the password ──────────────────────────────────────────────────────────
    print("── the password")
    pw = field() or pw
    open(RECEIVED, "w").close()
    bus = Bus("password")
    h = heard()


    def shows():
        return text(pw), number(pw, "CharacterCount"), number(pw, "CaretOffset")


    keys(WRONG)
    check("typed: the field reports no text, no length and no caret", shows() == ("", 0, 0), shows())
    keys("-k", "BackSpace", "-k", "BackSpace")
    check("the text cannot be written from outside", not write(pw, "written"))
    keys("-k", "Escape")
    keys(WRONG, "-k", "Return", wait=0)
    until(lambda: read(RECEIVED) != "")
    wrongly = until(lambda: [n["description"] for n in nodes() if "Wrong" in n["description"] or "Wrong" in n["name"]])
    check("a wrong password is refused, and a screen reader can read that", bool(wrongly) and locked(sh), wrongly)
    check("PAM was given exactly what was typed", read(RECEIVED).split("\n")[:-1] == [WRONG], read(RECEIVED))
    time.sleep(0.6)
    keys("ABC")
    check("Caps Lock is reported", any("Caps Lock" in w for w in words(nodes())), words(nodes()))
    keys("-k", "Escape")
    sh.ipc("thief", "steal")
    time.sleep(0.4)
    keys(WRONG[:5], "-k", "Return", wait=1.5)
    check("the focus was taken: the next keys are the password's all the same",
          read(RECEIVED).split("\n")[1:2] == [WRONG[:5]], read(RECEIVED))
    ear.terminate()
    ear.wait()
    ear = listener()     # one that arrives while it is locked
    h2 = heard()
    keys("é€Ω", "-M", "shift", "-k", "a", "-m", "shift", "-k", "space", "-k", "Return", wait=1.5)
    got = read(RECEIVED).split("\n")[2:3]
    check("accents, the third level, Shift and a space arrive as typed", got in (["é€ΩA "], ["é€Ωa "]), got)
    open(RECEIVED, "w").close()
    keys(RIGHT, "-k", "Return", wait=0)
    until(lambda: free(sh) and not state(sh).get("lockSecure"))
    check("the right password unlocks, Enter straight after its last character", free(sh), state(sh))
    check("and is exactly what was typed, each key once and in order", read(RECEIVED) == RIGHT + "\n", read(RECEIVED))
    time.sleep(1.5)
    bus.stop()
    secrets = [WRONG, RIGHT]
    check("no listener heard a key of it", heard() == h, heard() - h)
    check("no string on the bus holds any of it", not leaks(bus, secrets), leaks(bus, secrets)[:20])
    check("no key event crossed the bus", bus.keys == 0, bus.keys)
    check("no text, caret or selection event came from the field", not text_events(bus, pw["path"]),
          text_events(bus, pw["path"])[:20])

    # ── 4. unlocked again ────────────────────────────────────────────────────────
    print("── unlocked again")
    back = until(lambda: [w for w in words(nodes()) if "LABTITLE" in w], 4)
    check("what was open is published again", bool(back), words(nodes())[:12])
    h = heard()
    sh.ipc("notepad-toggle", "open")
    time.sleep(1)
    keys("abc")
    check("and a listener hears the notepad again", heard() - h >= 3, heard() - h)

    print("── locked from the power menu, and by the idle timer's command")
    sh.ipc("PowerMenu-toggle", "toggle")
    time.sleep(1.2)
    row = [n for n in nodes() if n["name"] == "Lock"]
    check("control: Lock is in the menu", bool(row))
    if row:
        press(row[0])
        until(lambda: locked(sh))
        time.sleep(1)
        w = [x for x in words(nodes()) if MARK in x]
        check("locked from the menu: nothing behind it is published", locked(sh) and not w, (state(sh), w))
        check("and the menu ran nothing else", read(RAN) == "", read(RAN))
        keys(RIGHT, "-k", "Return", wait=0)
        check("and it unlocks", until(lambda: free(sh)), state(sh))
    errs = [x for x in read(sh.log).splitlines() if re.search(r"TypeError|ReferenceError|NOT being checked|NOT ACTIVE", x)]
    check("the Shell logged no error", not errs, errs[:6])
    check("and says that requests are checked", "accessibility requests are checked" in read(sh.log))
    print("── locked by the idle timer, and what still works then")
    conf = read(TREE + "/src/config/hypridle.conf")
    check("the lock before sleep and on idle is the call tested above",
          re.search(r"lock_cmd = .* ipc call lockscreen lock\n", conf) and "before_sleep_cmd = loginctl lock-session" in conf
          and "on-timeout = loginctl lock-session" in conf)
    if shutil.which("swayidle"):
        idle = subprocess.Popen(["swayidle", "timeout", "2", "quickshell -p %s ipc call lockscreen lock" % sh.entry])
        until(lambda: locked(sh), 15)
        idle.terminate()
        time.sleep(1)
        w = [x for x in words(nodes()) if MARK in x]
        check("locked on idle: nothing behind it is published", locked(sh) and not w, (state(sh), w))
    else:
        print("  SKIP no swayidle")
        sh.ipc("lockscreen", "lock")
        until(lambda: locked(sh))
    for a in (("idle", "dim"), ("idle", "wake"), ("idle", "state"), ("keyboard-layout", "next"), ("keyboard-layout", "prev"),
              ("caffeine", "toggle"), ("caffeine", "toggle"), ("caffeine", "state"), ("touchpad", "stop"),
              ("lockscreen", "lock"), ("lockscreen", "unlock"), ("shell", "revision"), ("display", "revert"),
              ("nexus", "close"), ("overview-toggle", "close")):
        r = sh.ipc(*a)
        check("ipc %s %s still answers" % a, r != "locked" and not r.startswith("ERR"), r)
    check("still locked after all of them", locked(sh), state(sh))
    check("and it unlocks", unlock(sh), state(sh))

    sh.stop()
    ear.terminate()
    ear.wait()

# ── 5a. killed while locked, and started again ───────────────────────────────
if want("restart"):
    print("── killed while locked, and started again")
    sh = App("shell.qml", "restart.log")
    open_all(sh)
    sh.ipc("lockscreen", "lock")
    until(lambda: locked(sh))
    sh.p.send_signal(signal.SIGKILL)
    sh.p.wait()
    bus = Bus("restart")
    sh = App("shell.qml", "restart2.log", wait=False)
    seen, looks, end = set(), 0, time.time() + 40
    while time.time() < end and not (looks % 5 == 0 and locked(sh)):
        looks += 1
        for n in nodes():
            if n["role"] not in ("application", "frame", "label") or n["name"] not in ("", "quickshell") and n["role"] != "application":
                seen.add((n["role"], n["name"], n["description"]))
        time.sleep(0.05)
    notify()
    time.sleep(1.5)
    check("it locks again by itself", locked(sh), state(sh))
    other = [x for x in seen if x[0] != "text" or "unlock" not in x[2]]
    check("from its start until the lock is up only the lock screen is published (%d looks)" % looks, not other, other)
    bus.stop()
    check("and the bus carried nothing else", not [x for x in bus.strings if MARK in x], [x for x in bus.strings if MARK in x][:5])
    check("and it unlocks", unlock(sh), state(sh))
    sh.stop()

# ── 5b. the module missing, and broken ───────────────────────────────────────
if want("module"):
    for kind in ("missing", "broken"):
        print("── Rime.Guard " + kind)
        d = W + "/imports-" + kind
        os.makedirs(d + "/Rime")
        for p in os.environ["QML_IMPORT_PATH"].split(":"):
            for sub_, into in ((p, d), (p + "/Rime", d + "/Rime")):
                for e in os.listdir(sub_) if os.path.isdir(sub_) else ():
                    if e not in ("Rime", "Guard") and not os.path.lexists(into + "/" + e):
                        os.symlink(sub_ + "/" + e, into + "/" + e)
            if kind == "broken" and os.path.isdir(p + "/Rime/Guard") and not os.path.isdir(d + "/Rime/Guard"):
                os.makedirs(d + "/Rime/Guard")
                shutil.copy(p + "/Rime/Guard/qmldir", d + "/Rime/Guard/qmldir")
                open(d + "/Rime/Guard/librimeguard.so", "w").write("not a library")
        open(RAN, "w").close()
        sh = App("shell.qml", "module-" + kind + ".log", imports=d)
        check("the Shell starts, and its log says so", "rime-guard: NOT ACTIVE" in read(sh.log), read(sh.log)[-300:])
        sh.ipc("PowerMenu-toggle", "toggle")
        time.sleep(1.5)
        menu = [n for n in nodes() if n["name"] in POWER]
        check("control: the power menu is there to press", len(menu) >= 3, [n["name"] for n in menu])
        sh.ipc("lockscreen", "lock")
        check("it locks", until(lambda: locked(sh)), state(sh))
        time.sleep(1)
        for n in menu:
            press(n)
        time.sleep(1.5)
        check("the power menu's own check refuses what is pressed from outside", read(RAN) == "", read(RAN))
        check("ipc answers only that it is locked", sh.ipc("notepad-toggle", "open") == "locked")
        open(RECEIVED, "w").close()
        keys(WRONG, "-k", "Return", wait=1.5)
        check("a wrong password is refused", locked(sh) and read(RECEIVED) == WRONG + "\n", (state(sh), read(RECEIVED)))
        check("and the right one unlocks", unlock(sh), state(sh))
        sh.stop()

# ── 5. every kind of field ───────────────────────────────────────────────────
if want("fields"):
    print("── every kind of field, unlocked")
    sh = App("guard-fields.qml", "fields.log")
    ear = listener()
    for f in ("plain", "secret", "shown", "code"):
        if f == "shown":
            sh.ipc("fields", "focus", f)
            keys("w", wait=0.3)
            sh.ipc("fields", "reveal")
            sh.ipc("fields", "clear", f)
            time.sleep(0.4)
        sh.ipc("fields", "focus", f)
        time.sleep(0.4)
        n = next((x for x in nodes() if x["name"] == f or (x["name"] == "" and x["role"] == "text" and "focused" in x["states"])), None)
        bus, h = Bus("field-" + f), heard()
        keys(WRONG)
        typed = sh.ipc("fields", "read", f)
        seen = shows_ = (text(n), number(n, "CharacterCount"), number(n, "CaretOffset")) if n else None
        wrote = write(n, "written") if n else None
        sh.ipc("fields", "select", f)
        sh.ipc("fields", "put", f, WRONG + WRONG)
        sh.ipc("fields", "clear", f)
        bus.stop()
        if f == "plain":
            check("plain: a screen reader gets the text and the keys, as before",
                  seen == (WRONG, len(WRONG), len(WRONG)) and heard() - h >= len(WRONG) and wrote, (seen, heard() - h, wrote))
        else:
            check(f + ": the field has what was typed", typed == WRONG, typed)
            check(f + ": it reports no text, length or caret, and takes none from outside",
                  seen == ("", 0, 0) and not wrote, (seen, wrote))
            check(f + ": nothing of it crossed the bus, typed, selected, replaced or cleared",
                  not leaks(bus, [WRONG]) and bus.keys == 0 and heard() == h and not text_events(bus),
                  (leaks(bus, [WRONG])[:10], bus.keys, heard() - h, text_events(bus)[:8]))

    print("── typing is the same with it")
    got, took = {}, {}
    for f in ("plain", "secret", "code"):
        sh.ipc("fields", "focus", f)
        sh.ipc("fields", "clear", f)
        keys("aé€", "-M", "shift", "-k", "b", "-m", "shift", "-k", "dead_acute", "-k", "e", "-k", "BackSpace", "xy", "-k", "Left", "c")
        got[f] = [sh.ipc("fields", "read", f)]
        sh.ipc("fields", "clear", f)
        keys("-P", "z", "-s", "1200", "-p", "z")
        held_ = sh.ipc("fields", "read", f)
        got[f].append(len(held_) > 5 and set(held_) == {"z"})
        keys("-P", "BackSpace", "-s", "2500", "-p", "BackSpace")
        got[f].append(sh.ipc("fields", "read", f))
        if shutil.which("wl-copy"):
            run("wl-copy", "pasted text")
            keys("-M", "ctrl", "-k", "v", "-m", "ctrl")
            got[f].append(sh.ipc("fields", "read", f))
            sh.ipc("fields", "clear", f)
        t = time.time()
        keys("abcdefghij" * 20, wait=0)
        whole = until(lambda: sh.ipc("fields", "read", f) == "abcdefghij" * 20, 10)
        took[f] = round(time.time() - t, 2)
        got[f].append(bool(whole))
        sh.ipc("fields", "clear", f)
    print("  note typed:", got["plain"], "200 keys took", took)
    check("accents, Shift, a dead key, BackSpace, Left, a held key, paste and 200 quick keys: as in a plain field",
          got["secret"] == got["plain"] == got["code"] and got["plain"][1] and got["plain"][-1], got)
    check("and no slower", took["secret"] <= took["plain"] + 0.5, took)

    if "GuardLoader {" in read(sh.entry):
        sh.ipc("fields", "focus", "plain")
        sh.ipc("fields", "second")
        time.sleep(1)
        to = sh.ipc("fields", "lock")
        time.sleep(0.3)
        keys("redirected")
        r = {f: sh.ipc("fields", "read", f) for f in ("plain", "lockfield")}
        check("while closed, keys sent to a window behind the lock reach the lock's",
              to in r and r == {**{f: "" for f in r}, to: "redirected"}, (to, r))
        sh.ipc("fields", "unlock")
    sh.stop()
    ear.terminate()

print("run-guard-test: passed=%d failed=%d" % (passed, failed))
sys.exit(1 if failed else 0)
