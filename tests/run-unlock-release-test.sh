#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-unlock-release-test.sh — a correct password gives the desktop back at
#  once; a wrong one gives nothing back.
#
#  Until 2026-12 the lock screen played its exit on the lock surface and held
#  every key and click for Motion.hero (640 ms) after a correct password.
#  Lockscreen.release() now lets the lock go as soon as PAM says yes, or when
#  the Enter that submitted the password comes back up if it is still held
#  (at most 300 ms), and UnlockCurtain plays the exit over the live desktop
#  without taking input. This drives that for real:
#
#    * the shipped Lockscreen, LockState and UnlockCurtain, in a COPY of the
#      tree whose PamContext reads a private PAM directory (pam_permit for a
#      correct password, pam_deny for a wrong one): nobody's account and no
#      real lock screen is ever involved;
#    * a headless labwc in a private runtime dir, an out-of-process probe
#      window with a focused text field (what an app sees), and a virtual
#      keyboard (wtype) that types "hunter", Enter, then, once the app has
#      the keyboard again, "zzz".
#
#  Scenarios: tap (Enter pressed and released at once), hold (Enter held
#  200 ms), stuck (held 1.2 s: the 300 ms cap), deny (a wrong password), retry
#  (a wrong password, keys typed while it is being checked, then the right one,
#  against a pam_exec stack that takes 0.5 s and logs what it was handed),
#  kpenter (Return held about 150 ms, keypad Enter pressed and released 60 ms into
#  it: only the submitting key's key-up may end the wait, or Return's key-up
#  reaches the app) and kpdeny (the same with a wrong password: no key-up of
#  any Enter releases a lock whose password was not accepted).
#  Proved from the probe's side: no character of the password and no Enter
#  press ever reaches the app; the keys typed after the Enter's key-up do,
#  while the exit is still playing. From the Shell's side, with times:
#  PAM success → release, key-up → release, release → compositor unlocked.
#  Then the release is broken a piece at a time on another copy, and each
#  break must fail.
#
#  UNLOCK_TEST_COMPOSITOR=hyprland runs every scenario in a Hyprland nested in
#  the headless labwc instead (the recipe of run-hypr-motion-sync-test.sh: a
#  private runtime dir, LIBSEAT_BACKEND=seatd with no seatd, a headless output
#  made with the nested instance's own hyprctl signature).
#
#  Skips cleanly (status 0) without quickshell, labwc or wtype (or Hyprland,
#  when asked for).
#  Run from the repository root: ./tests/run-unlock-release-test.sh
#  UNLOCK_TEST_TREE=<dir> runs the scenarios against another tree (a before
#  measurement) and skips the mutants; UNLOCK_TEST_NO_MUTANTS=1 skips them.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
tree_src="${UNLOCK_TEST_TREE:-$root}"

for f in src/windows/Lockscreen.qml src/windows/UnlockCurtain.qml src/state/LockState.qml; do
    [[ -f "$tree_src/$f" ]] || { echo "FAIL: $tree_src has no $f"; exit 1; }
done
command -v quickshell >/dev/null 2>&1 || { echo "SKIP: quickshell not installed"; exit 0; }
command -v labwc >/dev/null 2>&1 || { echo "SKIP: no labwc to host the test"; exit 0; }
command -v wtype >/dev/null 2>&1 || { echo "SKIP: no wtype to type with"; exit 0; }

W="$(mktemp -d /tmp/urt.XXXXXX)"
pids=()
comp_pid=""
stop_pid() {
    local p="$1"
    [[ -n "$p" ]] || return 0
    kill "$p" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    kill -9 "$p" 2>/dev/null
    wait "$p" 2>/dev/null
    return 0
}
cleanup() {
    local p
    for p in "${pids[@]}"; do stop_pid "$p"; done
    pids=()
    stop_pid "$comp_pid"; comp_pid=""
    rm -rf "$W"
    return 0
}
trap cleanup EXIT INT TERM

