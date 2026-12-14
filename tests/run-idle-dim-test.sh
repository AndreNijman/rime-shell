#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Run the idle dim for real: hypridle decides the session is idle, the Shell
#  (services/IdleDimService.qml) dims the panel and puts it back.
#
#  The bug this guards. src/config/hypridle.conf used to dim with
#  `brightnessctl -s set 10%` and restore with `brightnessctl -r` in the
#  listener's on-resume. hypridle 0.1.8 recreates every listener's idle
#  notification when its inhibitor count drops to 0 while the session is idle
#  (an app taking and releasing an org.freedesktop.ScreenSaver inhibit is
#  enough), so a listener whose on-timeout already ran never gets "resumed":
#  the restore never ran and the panel stayed at 10% after the person came
#  back. A second on-timeout made `brightnessctl -s` save 10% as the level to
#  restore. The display-off listener's `DpmsControl.sh on` was lost the same
#  way. Now the Shell watches for input itself.
#
#  Each case gets a fresh headless labwc, a fresh Shell host (tests/
#  idle-dim-test.qml: the shipped IpcManager and IdleDimService) and the real
#  hypridle, with a config made from the SHIPPED dim and display-off listeners
#  (picked by their 300 s / 360 s timeouts, set to 3 s / 5 s, the shell path
#  pointed at this tree). So the run fails if the shipped commands stop doing
#  their job. Each on-timeout / on-resume also appends its name to a log, which
#  is how a case shows hypridle's own on-resume did NOT run and the Shell did
#  the restore.
#   a  idle, then input: the exact prior level comes back
#   b  idle, an inhibit taken and released, then input: restored (the bug)
#   c  as b, then idle past another timeout (a second dim), then input:
#      restored to the ORIGINAL level, not 10%
#   d  display off reached, inhibit taken and released, input: the display is
#      turned back on (DpmsControl.sh on → wlopm --on) and the level restored
#   e  the Shell restarted while dimmed: the level comes back at start, with no
#      input and no hypridle
#   f  input in the first second after a dim (direct `idle dim`, no hypridle,
#      so only the Shell's watcher can see it): one key, then steady typing
#   g  a panel already below the dim level is not raised and is unchanged
#      after the wake; the watcher is still armed
#   h  no backlight device: nothing is written; screenOff and wake still work
#  Every case also checks that no brightness OSD was raised (BrightnessService
#  changedExternally) and that nothing woke the panel early.
#  Then mutants of the service, and the old conf, must each fail.
#
#  ── NOTHING HERE TOUCHES THE REAL PANEL, LOGIND OR DESKTOP ──────────────────
#  * brightnessctl is a stub over a fake backlight tree; BrightnessService is
#    pointed at the same tree with RIME_BACKLIGHT_DIR. The run refuses to start
#    unless `brightnessctl` resolves to the stub, and compares every real
#    /sys/class/backlight/*/brightness before and after.
#  * wlopm (labwc's display power), loginctl and systemctl are stubs that log.
#  * hypridle needs the system bus (it will not start without it). It only
#    listens there: the generated config has no lock_cmd, unlock_cmd,
#    before_sleep_cmd or after_sleep_cmd, inhibit_sleep = 0, and only the dim
#    and display-off listeners (never the lock or suspend ones).
#    ignore_systemd_inhibit = true keeps a real idle inhibitor on the desktop
#    from making every case vacuous.
#  * a private session bus (tests/lib/private-bus.sh), runtime dir and HOME;
#    the compositor is headless and private.
#
#  Skips cleanly (status 0) without quickshell, qs, labwc, hypridle, wtype or
#  gdbus. Run from the repository root: ./tests/run-idle-dim-test.sh
#  IDLE_DIM_TEST_NO_MUTANTS=1 skips the mutants (the shipped tree only).
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

for tool in quickshell qs labwc hypridle wtype gdbus python3; do
    command -v "$tool" >/dev/null 2>&1 || { echo "SKIP: $tool not installed"; exit 0; }
done

for f in src/services/IdleDimService.qml src/services/system/BrightnessService.qml \
         src/state/IpcManager.qml src/config/hypridle.conf src/scripts/DpmsControl.sh; do
    [[ -f "$root/$f" ]] || { echo "FAIL: this tree has no $f"; exit 1; }
done
grep -q "^singleton IdleDimService " "$root/src/services/qmldir" || {
    echo "FAIL: IdleDimService is not registered in src/services/qmldir"; exit 1; }

W="$(mktemp -d)"
comp_pid=""
qs_pid=""
hyp_pid=""
# Killed by pid, never by name: a pkill for a compositor on a developer's
# machine takes down the session they are working in.
stop_pid() {
    local p="$1"
    [[ -n "$p" ]] || return 0
    kill "$p" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    kill -9 "$p" 2>/dev/null
    wait "$p" 2>/dev/null
    return 0
}
stop_world() {
    stop_pid "$hyp_pid"; hyp_pid=""
    stop_pid "$qs_pid"; qs_pid=""
    stop_pid "$comp_pid"; comp_pid=""
}
cleanup() {
    stop_world
    rm -f "$root/.idle-dim-test.qml"
    rm -rf "$W"
    return 0
}
trap cleanup EXIT INT TERM

