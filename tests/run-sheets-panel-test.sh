#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-sheets-panel-test.sh: the clipboard, the wallpapers and the screen
#  recording of the new top bars, on a private headless labwc
#  (tests/sheets-panel-test.qml).
#
#  The clipboard, the recorder and the wallpaper tools are stand-ins that write
#  down what they are asked. Copying, typing, keeping and deleting reach them;
#  the wallpaper chosen with the arrows is the one put up; a recording that is
#  being set up opens its panel from every side, closing calls it off, and it
#  starts only once the panel is gone. Then each of these is broken.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
export BAR_WTYPE
bar_begin sheets-panel
bin="$HOME/stand-ins"; mkdir -p "$bin" "$HOME/Pictures/Wallpapers"
export BAR_CALLS="$HOME/calls"
for n in one two three four five six; do cp "$bar_root/tests/fixtures/wallpapers/rime-wallpaper-default.jpg" "$HOME/Pictures/Wallpapers/$n.jpg"; done
cat > "$bin/cliphist" <<'X'
#!/usr/bin/env bash
f="$HOME/clips"
case "${1:-}" in
    list)   cat "$f" ;;
    decode) sed -n "s/^${2%%[!0-9]*}\t//p" "$f" | tr -d '\n' ;;
    delete) IFS= read -r l; echo "delete ${l%%$'\t'*}" >> "$BAR_CALLS"; grep -vxF -- "$l" "$f" > "$f.new"; mv "$f.new" "$f" ;;
    wipe)   echo wipe >> "$BAR_CALLS"; : > "$f" ;;
esac
X
printf '#!/usr/bin/env bash\necho "copy $(cat)" >> "$BAR_CALLS"\n' > "$bin/wl-copy"
printf '#!/usr/bin/env bash\nprintf pasted\n' > "$bin/wl-paste"
# Typing for the panel is written down, typing for the test is real.
printf '#!/usr/bin/env bash\n[ "$1" = - ] && { echo "type $(cat)" >> "$BAR_CALLS"; exit; }\nexec "$BAR_WTYPE" "$@"\n' > "$bin/wtype"
printf '#!/usr/bin/env bash\necho "record $*" >> "$BAR_CALLS"\nwhile [ $# -gt 1 ]; do [ "$1" = -f ] && echo video > "$2"; shift; done\ntrap "echo stopped >> $BAR_CALLS; exit 0" INT\nwhile :; do sleep 0.05; done\n' > "$bin/wf-recorder"
printf '#!/usr/bin/env bash\necho "pick" >> "$BAR_CALLS"\necho "10,20 300x200"\n' > "$bin/slurp"
printf '#!/usr/bin/env bash\n[ "$2" = wf-recorder ] || exit 1\nfor p in /proc/[0-9]*; do case "$(tr "\\0" " " < "$p/cmdline" 2>/dev/null)" in *stand-ins/wf-recorder*) kill "$1" "${p#/proc/}";; esac; done\n' > "$bin/pkill"
for n in awww awww-daemon matugen notify-send systemctl; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$BAR_CALLS"\n' "$n" > "$bin/$n"; done
chmod +x "$bin"/*; export PATH="$bin:$PATH"
bar_stage() {
    printf '14\tfirst text\n13\t#8ecae6\n12\ta second text that is a good deal longer than the panel is wide, so that it has to go on to a second line and then stop\n11\thttps://example.org/\n' > "$HOME/clips"
    for i in $(seq 1 30); do printf '%s\told entry %s\n' "$((40 - i))0" "$i" >> "$HOME/clips"; done
    : > "$BAR_CALLS"
    mkdir -p "$HOME/.config/rime-shell/src/user_data"; rm -f "$HOME/.config/rime-shell/src/user_data/"{clipboard_pins,screenrec}.json
    printf '{"currentWall":"%s","scheme":"content"}' "$HOME/Pictures/Wallpapers/four.jpg" > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"
}
bar_shipped 30
mutant "Enter only copies" src/bar/panels/ClipPanel.qml "root.copy(row, true); break" "root.copy(row, false); break"
mutant "the choice moves when an entry goes" src/bar/panels/ClipPanel.qml "root.chosen = after ? after.key : \"\"" "root.chosen = root.rows[0].key"
mutant "Enter puts up the wallpaper that is there" src/bar/panels/WallPanel.qml "root.put(Wallpapers.chosen(root.walls, WallpaperService.previewWall))" "root.put(WallpaperService.currentWall)"
mutant "the recording starts with the panel in it" src/bar/panels/RecordPanel.qml "else root.starting = true" "else ScreenRecService.startRecording()"
mutant "closing does not call the setup off" src/bar/state/BarState.qml "ScreenRecService.cancelSetup()" "undefined"
bar_end
