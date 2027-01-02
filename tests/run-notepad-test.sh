#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-notepad-test.sh — the notepad, driven for real (windows/Notepad.qml).
#
#  The whole shell under a headless labwc (tests/lib/headless.sh: private
#  HOME, XDG dirs, runtime dir and session bus), keys from wtype, a pointer
#  from tests/lib/vpointer.py, the clipboard through wl-copy. What is asserted
#  is what lands on disk, read back with python, and what the pad reports
#  over its IPC target; not what the QML says about itself:
#
#    * nothing is read or written for the notepad at start, and opening it
#      writes nothing either;
#    * typed text reaches the state file within a second, and a picture and
#      a file pasted with Ctrl+V land in it as objects, the picture's bytes
#      copied into the notepad's image directory under their sha256;
#    * text offered only as HTML is not pasted, and plain text that looks
#      like HTML is pasted as the characters it is; more than 1 MB of text,
#      a picture over 20 MB and a typed U+FFFC are refused;
#    * a picture pasted over a selected picture, a file over a selected chip,
#      Backspace on a picture, and their undo and redo, are what is saved,
#      and the picture in the note survives the next start's clean-up;
#    * Ctrl+C on a selected picture copies the picture, on text copies text;
#    * Clear works from the keyboard, and its undo survives closing the pad;
#    * Save of a note with pictures writes one .html page with the pictures
#      in it; a second save asks before replacing it; a forced .txt name
#      writes text only, and Open then still asks before replacing the note;
#      Open of a text file is undone with ONE Ctrl+Z; Open of the page gives
#      back the same text and byte-identical pictures;
#    * a chip opens its file with xdg-open, and a missing file is not opened;
#    * dragging the header moves the pad, dragging a corner resizes it, and
#      both survive a restart; a resting pad unmaps under a fullscreen window;
#    * a state file that cannot be read is not written over, and a retry reads
#      it; one that does not parse is kept byte for byte and its pictures
#      survive two restarts; a write that fails says "unsaved" and is retried;
#      the state file is 0600;
#    * Escape closes and keeps the text; a restart brings it back; a shell
#      killed with SIGKILL half a second after a keystroke has it;
#    * the shell's log has no QML warning from any notepad file.
#
#  SHOTS=<dir> keeps pictures of the pad.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wtype wl-copy wl-paste python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

headless_begin
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; declare -F release_writes >/dev/null && release_writes; headless_cleanup; }
trap cleanup EXIT INT TERM
[ -e /dev/dri/renderD128 ] && export HEADLESS_WLR_RENDERER=gles2
headless_start labwc 1920x1080 || exit 0

ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell" "$HOME/Documents"
# Classic's power menu, whose rows this suite counts; and a background of its
# own, so that the pad stands out from the black desktop behind it.
printf '{"barStyle":"classic","lookVersion":1,"animDuration":0,"motionScale":1,"reduceMotion":true}' > "$ud/settings.json"
printf '{"background":"#1a282a"}' > "$ud/custom-colors.json"
headless_rime_palette dark

nd="$XDG_STATE_HOME/rime-shell/notepad"
state="$nd/notepad.json"
log="$HEADLESS_W/shell.log"

