#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  preview.sh: see a QML edit without touching the desktop you are using.
#
#    tools/preview.sh [entry.qml]        default shell.qml; also settings.qml, app-*.qml
#      --out FILE     the picture, rewritten after every reload (default .preview/<entry>.png)
#      --size WxH     default 1920x1080
#      --ipc "T F A"  call `quickshell ipc call T F A` before each picture, to open a surface
#      --once         one picture, then exit
#
#  Runs this checkout on an invisible compositor with its own HOME, bus and
#  runtime directory (tests/lib/headless.sh). Each save under src/, translations/
#  or a top-level .qml restarts it, prints how long that took and redraws the picture.
#  A broken edit prints the QML error and keeps the last good picture.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
entry=shell.qml out="" size=1920x1080 ipc="" once=0
while [ $# -gt 0 ]; do
    case "$1" in
        --out) out="$2"; shift ;;
        --size) size="$2"; shift ;;
        --ipc) ipc="$2"; shift ;;
        --once) once=1 ;;
        -h | --help) sed -n '3,16p' "$0"; exit 0 ;;
        -*) echo "preview: unknown option $1" >&2; exit 2 ;;
        *) entry="$1" ;;
    esac
    shift
done
[ -f "$root/$entry" ] || { echo "preview: $entry is not in $root" >&2; exit 2; }
out="$(realpath -m "${out:-$root/.preview/$(basename "$entry" .qml).png}")"
mkdir -p "$(dirname "$out")"

# shellcheck source=../tests/lib/headless.sh
. "$root/tests/lib/headless.sh"
headless_require quickshell grim sway
headless_begin
shell_pid=""
# shellcheck disable=SC2317
cleanup() { [ -n "$shell_pid" ] && kill "$shell_pid" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT
trap 'exit 130' INT TERM
headless_rime_palette
headless_start sway "$size" || exit 1

log="$HEADLESS_W/preview.log"
now() { date +%s%3N; }
picture() {
    # shellcheck disable=SC2086
    [ -z "$ipc" ] || quickshell ipc --pid "$shell_pid" call $ipc >/dev/null 2>&1
    [ -z "$ipc" ] || sleep 0.4
    grim "$out.part" && mv "$out.part" "$out"
}
# When the checkout last changed, in ms. Change times, and directories too, so a
# save by rename, a delete and a branch switch all count.
newest_edit() {
    find "$root/src" "$root/translations" "$root"/*.qml -printf '%C@\n' |
        awk '$1 > m { m = $1 } END { printf "%d", m * 1000 }'
}
start_shell() {
    started="$(now)" seen=0
    stdbuf -oL quickshell --no-color -p "$root/$entry" > "$log" 2>&1 &
    shell_pid=$!
}
start_shell
handled="$(newest_edit)" from="$started" what=started

while :; do
    edit="$(newest_edit)"
    if [ "$edit" != "$handled" ]; then
        handled="$edit" from="$edit" what=reloaded
        # Not quickshell's own reload: it watches only the files it has loaded, and
        # misses saves after a failed load and files replaced by a rename.
        kill "$shell_pid" 2>/dev/null; wait "$shell_pid" 2>/dev/null
        start_shell
    fi
    events="$(grep -aE 'Configuration Loaded|Failed to load configuration' "$log")"
    count="$(grep -c . <<< "$events")"
    if [ "$count" -gt "$seen" ]; then
        loaded_at="$(now)" seen="$count"
        case "$(tail -1 <<< "$events")" in
            *Failed*)
                echo "NOT LOADED, the last good picture stays:"
                awk '/Failed to load configuration/ { text = ""; next } { text = text $0 "\n" } END { printf "%s", text }' "$log" | head -8
                [ "$once" = 0 ] || exit 1
                ;;
            *)
                picture || exit 1
                echo "$what in $((loaded_at - from)) ms, picture after $(($(now) - from)) ms: $out"
                [ "$once" = 0 ] || exit 0
                ;;
        esac
    fi
    # Quickshell quits when its first load fails: wait for the next save. Quitting
    # for any other reason is a crash.
    if [ "$seen" = 0 ] && ! kill -0 "$shell_pid" 2>/dev/null &&
        ! grep -aq 'Failed to load configuration' "$log"; then break; fi
    sleep 0.1
done
tail -20 "$log"
echo "preview: quickshell ended" >&2
exit 1
