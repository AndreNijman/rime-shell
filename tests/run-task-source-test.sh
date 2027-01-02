#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-task-source-test.sh — the Tasks page with the tasks of another program
#  (src/services/TaskSource.qml, docs/tasks.md).
#
#  The real shell in a headless labwc, the Dashboard opened over IPC and typed
#  into with wtype. ~/.config/rime-shell/task-source is tests/lib/
#  fake-task-source, which logs each question; the log and its list are the
#  observable:
#
#    it is asked for the list while the page is open, and not while it is shut;
#    a card moves, is opened (asks for its text), takes an urgency, a word, and
#    is removed, each as one request with the source's own id;
#    a refused change is put back; a locked card takes no change;
#    a new task goes to the group chosen with Tab;
#    a list that comes in does not take a half-typed task away;
#    tasks.json is never written.
#
#  Without a source nothing changes: run-dashboard-keys-test.sh covers that.
#
#  BAR_STYLE=drift runs it in the other look. SHOTS=<dir> keeps a frame of each
#  step. Skips (status 0) without quickshell, labwc, wtype, grim or python3.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wtype grim python3

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }

headless_begin
for n in nmcli bluetoothctl brightnessctl nmtui blueman-manager rfkill hyprshade hyprsunset systemd-inhibit; do
    ln -sf "$HEADLESS_W/bin/_stub" "$HEADLESS_W/bin/$n"
done
qs=""
cleanup() { [ -n "$qs" ] && kill "$qs" 2>/dev/null; headless_cleanup; }
trap cleanup EXIT INT TERM
[ -e /dev/dri/renderD128 ] && export HEADLESS_WLR_RENDERER=gles2
headless_start labwc 1920x1080 || exit 0

conf="$HOME/.config/rime-shell"; ud="$conf/src/user_data"; mkdir -p "$ud" "$HOME/.cache/rime-shell"
printf '{"barStyle":"%s","lookVersion":1,"barEnabled":false,"animDuration":320,"motionScale":1,"reduceMotion":false,"dashboardWidth":900,"dashboardHeight":520}' \
    "${BAR_STYLE:-classic}" > "$ud/settings.json"
headless_rime_palette dark
ln -s "$here/lib/fake-task-source" "$conf/task-source"
export FAKE_TASKS="$HEADLESS_W/tasks.json"; asked="$FAKE_TASKS.log"; : > "$asked"
cat > "$FAKE_TASKS" <<'JSON'
{"groups":[{"id":"home","name":"Home"},{"id":"work","name":"Work"}],"urgencies":["low","medium","high","urgent"],
 "say":"Add a comment","remove":"Cancel task","message":"2 need you","url":"https://example.org/tasks",
 "tasks":[{"id":"A-1","title":"Water the plants","column":0,"group":"home","tag":"A-1","urgency":"low","dueDate":"2030-01-02"},
          {"id":"B-7","title":"Send the report","column":0,"group":"work","tag":"B-7","urgency":"urgent","note":"Waiting for an answer: which one?","tone":"warning","say":"Answer"},
          {"id":"B-8","title":"Being done by somebody else","column":1,"group":"work","tag":"B-8","note":"Sam has it","locked":"Sam has this task."}]}
JSON
log="$HEADLESS_W/shell.log"
shell() {   # a fresh one: each look keeps its focus between opens in its own way
    [ -n "$qs" ] && { kill "$qs"; wait "$qs"; cat "$log" >> "$log.all"; } 2>/dev/null
    quickshell -p "$root/shell.qml" > "$log" 2>&1 &
    qs=$!
    local _
    for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
    grep -q "Configuration Loaded" "$log" || { echo "RESULT: the shell did not load"; tail -20 "$log"; exit 1; }
    sleep 3
}
shell

ipc()   { quickshell -p "$root/shell.qml" ipc call "$@" >/dev/null 2>&1; }
keys()  { local k; for k in "$@"; do wtype -k "$k"; sleep 0.3; done; }
tabs()  { local _; for _ in $(seq 1 "$1"); do keys Tab; done; }
ctrl()  { wtype -M ctrl -k "$1" -m ctrl; sleep 0.4; }
shot()  { [ -n "${SHOTS:-}" ] && mkdir -p "$SHOTS" && grim -g "480,0 960x600" "$SHOTS/$1.png"; }
count() { grep -cxF -- "$1" "$asked"; }
asks()  {   # asks <the request, exactly> <what it shows>
    local _
    for _ in $(seq 1 20); do
        # A change is asked for once; a card's text again with each new list.
        case "$(count "$1"):$1" in 1:*|[1-9]*:show*) ok "$2"; return ;; esac
        sleep 0.25
    done
    bad "$2 — asked: $(grep -vx list "$asked" | tr '\n' '|')"
}
wtype -k Shift_L; sleep 0.3          # the first wtype key of a session is lost