start_shell() {
    : > "$log"
    quickshell -p "$root/shell.qml" > "$log" 2>&1 &
    qs=$!
    local _
    for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
    grep -q "Configuration Loaded" "$log" || { echo "RESULT: the shell did not load"; tail -20 "$log"; exit 1; }
    sleep 2
}
stop_shell() { kill "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""; }
ipc()  { quickshell -p "$root/shell.qml" ipc call "$@" 2>/dev/null; }
ctrl() { wtype -M ctrl -k "$1" -m ctrl; sleep 0.5; }
note() {   # note <python expression over d, the parsed state file>
    python3 - "$state" "$1" <<'PY' 2>/dev/null
import json, sys
try: d = json.load(open(sys.argv[1]))
except Exception: print("<no state>"); sys.exit(0)
print(eval(sys.argv[2]))
PY
}
becomes() {  # becomes <expr> <expected> <seconds>
    local _
    for _ in $(seq 1 $(( $3 * 4 ))); do [ "$(note "$1")" = "$2" ] && return 0; sleep 0.25; done
    return 1
}
SHOTS_DIR="${SHOTS:-$HEADLESS_W/shots}"
shot() { command -v grim >/dev/null && mkdir -p "$SHOTS_DIR" && grim "$SHOTS_DIR/$1.png"; }

start_shell
wtype -k Shift_L; sleep 0.3          # the first wtype key of a session is lost

# xdg-open, recorded (headless.sh's stub says nothing).
rm -f "$HEADLESS_W/bin/xdg-open"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/xdg-open.log"\n' "$HEADLESS_W" > "$HEADLESS_W/bin/xdg-open"
chmod +x "$HEADLESS_W/bin/xdg-open"

[ ! -e "$nd" ] && ok "nothing for the notepad exists on disk after start" \
               || bad "the notepad directory exists before the pad was opened"

ipc notepad-toggle toggle >/dev/null; sleep 1
[ "$(ipc notepad-toggle state)" = "open" ] && ok "SUPER+SHIFT+N's target opens the pad holding the keyboard" \
    || bad "after toggle the pad is '$(ipc notepad-toggle state)'"
[ "$(stat -c %a "$nd" 2>/dev/null)" = 700 ] && ok "the notepad directory is private (0700)" \
    || bad "the notepad directory is $(stat -c %a "$nd" 2>/dev/null)"
[ ! -e "$state" ] && ok "opening the pad wrote nothing" || bad "opening the pad wrote $state"

wtype "Hello notepad"; sleep 0.2
becomes 'd["note"]["text"]' "Hello notepad" 2 \
    && ok "typed text is in the state file within a second" \
    || bad "the state file says: $(note 'd["note"]')"

mkpng() {   # mkpng <file> <w> <h> <r> <g> <b>
    python3 - "$@" <<'PY'
import struct, sys, zlib
f, w, h, r, g, b = sys.argv[1], *map(int, sys.argv[2:])
raw = b"".join(b"\x00" + bytes([r, g, b, 255]) * w for _ in range(h))
c = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
open(f, "wb").write(b"\x89PNG\r\n\x1a\n" + c(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                    + c(b"IDAT", zlib.compress(raw)) + c(b"IEND", b""))
PY
}
mkpng "$HEADLESS_W/pic.png" 64 48 200 40 40
mkpng "$HEADLESS_W/pic2.png" 40 30 40 40 200
sha="$(sha256sum "$HEADLESS_W/pic.png" | cut -d' ' -f1)"
sha2="$(sha256sum "$HEADLESS_W/pic2.png" | cut -d' ' -f1)"

# A picture on the clipboard, pasted.
wtype -k Return
wl-copy --type image/png < "$HEADLESS_W/pic.png"; sleep 0.3
ctrl v
becomes '[(o["type"], o.get("file"), o.get("w"), o.get("h")) for o in d["note"]["objects"]]' "[('image', '$sha.png', 64, 48)]" 4 \
    && ok "a pasted picture is in the note, stored by content, at its own size" \
    || bad "after pasting a picture: $(note 'd["note"]')"
cmp -s "$HEADLESS_W/pic.png" "$nd/images/$sha.png" && ok "the stored picture is a byte copy of the clipboard's" \
    || bad "no stored copy at images/$sha.png: $(ls -la "$nd/images" 2>&1 | tr '\n' ' ')"

# A file, as a file manager copies one.
printf 'report\n' > "$HOME/Documents/q3 report.pdf"
wtype " "; sleep 0.2
printf 'file://%s/Documents/q3%%20report.pdf\r\n' "$HOME" | wl-copy --type text/uri-list; sleep 0.3
ctrl v
becomes '[(o["type"], o.get("path")) for o in d["note"]["objects"]][1:]' "[('file', '$HOME/Documents/q3 report.pdf')]" 4 \
    && ok "a pasted file is in the note as a reference to its path" \
    || bad "after pasting a file: $(note 'd["note"]')"
[ "$(find "$nd/images" -type f | wc -l)" = 1 ] && ok "a pasted file is not copied anywhere" \
    || bad "the image directory holds: $(ls "$nd/images" | tr '\n' ' ')"

# Rich text arrives as its characters, never as styling. wl-copy offers HTML
# under the plain-text names as well, so the helper's plain-text read is what
# decides this: a bold run would come back as "styled", tags gone.
wtype -k Return
printf '<b>styled</b>' | wl-copy --type text/html; sleep 0.3
ctrl v
becomes 'repr(d["note"]["text"].split(chr(10))[-1])' "'<b>styled</b>'" 3 \
    && ok "HTML on the clipboard is pasted as the characters it is, not as bold text" \
    || bad "the last line is: $(note 'repr(d["note"]["text"].split(chr(10))[-1])')"
wtype -k Return
printf '  <i>a & b</i>\tc' | wl-copy; sleep 0.3
ctrl v
becomes 'repr(d["note"]["text"].split(chr(10))[-1])' "'  <i>a & b</i>\\tc'" 3 \
    && ok "plain text keeps its leading spaces, its tab and its angle brackets" \
    || bad "the last line is: $(note 'repr(d["note"]["text"].split(chr(10))[-1])')"

# Refused: 2 MB of text, a 21 MB picture, a typed U+FFFC.
before="$(note 'repr(d["note"])')"
head -c 2097152 /dev/zero | tr '\0' 'x' | wl-copy; sleep 0.5
ctrl v; sleep 1
# Typed before the picture, where pairing by position would move the
# picture to it.
ctrl Home; wtype "$(printf '\xef\xbf\xbc')"; sleep 0.8; ctrl End
{ printf '\x89PNG\r\n\x1a\n'; head -c 22020096 /dev/zero; } | wl-copy --type image/png; sleep 0.8
ctrl v; sleep 2
[ "$(note 'repr(d["note"])')" = "$before" ] \
    && ok "2 MB of pasted text, a typed U+FFFC and a 21 MB picture change nothing" \
    || bad "the note changed: $(note 'repr(d["note"]["text"][-40:])') objects $(note 'len(d["note"]["objects"])')"
[ "$(find "$nd/images" -type f | wc -l)" = 1 ] && ok "the refused picture was not stored" \
    || bad "the image directory holds: $(ls "$nd/images" | tr '\n' ' ')"

shot notepad-open

# Copy: a selection that is exactly the picture copies the picture.
ctrl Home; wtype -k Down; wtype -k Home; wtype -M shift -k Right -m shift; sleep 0.3
ctrl c; sleep 0.8
if wl-paste --list-types 2>/dev/null | grep -qx image/png \
   && cmp -s <(wl-paste --type image/png 2>/dev/null) "$HEADLESS_W/pic.png"; then
    ok "Ctrl+C on a selected picture puts the picture on the clipboard"
else
    bad "after copying the picture the clipboard offers: $(wl-paste --list-types 2>&1 | tr '\n' ' ')"
fi

# A picture pasted over the selected picture: the note has the NEW one.
wl-copy --type image/png < "$HEADLESS_W/pic2.png"; sleep 0.3
ctrl v
becomes '[o.get("file") for o in d["note"]["objects"]][0]' "$sha2.png" 4 \
    && ok "a picture pasted over a selected picture is the one saved" \
    || bad "after pasting over the picture: $(note '[o.get("file") for o in d["note"]["objects"]]')"
# Two steps, as TextEdit records a replaced selection: the insert, then the
# removal.
ctrl z; ctrl z
becomes '[o.get("file") for o in d["note"]["objects"]][0]' "$sha.png" 3 \
    && ok "Ctrl+Z puts the first picture back in the saved note" \
    || bad "after undo: $(note '[o.get("file") for o in d["note"]["objects"]]')"
wtype -M ctrl -M shift -k z -m shift -m ctrl; sleep 0.3
wtype -M ctrl -M shift -k z -m shift -m ctrl; sleep 0.5
becomes '[o.get("file") for o in d["note"]["objects"]][0]' "$sha2.png" 3 \
    && ok "Ctrl+Shift+Z brings the pasted one back" \
    || bad "after redo: $(note '[o.get("file") for o in d["note"]["objects"]]')"
ctrl z; ctrl z; sleep 0.5

# A file pasted over the selected chip.
printf 'notes\n' > "$HOME/Documents/other notes.txt"
ctrl Home; wtype -k Down; wtype -k Home; wtype -k Right; wtype -k Right
wtype -M shift -k Right -m shift; sleep 0.3
printf 'file://%s/Documents/other%%20notes.txt\r\n' "$HOME" | wl-copy --type text/uri-list; sleep 0.3
ctrl v
becomes '[o.get("path") for o in d["note"]["objects"]][1]' "$HOME/Documents/other notes.txt" 4 \
    && ok "a file pasted over a selected chip is the one saved" \
    || bad "after pasting over the chip: $(note 'd["note"]["objects"]')"
ctrl z; ctrl z
becomes '[o.get("path") for o in d["note"]["objects"]][1]' "$HOME/Documents/q3 report.pdf" 3 \
    || bad "undoing the chip paste: $(note 'd["note"]["objects"]')"

# Backspace on the picture, then Ctrl+Z.
ctrl Home; wtype -k Down; wtype -k Home; wtype -k Right; wtype -k BackSpace
becomes 'len([o for o in d["note"]["objects"] if o["type"] == "image"])' "0" 3 \
    && ok "Backspace after a picture removes it from the saved note" \
    || bad "after Backspace: $(note 'd["note"]["objects"]')"
ctrl z
becomes '[o.get("file") for o in d["note"]["objects"]][0]' "$sha.png" 3 \
    && ok "…and Ctrl+Z puts it back" || bad "after undoing Backspace: $(note 'd["note"]["objects"]')"

# Text copy: the file as its path, no picture.
ctrl a; ctrl c; sleep 0.8
want="$(note 'd["note"]["text"].replace(chr(0xFFFC) + " " + chr(0xFFFC), " " + d["note"]["objects"][1]["path"])')"
[ "$(wl-paste --no-newline 2>/dev/null)" = "$want" ] \
    && ok "Ctrl+A, Ctrl+C copies the text, with the file as its path and no picture" \
    || bad "the clipboard holds: $(wl-paste --no-newline 2>&1 | head -c 120)"

# A chip opens its file; a chip whose file is gone does not.
ctrl Home; wtype -k Down; wtype -k Home; wtype -k Right; wtype -k Right; sleep 0.2
wtype -M ctrl -k Return -m ctrl; sleep 1
grep -qxF "$HOME/Documents/q3 report.pdf" "$HEADLESS_W/xdg-open.log" 2>/dev/null \
    && ok "Ctrl+Enter on a chip opens its file with xdg-open" \
    || bad "xdg-open got: $(cat "$HEADLESS_W/xdg-open.log" 2>&1)"
mv "$HOME/Documents/q3 report.pdf" "$HEADLESS_W/moved.pdf"; : > "$HEADLESS_W/xdg-open.log"
wtype -M ctrl -k Return -m ctrl; sleep 1
[ ! -s "$HEADLESS_W/xdg-open.log" ] && ok "a chip whose file has gone does not run xdg-open" \
    || bad "xdg-open ran for a missing file: $(cat "$HEADLESS_W/xdg-open.log")"
mv "$HEADLESS_W/moved.pdf" "$HOME/Documents/q3 report.pdf"

# Clear from the keyboard: Ctrl+Tab to the buttons, Tab to Clear. Undo comes
# back after the pad was closed and opened again.
wtype -M ctrl -k Tab -m ctrl; sleep 0.3
wtype -k Tab; wtype -k Tab; wtype -k Tab; sleep 0.3; wtype -k Return
becomes 'repr(d["note"]["text"])' "''" 3 && ok "Ctrl+Tab, Tab ×3, Return clears the note" \
    || bad "after Clear: $(note 'repr(d["note"]["text"])')"
shot notepad-cleared
ipc notepad-toggle toggle >/dev/null; sleep 0.8
ipc notepad-toggle toggle >/dev/null; sleep 0.8
ctrl z
becomes '"Hello notepad" in d["note"]["text"] and len(d["note"]["objects"])' "2" 3 \
    && ok "after closing and opening again, Ctrl+Z brings the cleared note back, picture and file too" \
    || bad "after undoing Clear: $(note 'd["note"]')"

wtype -k Escape; sleep 1
[ "$(ipc notepad-toggle state)" = "closed" ] && ok "Escape closes the pad" || bad "after Escape the pad is '$(ipc notepad-toggle state)'"
note 'd["note"]["text"]' | grep -q "Hello notepad" && ok "closing keeps the text" || bad "after closing: $(note 'd["note"]')"

# A stored picture nothing refers to, left from an earlier session; and the
# one pasted over the picture above, which the note no longer uses.
stray="$(printf '%064d' 7).png"
cp "$HEADLESS_W/pic.png" "$nd/images/$stray"
touch -d '1 hour ago' "$nd/images/$stray"
printf 'mine' > "$nd/images/keep-me.txt"

stop_shell
m0="$(stat -c %Y.%s "$state")"
start_shell
before="$(note 'd["note"]["text"]')"
ipc notepad-toggle toggle >/dev/null; sleep 2
[ "$(stat -c %Y.%s "$state")" = "$m0" ] && ok "opening the pad after a restart writes nothing" \
    || bad "the state file was rewritten on open"
wtype -k End; wtype " again"; sleep 0.2
becomes 'd["note"]["text"]' "$before again" 3 \
    && ok "after a restart the note is back and editable" \
    || bad "after a restart: $(note 'repr(d["note"]["text"])') (was $before)"
sleep 1
[ ! -e "$nd/images/$stray" ] && ok "the restart deleted a stored picture nothing refers to" \
    || bad "the unreferenced picture is still there"
[ -e "$nd/images/$sha.png" ] && ok "…and kept the one the note uses" || bad "the note's own picture was deleted"
[ -e "$nd/images/keep-me.txt" ] && ok "…and left a file that is not a stored picture alone" || bad "a file that is not a stored picture was deleted"
[ "$(stat -c %a "$state")" = 600 ] && ok "the state file is 0600 after many writes" || bad "the state file is $(stat -c %a "$state")"

# ── Save and Open ───────────────────────────────────────────────────────────
today="$(date +%Y-%m-%d)"
page="$HOME/Documents/note-$today.html"
ctrl s; sleep 0.6
shot notepad-save
wtype -k Return; sleep 2
if [ -f "$page" ] && python3 - "$page" "$HEADLESS_W/pic.png" "$HOME/Documents/q3 report.pdf" <<'PY'
import base64, re, sys
page = open(sys.argv[1], encoding="utf-8").read()
pic = open(sys.argv[2], "rb").read()
assert '<meta name="generator" content="rime-notepad 1">' in page
data = re.findall(r'^src="data:image/png;base64,([A-Za-z0-9+/=]*)"$', page, re.M)
assert len(data) == 1 and base64.b64decode(data[0]) == pic, "picture"
assert "Hello notepad" in page and sys.argv[3] in page, "text"
low = page.lower()
assert "<script" not in low and "http:" not in low and "https:" not in low and "url(" not in low
PY
then ok "Ctrl+S, Return: ~/Documents/note-<date>.html has the text, the file as its path, the picture's own bytes, no script, no outside reference"
else bad "the page $page: $(head -c 300 "$page" 2>&1 | tr '\n' '|')"
fi
want_mode="$(printf '%o' $(( 0666 & ~$(umask) )))"
[ "$(stat -c %a "$page" 2>/dev/null)" = "$want_mode" ] && ok "the page has the mode the umask gives ($want_mode)" \
    || bad "the page is $(stat -c %a "$page" 2>/dev/null), want $want_mode"
printf 'old' > "$page"
wtype -k End; wtype "!"; sleep 0.4
ctrl s; sleep 0.6
wtype -k Return; sleep 1.5
shot notepad-overwrite
[ "$(cat "$page")" = old ] && ok "saving over an existing file does not write before it is confirmed" \
    || bad "the existing file was replaced without asking"
wtype -k Return; sleep 2
grep -q "again!" "$page" && ok "Replace writes it" || bad "after Replace: $(head -c 80 "$page")"

# A .txt name for a note with pictures: text only, and the note is still
# "not in a file", so Open asks before replacing it.
forced="$HOME/Documents/forced.txt"
ctrl s; sleep 0.6
wtype -M ctrl -k a -m ctrl; wtype "$HOME/Documents/forced.txt"; wtype -k Return; sleep 1.5
if [ -f "$forced" ] && grep -q "again!" "$forced" && ! grep -q 'data:' "$forced"; then
    ok "a .txt name saves the text only"
else
    bad "forced.txt: $(head -c 120 "$forced" 2>&1)"
fi
note_before_open="$(note 'repr(d["note"])')"
printf 'from a file\nline two\n' > "$HOME/Documents/other.txt"
ctrl o; sleep 0.6
wtype "other.txt"; wtype -k Return; sleep 1.5
[ "$(note 'repr(d["note"])')" = "$note_before_open" ] \
    && ok "after a save that left pictures out, Open asks before replacing the note" \
    || bad "Open replaced the note without asking: $(note 'repr(d["note"]["text"])')"
wtype -k Return; sleep 1.5
becomes 'repr(d["note"]["text"])' "'from a file\\nline two\\n'" 3 \
    && ok "Replace loads the text file into the pad" \
    || bad "after Ctrl+O: $(note 'repr(d["note"]["text"])')"
ctrl z
becomes 'repr(d["note"])' "$note_before_open" 3 \
    && ok "ONE Ctrl+Z puts the note from before Open back, pictures and file too" \
    || bad "after one undo: $(note 'repr(d["note"])')"
wtype -M ctrl -M shift -k z -m shift -m ctrl
becomes 'repr(d["note"]["text"])' "'from a file\\nline two\\n'" 3 \
    && ok "Ctrl+Shift+Z redoes the Open" || bad "after redo: $(note 'repr(d["note"]["text"])')"
ctrl z
becomes 'repr(d["note"])' "$note_before_open" 3 || bad "undoing the Open again: $(note 'repr(d["note"])')"

# The page, read back: clear the pad and drop the stored copy of the picture,
# then open the page. Same text (the chip comes back as its path), the
# picture's bytes re-created from the page.
expect="$(note 'repr(d["note"]["text"].replace(chr(0xFFFC) + " " + chr(0xFFFC), chr(0xFFFC) + " " + d["note"]["objects"][1]["path"]))')"
wtype -M ctrl -k Tab -m ctrl; sleep 0.3
wtype -k Tab; wtype -k Tab; wtype -k Tab; sleep 0.3; wtype -k Return; sleep 1
rm -f "$nd/images/$sha.png"
wtype -k Escape; sleep 0.8
ipc notepad-toggle toggle >/dev/null; sleep 0.8
ctrl o; sleep 0.6
wtype "note-$today.html"; wtype -k Return; sleep 2.5
becomes 'repr(d["note"]["text"])' "$expect" 3 \
    && ok "Open of the page gives back the same text" \
    || bad "after opening the page: $(note 'repr(d["note"]["text"])'), want $expect"
[ "$(note '[(o["type"], o.get("file")) for o in d["note"]["objects"]]')" = "[('image', '$sha.png')]" ] \
    && cmp -s "$nd/images/$sha.png" "$HEADLESS_W/pic.png" \
    && ok "…and the picture, byte for byte, under the same name" \
    || bad "objects after opening the page: $(note 'd["note"]["objects"]'); stored: $(ls "$nd/images")"

# A page that only claims to be one: opened as the characters it is.
cat > "$HOME/Documents/fake.html" <<'HTML'
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="generator" content="rime-notepad 1">
<script>alert(1)</script>
</head>
<body>
<div class="note">hi<img src="https://example.invalid/x.png"></div>
</body>
</html>
HTML
nimg="$(find "$nd/images" -type f | wc -l)"
ctrl o; sleep 0.6
wtype "fake.html"; wtype -k Return; sleep 1.5
note 'd["note"]["text"]' | grep -qF '<script>alert(1)</script>' && [ "$(note 'len(d["note"]["objects"])')" = 0 ] \
    && [ "$(find "$nd/images" -type f | wc -l)" = "$nimg" ] \
    && ok "a page with a script and an outside picture opens as plain text, nothing stored" \
    || bad "after opening fake.html: $(note 'repr(d["note"])' | head -c 200)"
ctrl z; sleep 1

# ── The pointer: drag, resize, and where it is after a restart ─────────────
vp() { python3 "$here/lib/vpointer.py" 1920 1080 "$@"; }
pixel() { python3 -c 'import sys; from PIL import Image; print(Image.open(sys.argv[1]).convert("RGB").getpixel((int(sys.argv[2]), int(sys.argv[3]))))' "$@" 2>/dev/null; }
ipc notepad-toggle close >/dev/null; sleep 0.6
ipc notepad-toggle toggle >/dev/null; sleep 1
rect() { note '" ".join(str(d["view"][k]) for k in ("x", "y", "w", "h"))'; }
pixels=1
command -v grim >/dev/null && python3 -c 'import PIL' 2>/dev/null || pixels=""
if vp wait 10 2>/dev/null; then
    read -r x y w h <<<"$(node -e '
        const N = require(process.argv[1]); const v = JSON.parse(process.argv[2]);
        const r = N.clampRect(v, { w: 1920, h: 1080 }, { w: 420, h: 240 }, 8);
        console.log(r.x, r.y, r.w, r.h)' "$root/src/services/notepad.js" "$(note 'json.dumps(d["view"])' 2>/dev/null || echo '{}')")"
    # Closed and opened again (as just now), the pad is drawn: a layer
    # surface shrunk while it unmapped once came back at the small size.
    if [ -n "$pixels" ]; then
    shot reopened
    px_in="$(pixel "$SHOTS_DIR/reopened.png" $((x + w / 2)) $((y + h - 60)))"
    px_out="$(pixel "$SHOTS_DIR/reopened.png" $((x - 40)) $((y + h / 2)))"
    [ -n "$px_in" ] && [ "$px_in" != "$px_out" ] && ok "closed and opened again, the pad is drawn" \
        || bad "after reopening, the pad's area is $px_in, beside it $px_out"
    else
        echo "  SKIP  no grim or python3-pillow: the pad is not checked by its pixels"
    fi
    vp drag $((x + 60)) $((y + 20)) $((x + 60 - 300)) $((y + 20 + 100))
    sleep 1
    [ "$(rect)" = "$((x - 300)) $((y + 100)) $w $h" ] && ok "dragging the header moves the pad (to $(rect))" \
        || bad "after the drag the pad is $(rect), want $((x - 300)) $((y + 100)) $w $h"
    x=$((x - 300)); y=$((y + 100))
    vp drag $((x + w - 4)) $((y + h - 4)) $((x + w - 4 + 120)) $((y + h - 4 + 80))
    sleep 1
    [ "$(rect)" = "$x $y $((w + 120)) $((h + 80))" ] && ok "dragging the bottom-right corner resizes it (to $(rect))" \
        || bad "after the resize the pad is $(rect), want $x $y $((w + 120)) $((h + 80))"
    w=$((w + 120)); h=$((h + 80))
    # A click beside the pad lets go of the keyboard; a click on it takes it back.
    vp click 40 1000; sleep 0.6
    [ "$(ipc notepad-toggle state)" = resting ] && ok "a click beside the pad lets go of the keyboard" \
        || bad "after a click outside the pad is '$(ipc notepad-toggle state)'"
    vp click $((x + 200)) $((y + 200)); sleep 0.6
    [ "$(ipc notepad-toggle state)" = open ] && ok "a click on the resting pad gives it the keyboard back" \
        || bad "after a click on the pad it is '$(ipc notepad-toggle state)'"
    shot notepad-moved
    stop_shell; start_shell
    ipc notepad-toggle toggle >/dev/null; sleep 1.5
    shot notepad-restored
    if [ -z "$pixels" ]; then
        echo "  SKIP  no grim or python3-pillow: where the restored pad is drawn is not checked"
    elif python3 - "$SHOTS_DIR/notepad-restored.png" "$x" "$y" "$w" "$h" <<'PY' 2>/dev/null
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
x, y, w, h = map(int, sys.argv[2:])
inside = im.getpixel((x + w // 2, y + h - 60))
outside = im.getpixel((x - 40, y + h // 2))
sys.exit(0 if inside != outside and im.getpixel((x + w - 30, y + h - 60)) == inside else 1)
PY
    then ok "after a restart the pad is drawn where it was left, at its size"
    else bad "the restored pad is not at $x $y $w $h (screenshot $SHOTS_DIR/notepad-restored.png)"
    fi
    # Resting under a fullscreen window: unmapped, like the bar.
    if ! command -v foot >/dev/null || [ -z "$pixels" ]; then
        echo "  SKIP  no foot, grim or python3-pillow: the pad over a fullscreen window is not checked"
    else
        grim "$SHOTS_DIR/fs0.png"
        pad_px="$(pixel "$SHOTS_DIR/fs0.png" $((x + w / 2)) $((y + h / 2)))"
        foot --fullscreen sleep 30 >/dev/null 2>&1 &
        foot_pid=$!; sleep 2
        vp click 40 1000; sleep 1
        grim "$SHOTS_DIR/fs.png"
        px="$(pixel "$SHOTS_DIR/fs.png" $((x + w / 2)) $((y + h / 2)))"
        [ "$(ipc notepad-toggle state)" = resting ] && [ -n "$px" ] && [ "$px" != "$pad_px" ] \
            && ok "a resting pad is not drawn over a fullscreen window (pad $pad_px, there now $px)" \
            || bad "over the fullscreen window the pad's middle is $px, the pad is $pad_px ($(ipc notepad-toggle state))"
        # The shortcut on that unmapped, pad-sized window: it maps again at the
        # full output (holding), so it has to come back drawn and at its size.
        ipc notepad-toggle toggle >/dev/null; sleep 1.2
        grim "$SHOTS_DIR/fs-held.png"
        mid="$(pixel "$SHOTS_DIR/fs-held.png" $((x + w / 2)) $((y + h / 2)))"
        corner="$(pixel "$SHOTS_DIR/fs-held.png" $((x + w - 30)) $((y + h - 60)))"
        [ "$(ipc notepad-toggle state)" = open ] && [ "$mid" = "$pad_px" ] && [ "$corner" = "$pad_px" ] \
            && ok "the shortcut over a fullscreen window brings the pad back drawn, at its size" \
            || bad "after the shortcut over the fullscreen window: $(ipc notepad-toggle state), middle $mid, corner $corner, pad $pad_px"
        wtype -M ctrl -k End -m ctrl; wtype " fs"; sleep 0.2
        becomes 'd["note"]["text"].endswith(" fs")' "True" 3 \
            && ok "…and takes the keyboard" || bad "typing after the shortcut: $(note 'repr(d["note"]["text"][-20:])')"
        vp click 40 1000; sleep 1
        kill "$foot_pid" 2>/dev/null; wait "$foot_pid" 2>/dev/null; sleep 1.5
        grim "$SHOTS_DIR/fs2.png"
        [ "$(pixel "$SHOTS_DIR/fs2.png" $((x + w / 2)) $((y + h / 2)))" = "$pad_px" ] \
            && ok "…and is drawn again when the fullscreen window goes" \
            || bad "after the fullscreen window closed the pad's middle is $(pixel "$SHOTS_DIR/fs2.png" $((x + w / 2)) $((y + h / 2)))"
    fi
else
    echo "  SKIP  no virtual pointer in this compositor: drag, resize and click not driven"
fi

# The pad takes the keyboard from a popup that had it.
ipc notepad-toggle close >/dev/null; sleep 0.6
ipc dashboard-home toggle >/dev/null; sleep 1.2
ipc notepad-toggle toggle >/dev/null; sleep 1.5
wtype -M ctrl -k End -m ctrl; wtype " from dash"; sleep 0.2
becomes 'd["note"]["text"].endswith(" from dash")' "True" 3 \
    && ok "opened over the Dashboard, the pad has the keys" \
    || bad "typing after opening over the Dashboard: $(note 'repr(d["note"]["text"][-30:])')"

shot notepad-after

# SUPER+SHIFT+N in what the shell generated for each compositor.
kdl="$HOME/.config/rime-shell/RimeShellKeybinds.kdl"
lua="$HOME/.config/hypr/rime/shell-keybinds.lua"
grep -q 'Mod+Shift+N .*notepad-toggle' "$kdl" 2>/dev/null \
    && ok "niri's generated binds have Mod+Shift+N calling notepad-toggle" \
    || bad "niri's binds: $(grep -i notepad "$kdl" 2>&1 | head -2)"
grep -qi 'notepad-toggle' "$lua" 2>/dev/null \
    && ok "Hyprland's generated binds name notepad-toggle" \
    || bad "Hyprland's binds: $(ls "$(dirname "$lua")" 2>&1 | head -3)"

# ── When the disk says no ──────────────────────────────────────────────────
# A write that fails: unsaved, said so, and retried until it lands.
chmod 500 "$nd"
wtype " offline"; sleep 2.5
case "$(ipc notepad-toggle saved)" in
    unsaved:*) ok "a write that fails reports '$(ipc notepad-toggle saved)'" ;;
    *) bad "with the folder read-only the pad says '$(ipc notepad-toggle saved)'" ;;
esac
chmod 700 "$nd"
becomes 'd["note"]["text"].endswith(" offline")' "True" 6 \
    && [ "$(ipc notepad-toggle saved)" = saved ] \
    && ok "once the folder is writable again the retry writes it and the pad says saved" \
    || bad "after the folder came back: '$(ipc notepad-toggle saved)', note ends $(note 'repr(d["note"]["text"][-12:])')"

# A state file that cannot be read: nothing is written over it.
stop_shell
cp "$state" "$HEADLESS_W/state.bak"
chmod 000 "$state"
start_shell
ipc notepad-toggle toggle >/dev/null; sleep 1.5
wtype "typed while unreadable"; sleep 1.5
case "$(ipc notepad-toggle saved)" in
    unreadable:*) ok "a state file that cannot be read is reported ('$(ipc notepad-toggle saved)')" ;;
    *) bad "with the state file unreadable the pad says '$(ipc notepad-toggle saved)'" ;;
esac
chmod 600 "$state"
cmp -s "$state" "$HEADLESS_W/state.bak" && ok "…and is not written over" || bad "the unreadable state file was written over"
ipc notepad-toggle close >/dev/null; sleep 0.5
ipc notepad-toggle toggle >/dev/null; sleep 1.5
wtype -M ctrl -k End -m ctrl; wtype " read"; sleep 0.2
becomes 'd["note"]["text"].endswith(" offline read")' "True" 3 \
    && ok "opening it again once it can be read loads it and saves edits" \
    || bad "after the state file came back: $(note 'repr(d["note"]["text"][-20:])')"

# A state file that does not parse: kept byte for byte, and while that copy
# exists no picture is collected, on this start or the next.
stop_shell
printf '{"version":1,"note":{"text":"\xff broken' > "$state"
cp "$state" "$HEADLESS_W/broken.bak"
mkpng "$HEADLESS_W/pic3.png" 8 8 1 2 3
cp "$HEADLESS_W/pic3.png" "$nd/images/$(sha256sum "$HEADLESS_W/pic3.png" | cut -d' ' -f1).png"
touch -d '1 hour ago' "$nd/images/"*.png
nimg="$(find "$nd/images" -maxdepth 1 -type f -name '*.png' | wc -l)"
start_shell
ipc notepad-toggle toggle >/dev/null; sleep 2
copy="$(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable-*' | head -n 1)"
[ -n "$copy" ] && cmp -s "$copy" "$HEADLESS_W/broken.bak" \
    && ok "a state file that does not parse is kept byte for byte ($(basename "$copy"))" \
    || bad "no byte-exact copy of the broken state file: $(ls "$nd")"
wtype "fresh"; sleep 1
becomes 'd["note"]["text"]' "fresh" 3 && ok "…and the pad starts a new note that is saved" \
    || bad "after a broken state file: $(note 'repr(d["note"])')"
stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
[ "$(find "$nd/images" -maxdepth 1 -type f -name '*.png' | wc -l)" = "$nimg" ] \
    && ok "while the kept copy exists, no stored picture is collected (two starts)" \
    || bad "pictures were collected: $(ls "$nd/images")"
[ "$(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable-*' | wc -l)" = 1 ] \
    && ok "the kept copy is not written over" || bad "unreadable copies: $(ls "$nd")"

# The kept copy is shown and can be discarded; then pictures are collected
# again (at the next start, against a clean note).
[ "$(ipc notepad-toggle kept)" = 1 ] && ok "the pad reports the kept copy" || bad "kept: $(ipc notepad-toggle kept)"
ipc notepad-toggle discardKept >/dev/null; sleep 1
[ "$(ipc notepad-toggle kept)" = 0 ] && [ -z "$(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable*')" ] \
    && ok "Discard deletes the kept copy" || bad "after Discard: kept $(ipc notepad-toggle kept), $(ls "$nd")"

# ── State files that are there but are not a version-1 note ───────────────
# Each must keep every stored picture, and none may be read as an empty note.
v1() { python3 -c 'import json,sys; print(json.dumps({"version":1,"note":{"text":sys.argv[1],"objects":json.loads(sys.argv[2])}}))' "$@"; }
npics() { find "$nd/images" -maxdepth 1 -type f -name '*.png' | wc -l; }
for bad_state in "empty" "{}" "[]"; do
    stop_shell
    case "$bad_state" in empty) : > "$state" ;; *) printf '%s' "$bad_state" > "$state" ;; esac
    touch -d '1 hour ago' "$nd/images/"*.png
    n0="$(npics)"
    start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
    stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
    [ "$(npics)" = "$n0" ] && [ "$(ipc notepad-toggle kept)" -ge 1 ] \
        && ok "a state file that is $bad_state keeps all $n0 stored pictures across two starts, and a copy is kept" \
        || bad "with a $bad_state state file: pictures $(npics) of $n0, kept $(ipc notepad-toggle kept)"
    ipc notepad-toggle discardKept >/dev/null; sleep 0.5