# ── the real panel, before ──────────────────────────────────────────────────
real_backlight() {
    local f
    for f in /sys/class/backlight/*/brightness; do
        [[ -r "$f" ]] && printf '%s %s\n' "$f" "$(cat "$f" 2>/dev/null)"
    done
    return 0
}
real_before="$(real_backlight)"

# ── the fakes ────────────────────────────────────────────────────────────────
mkdir -p "$W/bin"
cat > "$W/bin/brightnessctl" <<'FAKE'
#!/usr/bin/env bash
# brightnessctl over $FAKE_BACKLIGHT/<device>/{brightness,max_brightness}.
# Understands what the Shell and the old hypridle.conf use: -m, set N, set N%,
# -s (save before acting) and -r (restore the saved value).
[[ -n "${FAKE_BACKLIGHT:-}" && -d "$FAKE_BACKLIGHT" ]] || { echo "fake brightnessctl: no FAKE_BACKLIGHT" >&2; exit 1; }
printf 'brightnessctl %s\n' "$*" >> "$FAKE_BACKLIGHT/../brightnessctl.log"
dev=""
for d in "$FAKE_BACKLIGHT"/*; do
    [[ -f "$d/max_brightness" ]] && { dev="${d##*/}"; break; }
done
[[ -n "$dev" ]] || { echo "Failed to find a suitable device." >&2; exit 1; }
f="$FAKE_BACKLIGHT/$dev/brightness"
max="$(cat "$FAKE_BACKLIGHT/$dev/max_brightness")"
cur="$(cat "$f")"
save=0 restore=0 machine=0
args=()
for a in "$@"; do
    case "$a" in
        -s|--save) save=1 ;;
        -r|--restore) restore=1 ;;
        -m|--machine-readable) machine=1 ;;
        *) args+=("$a") ;;
    esac
done
saved="$FAKE_BACKLIGHT/../saved"
[[ $save == 1 ]] && printf '%s\n' "$cur" > "$saved"
if [[ $restore == 1 ]]; then
    [[ -f "$saved" ]] && printf '%s\n' "$(cat "$saved")" > "$f"
    exit 0
fi
if [[ "${args[0]:-}" == set ]]; then
    v="${args[1]:-}"
    # What the Shell's record said when this write arrived: the record must be
    # on disk before the panel is lowered.
    rec="$(sed -n 's/.*"raw":\([0-9-]*\).*/\1/p' "${XDG_RUNTIME_DIR:-/nonexistent}/rime-shell/idle-dim.json" 2>/dev/null)"
    printf 'set %s record=%s\n' "$v" "${rec:-none}" >> "$FAKE_BACKLIGHT/../sets.log"
    # bctl-fail: refuse, as brightnessctl does without access to the device.
    [[ -e "$FAKE_BACKLIGHT/../bctl-fail" ]] && { echo "fake brightnessctl: refused" >&2; exit 1; }
    # bctl-hang: never finish (until the file goes), and never write.
    while [[ -e "$FAKE_BACKLIGHT/../bctl-hang" ]]; do sleep 0.1; done
    case "$v" in *%) v=$(( max * ${v%\%} / 100 )) ;; esac
    printf '%s\n' "$v" > "$f"
    exit 0
fi
[[ $machine == 1 ]] && printf '%s,backlight,%s,%s%%,%s\n' "$dev" "$cur" "$(( cur * 100 / max ))" "$max"
exit 0
FAKE
cat > "$W/bin/_log" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s\n' "${0##*/}" "$*" >> "$CALLS_LOG"
# $WLOPM_FAIL_ON: this many `wlopm --on` calls fail first (a display that
# would not come back on).
if [[ "${0##*/}" == wlopm && "${1:-}" == --on && -n "${WLOPM_FAIL_ON:-}" ]]; then
    n="$(cat "$WLOPM_FAIL_ON" 2>/dev/null || echo 0)"
    if [[ "$n" -gt 0 ]]; then echo $((n - 1)) > "$WLOPM_FAIL_ON"; exit 1; fi
fi
exit 0
FAKE
cat > "$W/bin/_stub" <<'FAKE'
#!/usr/bin/env bash
case "$*" in *json*|*-j*) echo "{}" ;; esac
exit 0
FAKE
# sh, slowed down only for the Shell's record writes when $SLOW_RECORD is set:
# a dim that does not wait for its record then reaches brightnessctl first.
cat > "$W/bin/sh" <<'FAKE'
#!/bin/bash
[[ -n "${SLOW_RECORD:-}" && "$*" == *idle-dim.json* ]] && sleep 0.4
exec /bin/sh "$@"
FAKE
chmod +x "$W/bin/brightnessctl" "$W/bin/_log" "$W/bin/_stub" "$W/bin/sh"
for n in wlopm loginctl systemctl; do ln -sf "$W/bin/_log" "$W/bin/$n"; done
for n in rime hyprctl wlr-randr niri matugen xdg-open playerctl wpctl ddcutil \
         pkcheck notify-send swww grim; do
    ln -sf "$W/bin/_stub" "$W/bin/$n"
done
export PATH="$W/bin:$PATH"
[[ "$(command -v brightnessctl)" == "$W/bin/brightnessctl" ]] || {
    echo "FAIL: brightnessctl does not resolve to the stub; refusing to run"; exit 1; }
