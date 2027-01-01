#!/usr/bin/env python3
"""fake-radios.py: nmcli, bluetoothctl and systemctl for the network panel's tests.

Linked under those names in front of the real ones, so no test touches a
machine's Wi-Fi, Bluetooth or VPN. Unlike fake-nmcli it keeps a state
($FAKE_RADIOS/state.json, which a test may write) and takes a password the way
the real tools do: on stdin or in a passwd-file. Every call goes to
$FAKE_RADIOS/log with the command lines of the programs that started it, which
is where a secret must never stand.

What nmcli 1.54 was seen to do on pretend radios, and this does too: a first
connection that fails leaves its profile behind ("half"), and the next one then
fails on that profile, whatever the password; an enterprise profile asks for the
user name as well as the password; `-g` puts a backslash before a colon.
"""
import json, os, sys, time

D = os.environ["FAKE_RADIOS"]
me, a = os.path.basename(sys.argv[0]), sys.argv[1:]
line = " ".join(a)


def load():
    for _ in range(20):
        try:
            return json.load(open(f"{D}/state.json"))
        except ValueError:
            time.sleep(0.02)
    sys.exit(9)


s = load()


def save():
    tmp = f"{D}/.state.{os.getpid()}"
    json.dump(s, open(tmp, "w"))
    os.replace(tmp, f"{D}/state.json")


def note(text):
    with open(f"{D}/log", "a") as f:
        f.write(text + "\n")


def parents():
    out, p = [], os.getppid()
    for _ in range(3):
        try:
            out.append(open(f"/proc/{p}/cmdline").read().replace("\0", " "))
            p = int(open(f"/proc/{p}/stat").read().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError):
            break
        if p <= 1:
            break
    return " <- ".join(x for x in out if "quickshell" not in x)


note(f"{me} {line}  <- {parents()}")


def net(ssid):
    return next((n for n in s["wifi"] if n["ssid"] == ssid), None)


def stdin():
    return sys.stdin.readline().rstrip("\n")


def uuid(name):
    return name.encode().hex()


def name_of(x):
    return next((n for n in s["saved"] + [v["name"] for v in s["vpn"]] if uuid(n) == x), x)


def half():
    return s.setdefault("half", [])


def join(n, pw, user=None, made=""):
    time.sleep(s.get("slow", 0))
    if n is None or n.get("pw", "") != pw or n.get("user") != user:
        if made and made not in s["saved"]:
            s["saved"].append(made)
            half().append(made)
            save()
        print("Error: Connection activation failed: Secrets were required, but not provided.", file=sys.stderr)
        sys.exit(4)
    s["active"] = n["ssid"]
    n.pop("hidden", None)
    s["half"] = [x for x in half() if x != n["ssid"]]
    if n["ssid"] not in s["saved"]:
        s["saved"].append(n["ssid"])
    save()