done

stop_shell
printf '{"version":2,"note":{"blocks":["from the future"]}}\n' > "$state"
cp "$state" "$HEADLESS_W/v2.bak"
n0="$(npics)"
start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
wtype "typed over v2"; sleep 1.5
case "$(ipc notepad-toggle saved)" in
    newer:*) ok "a version-2 note is refused as newer ('$(ipc notepad-toggle saved)')" ;;
    *) bad "with a version-2 note the pad says '$(ipc notepad-toggle saved)'" ;;
esac
stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
cmp -s "$state" "$HEADLESS_W/v2.bak" && [ "$(npics)" = "$n0" ] \
    && ok "…never written over, and no stored picture is collected" \
    || bad "after a version-2 note: state $(head -c 80 "$state"), pictures $(npics) of $n0"

# A note that names a 1x999999 picture (a page could once declare one):
# clamped, so the pad opens and keeps working.
stop_shell
v1 "$(printf 'tall \xef\xbf\xbc end')" "[{\"type\":\"image\",\"file\":\"$sha.png\",\"w\":1,\"h\":999999}]" > "$state"
start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
wtype -M ctrl -k End -m ctrl; wtype " ok"; sleep 0.3
becomes '[d["note"]["text"].endswith(" ok"), d["note"]["objects"][0]["h"]]' "[True, 16384]" 4 \
    && ok "a 1x999999 picture in the note is clamped to 16384 and the pad keeps working" \
    || bad "with a 1x999999 picture: $(note 'd["note"]')"

