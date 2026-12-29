#!/usr/bin/env python3
"""rime-photos-backup against a stand-in for Google (photos-google-fake.py): what arrives, what is never sent twice, and
what happens when the line, the storage or the sign-in goes. Its own home, keyring, network and power; no real account.
"""
import hashlib
import json
import os
import random
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOOL = HERE.parent / "bin/rime-photos-backup"
good = bad = 0


def check(what, ok, more=""):
    global good, bad
    if ok:
        good += 1
        print(f"  PASS  {what}")
    else:
        bad += 1
        print(f"  FAIL  {what} {more}")


class Rig:
    def __init__(self, at):
        self.at, self.home, self.google = at, at / "home", at / "google"
        for d in (self.home / "Pictures/Camera", self.home / "Videos", self.home / "Downloads", self.google, at / "bin", at / "power/usb"):
            d.mkdir(parents=True)
        (at / "power/usb/type").write_text("USB\n")
        self.power(True)
        self.network("802-11-wireless", 4)
        self.tool("secret-tool", 'case "$1" in store) cat > "$KEYRING";; lookup) [ -e "$KEYRING" ] && cat "$KEYRING";; clear) rm -f "$KEYRING";; esac')
        self.tool("busctl", 'for w; do last=$w; done; cat "$RIG/net-$last"')
        self.tool("notify-send", 'echo "$*" >> "$RIG/notes"')
        self.tool("systemd-inhibit", 'echo held >> "$RIG/holds"; exec cat')
        self.server = subprocess.Popen([sys.executable, HERE / "photos-google-fake.py", self.google], stdout=subprocess.PIPE, text=True)
        port = self.server.stdout.readline().strip()
        self.env = {"PATH": f"{at / 'bin'}:{os.environ['PATH']}", "HOME": str(self.home), "RIG": str(at), "KEYRING": str(at / "keyring"), "RIME_PHOTOS_TEST_GOOGLE": f"http://127.0.0.1:{port}",
                    "RIME_PHOTOS_TEST_POWER": str(at / "power"), "LC_ALL": "C.UTF-8"}

    def tool(self, name, what):
        p = self.at / "bin" / name
        p.write_text("#!/bin/sh\n" + what + "\n")
        p.chmod(0o755)

    def power(self, on):
        (self.at / "power/usb/online").write_text("1" if on else "0")

    def network(self, kind, metered):
        (self.at / "net-PrimaryConnectionType").write_text(json.dumps({"type": "s", "data": kind}))
        (self.at / "net-Metered").write_text(json.dumps({"type": "u", "data": metered}))

    def orders(self, *words):
        (self.google / "orders").write_text(" ".join(words))

    def call(self, *a):
        return subprocess.run([sys.executable, TOOL, *map(str, a)], env=self.env, capture_output=True, text=True, timeout=120)

    def status(self):
        return json.loads(self.call("status").stdout)

    def there(self):
        return json.loads((self.google / "state.json").read_text())

    def file(self, name, size=3000, seed=None):
        p = self.home / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(random.Random(seed or name).randbytes(size))
        return p

    def key(self):
        p = self.home / "Downloads/client_secret_1.json"
        p.write_text(json.dumps({"installed": {"client_id": "someone", "client_secret": "THE-SECRET"}}))
        return p

    def connect(self):
        """As a person in a browser would: the address it says to open is opened, and leads back."""
        p = subprocess.Popen([sys.executable, TOOL, "connect"], env=self.env, stdout=subprocess.PIPE, text=True)
        said = []
        for line in p.stdout:
            said.append(json.loads(line))
            if "open" in said[-1]:
                urllib.request.urlopen(said[-1]["open"]).read()
        p.wait()
        return said


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main(r):
    print("── signing in ──")
    check("without a key it says what is missing", "no key" in r.call("connect").stdout)
    a, b = r.file("Pictures/Camera/IMG_1.jpg"), r.file("Pictures/Camera/IMG_1.dng", 40000)
    r.call("run")
    check("and nothing is sent before anybody asked for it", not (r.google / "state.json").exists())
    k = r.key()
    r.orders("untick")
    check("a box left unticked is said", "ticked" in json.dumps(r.connect()) and not (r.at / "keyring").exists() and k.exists())
    r.orders()
    said = r.connect()
    check("signed in through the browser", said[-1].get("done"), said)
    check("the downloaded key is gone, for the keyring has it", not k.exists() and "THE-SECRET" in (r.at / "keyring").read_text())
    left = [str(p) for p in r.home.rglob("*") if p.is_file() and (b"THE-SECRET" in p.read_bytes() or b'"rt"' in p.read_bytes())]
    check("and it is in no file", not left, left)
    s = r.status()
    check("backup is on, two wait", s["settings"]["on"] and s["waiting"]["count"] == 2 and (r.home / ".config/rime-photos/backup-on").exists(), s)

    print("── what goes where ──")
    dark, brought, down = r.file("Pictures/Darkroom/edit.jpg"), r.file("Pictures/From Google Photos/x.jpg"), r.file("Downloads/meme.png")
    jxl, again = r.file("Pictures/Camera/IMG_2.jxl", 70000), r.file("Pictures/Trip/copy.jpg", seed="Pictures/Camera/IMG_1.jpg")
    r.file("Pictures/Camera/notes.txt")
    r.file("Pictures/.thumbs/hidden.jpg")
    film = r.file("Videos/FILM_1.mp4", 40 * 1024**2 + 77)
    r.power(False)
    r.call("run")
    check("on battery nothing goes", not r.there()["items"] and r.status()["held"] == "power")
    r.power(True)
    r.network("gsm", 1)
    r.call("run")
    check("nor over mobile data", not r.there()["items"] and r.status()["held"] == "wifi")
    r.network("802-11-wireless", 1)
    r.call("run")
    check("nor over Wi-Fi that counts what is used", not r.there()["items"])
    r.network("802-11-wireless", 4)
    r.orders("drop-once", "busy-once")
    r.call("run")
    r.orders()
    t = r.there()
    check("a photo, its raw and a film arrive whole, though the line broke in the film", {i["hash"] for i in t["items"]} == {sha(a), sha(b), sha(film)} and len(t["items"]) == 3, t["items"])
    check("the broken film was gone on with, not begun again", t["calls"].count("POST photoslibrary.googleapis.com/v1/uploads") < 14, t["calls"])
    check("JPEG XL is in Drive, byte for byte, in its folder", [d["hash"] for d in t["drive"].values() if not d["folder"]] == [sha(jxl)] and t["drive"]["folder"]["name"] == "Rime Photos", t["drive"])
    names = {i["name"] for i in t["items"]}
    check("Darkroom's, Google's own and downloads stay out", not names & {dark.name, brought.name, down.name, "hidden.jpg"})
    s = r.status()
    check("nothing waits, and it says how many are where", s["waiting"]["count"] == 0 and s["sent"] == {"photos": 3, "drive": 1} and s["sending"] is None, s)
    check("with how much room there is", s["room"]["limit"] == 4 * 1000**4 and s["room"]["level"] == 0)
    check("the phone was kept from sleeping meanwhile", (r.at / "holds").exists())

    print("── never twice ──")
    n = len(t["calls"])
    r.call("run")
    check("with nothing new, Google isn't asked anything", len(r.there()["calls"]) == n)
    a.rename(a.with_name("renamed.jpg"))
    r.call("run")
    check("a renamed one isn't sent again", len(r.there()["items"]) == 3)
    c = r.file("Pictures/Camera/IMG_3.jpg")
    r.orders("lose-create")
    r.call("run")
    r.orders()
    r.call("run")
    check("nor one whose answer was lost", [i["hash"] for i in r.there()["items"]].count(sha(c)) == 1 and r.status()["waiting"]["count"] == 0)

    print("── when Google says no ──")
    d = r.file("Pictures/Camera/IMG_4.dng", 50000)
    r.orders("refuse-dng")
    r.call("run")
    r.orders()
    check("a raw that Google Photos can't read goes to Drive", sha(d) in {x.get("hash") for x in r.there()["drive"].values()})
    r.file("Pictures/Camera/IMG_5.jpg")
    r.orders("full")
    r.call("run")
    s = r.status()
    check("full storage is said, and the photo still waits", s["problem"] == "full" and s["waiting"]["count"] == 1, s)
    r.orders("nearly")
    r.call("run")
    check("room again: it goes", r.status()["waiting"]["count"] == 0 and r.status()["problem"] == "")
    r.call("run"), r.file("Pictures/Camera/IMG_6.jpg"), r.call("run")
    notes = (r.at / "notes").read_text().splitlines()
    check("nearly full is told, once", len(notes) == 1 and "nearly full" in notes[0], notes)
    f = r.file("Pictures/Camera/IMG_7.jpg")
    r.orders("signedout")
    r.call("run")
    check("signed out at Google: it says so", r.status()["problem"] == "signin" and "sign in again" in (r.at / "notes").read_text())
    r.orders()

    print("── about one, and choices ──")
    a = a.with_name("renamed.jpg")
    by = {Path(x["path"]).name: x for x in map(json.loads, r.call("about", a, jxl, f, dark, brought, down).stdout.splitlines())}
    check("where each is", [by[x]["state"] for x in ("renamed.jpg", "IMG_2.jxl", "IMG_7.jpg", "edit.jpg", "x.jpg", "meme.png")] == ["photos", "drive", "waiting", "left-out", "here-from-google", "left-out"], by)
    check("with a link to it", by["renamed.jpg"]["link"].startswith("https://photos.google.com/"))
    r.call("set", "skip", f"-{r.home / 'Downloads'}")
    check("downloads can be let in", r.status()["waiting"]["count"] == 2)
    check("a setting that isn't one is refused", r.call("set", "on", "maybe").returncode == 2)
    r.call("set", "anytime", "true")
    r.power(False)
    r.call("run")
    check("and it can go on battery", r.status()["waiting"]["count"] == 0)

    print("── bringing some here ──")
    (r.google / "picked.jpg").write_bytes(b"\xff\xd8 picked")
    p = r.call("pick")
    got = sorted(x.name for x in (r.home / "Pictures/From Google Photos").iterdir())
    check("three are fetched, none over another", got == ["IMG 1 2.jpg", "IMG 1.jpg", "bad name.jpg", "x.jpg"], (got, p.stdout, p.stderr))
    check("with their own date", abs((r.home / "Pictures/From Google Photos/IMG 1.jpg").stat().st_mtime - 1714979289) < 1)
    check("the session is closed", r.there()["sessions"]["one"] == -1)
    check("and they aren't sent back", r.status()["waiting"]["count"] == 0)

    print("── signing out ──")
    was = r.there()["revoked"]
    r.call("disconnect")
    s = r.status()
    check("Google is told, and the keyring is empty", r.there()["revoked"] == was + 1 and not (r.at / "keyring").exists() and not s["linked"] and not s["settings"]["on"])
    n = len(r.there()["calls"])
    r.file("Pictures/Camera/IMG_8.jpg")
    r.call("run")
    check("and nothing goes any more", len(r.there()["calls"]) == n)


with tempfile.TemporaryDirectory() as t:
    rig = Rig(Path(t))
    try:
        main(rig)
    finally:
        rig.server.kill()
print(f"\nphotos-backup-test: passed={good} failed={bad}")
sys.exit(bad > 0)