# ── the fakes (as tests/run-reload-lock-test.sh) ─────────────────────────────
mkdir -p "$W/bin"
cat > "$W/bin/loginctl" <<'FAKE'
#!/usr/bin/env bash
echo "3"
FAKE
cat > "$W/bin/busctl" <<'FAKE'
#!/usr/bin/env bash
case "$*" in *GetSession*) printf 'o "/org/freedesktop/login1/session/_33"\n' ;; esac
exit 0
FAKE
cat > "$W/bin/_stub" <<'FAKE'
#!/usr/bin/env bash
case "$*" in *json*) echo "{}" ;; esac
exit 0
FAKE
chmod +x "$W/bin/loginctl" "$W/bin/busctl" "$W/bin/_stub"
for n in rime hyprctl wlr-randr niri matugen xdg-open playerctl wpctl \
         brightnessctl pkcheck notify-send swww hypridle grim; do
    ln -sf "$W/bin/_stub" "$W/bin/$n"
done
export PATH="$W/bin:$PATH"
real_home="$(getent passwd "$(id -u)" | cut -d: -f6)"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET SWAYSOCK
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1
export XDG_SESSION_TYPE=wayland QT_QPA_PLATFORM=wayland
cp "$here/unlock-release-probe.qml" "$W/probe.qml"

# stage <from> <to> <permit|deny|check> — a copy of the tree whose lock screen
# asks a private PAM directory. Nothing else in it differs from <from>.
# `check` accepts exactly the throwaway string "right", after 0.5 s, and logs
# every password it was handed (pam_exec expose_authtok) to pam.d/received.
stage() {
    local from="$1" to="$2" mode="$3"
    mkdir -p "$to/pam.d"
    cp -r "$from/src" "$to/src"
    cp "$here/unlock-release-test.qml" "$to/.unlock-release-test.qml"
    if [[ "$mode" == check ]]; then
        cat > "$to/pam.d/check-pw" <<CHECK
#!/bin/sh
pw="\$(head -c 512 | tr -d '\\000\\n')"
printf '%s\\n' "\$pw" >> "$to/pam.d/received"
sleep 0.5
[ "\$pw" = right ]
CHECK
        # PAM asks for the password only 0.4 s after the check starts, after
        # the keys typed during the check have arrived: a Shell that lets
        # them into the field submits them as part of the password. Measured
        # on a loaded machine without this: the Shell's response came late
        # on its own and PAM was handed "wrongabc".
        printf '#!/bin/sh\nsleep 0.4\n' > "$to/pam.d/slow-prompt"
        chmod +x "$to/pam.d/check-pw" "$to/pam.d/slow-prompt"
        printf 'auth required pam_exec.so quiet %s\nauth required pam_exec.so expose_authtok quiet %s\naccount required pam_permit.so\n' \
            "$to/pam.d/slow-prompt" "$to/pam.d/check-pw" > "$to/pam.d/system-auth"
    else
        printf 'auth required pam_%s.so\naccount required pam_permit.so\n' "$mode" > "$to/pam.d/system-auth"
    fi
    python3 - "$to/src/windows/Lockscreen.qml" "$to/pam.d" <<'PY' || return 1
import sys
p, d = sys.argv[1:3]
s = open(p).read()
old = 'config: "system-auth"\n'
if s.count(old) != 1: sys.exit("the PamContext's config line is not where it was")
open(p, "w").write(s.replace(old, old + '            configDirectory: "%s"\n' % d, 1))
PY
}