# 200 pictures: the 201st is refused.
stop_shell
v1 "$(python3 -c 'print("\ufffc" * 200, end="")')" "$(python3 -c 'import json,sys; print(json.dumps([{"type":"image","file":sys.argv[1],"w":4,"h":4}]*200))' "$sha.png")" > "$state"
start_shell; ipc notepad-toggle toggle >/dev/null; sleep 3
wl-copy --type image/png < "$HEADLESS_W/pic2.png"; sleep 0.3
ctrl v; sleep 2
wtype " x"; sleep 0.5
becomes '[len(d["note"]["objects"]), d["note"]["text"].endswith(" x")]' "[200, True]" 3 \
    && ok "a note with 200 pictures refuses the 201st" \
    || bad "after pasting a 201st picture: $(note 'len(d["note"]["objects"])') objects"
v1 "fresh again" "[]" > "$HEADLESS_W/fresh.json"
stop_shell; cp "$HEADLESS_W/fresh.json" "$state"; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 1.5

# A state file with a generation this shell never wrote (put back from a
# backup, copied from another machine): the next edit still lands, rather
# than every write being refused as older while the pad says saved.
python3 - "$state" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
# Spaces around the colons, as Python and most other tools write JSON.
open(sys.argv[1], "w").write(json.dumps({"version": d["version"], "gen": 1000, "note": d["note"], "view": d.get("view", {})}))
PY
[ "$(head -c 40 "$state")" = '{"version": 1, "gen": 1000, "note": {"te' ] || bad "the state file was not rewritten with generation 1000: $(head -c 40 "$state")"
wtype -M ctrl -k End -m ctrl; wtype " after restore"; sleep 0.2
becomes '[d["note"]["text"].endswith(" after restore"), d["gen"] > 1000]' "[True, True]" 4 \
    && ok "a state file with a higher generation from elsewhere: the next edit lands, above it" \
    || bad "after a restored file with generation 1000: $(note '[d["note"]["text"][-16:], d.get("gen")]'), pad says '$(ipc notepad-toggle saved)'"

