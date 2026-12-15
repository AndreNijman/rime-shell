#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-notepad-test.sh — the notepad, driven for real (windows/Notepad.qml).
#
#  The whole shell under a headless labwc (tests/lib/headless.sh: private
#  HOME, XDG dirs, runtime dir and session bus), keys from wtype, the
#  clipboard through wl-copy. What is asserted is what lands on disk, read
#  back with python, not what the QML says about itself:
#
#    * nothing is read or written for the notepad at start;
#    * typed text reaches the state file within a second, and a picture and
#      a file pasted with Ctrl+V land in it as objects, the picture's bytes
#      copied into the notepad's image directory under their sha256;
#    * text offered only as HTML is not pasted, and plain text that looks
#      like HTML is pasted as the characters it is;
#    * a shell killed with SIGKILL half a second after a keystroke has it;
#    * Escape closes and keeps the text; a shell restart brings it back, and
#      the restart deletes a stored picture nothing refers to and keeps the
#      one the note uses;
#    * Ctrl+S writes ~/Documents/note-<date>.txt, a second save asks before
#      replacing it, and Ctrl+O loads a text file into the pad, undoably;
#    * Ctrl+C on a selected picture copies the picture, on text copies text;
#    * Clear works from the keyboard, and its undo survives closing the pad;
#    * opened over the Dashboard, the pad gets the keyboard;
#    * the shell's log has no QML warning from any notepad file.
#
#  SHOTS=<dir> keeps a picture of the pad.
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
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
[ -e /dev/dri/renderD128 ] && export HEADLESS_WLR_RENDERER=gles2
headless_start labwc 1920x1080 || exit 0

ud="$HOME/.config/rime-shell/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell" "$HOME/Documents"
printf '{"animDuration":0,"motionScale":1,"reduceMotion":true}' > "$ud/settings.json"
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
shot() { [ -n "${SHOTS:-}" ] && command -v grim >/dev/null && mkdir -p "$SHOTS" && grim "$SHOTS/$1.png"; }

start_shell
wtype -k Shift_L; sleep 0.3          # the first wtype key of a session is lost

[ ! -e "$nd" ] && ok "nothing for the notepad exists on disk after start" \
               || bad "the notepad directory exists before the pad was opened"

ipc notepad-toggle toggle >/dev/null; sleep 1
[ "$(ipc notepad-toggle state)" = "open" ] && ok "SUPER+SHIFT+N's target opens the pad holding the keyboard" \
    || bad "after toggle the pad is '$(ipc notepad-toggle state)'"
[ "$(stat -c %a "$nd" 2>/dev/null)" = 700 ] && ok "the notepad directory is private (0700)" \
    || bad "the notepad directory is $(stat -c %a "$nd" 2>/dev/null)"

wtype "Hello notepad"; sleep 0.2
becomes 'd["note"]["text"]' "Hello notepad" 2 \
    && ok "typed text is in the state file within a second" \
    || bad "the state file says: $(note 'd["note"]')"

# A picture on the clipboard, pasted.
python3 - "$HEADLESS_W/pic.png" <<'PY'
import struct, sys, zlib
w, h = 64, 48
raw = b"".join(b"\x00" + bytes([200, 40, 40, 255]) * w for _ in range(h))
c = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + c(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                             + c(b"IDAT", zlib.compress(raw)) + c(b"IEND", b""))
PY
sha="$(sha256sum "$HEADLESS_W/pic.png" | cut -d' ' -f1)"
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

shot notepad-open

wtype -k Escape; sleep 1
[ "$(ipc notepad-toggle state)" = "closed" ] && ok "Escape closes the pad" || bad "after Escape the pad is '$(ipc notepad-toggle state)'"
note 'd["note"]["text"]' | grep -q "Hello notepad" && ok "closing keeps the text" || bad "after closing: $(note 'd["note"]')"

# A stored picture nothing refers to, left from an earlier session.
stray="$(printf '%064d' 7).png"
cp "$HEADLESS_W/pic.png" "$nd/images/$stray"
printf 'mine' > "$nd/images/keep-me.txt"

stop_shell
start_shell
before="$(note 'd["note"]["text"]')"
ipc notepad-toggle toggle >/dev/null; sleep 1.5
wtype -k End; wtype " again"; sleep 0.2
becomes 'd["note"]["text"]' "$before again" 3 \
    && ok "after a restart the note is back and editable" \
    || bad "after a restart: $(note 'repr(d["note"]["text"])') (was $before)"