if me == "nmcli":
    if "dev wifi list" in line:
        if s["radio"]:
            for n in sorted(s["wifi"], key=lambda n: -n["signal"]):
                if not n.get("hidden"):
                    sec = "WPA2 802.1X" if n.get("user") else "WPA2" if n.get("pw") else ""
                    print(f'{"*" if n["ssid"] == s["active"] else ""}:{n["ssid"].replace(":", chr(92) + ":")}:{n["signal"]}:{sec}')
    elif line.startswith("radio wifi"):
        if a[-1] in ("on", "off"):
            s["radio"] = a[-1] == "on"
            save()
        else:
            print("enabled" if s["radio"] else "disabled")
    elif line == "-g DEVICE,TYPE dev":
        print("eth0:ethernet")
        if s["present"]:
            print("wlan0:wifi")
    elif line == "-t -f TYPE,STATE dev":
        print("ethernet:" + ("connected" if s.get("cable") else "unavailable"))
    elif "dev wifi connect" in line:
        n = net(a[a.index("connect") + 1])
        if n and n.get("hidden") and "hidden" not in a:
            sys.exit(10)
        ssid = a[a.index("connect") + 1]
        if ssid in half():
            print("Error: 802-11-wireless-security.key-mgmt: property is missing.", file=sys.stderr)
            sys.exit(1)
        join(n, stdin() if "--ask" in a else "", made=ssid)
    elif line.startswith("con add"):
        ssid = a[a.index("ssid") + 1]
        s["saved"] = [x for x in s["saved"] if x != ssid] + [ssid]
        half().append(ssid)
        save()
    elif line.startswith("con up id") or line.startswith("con up uuid"):
        name = name_of(a[3])
        if name not in s["saved"]:
            sys.exit(10)
        if "passwd-file" in a:
            given = dict(x.split(":", 1) for x in open(a[a.index("passwd-file") + 1]).read().splitlines())
            join(net(name), given.get("802-1x.password") or given.get("802-11-wireless-security.psk"), given.get("802-1x.identity"))
        elif name not in half():
            s["active"] = name
            save()
        else:
            sys.exit(4)
    elif line.startswith("con up"):
        for v in s["vpn"]:
            v["on"] = v["name"] == a[2]
        save()
        sys.exit(0 if any(v["on"] for v in s["vpn"]) else 10)
    elif line.startswith("con down") or line.startswith("connection down"):
        a[2] = name_of(a[-1])
        if a[2] == s["active"]:
            s["active"] = ""
        for v in s["vpn"]:
            if v["name"] == a[2]:
                v["on"] = False
        save()
    elif line.startswith("connection delete") or line.startswith("con delete"):
        a[2] = name_of(a[-1])
        s["saved"] = [x for x in s["saved"] if x != a[2]]
        s["half"] = [x for x in half() if x != a[2]]
        if s["active"] == a[2]:
            s["active"] = ""
        save()
    elif "-g 802-11-wireless.ssid" in line:
        name = name_of(a[-1])
        print(name if line.startswith("-e no") else name.replace(":", chr(92) + ":"))
    elif "-g 802-11-wireless-security.key-mgmt" in line:
        print("" if name_of(a[-1]) in half() else "wpa-psk")
    elif "con show" in line or "connection show" in line:
        act = "--active" in a
        rows = [(x, "802-11-wireless", x == s["active"]) for x in s["saved"]] + [(v["name"], "wireguard", v["on"]) for v in s["vpn"]]
        for name, kind, on in rows:
            if act and not on:
                continue
            print(f"{uuid(name) if 'UUID' in line else name}:{kind}" + (":" + ("yes" if on else "no") if "ACTIVE" in line else ""))
elif me == "systemctl":
    if "is-active" in a:
        print("inactive")
        sys.exit(3)
elif me == "bluetoothctl":
    if a[:1] == ["show"]:
        if s["adapter"]:
            print(f"Controller 00:11:22:33:44:55 (public)\n\tPowered: {'yes' if s['power'] else 'no'}")
    elif a[:1] == ["devices"]:
        for d in s["bt"]:
            if len(a) == 1 or d.get({"Paired": "paired", "Connected": "on"}[a[1]]):
                print(f'Device {d["mac"]} {d["name"]}')
    elif a[:1] == ["power"]:
        s["power"] = a[1] == "on"
        save()
    elif a[:1] in (["connect"], ["disconnect"], ["remove"], ["untrust"]):
        time.sleep(s.get("slow", 0))
        for d in s["bt"]:
            if d["mac"] == a[1] and a[0] != "untrust":
                d["on"] = a[0] == "connect"
                if a[0] == "remove":
                    d["paired"] = False
        save()
    elif not a:
        want = None
        for x in sys.stdin:
            x = x.strip()
            if x.startswith("pair "):
                want = next((d for d in s["bt"] if d["mac"] == x[5:]), None)
            elif want is not None and x:
                if x == want.get("pin", "yes"):
                    want["paired"] = want["on"] = True
                    save()
                    note("paired " + want["name"])
                want = None