# ── Pictures nothing names any more ──────────────────────────────────────
# No note, but stored pictures (the note was lost, the folder restored): a
# marker is kept, so the new note's first write does not let the next start
# collect every picture.
stop_shell; rm -f "$state"
mkpng "$HEADLESS_W/pic5.png" 8 8 7 8 9
cp "$HEADLESS_W/pic5.png" "$nd/images/$(sha256sum "$HEADLESS_W/pic5.png" | cut -d' ' -f1).png"
touch -d '1 hour ago' "$nd/images/"*.png
n0="$(npics)"
start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
wtype "new note"; sleep 1
stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
[ "$n0" -gt 0 ] && [ "$(npics)" = "$n0" ] && [ "$(ipc notepad-toggle kept)" -ge 1 ] \
    && ok "no note but $n0 stored pictures: a marker is kept and none is collected on the next start" \
    || bad "no note with $n0 pictures: $(npics) left, kept $(ipc notepad-toggle kept): $(ls -a "$nd" "$nd/images" | tr '\n' ' ')"
ipc notepad-toggle discardKept >/dev/null; sleep 0.5

# A version-1 note that loses an object on the way in (two objects for one
# object character): a byte-exact copy is kept before the trimmed note is
# written, and the picture only the dropped object named survives.
stop_shell
mkpng "$HEADLESS_W/pic4.png" 8 8 4 5 6
sha4="$(sha256sum "$HEADLESS_W/pic4.png" | cut -d' ' -f1)"
cp "$HEADLESS_W/pic4.png" "$nd/images/$sha4.png"
touch -d '1 hour ago' "$nd/images/"*.png
v1 "$(printf 'trim \xef\xbf\xbc')" "[{\"type\":\"image\",\"file\":\"$sha.png\",\"w\":4,\"h\":4},{\"type\":\"image\",\"file\":\"$sha4.png\",\"w\":8,\"h\":8}]" > "$state"
cp "$state" "$HEADLESS_W/trim.bak"
start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
# Read again before any edit: the copy already kept is the answer, so the
# newest 5 are not filled with the same note.
stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
[ "$(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable-*' | wc -l)" = 1 ] \
    && ok "…two starts with no edit keep one copy of it, not two" \
    || bad "two starts with no edit kept $(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable-*' | wc -l) copies"