[ "$(count list)" = 0 ] && ok "a page that is shut asks for nothing" || bad "asked $(count list) times with the page shut"
# The tab bar, its More and Settings; All, Home, Work, and the way out; +; the
# list. Drift has each page and its two buttons in that first part.
LIST=9; [ "${BAR_STYLE:-classic}" = drift ] && LIST=13
ipc dashboard-kanban toggle; sleep 2; shot 1-open
[ "$(count list)" -ge 1 ] && ok "an open one asks for the list" || bad "the open page did not ask for the list"

tabs "$LIST"; shot 2-list; ctrl Right
asks '{"column": 1, "do": "move", "id": "A-1"}' "Ctrl+Right moves the first card"
ctrl Left
asks '{"column": 0, "do": "move", "id": "A-1"}' "and Ctrl+Left moves it back"
keys Down Return; sleep 0.5; shot 3-card
asks 'show B-7' "Return on the next card opens it and asks for its text"

# The open card: its title, None, Low, Medium, High, Urgent, Due, the comment.
# The fake refuses High, so the card's badge must be Urgent again.
badge() { grim -g "$1" -t ppm - | sha256sum; }
spot="540,317 50x16"; [ "${BAR_STYLE:-classic}" = drift ] && spot="550,325 50x16"
was="$(badge "$spot")"
tabs 5; keys space
asks '{"do": "set", "id": "B-7", "key": "urgency", "value": "high"}' "a chip on the open card sets its urgency"
sleep 1; shot 4-refused
[ "$(badge "$spot")" = "$was" ] && ok "refused, it is as it was" || bad "the refused urgency is still on the card"

again() { shell; ipc dashboard-kanban toggle; sleep 1.5; tabs "$1"; }
again "$LIST"; keys Down Return; tabs 8
wtype "the blue "; sleep 0.5
sed -i 's/Water the plants/Water all plants/' "$FAKE_TASKS"     # a new list, with somebody typing
n="$(count list)"; for _ in $(seq 1 80); do [ "$(count list)" -gt "$n" ] && break; sleep 0.25; done; sleep 0.5
wtype "one"; sleep 0.3; shot 5-answer; keys Return
asks '{"do": "say", "id": "B-7", "text": "the blue one"}' "a list that comes in takes nothing from a field in use; Return sends it"

# From the first card, closed: its title, ▾, →, ✕; the next +; that list.
again "$((LIST + 6))"
n="$(grep -cE 'move|remove' "$asked")"; ctrl Right; keys Delete Return; sleep 0.5; shot 6-locked
asks 'show B-8' "a card somebody else has can be opened"
[ "$(grep -cE 'move|remove' "$asked")" = "$n" ] && ok "but not moved or removed" || bad "the locked card was changed"

again "$((LIST - 1))"; keys Return; sleep 0.4; wtype "Buy milk"; keys Tab; shot 7-draft; keys Return
asks '{"column": 0, "do": "add", "group": "work", "title": "Buy milk"}' "a new task goes to the group chosen with Tab"
sleep 1; shot 8-added
again "$LIST"; keys Down Delete; shot 9-remove; keys Return
asks '{"do": "remove", "id": "A-1"}' "Delete asks, Return removes"

ipc dashboard-kanban toggle; sleep 1.5
n="$(count list)"; sleep 16
[ "$(count list)" = "$n" ] && ok "shut again, it asks for nothing more" || bad "it went on asking with the page shut"
[ ! -e "$ud/tasks.json" ] && ok "and the page's own tasks.json was left alone" || bad "tasks.json was written"
errs="$(grep -E 'ReferenceError|TypeError' "$log" "$log.all" | grep -E 'Kanban|TaskSource' | head -3 | tr '\n' '|')"
[ -z "$errs" ] && ok "no script error" || bad "script errors: $errs"

printf '\nrun-task-source-test: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