[[ "$(command -v wlopm)" == "$W/bin/wlopm" ]] || { echo "FAIL: wlopm is not the stub"; exit 1; }

real_home="$(getent passwd "$(id -u)" | cut -d: -f6)"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1
export XDG_SESSION_TYPE=wayland QT_QPA_PLATFORM=wayland
# DpmsControl.sh's answer on labwc is wlopm (the stub above).
export RIME_COMPOSITOR=labwc XDG_CURRENT_DESKTOP=labwc

# ── the hypridle config, from the shipped listeners ─────────────────────────
# gen_conf <tree> <out> <host.qml> <log>
gen_conf() {
    python3 - "$1/src/config/hypridle.conf" "$2" "$3" "$1" "$4" <<'PY'
import re, sys
src, out, host, tree, log = sys.argv[1:6]
text = open(src).read()
want = {"300": ("dim", "3"), "360": ("off", "5")}
blocks = []
for body in re.findall(r'^listener\s*\{\n(.*?)^\}', text, re.M | re.S):
    m = re.search(r'^\s*timeout\s*=\s*(\d+)\s*$', body, re.M)
    if not m or m.group(1) not in want:
        continue
    tag, secs = want[m.group(1)]
    lines = []
    for line in body.splitlines():
        if not line.strip() or line.strip().startswith("#"):
            continue
        k = re.match(r'\s*([\w-]+)\s*=\s*(.*)$', line)
        if not k:
            sys.exit("unreadable line in the %s listener: %r" % (tag, line))
        key, val = k.groups()
        if key == "timeout":
            val = secs
        elif key in ("on-timeout", "on-resume"):
            val = val.replace("qs -c /usr/share/rime-shell", "qs -p " + host)
            val = val.replace("/usr/share/rime-shell", tree)
            val = "echo %s-%s >> %s; %s" % (key, tag, log, val)
        else:
            sys.exit("unexpected key %r in the %s listener" % (key, tag))
        lines.append("    %s = %s" % (key, val))
    blocks.append("listener {\n" + "\n".join(lines) + "\n}\n")
if len(blocks) != 2:
    sys.exit("expected the 300 s and 360 s listeners, found %d" % len(blocks))
conf = ("general {\n    inhibit_sleep = 0\n    ignore_systemd_inhibit = true\n"
        "    ignore_dbus_inhibit = false\n}\n\n" + "\n".join(blocks))
for bad in ("loginctl", "systemctl", "lock_cmd", "sleep_cmd"):
    if bad in conf:
        sys.exit("the generated config names %s" % bad)
open(out, "w").write(conf)
PY
}

# ── one world: compositor, Shell host, optional hypridle ────────────────────
# world_begin <tree> <level|none>
world_begin() {
    local tree="$1" level="$2"
    S="$(mktemp -d "$W/case.XXXX")"
    export XDG_RUNTIME_DIR="$S/run" HOME="$S/home"
    export XDG_STATE_HOME="$S/state" XDG_CONFIG_HOME="$S/config" XDG_CACHE_HOME="$S/cache"
    mkdir -p "$XDG_RUNTIME_DIR" "$HOME/.config/rime-shell/src/user_data" "$HOME/.local/share" \
             "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
    chmod 0700 "$XDG_RUNTIME_DIR"
    ln -sfn "$real_home/.local/share/fonts" "$HOME/.local/share/fonts" 2>/dev/null
    export FAKE_BACKLIGHT="$S/backlight" RIME_BACKLIGHT_DIR="$S/backlight"
    export CALLS_LOG="$S/calls.log" HYP_LOG="$S/hypridle-cmds.log"
    : > "$CALLS_LOG"; : > "$HYP_LOG"
    mkdir -p "$FAKE_BACKLIGHT"
    if [[ "$level" != none ]]; then
        mkdir -p "$FAKE_BACKLIGHT/panel"
        echo 1000 > "$FAKE_BACKLIGHT/panel/max_brightness"
        echo "$level" > "$FAKE_BACKLIGHT/panel/brightness"
    fi
    HOST="$tree/.idle-dim-test.qml"
    TREE="$tree"
    QS_N=0
    export WLOPM_FAIL_ON="$S/wlopm-fail-on"
    if [[ -n "${SEED_RECORD:-}" ]]; then
        mkdir -p "$XDG_RUNTIME_DIR/rime-shell"
        printf '%s\n' "$SEED_RECORD" > "$XDG_RUNTIME_DIR/rime-shell/idle-dim.json"
    fi

    mkdir -p "$S/labwc/labwc"
    cp "$here/labwc-test-rc.xml" "$S/labwc/labwc/rc.xml" 2>/dev/null || true
    XDG_CONFIG_HOME="$S/labwc" labwc > "$S/comp.log" 2>&1 &
    comp_pid=$!
    local sock=""
    for _ in $(seq 1 60); do
        for f in "$XDG_RUNTIME_DIR"/wayland-*; do
            [[ -S "$f" ]] || continue
            case "${f##*/wayland-}" in '' | *[!0-9]*) continue ;; esac
            sock="${f##*/}"; break
        done
        [[ -n "$sock" ]] && break
        sleep 0.25
    done
    if [[ -z "$sock" ]]; then
        echo "SKIP: labwc did not come up headless"; tail -5 "$S/comp.log"
        exit 0
    fi
    export WAYLAND_DISPLAY="$sock"
    [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]] || { echo "FAIL: the socket is not in the private runtime dir"; exit 1; }
    shell_start || return 1
    # The first wtype makes the virtual keyboard; give it a harmless key.
    wtype -k Shift_L 2>/dev/null
    return 0
}