wtype -M ctrl -k End -m ctrl; wtype " edited"; sleep 1
stop_shell; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 2
copy="$(find "$nd" -maxdepth 1 -name 'notepad.json.unreadable-*' | head -n 1)"
[ -n "$copy" ] && cmp -s "$copy" "$HEADLESS_W/trim.bak" && [ -f "$nd/images/$sha4.png" ] \
    && ok "a note that lost an object keeps a byte-exact copy, and its picture survives the next start" \
    || bad "trimmed note: copy '$(basename "${copy:-none}")', picture $([ -f "$nd/images/$sha4.png" ] && echo kept || echo collected)"
ipc notepad-toggle discardKept >/dev/null; sleep 0.5
stop_shell; cp "$HEADLESS_W/fresh.json" "$state"; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 1.5

# ── Quitting ──────────────────────────────────────────────────────────────
# A `bash` ahead on PATH holds the helper's state write back until it is
# released, so that only the shell's own FileView writes (as it quits, before
# a power action) can put the note on disk in the meantime. Released, a held
# write carries on as a late one would, and must not put older text over
# newer. The same shim records each PowerControl.sh verb and forces
# RIME_COMPOSITOR_DRY_RUN on it, so a Suspend here only prints the command
# (a logout goes to the RIME_SESSION_LOGOUT stub instead, when one is set).
realbash="$(command -v bash)"
hold_writes() {
    rm -f "$HEADLESS_W/release" "$HEADLESS_W/held.pids"
    cat > "$HEADLESS_W/bin/bash" <<SHIM
#!$realbash
case "\${1:-}" in */PowerControl.sh)
    echo "\${2:-}" >> "$HEADLESS_W/power.log"
    # Every verb only prints its command, but a logout that goes to the stub.
    [ "\${2:-}" = logout ] && [ -n "\${RIME_SESSION_LOGOUT:-}" ] || export RIME_COMPOSITOR_DRY_RUN=1 ;;