# scenario <tree> <name> <wtype args...> — prints its verdict lines.
scenario() {
    local tree="$1" sc="$2"; shift 2
    local S; S="$(mktemp -d "$W/sc.XXXX")"
    export XDG_RUNTIME_DIR="$S/run" HOME="$S/home"
    # Hyprland's IPC sockets live under the runtime dir, below a ~60-character
    # instance directory: a long path leaves it with no IPC ("path is too
    # long"), so the nested case gets a short one.
    if [[ "${UNLOCK_TEST_COMPOSITOR:-labwc}" == hyprland ]]; then
        XDG_RUNTIME_DIR="$(mktemp -d /tmp/ur.XXXX)"; ln -s "$XDG_RUNTIME_DIR" "$S/run"
    fi
    export XDG_STATE_HOME="$S/state" XDG_CONFIG_HOME="$S/config" XDG_CACHE_HOME="$S/cache"
    mkdir -p "$XDG_RUNTIME_DIR" "$HOME/.config/rime-shell/src/user_data" "$HOME/.local/share" \
             "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
    chmod 0700 "$XDG_RUNTIME_DIR"
    ln -sfn "$real_home/.local/share/fonts" "$HOME/.local/share/fonts" 2>/dev/null
    mkdir -p "$S/labwc/labwc"
    cp "$here/labwc-test-rc.xml" "$S/labwc/labwc/rc.xml" 2>/dev/null || true
    # A Hyprland nested in it needs the host's dmabuf, which the pixman
    # renderer does not offer.
    if [[ "${UNLOCK_TEST_COMPOSITOR:-labwc}" == hyprland ]]; then
        env -u WLR_RENDERER XDG_CONFIG_HOME="$S/labwc" labwc -d > "$S/comp.log" 2>&1 &
    else
        XDG_CONFIG_HOME="$S/labwc" labwc -d > "$S/comp.log" 2>&1 &
    fi
    comp_pid=$!
    local sock="" f p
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
        stop_pid "$comp_pid"; comp_pid=""; exit 0
    fi
    export WAYLAND_DISPLAY="$sock"
    export LABWC_PID="$comp_pid"
    local hy_pid=""
    if [[ "${UNLOCK_TEST_COMPOSITOR:-labwc}" == hyprland ]]; then
        mkdir -p "$HOME/.config/hypr"
        printf 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.0 })\n' \
            > "$HOME/.config/hypr/hyprland.lua"
        env -i HOME="$HOME" PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" WAYLAND_DISPLAY="$sock" \
            XDG_CURRENT_DESKTOP=Hyprland LIBSEAT_BACKEND=seatd \
            Hyprland --i-am-really-stupid > "$S/hypr.log" 2>&1 &
        hy_pid=$!; pids+=("$hy_pid")
        local hsock="" nest=""
        for _ in $(seq 1 60); do
            for f in "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock; do [[ -S "$f" ]] && hsock="$f"; done
            [[ -n "$hsock" ]] && break; sleep 0.5
        done
        if [[ -z "$hsock" ]]; then
            echo "  FAIL  $sc: the nested Hyprland did not come up"; tail -3 "$S/hypr.log"
            [[ -n "${UNLOCK_TEST_KEEP:-}" ]] && cp -r "$S" "$UNLOCK_TEST_KEEP/$sc.$(date +%s%N)"
            for p in "${pids[@]}"; do stop_pid "$p"; done; pids=()
            stop_pid "$comp_pid"; comp_pid=""
            [[ -L "$S/run" ]] && rm -rf "$(readlink "$S/run")"
            echo "SCENARIO $sc passed=0 failed=1"; return 0
        fi
        local sig; sig="$(basename "$(dirname "$hsock")")"
        for _ in $(seq 1 40); do
            for f in "$XDG_RUNTIME_DIR"/wayland-*; do
                [[ -S "$f" && "${f##*/}" != "$sock" ]] || continue
                case "${f##*/wayland-}" in '' | *[!0-9]*) continue ;; esac
                nest="${f##*/}"
            done
            [[ -n "$nest" ]] && break; sleep 0.25
        done
        if [[ -z "$nest" ]]; then
            echo "  FAIL  $sc: the nested Hyprland published no wayland socket"
            for p in "${pids[@]}"; do stop_pid "$p"; done; pids=()
            stop_pid "$comp_pid"; comp_pid=""
            [[ -L "$S/run" ]] && rm -rf "$(readlink "$S/run")"
            echo "SCENARIO $sc passed=0 failed=1"; return 0
        fi
        sleep 1
        env -i HOME="$HOME" PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            /usr/bin/hyprctl output create headless > /dev/null 2>&1
        sleep 1
        export WAYLAND_DISPLAY="$nest"
        unset LABWC_PID
    fi

    quickshell -p "$W/probe.qml" > "$S/probe.log" 2>&1 &
    pids+=("$!")
    for _ in $(seq 1 80); do grep -q "PROBE .* active true" "$S/probe.log" && break; sleep 0.1; done

    local log="$S/shell.log"
    ( cd "$tree" && exec env UR_LINGER=7000 RIME_PACING_LOG=1 quickshell -p "$tree/.unlock-release-test.qml" ) > "$log" 2>&1 &
    pids+=("$!")
    for _ in $(seq 1 100); do grep -q "UR [0-9]* mark locked" "$log" && break; sleep 0.1; done
    sleep 1.2                        # the arrival has played; the field has focus
    # Arguments after `--then` are typed by a second wtype once the app has
    # the keyboard again. Typed on a fixed delay after the Enter instead, on
    # a loaded machine they reached the compositor while the lock still held
    # the keyboard (the Shell processed the key-up up to 190 ms after wtype
    # sent it, measured), so the lock got them and the app got "zz" or "".
    # That is the lock doing its job, and it said nothing about the release.
    local first=() later=() a seen=0
    for a in "$@"; do
        if [[ "$a" == --then ]]; then seen=1
        elif (( seen )); then later+=("$a")
        else first+=("$a"); fi
    done
    echo "TYPE $(date +%s%3N) start" >> "$S/type.log"
    wtype "${first[@]}" 2>> "$S/type.log"
    if (( ${#later[@]} )); then
        # The app is active again: its last focus line says so. A lock that
        # never lets go, or an exit that keeps the keyboard, times out here
        # (3 s) and the keys go wherever the keyboard is.
        for _ in $(seq 1 300); do
            [[ "$(grep -o 'PROBE [0-9]* active [a-z]*' "$S/probe.log" | tail -1)" == *"active true" ]] \
                && grep -q "UR [0-9]* locked false" "$log" && break
            sleep 0.01
        done
        echo "TYPE $(date +%s%3N) then" >> "$S/type.log"
        wtype "${later[@]}" 2>> "$S/type.log"
    fi
    echo "TYPE $(date +%s%3N) end" >> "$S/type.log"
    for _ in $(seq 1 100); do grep -q "UR [0-9]* done" "$log" && break; sleep 0.1; done
    for p in "${pids[@]}"; do stop_pid "$p"; done
    pids=()
    stop_pid "$comp_pid"; comp_pid=""
    [[ -n "${UNLOCK_TEST_KEEP:-}" ]] && cp -rL "$S" "$UNLOCK_TEST_KEEP/$sc.$(date +%s%N)"
    [[ -L "$S/run" ]] && rm -rf "$(readlink "$S/run")"

    python3 - "$sc" "$log" "$S/probe.log" "$tree/pam.d/received" <<'PY'
import os, re, sys
sc, logp, probep, receivedp = sys.argv[1:5]
clean = lambda s: re.sub(r'\x1b\[[0-9;]*m', '', s)
log = [clean(l) for l in open(logp, errors="replace")]
probe = [clean(l) for l in open(probep, errors="replace")]
def ev(name, val=None):
    out = []
    for l in log:
        m = re.search(r'UR (\d+) ' + re.escape(name) + r'(?: (\S+))?\s*$', l)
        if m and (val is None or m.group(2) == val): out.append(int(m.group(1)))
    return out
def pev(kind):
    return [(int(m.group(1)), (m.group(3) or "").strip()) for l in probe
            for m in [re.search(r'PROBE (\d+) (' + kind + r')(?: (.*))?$', l)] if m]
p = f = 0
def ok(w):
    global p; p += 1; print("  PASS  %s: %s" % (sc, w))
def bad(w):
    global f; f += 1; print("  FAIL  %s: %s" % (sc, w))
def measure(w): print("  MEASURE  %s: %s" % (sc, w))
locked_at = ev("mark locked")
success = ev("unlocking", "true")
release = ev("locked", "false")
unsecure = ev("secure", "false")
curtain_end = ev("curtain", "false")
up = ev("enterHeld", "false")
texts = pev("text")
presses = pev("return-press")
releases = pev("return-release")
if not locked_at:
    bad("premise: the compositor never acknowledged the lock"); print("SCENARIO %s passed=%d failed=%d" % (sc, p, f)); sys.exit()
t_lock = locked_at[0]
leak = [t for t, s in texts if t > t_lock and (not release or t < release[0])]
if not leak: ok("no character reached the app while the session was locked")
else: bad("%d characters reached the app while locked" % len(leak))
if any(re.search(r'[hunter]', s) for t, s in texts if t > t_lock):
    bad("a character of the password reached the app")
else: ok("no character of the password reached the app")
if not [t for t, _ in presses if t > t_lock]: ok("no Enter press reached the app")
else: bad("an Enter press reached the app")
if sc == "retry":
    got = open(receivedp).read().split("\n")[:-1] if os.path.exists(receivedp) else []
    if got == ["wrong", "right"]:
        ok("PAM was handed exactly the two passwords typed: nothing typed during the check was submitted")
    else: bad("PAM was handed %r, not ['wrong', 'right']" % got)
if sc in ("deny", "kpdeny"):
    if not release and not success: ok("a wrong password: the lock holds and nothing was released")
    else: bad("a wrong password released the lock")
    if not [t for t, s in texts if t > t_lock]: ok("a wrong password: nothing typed after it reached the app")
    else: bad("keys typed after a wrong password reached the app")
    print("SCENARIO %s passed=%d failed=%d" % (sc, p, f)); sys.exit()
if not success or not release:
    bad("the correct password never released the lock (success=%s release=%s)" % (bool(success), bool(release)))
    print("SCENARIO %s passed=%d failed=%d" % (sc, p, f)); sys.exit()
ts, tr = success[0], release[0]
d = tr - ts
measure("PAM success -> release: %d ms" % d)
if unsecure: measure("release -> compositor unlocked (secure=false): %d ms" % (unsecure[0] - tr))
after = [(t, s) for t, s in texts if t >= tr]
final = texts[-1][1] if texts else ""
# All three: they are typed once the app is active again (`--then`).
nz = final.count("z")
if after and nz == 3 and set(final) <= {"z"}:
    ok("the keys typed after the Enter's key-up reached the app (%d of 3, the first %d ms after the release)"
       % (nz, after[0][0] - tr))
else: bad("the keys typed after the Enter's key-up did not reach the app (app text %r)" % final)
pace = [l for l in log if "unlock retrace started" in l]
if pace: measure(re.sub(r'^.*Rime pacing: ', '', pace[-1]).strip())
if curtain_end:
    measure("release -> exit finished (curtain down): %d ms" % (curtain_end[0] - tr))
    # (stuck types its keys 1.2 s after Enter, after the exit has finished)
    if sc != "stuck":
        if after and after[0][0] < curtain_end[0]: ok("the app took keys while the exit was still playing")
        else: bad("no key reached the app before the exit had finished")
else: bad("the exit never finished (the curtain stayed up)")
if sc == "tap":
    if d <= 50: ok("Enter already up: released %d ms after PAM success (limit 50)" % d)
    else: bad("Enter already up: released %d ms after PAM success (limit 50)" % d)
elif sc in ("hold", "kpenter"):
    upa = [u for u in up if u >= ts - 2000]
    if upa:
        measure("Enter key-up -> release: %d ms" % (tr - upa[-1]))
        if 0 <= tr - upa[-1] <= 30 and d >= 40: ok("Enter held: released at its key-up (%d ms after it)" % (tr - upa[-1]))
        else: bad("Enter held: released %d ms after its key-up, %d ms after PAM success" % (tr - upa[-1], d))
    else: bad("the lock never saw the Enter come back up")
    if not [t for t, _ in releases if t > t_lock]: ok("the held Enter's key-up stayed with the lock")
    else: bad("the held Enter's key-up reached the app")
elif sc == "stuck":
    # QML timers are coarse (they may fire a few percent early)
    if 250 <= d <= 380: ok("Enter held past the cap: released by the cap, %d ms after PAM success" % d)
    else: bad("Enter held past the cap: released %d ms after PAM success (expected 300)" % d)
    measure("the held Enter's key-up after the cap reached the app as a bare release: %s"
            % ("yes" if [t for t, _ in releases if t > tr] else "no"))
print("SCENARIO %s passed=%d failed=%d" % (sc, p, f))
PY
    return 0
}

suite() {   # suite <tree-src> <label> — sets SUITE_PASS SUITE_FAIL
    local from="$1" label="$2"
    SUITE_PASS=0; SUITE_FAIL=0
    local T; T="$(mktemp -d "$W/tree.XXXX")"
    mkdir -p "$T/permit" "$T/deny" "$T/check"
    stage "$from" "$T/permit" permit || { echo "  FAIL  $label: the tree did not stage"; SUITE_FAIL=1; return; }
    stage "$from" "$T/deny" deny || { SUITE_FAIL=1; return; }
    stage "$from" "$T/check" check || { SUITE_FAIL=1; return; }
    local out s pp
    # Shift_L first, as run-reload-lock-test.sh does. Observed: the retry case
    # lost the "w" of "wrong" without it, and once more with it on a loaded
    # machine; the cause is not established.
    for spec in "tap|permit|-k Shift_L -s 50 -d 25 hunter -k Return --then -d 25 zzz" \
                "hold|permit|-k Shift_L -s 50 -d 25 hunter -P Return -s 200 -p Return --then -d 25 zzz" \
                "stuck|permit|-k Shift_L -s 50 -d 25 hunter -P Return -s 1200 -p Return --then -d 25 zzz" \
                "deny|deny|-k Shift_L -s 50 -d 25 hunter -k Return -s 400 -d 25 zzz" \
                "kpenter|permit|-k Shift_L -s 50 -d 25 hunter -P Return -s 60 -k KP_Enter -s 60 -p Return --then -d 25 zzz" \
                "kpdeny|deny|-k Shift_L -s 50 -d 25 hunter -P Return -s 60 -k KP_Enter -s 60 -p Return -s 400 -d 25 zzz" \
                "retry|check|-k Shift_L -s 50 -d 25 wrong -k Return -s 150 -d 25 abc -s 900 -d 25 right -k Return --then -d 25 zzz"; do
        local sc="${spec%%|*}" rest="${spec#*|}"
        local mode="${rest%%|*}" args="${rest#*|}"
        # shellcheck disable=SC2086  # the wtype argument list, split on purpose
        out="$(scenario "$T/$mode" "$sc" $args)"
        printf '%s\n' "$out"
        s="$(printf '%s\n' "$out" | grep -o 'SCENARIO [a-z]* passed=[0-9]* failed=[0-9]*' | tail -1)"
        if [[ -z "$s" ]]; then SUITE_FAIL=$((SUITE_FAIL + 1)); continue; fi
        pp="${s#*passed=}"; pp="${pp%% *}"
        SUITE_PASS=$((SUITE_PASS + pp)); SUITE_FAIL=$((SUITE_FAIL + ${s##*failed=}))
    done
}

echo "== $tree_src"
suite "$tree_src" shipped
real_pass=$SUITE_PASS real_fail=$SUITE_FAIL
if [[ -n "${UNLOCK_TEST_TREE:-}" ]]; then
    echo; echo "RESULT: unlock-release against $tree_src: passed=$real_pass failed=$real_fail (mutants not run)"
    [[ "$real_fail" -eq 0 ]]; exit
fi
if [[ "$real_fail" -ne 0 || "$real_pass" -lt 41 ]]; then
    echo; echo "RESULT: unlock-release: passed=$real_pass failed=$real_fail — the shipped tree fails"
    exit 1
fi
[[ "${UNLOCK_TEST_NO_MUTANTS:-0}" == 1 ]] && { echo; echo "RESULT: unlock-release: passed=$real_pass failed=0 (mutants skipped)"; exit 0; }

# ── mutants: each must make the suite fail ──────────────────────────────────
echo
echo "== mutants (each must fail)"
killed=0; survived=0; unapplied=0; misscored=0
# A mutant is killed only when the assertion aimed at it fails: a red suite
# for some other reason (a flaky key, a slow frame) is MISSCORED, not a kill.
mutant() {   # mutant <label> <text of the FAIL line that must appear> <file> <old> <new>
    local label="$1" target="$2" M; M="$(mktemp -d "$W/mut.XXXX")"
    shift
    cp -r "$root/src" "$M/src"
    if ! python3 - "$M/$2" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(3)
open(p, "w").write(s.replace(old, new, 1))
PY
    then echo "  FAIL  mutant '$label': the mutation did not apply"; unapplied=$((unapplied + 1)); return; fi
    suite "$M" "$label" > "$M/out.txt" 2>&1
    if grep -E '^ *FAIL  ' "$M/out.txt" | grep -qF -- "$target"; then
        echo "  PASS  mutant '$label': killed by \"$target\" ($SUITE_FAIL failed)"
        grep -E "^ *FAIL" "$M/out.txt" | head -3 | sed 's/^/          /'
        killed=$((killed + 1))
    elif [[ "$SUITE_FAIL" -ne 0 ]]; then
        echo "  FAIL  mutant '$label': MISSCORED, red but not on \"$target\""
        grep -E "^ *FAIL" "$M/out.txt" | head -3 | sed 's/^/          /'
        misscored=$((misscored + 1))
    else
        echo "  FAIL  mutant '$label': SURVIVED ($SUITE_PASS passed)"
        survived=$((survived + 1))
    fi
}
L=src/windows/Lockscreen.qml
mutant "the exit played on the lock again (the 640 ms hold)" "tap: Enter already up: released" "$L" \
    "sessionLock._release.interval = sessionLock.enterHeld ? sessionLock._enterCap : 0" \
    "sessionLock._release.interval = Math.max(1, Motion.hero)"
mutant "no wait for the Enter's key-up" "hold: the held Enter's key-up reached the app" "$L" \
    "sessionLock._release.interval = sessionLock.enterHeld ? sessionLock._enterCap : 0" \
    "sessionLock._release.interval = 0"
mutant "the key-up is lost while PAM checks (focus left on the disabled field)" \
    "tap: Enter already up: released" "$L" \
    "            content.forceActiveFocus()
" ""
# The curtain's empty input mask (pointer pass-through) is pinned statically by
# tests/check-lock-writes.sh (INPUT): this runner has no virtual pointer, and a
# mutant without the mask survived here (keys never depended on it).
mutant "keys typed during the check reach the field (forwarded to it while disabled)" \
    "retry: PAM was handed" "$L" \
    "Keys.forwardTo: surface.checking ? [] : [passwordInput]" "Keys.forwardTo: [passwordInput]"
# A second Enter (keypad Enter here) released during the wait for the
# submitting one: before the review fix any Enter's key-up ended the wait.
mutant "any Enter's key-up ends the wait (not only the submitting key's)" \
    "kpenter: the held Enter's key-up reached the app" "$L" \
    "if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()" \
    "if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat) sessionLock.enterUp()"
mutant "a second Enter's press taken for the submitting key" \
    "kpenter: the held Enter's key-up reached the app" "$L" \
    "
                                    && !sessionLock.enterHeld)" ")"
mutant "the key-up handler disconnected (the release waits out the cap)" \
    "hold: the lock never saw the Enter come back up" "$L" \
    "if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()" "if (sessionLock.isSubmitKeyUp(event)) {}"
mutant "the exit takes the keyboard (the curtain with keyboard focus)" \
    "no key reached the app before the exit had finished" src/windows/UnlockCurtain.qml \
    "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" "WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive"

echo
echo "shipped tree: passed=$real_pass failed=0; mutants: killed=$killed survived=$survived misscored=$misscored not-applied=$unapplied"
if [[ "$survived" -ne 0 || "$misscored" -ne 0 || "$unapplied" -ne 0 ]]; then
    echo "RESULT: unlock-release: a mutant survived, was caught by the wrong assertion, or did not apply"
    exit 1
fi
echo "RESULT: unlock-release: passed=$real_pass failed=0, $killed mutants killed — a correct password gives"
echo "        the desktop its keys at once (or at the Enter's key-up), and no part of the password reaches it"