shell_start() {
    QS_N=$((QS_N + 1))
    QS_LOG="$S/qs.$QS_N.log"
    ( cd "$TREE" && exec quickshell -p "$HOST" ) > "$QS_LOG" 2>&1 &
    qs_pid=$!
    for _ in $(seq 1 120); do
        grep -q "idle-dim-test: ready" "$QS_LOG" && return 0
        kill -0 "$qs_pid" 2>/dev/null || break
        sleep 0.25
    done
    bad "the Shell host came up (see below)"
    sed -e 's/\x1b\[[0-9;]*m//g' "$QS_LOG" | tail -15 | sed 's/^/        /'
    return 1
}

hypridle_start() {
    gen_conf "$TREE" "$S/hypridle.conf" "$HOST" "$HYP_LOG" || { bad "the hypridle config was generated from the shipped file"; return 1; }
    hypridle -c "$S/hypridle.conf" > "$S/hypridle.out" 2>&1 &
    hyp_pid=$!
    sleep 0.5
    kill -0 "$hyp_pid" 2>/dev/null || { bad "hypridle started"; tail -5 "$S/hypridle.out"; return 1; }
    wtype -k Shift_L 2>/dev/null   # every case starts its idle clock here
    return 0
}

# ── probes ───────────────────────────────────────────────────────────────────
level() { cat "$FAKE_BACKLIGHT/panel/brightness" 2>/dev/null || echo none; }
state() { qs -p "$HOST" ipc call idle state 2>/dev/null | tr -d '[:space:]'; }
ipc()   { qs -p "$HOST" ipc call idle "$1" >/dev/null 2>&1; }
# wait_for <seconds> <command...>: poll every 50 ms; prints the seconds taken.
wait_for() {
    local secs="$1"; shift
    local t0 now
    t0=$(date +%s%N)
    while :; do
        if "$@"; then
            now=$(date +%s%N); printf '%d.%02d' $(((now - t0) / 1000000000)) $((((now - t0) / 10000000) % 100))
            return 0
        fi
        now=$(date +%s%N)
        (( (now - t0) / 1000000 >= secs * 1000 )) && return 1
        sleep 0.05
    done
}
within() { wait_for "$@" >/dev/null; }
level_is() { [[ "$(level)" == "$1" ]]; }
state_is() { [[ "$(state)" == "$1" ]]; }
hyp_count() { grep -c -x -- "$1" "$HYP_LOG" 2>/dev/null; }
hyp_has()   { grep -q -x -- "$1" "$HYP_LOG"; }
calls_has() { grep -qF -- "$1" "$CALLS_LOG"; }
osd_count() { cat "$S"/qs.*.log 2>/dev/null | grep -c "idle-dim-test: osd brightness"; }
key()   { wtype -k a 2>/dev/null; }
# An org.freedesktop.ScreenSaver inhibit, taken and released: gdbus exits,
# its connection closes, and hypridle drops the inhibit.
pulse() {
    gdbus call --session --dest org.freedesktop.ScreenSaver --object-path /org/freedesktop/ScreenSaver \
        --method org.freedesktop.ScreenSaver.Inhibit idle-dim-test pulse >/dev/null 2>&1
}
record() { cat "$XDG_RUNTIME_DIR/rime-shell/idle-dim.json" 2>/dev/null; }
# record_has <text>...: the record holds every one of them.
record_has() { local r; r="$(record)"; for x in "$@"; do [[ "$r" == *"$x"* ]] || return 1; done; }
no_record() { [[ ! -e "$XDG_RUNTIME_DIR/rime-shell/idle-dim.json" ]]; }
shell_raw() { qs -p "$HOST" ipc call idle-dim-test raw 2>/dev/null | tr -d '[:space:]'; }
sets_has() { grep -qx -- "$1" "$S/sets.log" 2>/dev/null; }
qs_warned() { grep -qF -- "$1" "$S"/qs.*.log 2>/dev/null; }
on_count() { grep -c -x "wlopm --on \*" "$CALLS_LOG" 2>/dev/null; }
saved_raw() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["raw"])' "$XDG_RUNTIME_DIR/rime-shell/idle-dim.json" 2>/dev/null; }

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }

# The panel is at 100 (10% of 1000) and the Shell says dimmed; then, with no
# input, nothing wakes it early.
dimmed_and_stays() {
    local t
    if t=$(wait_for 7 level_is 100); then ok "dimmed to 100 (10%) ${t}s after the wait began"
    else bad "dimmed to 100 (level $(level))"; return 1; fi
    check "the Shell says dimmed" state_is dimmed
    # Past the watcher's 1.5 s check. The display-off stage (5 s) may have
    # begun by now, so "off" counts as not woken too.
    sleep 1.8
    local l st
    l="$(level)"; st="$(state)"
    if [[ "$l" == 100 && ( "$st" == dimmed || "$st" == off ) ]]; then
        ok "still 100 and not woken 1.8 s later, with no input (state $st)"
    else
        bad "still 100 and not woken 1.8 s later, with no input (level $l, state $st)"
    fi
}