esac
if [ "\${2:-}" = save-text ] && [ "\${3:-}" = "$state" ]; then
    echo \$\$ >> "$HEADLESS_W/held.pids"
    for _ in \$(seq 1 1200); do [ -e "$HEADLESS_W/release" ] && break; sleep 0.05; done
fi
exec $realbash "\$@"
SHIM
    chmod +x "$HEADLESS_W/bin/bash"
}
# A held write must really be held, or a check below passes for the wrong
# reason (a write that simply landed).
expect_held() {
    local _
    for _ in $(seq 1 40); do [ -s "$HEADLESS_W/held.pids" ] && break; sleep 0.05; done
    [ -s "$HEADLESS_W/held.pids" ] && ok "…the helper's state write was held ($(wc -l < "$HEADLESS_W/held.pids") held)" \
        || bad "no state write was held: the check above proves nothing"
}
release_writes() {
    touch "$HEADLESS_W/release"
    local p _
    if [ -f "$HEADLESS_W/held.pids" ]; then
        while read -r p; do
            for _ in $(seq 1 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.05; done
        done < "$HEADLESS_W/held.pids"
    fi
    rm -f "$HEADLESS_W/bin/bash" "$HEADLESS_W/held.pids" "$HEADLESS_W/release"
}
quit_shell() {   # what a graceful quit is: `quickshell kill`
    quickshell kill --pid "$qs" >/dev/null 2>&1
    local _
    for _ in $(seq 1 40); do kill -0 "$qs" 2>/dev/null || break; sleep 0.25; done
    wait "$qs" 2>/dev/null; qs=""
}
fresh_pad() { stop_shell; rm -f "$state"; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 1.5; }

# A graceful quit 50 ms after typing.
fresh_pad
wtype "quit at once"; sleep 0.05
quit_shell
start_shell
[ "$(note 'd["note"]["text"]')" = "quit at once" ] \
    && ok "a graceful quit 50 ms after typing keeps the text across a restart" \
    || bad "quit 50 ms after typing: '$(note 'd["note"]["text"]')'"

# A graceful quit after the edit was handed over, with its write held back:
# the window's teardown writes it (through FileView, so also 0600 on a first
# write: FileView alone gives the umask's 0644, measured).
hold_writes; fresh_pad
wtype "quit later"; sleep 0.4
expect_held
quit_shell
[ "$(note 'd["note"]["text"]')" = "quit later" ] && [ "$(stat -c %a "$state" 2>/dev/null)" = 600 ] \
    && ok "a graceful quit with the state write still running writes the note itself, 0600" \
    || bad "graceful quit with a held write: '$(note 'd["note"]["text"]')', mode $(stat -c %a "$state" 2>/dev/null)"
release_writes

# Log Out from the power menu, then SIGTERM, which is what logind's
# terminate-session sends and which runs no QML. RIME_SESSION_LOGOUT points
# PowerControl.sh at a stub that only records the call (it is taken before
# loginctl), and XDG_SESSION_ID is unset as well: this session is never ended.
printf '#!%s\necho logout >> "%s/logout.log"\n' "$realbash" "$HEADLESS_W" > "$HEADLESS_W/logout-stub"
chmod +x "$HEADLESS_W/logout-stub"
saved_sid="${XDG_SESSION_ID-}"; unset XDG_SESSION_ID
export RIME_SESSION_LOGOUT="$HEADLESS_W/logout-stub"
hold_writes; fresh_pad
wtype "by logout"; sleep 0.4
expect_held
ipc PowerMenu-toggle toggle >/dev/null; sleep 1
# Tab to the first row, Down to the last (Suspend), Up past Lock to Log Out;
# Return opens the confirmation, whose confirm button has the focus.
wtype -k Tab; sleep 0.1
for _ in 1 2 3 4 5 6 7; do wtype -k Down; sleep 0.05; done
wtype -k Up; sleep 0.05; wtype -k Up; sleep 0.2
wtype -k Return; sleep 1; wtype -k Return; sleep 1.5
kill -TERM "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""
[ "$(cat "$HEADLESS_W/logout.log" 2>/dev/null)" = logout ] && [ "$(note 'd["note"]["text"]')" = "by logout" ] \
    && ok "Log Out writes the note before it ends the session (then SIGTERM, state write held)" \
    || bad "Log Out: logout ran '$(cat "$HEADLESS_W/logout.log" 2>/dev/null)', note '$(note 'd["note"]["text"]')'"
release_writes
unset RIME_SESSION_LOGOUT
[ -n "$saved_sid" ] && export XDG_SESSION_ID="$saved_sid"

# Suspend from the power menu (the last row): with the helper's write of
# older text held, the note is written first. Then the session ends
# (SIGTERM, as after Log Out), so no later write of the shell's can tidy up,
# and the held write is let go: it starts only now, and still does not put
# its older text over the newer (the generation guard; the inode guard
# missed exactly this, a helper that starts after the newer file landed).
suspend_from_menu() {
    ipc PowerMenu-toggle toggle >/dev/null; sleep 1
    wtype -k Tab; sleep 0.1
    for _ in 1 2 3 4 5 6 7; do wtype -k Down; sleep 0.05; done
    wtype -k Return; sleep 1
}
hold_writes; fresh_pad; : > "$HEADLESS_W/power.log"
wtype "one"; sleep 0.4
expect_held
wtype " two"; sleep 0.3
suspend_from_menu
grep -qx suspend "$HEADLESS_W/power.log" && [ "$(note 'd["note"]["text"]')" = "one two" ] \
    && ok "Suspend writes the note first, with the helper's write held (then runs, dry)" \
    || bad "Suspend: ran '$(tr '\n' ' ' < "$HEADLESS_W/power.log")', note '$(note 'd["note"]["text"]')'"
kill -TERM "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""
release_writes; sleep 0.3
[ "$(note 'd["note"]["text"]')" = "one two" ] \
    && ok "a held write of older text, let go after the shell has gone, leaves the newer note" \
    || bad "after the held write ran: note '$(note 'd["note"]["text"]')'"

# The write before Suspend fails (the state file is a folder now, which no
# write can replace): the pad, still running, says unsaved, never "saved".
hold_writes; fresh_pad; : > "$HEADLESS_W/power.log"
wtype "will fail"; sleep 0.4
expect_held
rm -f "$state"; mkdir "$state"
wtype " here"; sleep 0.3
suspend_from_menu
case "$(grep -cx suspend "$HEADLESS_W/power.log"):$(ipc notepad-toggle saved)" in
    1:unsaved:*) ok "a write before Suspend that fails leaves the pad unsaved ('$(ipc notepad-toggle saved)'), and Suspend still runs" ;;
    *) bad "after a failed write before Suspend: ran '$(tr '\n' ' ' < "$HEADLESS_W/power.log")', pad says '$(ipc notepad-toggle saved)'" ;;