sleep 1
[ ! -e "$nd/images/$stray" ] && ok "the restart deleted a stored picture nothing refers to" \
    || bad "the unreferenced picture is still there"
[ -e "$nd/images/$sha.png" ] && ok "…and kept the one the note uses" || bad "the note's own picture was deleted"
[ -e "$nd/images/keep-me.txt" ] && ok "…and left a file that is not a stored picture alone" || bad "a file that is not a stored picture was deleted"

# Save to file, then again over it.
ctrl s; sleep 0.6
shot notepad-save
wtype -k Return; sleep 1
out="$HOME/Documents/note-$(date +%Y-%m-%d).txt"
if [ -f "$out" ] && grep -q "Hello notepad" "$out" && grep -qF "$HOME/Documents/q3 report.pdf" "$out"; then
    ok "Ctrl+S, Return: ~/Documents/note-<date>.txt holds the text, the file as its path"
else
    bad "Ctrl+S did not write $out: $(cat "$out" 2>&1 | head -3 | tr '\n' '|')"
fi
printf 'old' > "$out"
wtype -k End; wtype "!"; sleep 0.4
ctrl s; sleep 0.6
wtype -k Return; sleep 1
shot notepad-overwrite
[ "$(cat "$out")" = old ] && ok "saving over an existing file does not write before it is confirmed" \
    || bad "the existing file was replaced without asking"
wtype -k Return; sleep 1
grep -q "again!" "$out" && ok "Replace writes it" || bad "after Replace: $(head -c 80 "$out")"

# Open a text file.
printf 'from a file\nline two\n' > "$HOME/Documents/other.txt"
ctrl o; sleep 0.6
wtype "other.txt"; wtype -k Return; sleep 1.5
becomes 'repr(d["note"]["text"])' "'from a file\\nline two\\n'" 3 \
    && ok "Ctrl+O loads a text file into the pad" \
    || bad "after Ctrl+O: $(note 'repr(d["note"]["text"])')"
ctrl z; sleep 0.2; ctrl z
becomes '"Hello notepad" in d["note"]["text"]' "True" 3 \
    && ok "Ctrl+Z puts the note from before Open back" \
    || bad "after undo: $(note 'repr(d["note"]["text"])')"

# Copy: a selection that is exactly the picture copies the picture.
ctrl Home; wtype -k Down; wtype -k Home; wtype -M shift -k Right -m shift; sleep 0.3
ctrl c; sleep 0.8
if wl-paste --list-types 2>/dev/null | grep -qx image/png \
   && cmp -s <(wl-paste --type image/png 2>/dev/null) "$HEADLESS_W/pic.png"; then
    ok "Ctrl+C on a selected picture puts the picture on the clipboard"
else
    bad "after copying the picture the clipboard offers: $(wl-paste --list-types 2>&1 | tr '\n' ' ')"
fi
# …and a selection of text copies text, the file as its path, no picture.
ctrl a; ctrl c; sleep 0.8
want="$(note 'd["note"]["text"].replace(chr(0xFFFC) + " " + chr(0xFFFC), " " + d["note"]["objects"][1]["path"])')"
[ "$(wl-paste --no-newline 2>/dev/null)" = "$want" ] \
    && ok "Ctrl+A, Ctrl+C copies the text, with the file as its path and no picture" \
    || bad "the clipboard holds: $(wl-paste --no-newline 2>&1 | head -c 120)"

# Clear from the keyboard: Ctrl+Tab to the buttons, Tab to Clear. Undo comes
# back after the pad was closed and opened again.
wtype -k Right; sleep 0.2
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

# The pad takes the keyboard from a popup that had it.
wtype -k Escape; sleep 0.6
ipc dashboard-home toggle >/dev/null; sleep 1.2
ipc notepad-toggle toggle >/dev/null; sleep 1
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

# Killed half a second after a keystroke, with no chance to flush.
wtype " last"; sleep 0.5
kill -9 "$qs"; wait "$qs" 2>/dev/null; qs=""
[ "$(note 'd["note"]["text"].endswith(" from dash last")')" = True ] \
    && ok "a shell killed (SIGKILL) 0.5 s after typing has the typing on disk" \
    || bad "after SIGKILL the note ends: $(note 'repr(d["note"]["text"][-30:])')"

warn="$(grep -iE 'Notepad(State|Editor)?\.qml|notepad\.js' "$log" | grep -iE 'warn|error|TypeError|ReferenceError|Unable' | head -5)"
[ -z "$warn" ] && ok "the shell logged no warning from the notepad's files" || bad "notepad warnings: $warn"

echo
echo "run-notepad-test: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