# ── the cases ────────────────────────────────────────────────────────────────
case_a() {
    SLOW_RECORD=1 world_begin "$1" 700 && hypridle_start || return
    dimmed_and_stays || return
    check "the saved level on disk is 700" eval '[[ "$(saved_raw)" == 700 ]]'
    check "the record said 700 when the dim write reached brightnessctl" sets_has "set 100 record=700"
    key
    local t
    if t=$(wait_for 3 level_is 700); then ok "input → 700 again (${t}s)"; else bad "input → 700 again (level $(level))"; fi
    check "the Shell says awake" state_is awake
    check "the saved-level file is gone" within 2 no_record
}

case_b() {
    world_begin "$1" 700 && hypridle_start || return
    dimmed_and_stays || return
    check "an inhibit was taken and released (gdbus returned a cookie)" pulse
    sleep 0.3
    local resumes_before; resumes_before=$(hyp_count on-resume-dim)
    key
    local t
    if t=$(wait_for 3 level_is 700); then ok "inhibit taken + released, then input → 700 again (${t}s)"
    else bad "inhibit taken + released, then input → 700 again (level $(level), state $(state))"; fi
    check "the Shell says awake" state_is awake
    sleep 0.3   # time for a late on-resume to show in the log
    # Without this the case would not exercise the defect at all.
    if [[ "$(hyp_count on-resume-dim)" == "$resumes_before" ]]; then
        ok "hypridle's own on-resume did not run (the restore was the Shell's)"
    else
        bad "hypridle's own on-resume did not run: it did, so this case no longer shows the defect"
    fi
}

case_c() {
    world_begin "$1" 700 && hypridle_start || return
    dimmed_and_stays || return
    pulse || bad "the inhibit pulse"
    local t
    if t=$(wait_for 6 eval '[[ "$(hyp_count on-timeout-dim)" -ge 2 ]]'); then
        ok "hypridle ran the dim a second time (${t}s after the pulse)"
    else bad "hypridle ran the dim a second time"; fi
    sleep 0.5
    check "after the second dim: still 100, not woken" eval '[[ "$(level)" == 100 && "$(state)" != awake ]]'
    check "the saved level on disk is still 700, not 100" eval '[[ "$(saved_raw)" == 700 ]]'
    key
    if t=$(wait_for 3 level_is 700); then ok "input → the ORIGINAL 700 (${t}s)"; else bad "input → the original 700 (level $(level))"; fi
}

case_d() {
    world_begin "$1" 700 && hypridle_start || return
    local t
    if t=$(wait_for 9 state_is off); then ok "the display-off stage told the Shell (${t}s)"; else bad "the display-off stage told the Shell (state $(state))"; return; fi
    check "DpmsControl.sh off ran (wlopm --off)" eval 'wait_for 3 calls_has "wlopm --off *" >/dev/null'
    check "the panel is dimmed under it" level_is 100
    pulse || bad "the inhibit pulse"
    sleep 0.3
    key
    if t=$(wait_for 3 calls_has "wlopm --on *"); then ok "input → DpmsControl.sh on (wlopm --on) (${t}s)"; else bad "input → DpmsControl.sh on (wlopm --on)"; fi
    if t=$(wait_for 3 level_is 700); then ok "input → 700 again (${t}s)"; else bad "input → 700 again (level $(level))"; fi
    check "the Shell says awake" state_is awake
    sleep 0.3   # time for a late on-resume to show in the log
    check "hypridle's own on-resume ran for neither listener" \
        eval '! hyp_has on-resume-dim && ! hyp_has on-resume-off'
}

case_e() {
    world_begin "$1" 700 && hypridle_start || return
    local t
    if t=$(wait_for 9 state_is off); then ok "dimmed, then the display-off stage (${t}s)"; else bad "the display-off stage (state $(state))"; return; fi
    check "the panel is at 100" level_is 100
    check "the record holds 700 and the display off" within 2 record_has '"raw":700' '"off":true'
    # Nothing else may wake it: hypridle goes first, then the Shell (SIGTERM).
    stop_pid "$hyp_pid"; hyp_pid=""
    stop_pid "$qs_pid"; qs_pid=""
    check "with the Shell gone the panel is still at 100" level_is 100
    : > "$CALLS_LOG"
    shell_start || return
    if t=$(wait_for 5 level_is 700); then ok "the restarted Shell put 700 back at start, with no input (${t}s)"
    else bad "the restarted Shell put 700 back at start (level $(level))"; fi
    check "the restarted Shell still has the display recorded off" state_is off
    sleep 1.6   # the watcher's first idle, with no input
    key
    if t=$(wait_for 3 calls_has "wlopm --on *"); then ok "input → DpmsControl.sh on from the restarted Shell (${t}s)"; else bad "input → DpmsControl.sh on from the restarted Shell"; fi
    check "the restarted Shell says awake" eval 'wait_for 2 state_is awake >/dev/null'
    check "the record is gone" eval 'wait_for 2 no_record >/dev/null'
}