esac
release_writes
stop_shell; rmdir "$state" 2>/dev/null; rm -rf "$state"

# SIGTERM runs no QML: what is on disk is what was written. An edit is handed
# over within 100 ms and written at once, so 0.19 s after the keys it is there
# (with the old 250 ms batch it was not).
fresh_pad
wtype "sigterm"; sleep 0.19
kill -TERM "$qs" 2>/dev/null; wait "$qs" 2>/dev/null; qs=""
[ "$(note 'd["note"]["text"]')" = "sigterm" ] \
    && ok "SIGTERM 0.19 s after typing still finds the text on disk" \
    || bad "SIGTERM 0.19 s after typing: '$(note 'd["note"]["text"]')'"
stop_shell; cp "$HEADLESS_W/fresh.json" "$state"; start_shell; ipc notepad-toggle toggle >/dev/null; sleep 1.5

# Killed half a second after a keystroke, with no chance to flush.
wtype " last"; sleep 0.5
kill -9 "$qs"; wait "$qs" 2>/dev/null; qs=""
[ "$(note 'd["note"]["text"].endswith(" last")')" = True ] \
    && ok "a shell killed (SIGKILL) 0.5 s after typing has the typing on disk" \
    || bad "after SIGKILL the note ends: $(note 'repr(d["note"]["text"][-30:])')"

warn="$(grep -iE 'Notepad(State|Editor)?\.qml|notepad\.js' "$log" | grep -iE 'warn|error|TypeError|ReferenceError|Unable' | grep -v 'did not parse; kept it' | head -5)"
[ -z "$warn" ] && ok "the shell logged no warning from the notepad's files" || bad "notepad warnings: $warn"

echo
echo "run-notepad-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
