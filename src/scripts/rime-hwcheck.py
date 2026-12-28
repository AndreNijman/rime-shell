#!/usr/bin/env python3
"""What hardware this system has a driver for (Settings, Hardware check).

Prints {"parts": [{id, label, glyph, state, detail, test?}]}. `state` is
"found", "missing", or "unknown" when the answer could not be read. "found"
means the kernel registered a device of that kind; it does not say the part
works. Reads /sys, /proc and /dev and changes nothing.

    rime-hwcheck.py             the list
    rime-hwcheck.py --tone      left, then right, through the default speaker
RIME_HW_ROOT=<dir> reads another tree (the tests).
"""
import glob, json, math, os, struct, subprocess, sys, tempfile, wave

ROOT = os.environ.get("RIME_HW_ROOT", "")


def read(path):
    try:
        with open(path, errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def find(pattern):
    return sorted(glob.glob(ROOT + pattern))


def name(path):
    return os.path.basename(path)


def bits(text):
    """An input capability mask: hex words, most significant first."""
    value = 0
    for word in text.split():
        value = (value << 64) | int(word, 16)
    return value


def inputs():
    out = []
    for d in find("/sys/class/input/event*"):
        try:
            caps = {k: bits(read(f"{d}/device/capabilities/{k}")) for k in ("abs", "key", "ff")}
        except ValueError:
            continue
        out.append((read(f"{d}/device/name"), caps))
    return out


def drm():
    panels = [p for p in find("/sys/class/drm/card*-*") if read(p + "/status") == "connected"]
    return [f"{name(p).split('-', 1)[1]} {(read(p + '/modes').splitlines() or [''])[0]}".strip() for p in panels]


def sensors():
    kinds = {"in_accel_x_raw": "movement", "in_anglvel_x_raw": "rotation", "in_magn_x_raw": "compass",
             "in_illuminance_raw": "light", "in_illuminance_input": "light", "in_proximity_raw": "proximity",
             "in_pressure_input": "pressure", "in_pressure_raw": "pressure"}
    seen = []
    for d in find("/sys/bus/iio/devices/iio:device*"):
        for f, kind in kinds.items():
            if os.path.exists(f"{d}/{f}") and kind not in seen:
                seen.append(kind)
    return seen


def power(kind):
    return [d for d in find("/sys/class/power_supply/*") if read(d + "/type") == kind
            and read(d + "/scope") != "Device"]


def battery():
    out = []
    for d in power("Battery"):
        level, status = read(d + "/capacity"), read(d + "/status").lower()
        out.append(", ".join(x for x in (level + "%" if level else "", status) if x) or name(d))
    return out


def pcm(way):
    return [l.split(":")[1].strip() for l in read(ROOT + "/proc/asound/pcm").splitlines()
            if way in l and l.count(":") >= 2]


def cameras():
    # A phone's camera chain is dozens of video nodes; its sensors are the
    # media entities that say so, and a webcam's node is named for itself.
    names = [read(d + "/name") for d in find("/sys/class/video4linux/v4l-subdev*")]
    lenses = [n for n in names if any(s in n.lower() for s in ("imx", "ov", "s5k", "gn", "hi8", "sensor"))]
    return lenses or [read(d + "/name") for d in find("/sys/class/video4linux/video*") if "cam" in read(d + "/name").lower()]


def part(id, label, glyph, seen, none="No driver found", test=None):
    seen = [s for s in seen if s]
    p = {"id": id, "label": label, "glyph": glyph, "state": "found" if seen else "missing",
         "detail": ", ".join(dict.fromkeys(seen))[:120] if seen else none}
    if test and seen:
        p["test"] = test
    return p


def parts():
    ins = inputs()
    KEY_POWER, KEY_VOLUP, ABS_MT_X, FF_RUMBLE = 116, 115, 0x35, 0x50
    gpu = [os.path.basename(os.path.realpath(d + "/device/driver")) for d in find("/sys/class/drm/renderD*")
           if os.path.exists(d + "/device/driver")]
    if not os.path.isdir(ROOT + "/sys/class"):
        sys.exit("rime-hwcheck: /sys is not readable here")
    return [
        part("screen", "Screen", "󰍹", drm(), "No connected panel found", "colour"),
        part("touch", "Touchscreen", "󰆽", [n for n, c in ins if c["abs"] >> ABS_MT_X & 1], test="touch"),
        part("gpu", "Graphics", "󰢮", gpu),
        part("buttons", "Side buttons", "󰐥", [n for n, c in ins if c["key"] >> KEY_POWER & 1 or c["key"] >> KEY_VOLUP & 1]),
        part("speaker", "Speakers", "󰓃", pcm("playback"), test="speaker"),
        part("mic", "Microphone", "󰍬", pcm("capture"), test="mic"),
        part("wifi", "Wi-Fi", "󰤨", [name(os.path.dirname(d)) for d in find("/sys/class/net/*/wireless") + find("/sys/class/net/*/phy80211")]),
        part("bluetooth", "Bluetooth", "󰂯", [name(d) for d in find("/sys/class/bluetooth/hci*") if ":" not in name(d)]),
        part("modem", "Calls and mobile data", "󰒢", [name(d) for d in find("/sys/class/wwan/wwan*") if not name(d).count("port")]),
        part("gps", "Location (GPS)", "󰆤", [name(d) for d in find("/sys/class/gnss/gnss*")]),
        part("nfc", "NFC", "󰎔", [name(d) for d in find("/sys/class/nfc/nfc*")]),
        part("camera", "Cameras", "󰄀", cameras()),
        part("torch", "Torch", "󰉄", [name(d) for d in find("/sys/class/leds/*") if "torch" in name(d) or "flash" in name(d)]),
        part("vibration", "Vibration", "󰕧", [n for n, c in ins if c["ff"] >> FF_RUMBLE & 1]),
        part("sensors", "Movement and light sensors", "󰵉", sensors()),
        fingerprint(),
        part("battery", "Battery", "󰁹", battery()),
        part("charging", "Charging", "󰂄", [name(d) for k in ("USB", "Mains", "Wireless") for d in power(k)]),
        part("usb", "USB port", "󰕓", [name(d) for d in find("/sys/class/udc/*") + find("/sys/class/typec/port[0-9]")]),
        part("tpu", "AI cores (TPU)", "󰚩", [name(d) for d in find("/dev/janeiro*") + find("/dev/edgetpu*")]),
    ]


def fingerprint():
    """fprintd is the only thing that knows a reader when it sees one."""
    p = {"id": "fingerprint", "label": "Fingerprint reader", "glyph": "󰈷", "state": "unknown",
         "detail": "Can't tell: the fingerprint service is not running"}
    try:
        r = subprocess.run(["busctl", "--system", "call", "net.reactivated.Fprint", "/net/reactivated/Fprint/Manager",
                            "net.reactivated.Fprint.Manager", "GetDevices"], capture_output=True, text=True, timeout=4)
    except (OSError, subprocess.TimeoutExpired):
        return p
    if r.returncode == 0:
        n = int((r.stdout.split() + ["", "0"])[1])
        p.update(state="found" if n else "missing", detail="Reader found" if n else "No reader found")
    return p


def tone():
    rate = 48000
    frames = bytearray()
    for side in (0, 1):
        for i in range(int(rate * 0.7)):
            t = i / rate
            fade = min(1, t / 0.03, (0.7 - t) / 0.03)
            v = int(9000 * fade * math.sin(2 * math.pi * 440 * t))
            frames += struct.pack("<hh", *((v, 0) if side == 0 else (0, v)))
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(rate); w.writeframes(bytes(frames))
        f.flush()
        for player in ("pw-play", "paplay"):
            try:
                return subprocess.run([player, f.name], timeout=10).returncode
            except FileNotFoundError:
                continue
            except subprocess.TimeoutExpired:
                return 1
    return 127


if __name__ == "__main__":
    if sys.argv[1:] == ["--tone"]:
        sys.exit(tone())
    print(json.dumps({"parts": parts()}, ensure_ascii=False))