case_f() {
    world_begin "$1" 700 || return
    sleep 1.2   # the keyboard's first key well behind us
    ipc dim
    local t
    if t=$(wait_for 3 level_is 100); then ok "idle dim (direct IPC) → 100 (${t}s)"; else bad "idle dim (direct IPC) → 100"; return; fi
    # About 0.8 s after the dim was armed: before the watcher's first idle (1 s)
    # and after the first half second, which the watcher cannot tell from
    # stillness (IdleDimService's header).
    sleep 0.7
    key
    if t=$(wait_for 3 level_is 700); then ok "one key in the first second → 700 again (${t}s)"; else bad "one key in the first second → 700 again (level $(level), state $(state))"; fi
    check "the Shell says awake" state_is awake
    sleep 1.2
    ipc dim
    if t=$(wait_for 3 level_is 100); then ok "dim again → 100 (${t}s)"; else bad "dim again → 100"; return; fi
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do key; sleep 0.15; done &
    local typer=$!
    if t=$(wait_for 4 level_is 700); then ok "steady typing from the dim on → 700 again (${t}s)"; else bad "steady typing from the dim on → 700 again (level $(level))"; fi
    wait "$typer" 2>/dev/null
    # The worst case: one key in the first half second after arming, then
    # nothing. The panel may stay dim (the watcher stays armed); the next
    # input must wake it.
    sleep 1.2
    ipc dim
    if t=$(wait_for 3 level_is 100); then ok "dim a third time → 100 (${t}s)"; else bad "dim a third time → 100"; return; fi
    key
    sleep 2.5
    if [[ "$(level)" == 700 ]]; then
        echo "  note: one key ~0.1 s after the dim woke it at once"
    else
        echo "  note: one key ~0.1 s after the dim left it dim with the watcher armed (the known worst case)"
        check "the Shell still says dimmed, so the watcher is armed" state_is dimmed
    fi
    key
    if t=$(wait_for 3 level_is 700); then ok "the next input → 700 again (${t}s)"; else bad "the next input → 700 again (level $(level), state $(state))"; fi
}

case_g() {
    world_begin "$1" 50 && hypridle_start || return
    local t
    if t=$(wait_for 7 state_is dimmed); then ok "hypridle's dim reached the Shell (${t}s)"; else bad "hypridle's dim reached the Shell"; return; fi
    sleep 0.5
    check "a panel at 50 (below the dim level 100) was not raised" level_is 50
    check "nothing to restore, so no saved-level file" eval '[[ ! -e "$XDG_RUNTIME_DIR/rime-shell/idle-dim.json" ]]'
    pulse || bad "the inhibit pulse"
    sleep 0.3
    key
    if t=$(wait_for 3 state_is awake); then ok "the watcher was armed: input → awake (${t}s)"; else bad "the watcher was armed: input → awake (state $(state))"; fi
    check "the panel is still at 50" level_is 50
    check "the Shell wrote no level at all" eval '! grep -q "brightnessctl set" "$S/brightnessctl.log"'
}

case_h() {
    world_begin "$1" none && hypridle_start || return
    local t
    if t=$(wait_for 9 state_is off); then ok "no backlight: dim then display-off reached the Shell (${t}s)"; else bad "no backlight: display-off reached the Shell (state $(state))"; return; fi
    pulse || bad "the inhibit pulse"
    sleep 0.3
    key
    if t=$(wait_for 3 calls_has "wlopm --on *"); then ok "input → DpmsControl.sh on (${t}s)"; else bad "input → DpmsControl.sh on"; fi
    check "the Shell says awake" state_is awake
    check "nothing tried to set a level" eval '! grep -q " set" "$S/brightnessctl.log"'
}

case_i() {   # no backlight, display off, the Shell restarted
    world_begin "$1" none && hypridle_start || return
    local t
    if t=$(wait_for 9 state_is off); then ok "no backlight: display-off reached the Shell (${t}s)"; else bad "no backlight: display-off reached the Shell"; return; fi
    check "the record holds the display off" within 2 record_has '"off":true'
    stop_pid "$hyp_pid"; hyp_pid=""
    stop_pid "$qs_pid"; qs_pid=""
    : > "$CALLS_LOG"
    shell_start || return
    check "the restarted Shell has the display recorded off" state_is off
    sleep 1.6
    key
    if t=$(wait_for 3 calls_has "wlopm --on *"); then ok "input → DpmsControl.sh on (${t}s)"; else bad "input → DpmsControl.sh on"; fi
    check "the restarted Shell says awake" eval 'wait_for 2 state_is awake >/dev/null'
}

case_j() {   # DpmsControl.sh on fails once
    world_begin "$1" 700 && hypridle_start || return
    echo 1 > "$WLOPM_FAIL_ON"
    local t
    if t=$(wait_for 9 state_is off); then ok "the display-off stage (${t}s)"; else bad "the display-off stage"; return; fi
    pulse || bad "the inhibit pulse"
    sleep 0.3
    key
    if t=$(wait_for 3 eval '[[ "$(on_count)" -ge 1 ]]'); then ok "input → DpmsControl.sh on, which fails (${t}s)"; else bad "input → DpmsControl.sh on"; return; fi
    sleep 0.3
    check "after the failure the Shell still says off" state_is off
    check "the failure was logged once" eval '[[ "$(cat "$S"/qs.*.log | grep -c "DpmsControl.sh on failed")" == 1 ]]'
    check "the record still holds the display off" record_has '"off":true'
    sleep 1.6   # the re-armed watcher's first idle
    key
    if t=$(wait_for 3 eval '[[ "$(on_count)" -ge 2 ]]'); then ok "the next input tries DpmsControl.sh on again (${t}s)"; else bad "the next input tries DpmsControl.sh on again"; fi
    check "now the Shell says awake" eval 'wait_for 2 state_is awake >/dev/null'
    check "and the panel is at 700" level_is 700
}

case_k() {   # the Shell stops while the restore write is still in flight
    world_begin "$1" 700 && hypridle_start || return
    local t
    if t=$(wait_for 7 level_is 100); then ok "dimmed to 100 (${t}s)"; else bad "dimmed to 100"; return; fi
    stop_pid "$hyp_pid"; hyp_pid=""
    : > "$S/bctl-hang"
    sleep 1.6
    key
    if t=$(wait_for 3 sets_has "set 700 record=700"); then ok "input → the restore write started, and hangs (${t}s)"; else bad "input → the restore write started"; return; fi
    sleep 0.5
    check "while it is in flight the record still holds 700" eval '[[ "$(saved_raw)" == 700 ]]'
    stop_pid "$qs_pid"; qs_pid=""
    rm -f "$S/bctl-hang"
    check "with the Shell gone the panel is still at 100 and the record holds 700" \
        eval '[[ "$(level)" == 100 && "$(saved_raw)" == 700 ]]'
    shell_start || return
    if t=$(wait_for 5 level_is 700); then ok "the restarted Shell put 700 back (${t}s)"; else bad "the restarted Shell put 700 back (level $(level))"; fi
    check "then the record is gone" eval 'wait_for 2 no_record >/dev/null'
}

case_l() {   # brightnessctl refuses every write
    world_begin "$1" 700 && hypridle_start || return
    : > "$S/bctl-fail"
    local t
    if t=$(wait_for 7 state_is dimmed); then ok "hypridle's dim reached the Shell (${t}s)"; else bad "hypridle's dim reached the Shell"; return; fi
    check "the refused write was logged" eval 'wait_for 2 qs_warned "brightnessctl set 100 failed" >/dev/null'
    check "the Shell's level is the panel's real 700 again, not its own 100" eval 'wait_for 2 eval "[[ \"\$(shell_raw)\" == 700 ]]" >/dev/null'
    check "the panel is at 700" level_is 700
    check "no dim is claimed: the record is gone" eval 'wait_for 2 no_record >/dev/null'
    key
    check "input → awake" eval 'wait_for 3 state_is awake >/dev/null'
    check "the panel is still at 700" level_is 700
}

case_m() {   # a record whose panel discovery does not find
    SEED_RECORD='{"device":"panel","raw":700,"off":false}' world_begin "$1" none || return
    sleep 1.5
    check "a Shell that finds no panel keeps the record" eval '[[ "$(saved_raw)" == 700 ]]'
    stop_pid "$qs_pid"; qs_pid=""
    mkdir -p "$FAKE_BACKLIGHT/panel"
    echo 1000 > "$FAKE_BACKLIGHT/panel/max_brightness"
    echo 100 > "$FAKE_BACKLIGHT/panel/brightness"
    shell_start || return
    local t
    if t=$(wait_for 5 level_is 700); then ok "once the panel is there, the next Shell puts 700 back (${t}s)"; else bad "once the panel is there, the next Shell puts 700 back (level $(level))"; fi
    check "then the record is gone" eval 'wait_for 2 no_record >/dev/null'
}

case_n() {   # a record for another panel
    SEED_RECORD='{"device":"other","raw":700,"off":false}' world_begin "$1" 300 || return
    check "a record for a different panel is dropped" eval 'wait_for 3 no_record >/dev/null'
    check "and this panel is left at 300" level_is 300
}

# run_case <tree> <letter>: one case in its own world, then the OSD check.
run_case() {
    local tree="$1" c="$2"
    S=""
    echo "── case $c"
    "case_$c" "$tree"
    if [[ -n "${S:-}" && -d "$S" ]]; then
        check "no brightness OSD was raised by the Shell's own writes" eval '[[ "$(osd_count)" == 0 ]]'
        if grep -q "Failed to load configuration" "$S"/qs.*.log 2>/dev/null; then
            bad "the Shell host loaded"; sed -e 's/\x1b\[[0-9;]*m//g' "$S"/qs.*.log | tail -15
        fi
    fi
    stop_world
}

stage() { cp "$here/idle-dim-test.qml" "$1/.idle-dim-test.qml"; }

# ── the shipped tree ─────────────────────────────────────────────────────────
stage "$root"
echo "== the shipped tree"
for c in ${IDLE_DIM_TEST_CASES:-a b c d e f g h i j k l m n}; do run_case "$root" "$c"; done
rm -f "$root/.idle-dim-test.qml"
real_pass=$pass real_fail=$fail

real_after="$(real_backlight)"
if [[ "$real_before" != "$real_after" ]]; then
    echo "  FAIL  the real backlight changed during the run (this run writes only a fake tree;"
    echo "        the desktop's own idle dim can also cause this):"
    diff <(echo "$real_before") <(echo "$real_after") | sed 's/^/        /'
    real_fail=$((real_fail + 1))
else
    echo "  PASS  the real backlight is unchanged ($(echo "$real_before" | grep -c . ) device(s) compared)"
fi

# A floor on the count, so a run where cases stop early cannot pass by default.
min_pass=90
[[ -n "${IDLE_DIM_TEST_CASES:-}" ]] && min_pass=1
if [[ "$real_fail" -ne 0 || "$real_pass" -lt "$min_pass" ]]; then
    echo
    echo "RESULT: idle-dim: passed=$real_pass failed=$real_fail — the shipped tree fails"
    exit 1
fi

[[ "${IDLE_DIM_TEST_NO_MUTANTS:-0}" == 1 ]] && {
    echo; echo "RESULT: idle-dim: passed=$real_pass failed=0 (mutants skipped)"; exit 0; }

# ── mutants: each must make its cases fail ───────────────────────────────────
echo
echo "== mutants (each must fail)"
killed=0; survived=0; unapplied=0
mutant() {   # mutant <label> <file> <old> <new> <case>...
    local label="$1" file="$2" old="$3" new="$4"; shift 4
    local M; M="$(mktemp -d "$W/mut.XXXX")"
    cp -r "$root/src" "$M/src"
    if ! python3 - "$M/$file" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(3)
open(p, "w").write(s.replace(old, new, 1))
PY
    then echo "  FAIL  mutant '$label': the mutation did not apply"; unapplied=$((unapplied + 1)); return; fi
    stage "$M"
    pass=0; fail=0
    local c
    for c in "$@"; do run_case "$M" "$c"; done > "$M/out.txt" 2>&1
    if [[ "$fail" -ne 0 ]]; then
        echo "  PASS  mutant '$label': killed ($fail failed)"
        grep -E "^ *FAIL" "$M/out.txt" | head -5 | sed 's/^/          /'
        killed=$((killed + 1))
    else
        echo "  FAIL  mutant '$label': SURVIVED ($pass passed)"
        survived=$((survived + 1))
    fi
}

svc=src/services/IdleDimService.qml
mutant "the old conf: brightnessctl -s set 10% / brightnessctl -r" \
    src/config/hypridle.conf \
    "    on-timeout = qs -c /usr/share/rime-shell ipc call idle dim
    on-resume = qs -c /usr/share/rime-shell ipc call idle wake" \
    "    on-timeout = brightnessctl -s set 10%
    on-resume = brightnessctl -r" b
mutant "a second dim() saves the dimmed level over the first" "$svc" \
    "        if (root.dimmed)
            return       // a second on-timeout: keep the level saved the first time
        root.dimmed = true" \
    "        root._savedRaw = -1
        root.dimmed = true" c
mutant "the wake watcher is never armed" "$svc" \
    "        if (root._armed)
            return
        root._sawIdle = false" \
    "        return
        root._sawIdle = false" b
# The start-up restore runs from two places (completion and BrightnessService's
# discovery), so the mutant takes away what both need: the record's level.
mutant "no restore at start: the record's level is not read" "$svc" \
    "                    root._savedRaw = v.raw" \
    "                    root._savedRaw = -1" e
mutant "input before the watcher's first idle is not seen" "$svc" \
    "            if (root._armed && !root._sawIdle)
                root.wake()" \
    "            if (false)
                root.wake()" f
mutant "wake() leaves the display off" "$svc" \
    "        if (root.screenIsOff)
            root._turnOn()" \
    "        if (false)
            root._turnOn()" d
mutant "the display-off listener does not tell the Shell" \
    src/config/hypridle.conf \
    "on-timeout = qs -c /usr/share/rime-shell ipc call idle screenOff; " "on-timeout = " d
mutant "the display-off state is not in the record" "$svc" \
    "            \"off\": root.screenIsOff" "            \"off\": false" e i
mutant "wake() forgets the display is off before it is back on" "$svc" \
    "        if (root.screenIsOff)
            root._turnOn()" \
    "        if (root.screenIsOff) {
            root.screenIsOff = false
            root._turnOn()
        }" j
mutant "the record is removed before the restore is written" "$svc" \
    "        root._restoring = root._savedRaw
        BrightnessService.setRaw(root._savedRaw)" \
    "        BrightnessService.setRaw(root._savedRaw)
        root._forget()" k
mutant "a record is dropped when no panel is found yet" "$svc" \
    "            return       // no panel found (yet): keep the record" \
    "        { root._forget(); return }" m
mutant "the panel is lowered before its record is on disk" "$svc" \
    "        if (root._dimSeq < 0)
            root._writeDim()             // no runtime dir: nothing to wait for" \
    "        root._writeDim()" a
mutant "a failed brightness write is not noticed" src/services/system/BrightnessService.qml \
    "            if (exitCode !== 0) {" "            if (false) {" l

echo
echo "shipped tree: passed=$real_pass failed=0; mutants: killed=$killed survived=$survived not-applied=$unapplied"
if [[ "$survived" -ne 0 || "$unapplied" -ne 0 ]]; then
    echo "RESULT: idle-dim: a mutant survived or did not apply"
    exit 1
fi
echo "RESULT: idle-dim: passed=$real_pass failed=0, $killed mutants killed — the Shell restores the panel"
echo "        (and the display) after an idle dim even when hypridle loses its own on-resume"
