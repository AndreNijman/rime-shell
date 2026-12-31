#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-lock-writes.sh — who may lock the session, and who may unlock it.
#
#  Since 2026-09-26 a correct password can release the lock a beat LATER
#  (Lockscreen.release(): until 2026-12 the lock UI played its exit first, for
#  640 ms; now only while the submitting Enter is still held, at most 300 ms),
#  and during that beat LockState.locked is still true. A bare `LockState.locked = true` then
#  changes nothing — a lock asked for in that window (hypridle's
#  before_sleep_cmd, a lid closed just after Enter) was LOST and the release
#  unlocked anyway. So:
#
#   1. Nothing in src/ writes `LockState.locked` except LockState itself (its
#      lock(), which also cancels a pending release) and Lockscreen.qml (the
#      release, `= false`, and only that).
#   2. Every request for a lock — the IPC handler and the power menu — calls
#      LockState.lock().
#   3. The release unlocks only if it has not been cancelled: its timer
#      returns early unless LockState.unlocking is still set, and
#      LockState.lock() clears unlocking before anything else.
#   4. The IPC unlock() stays a no-op: it touches no lock state at all.
#
#  Since 2026-09-27 a fresh lock may wait for windows/LockCapture.qml's
#  picture of the desktop (the arrival's first frame) before it engages. A
#  lock that waits is a lock that can be lost, so two more rules:
#
#   5. IMMEDIATE — a lock asked for while locked (the release window
#      included: that is rule 3's hold), while a capture is already running,
#      or with no capture available engages AT ONCE; and _engage() sets
#      locked = true with no condition of its own.
#   6. BOUNDED — the waiting path always arms _captureCap before it asks for
#      the picture, the cap is at most 150 ms, and when it fires it engages,
#      unconditionally. Nothing the capture does (or fails to do) can hold the
#      session unlocked past it.
#
#  Since 2026-11-22 a configuration reload is an unlock path to guard: on
#  Quickshell 0.3.2 a new generation that does not want the lock when it is
#  handed the old one releases it (services/system/LockKeeper.qml). So:
#
#   7. RESUME — LockState.resume(), what LockKeeper calls when a Shell starts
#      on a held lock, cancels a release, says lockStarting, and engages AT
#      ONCE with no condition (never through the capture); only LockKeeper
#      calls it.
#   8. RELOADS — nothing in src/ calls Quickshell.reload() or sets
#      Quickshell.watchFiles except LockKeeper, whose reload() defers while a
#      lock is held or being taken, and whose after-unlock reload re-checks.
#
#  Since 2026-12 the release is PROMPT, because input is held until it:
#
#   9. PROMPT — Lockscreen.release() arms the release timer with 0 ms, or
#      with _enterCap (at most 300 ms) only while the submitting Enter is
#      still held, and the Enter's key-up re-arms it with 0 ms. The exit's
#      motion plays on UnlockCurtain, after the lock has let go.
#
#  10. INPUT — UnlockCurtain, which plays the exit over a desktop that already
#      has the session back, takes no input: an empty input mask (clicks pass
#      through) and no keyboard focus. tests/run-unlock-release-test.sh drives
#      the keyboard half; nothing here can drive a pointer, so the mask is
#      pinned here.
#
#  11. CHECKING — while PAM checks a password, keys go nowhere: the focus
#      holder (`content`, which sees the Enter's key-up) forwards to the field
#      only when not checking. A disabled TextInput still inserts what is sent
#      to it, and the password is read when PAM asks for it, so keys typed
#      behind the Enter would otherwise be submitted with it (measured: PAM
#      was handed "wrongabc"). tests/run-unlock-release-test.sh drives it.
#
#  After review (2026-12):
#
#  12. ONLYPAM — a key-up can never unlock. `unlocking = true` is written
#      only by Lockscreen.release(), release() is called once, from the PAM
#      success branch, and enterUp() (the key-up path) neither calls
#      release() nor writes `unlocking` or `locked`. With CANCEL, the
#      release timer is then the only way to `locked = false`, and only
#      after PAM success.
#  13. KEYUP — the key-up handler is connected, and to the submitting key
#      only: `content`'s Keys.onReleased calls enterUp() exactly when
#      isSubmitKeyUp(event), which compares the key AND its scan code with
#      the ones the field recorded at the first Enter press while none was
#      held (enterDown). Any Enter's
#      key-up used to end the wait, so a second Enter released the lock
#      while the submitting one was still held.
#  14. EXIT — UnlockCurtain never takes the shared curtain down itself: each
#      output reports its retrace to LockState (retraceBegan/retraceEnded),
#      which takes it down when the last has ended.
#  15. EDGES — UnlockCurtain's blurred wallpaper has autoPaddingEnabled off,
#      as the lock surface's: with the default padding the blur fades out at
#      the screen's edge and the gradient under it shows as a light frame.
#
#  16. MOBILE — the phone's lock (src/mobile/MobileLock.qml) is the second and
#      last file that may release: PAM's success alone calls its release(), a
#      newer lock cancels it, nothing is typed or tried while PAM checks or
#      while the wait after wrong PINs runs, every refusal counts towards that
#      wait, and the phone's own IPC and power menu go through
#      LockState.lock(). tests/run-mobile-shell-test.sh drives it.
#
#  Each rule is mutated on a copy to prove it can fail (repo idiom: a mutant
#  that did not apply is reported as such, never as caught).
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fail=$((fail + 1)); }

check_tree() {   # check_tree <root> — one verdict line per rule: RULE PASS|FAIL detail
    python3 - "$1" <<'PY'
import re, sys, pathlib
root = pathlib.Path(sys.argv[1])
def code(p):
    return "\n".join(l.split("//", 1)[0] for l in (root / p).read_text().split("\n"))
def verdict(rule, good, detail=""):
    print(rule, "PASS" if good else "FAIL", detail)

writers = []
for f in (root / "src").rglob("*.qml"):
    rel = str(f.relative_to(root))
    c = "\n".join(l.split("//", 1)[0] for l in f.read_text(errors="replace").split("\n"))
    for m in re.finditer(r'LockState\s*\.\s*locked\s*=(?!=)\s*([^\n;]+)', c):
        writers.append((rel, m.group(1).strip()))
bad_writers = [w for w in writers
               if not (w[0] in ("src/windows/Lockscreen.qml", "src/mobile/MobileLock.qml") and w[1] == "false")]
verdict("WRITERS", not bad_writers, "; ".join("%s = %s" % w for w in bad_writers))

ipc = code("src/state/IpcManager.qml")
pm  = code("src/services/PowerActions.qml")
lk  = re.search(r'target:\s*"lockscreen"(.*?)\n    \}', ipc, re.S)
lk  = lk.group(1) if lk else ""
lockfn = re.search(r'function\s+lock\s*\(\s*\)\s*\{([^}]*)\}', lk)
unlockfn = re.search(r'function\s+unlock\s*\(\s*\)\s*\{([^}]*)\}', lk)
verdict("CALLERS",
        bool(lockfn) and "LockState.lock()" in lockfn.group(1)
        and re.search(r'action\s*===\s*"lock"\)\s*\{[^}]*LockState\.lock\(\)', pm) is not None,
        "the IPC lock() and the power menu's lock must call LockState.lock()")

st = code("src/state/LockState.qml")

def body(src, head):
    """The brace-balanced body of the first `head {`, or None."""
    m = re.search(head + r'\s*\{', src)
    if not m: return None
    i = m.end(); depth = 1
    while i < len(src) and depth:
        depth += {"{": 1, "}": -1}.get(src[i], 0); i += 1
    return src[m.end():i - 1] if depth == 0 else None

lock_body = body(st, r'function\s+lock\s*\(\s*\)') or ""
engage_body = body(st, r'function\s+_engage\s*\(\s*\)') or ""
cap_body = body(st, r'property\s+Timer\s+_captureCap\s*:\s*Timer') or ""
ls = code("src/windows/Lockscreen.qml")
rel_timer = re.search(r'property\s+Timer\s+_release\s*:\s*Timer\s*\{(.*?)\n    \}', ls, re.S)
guarded = bool(rel_timer) and re.search(
    r'onTriggered\s*:\s*\{\s*if\s*\(\s*!\s*LockState\.unlocking\s*\)\s*return', rel_timer.group(1)) is not None
first = [l.strip() for l in lock_body.split("\n") if l.strip()]
verdict("CANCEL", guarded and bool(first) and re.fullmatch(r'root\.unlocking\s*=\s*false;?', first[0]) is not None,
        "the release must return unless still unlocking, and lock() must clear unlocking first")

imm = re.search(r'if\s*\(([^)]*)\)\s*\{\s*root\._engage\(\)\s*;?\s*return\s*;?\s*\}', lock_body)
cond = imm.group(1) if imm else ""
verdict("IMMEDIATE",
        bool(imm) and re.search(r'root\.locked\b', cond) is not None and re.search(r'root\.capturing\b', cond) is not None
        and re.search(r'!\s*root\.captureEnabled\b', cond) is not None and "&&" not in cond
        and re.search(r'^\s*root\.locked\s*=\s*true\s*;?\s*$', engage_body, re.M) is not None
        and not re.search(r'\bif\b|\breturn\b|\?', engage_body),
        "lock() must engage at once while locked, while capturing, or with no capture; _engage() must lock unconditionally")

iv = re.search(r'interval\s*:\s*(\d+)', cap_body)
defer = lock_body[imm.end():] if imm else ""
arm, ask = defer.find("root._captureCap.restart()"), defer.find("root.captureRequested(")
verdict("BOUNDED",
        bool(iv) and int(iv.group(1)) <= 150 and re.search(r'repeat\s*:\s*false', cap_body) is not None
        and re.search(r'onTriggered\s*:\s*root\._engage\(\)\s*$', cap_body, re.M) is not None
        and arm >= 0 and ask >= 0 and arm < ask,
        "the waiting path must arm a cap of at most 150 ms before asking, and the cap must engage unconditionally")

verdict("NOUNLOCK", bool(unlockfn) and "LockState" not in unlockfn.group(1),
        "the IPC unlock() must not touch lock state")

resume_body = body(st, r'function\s+resume\s*\(\s*\)')
rl = [l.strip().rstrip(";") for l in (resume_body or "").split("\n") if l.strip()]
resume_callers = []
reload_calls = []
watch_writes = []
for f in (root / "src").rglob("*.qml"):
    rel = str(f.relative_to(root))
    c = "\n".join(l.split("//", 1)[0] for l in f.read_text(errors="replace").split("\n"))
    if re.search(r'LockState\s*\.\s*resume\s*\(', c): resume_callers.append(rel)
    if re.search(r'Quickshell\s*\.\s*reload\s*\(', c): reload_calls.append(rel)
    if re.search(r'Quickshell\s*\.\s*watchFiles\s*=(?!=)', c): watch_writes.append(rel)
keeper = "src/services/system/LockKeeper.qml"
verdict("RESUME", rl == ["root.unlocking = false", "root.lockStarting()", "root._engage()"]
        and resume_callers in ([], [keeper]),
        "resume() must be exactly: unlocking = false, lockStarting(), _engage(); called only by LockKeeper (%s; %s)"
        % (rl, resume_callers))
kp = code(keeper) if (root / keeper).exists() else ""
reload_body = body(kp, r'function\s+reload\s*\(\s*hard\s*\)') or ""
gate = re.match(r'\s*if\s*\(\s*root\.holding\s*\)\s*\{(.*?)\breturn\s+false\s*\}', reload_body, re.S)
after = body(kp, r'property\s+Timer\s+_after\s*:\s*Timer') or ""
after_trig = re.search(r'onTriggered\s*:\s*\{\s*if\s*\(\s*root\.holding\s*\)\s*return', after)
verdict("RELOADS", set(reload_calls) <= {keeper} and set(watch_writes) <= {keeper} and gate is not None
        and after_trig is not None,
        "only LockKeeper may reload or set watchFiles, its reload() must defer while holding, and its "
        "after-unlock reload must re-check (reload: %s; watchFiles: %s)" % (reload_calls, watch_writes))
rel_body = body(ls, r'function\s+release\s*\(\s*\)') or ""
up_body = body(ls, r'function\s+enterUp\s*\(\s*\)') or ""
cap = re.search(r'readonly\s+property\s+int\s+_enterCap\s*:\s*(\d+)', ls)
arm = re.findall(r'_release\.interval\s*=\s*([^\n;]+)', rel_body)
verdict("PROMPT",
        bool(cap) and int(cap.group(1)) <= 300
        and arm == ["sessionLock.enterHeld ? sessionLock._enterCap : 0"]
        and re.search(r'_release\.interval\s*=\s*0\b', up_body) is not None
        and re.search(r'_release\.start\(\)', up_body) is not None,
        "release() must arm 0 ms, or _enterCap (<= 300) while Enter is held, and enterUp() must re-arm 0 ms "
        "(release() arms: %s)" % arm)
uc = code("src/windows/UnlockCurtain.qml") if (root / "src/windows/UnlockCurtain.qml").exists() else ""
verdict("INPUT",
        re.search(r'^\s*mask\s*:\s*Region\s*\{\s*\}\s*$', uc, re.M) is not None
        and re.search(r'WlrLayershell\.keyboardFocus\s*:\s*WlrKeyboardFocus\.None\b', uc) is not None
        and len(re.findall(r'\bmask\s*:', uc)) == 1,
        "UnlockCurtain must keep an empty input mask and no keyboard focus")
pam_ok = re.search(r'if\s*\(\s*result\s*===\s*PamResult\.Success\s*\)\s*\{([^}]*)\}', ls)
release_calls = [(str(f.relative_to(root)), len(re.findall(r'\.release\s*\(\s*\)', "\n".join(l.split("//", 1)[0] for l in f.read_text(errors="replace").split("\n")))))
                 for f in (root / "src").rglob("*.qml")]
release_calls = [c for c in release_calls if c[1]]
unlocking_true = []
for f in (root / "src").rglob("*.qml"):
    c = "\n".join(l.split("//", 1)[0] for l in f.read_text(errors="replace").split("\n"))
    for m in re.finditer(r'\bunlocking\s*=(?!=)\s*true\b', c):
        unlocking_true.append(str(f.relative_to(root)))
verdict("ONLYPAM",
        bool(pam_ok) and re.search(r'sessionLock\.release\(\)', pam_ok.group(1)) is not None
        and sorted(release_calls) == [("src/mobile/MobileLock.qml", 1), ("src/windows/Lockscreen.qml", 1)]
        and sorted(unlocking_true) == ["src/mobile/MobileLock.qml", "src/windows/Lockscreen.qml"]
        and re.search(r'^\s*LockState\.unlocking\s*=\s*true\s*;?\s*$', rel_body, re.M) is not None
        and not re.search(r'release\s*\(|\bunlocking\s*=(?!=)|\blocked\s*=(?!=)', up_body),
        "only PAM success may call release(), only release() may set unlocking, and enterUp() may do neither "
        "(release() calls: %s; unlocking = true in: %s)" % (release_calls, unlocking_true))
sub_body = body(ls, r'function\s+isSubmitKeyUp\s*\(\s*event\s*\)') or ""
down_body = body(ls, r'function\s+enterDown\s*\(\s*event\s*\)') or ""
onrel = re.findall(r'Keys\.onReleased\s*:\s*function\s*\(\s*event\s*\)\s*\{([^}]*)\}', ls)
verdict("KEYUP",
        [re.sub(r'\s+', ' ', b).strip() for b in onrel] == ["if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()"]
        and re.search(r'event\.key\s*===\s*sessionLock\._enterKey', sub_body) is not None
        and re.search(r'event\.nativeScanCode\s*===\s*sessionLock\._enterCode', sub_body) is not None
        and re.search(r'!\s*event\.isAutoRepeat', sub_body) is not None
        and re.search(r'_enterKey\s*=\s*event\s*!==\s*null\s*\?\s*event\.key', down_body) is not None
        and re.search(r'_enterCode\s*=\s*event\s*!==\s*null\s*\?\s*event\.nativeScanCode', down_body) is not None
        and len(re.findall(r'sessionLock\.enterDown\(event\)', ls)) == 1
        and re.search(r'&&\s*!\s*sessionLock\.enterHeld\)\s*sessionLock\.enterDown\(event\)', ls) is not None,
        "the lock's only Keys.onReleased must be `if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()`, "
        "matching the key and scan code recorded at the press (found: %s)" % onrel)
verdict("EXIT",
        uc != "" and not re.search(r'LockState\s*\.\s*curtain\s*=(?!=)', uc)
        and len(re.findall(r'LockState\.retraceBegan\(\)', uc)) == 1
        and len(re.findall(r'LockState\.retraceEnded\(\)', uc)) == 1
        and re.search(r'onFinished\s*:\s*win\._ended\(\)', uc) is not None
        and re.search(r'Component\.onDestruction\s*:\s*win\._ended\(\)', uc) is not None,
        "UnlockCurtain must report its retrace to LockState and never write LockState.curtain itself")
blurs = [b for b in re.findall(r'MultiEffect\s*\{([^}]*)\}', uc) if re.search(r'blurEnabled\s*:\s*true', b)]
verdict("EDGES",
        bool(blurs) and all(re.search(r'autoPaddingEnabled\s*:\s*false', b) for b in blurs),
        "every blurred MultiEffect in UnlockCurtain must set autoPaddingEnabled: false (%d blurred)" % len(blurs))
fwd = re.findall(r'Keys\.forwardTo\s*:\s*([^\n]+)', ls)
verdict("CHECKING",
        fwd == ["surface.checking ? [] : [passwordInput]"],
        "the lock's Keys.forwardTo must be `surface.checking ? [] : [passwordInput]` (found: %s)" % fwd)

# The phone's lock (src/mobile/MobileLock.qml), held to the same rules.
ml = code("src/mobile/MobileLock.qml")
mi = code("src/mobile/MobileIpc.qml")
ps = code("src/mobile/PowerSheet.qml")
ml_timer = body(ml, r'property\s+Timer\s+_release\s*:\s*Timer') or ""
ml_rel = body(ml, r'function\s+release\s*\(\s*\)') or ""
ml_ok = re.search(r'if\s*\(\s*result\s*===\s*PamResult\.Success\s*\)\s*\{([^}]*)\}', ml)
ml_add = body(ml, r'function\s+add\s*\(\s*t\s*\)') or ""
ml_try = body(ml, r'function\s+tryAuth\s*\(\s*\)') or ""
ml_failed = re.search(r'\}\s*else\s*\{\s*sessionLock\.failed\(\)', ml)
mlk = re.search(r'target:\s*"lockscreen"(.*?)\n    \}', mi, re.S)
mlk = mlk.group(1) if mlk else ""
m_un = re.search(r'function\s+unlock\s*\(\s*\)\s*:\s*void\s*\{([^}]*)\}', mlk)
checks = {
    "only PAM's success releases": bool(ml_ok) and "sessionLock.release()" in ml_ok.group(1),
    "the release timer checks unlocking": re.search(r'interval\s*:\s*0\b', ml_timer) is not None
        and re.search(r'onTriggered\s*:\s*\{\s*if\s*\(\s*!\s*LockState\.unlocking\s*\)\s*return', ml_timer) is not None,
    "release() refuses while unlocked or unlocking":
        re.match(r'\s*if\s*\(\s*!\s*LockState\.locked\s*\|\|\s*LockState\.unlocking\s*\)\s*return', ml_rel) is not None,
    "nothing is typed or tried during a check or a wait":
        re.search(r'readonly\s+property\s+bool\s+ready\s*:\s*!\s*surface\.checking\s*&&\s*sessionLock\.waiting\s*===\s*0', ml) is not None
        and re.match(r'\s*if\s*\(\s*surface\.ready\s*\)', ml_add) is not None
        and re.match(r'\s*if\s*\(\s*!\s*surface\.ready\b', ml_try) is not None,
    "a refusal is counted": ml_failed is not None,
    "LockKeeper starts first": re.search(r'Component\.onCompleted\s*:\s*\{\s*LockKeeper\.start\(\)', ml) is not None,
    "every way in is LockState.lock()": "LockState.lock()" in mlk and mi.count("LockState.lock()") == 2 and "LockState.lock()" in ps,
    "the IPC unlock() does nothing": bool(m_un) and m_un.group(1).strip() == "",
}
verdict("MOBILE", all(checks.values()), "not so: " + "; ".join(k for k, v in checks.items() if not v))
PY
}

label() {
    case "$1" in
        WRITERS)  echo "only LockState and Lockscreen's release (= false) write LockState.locked" ;;
        CALLERS)  echo "the IPC lock and the power menu both lock through LockState.lock()" ;;
        CANCEL)   echo "a lock asked for during the release cancels it (lock() clears unlocking first, the timer checks it)" ;;
        IMMEDIATE) echo "a lock while locked, while capturing, or with no capture engages at once; _engage() is unconditional" ;;
        BOUNDED)  echo "a lock waiting for its picture is capped (<= 150 ms, armed first) and the cap always engages" ;;
        NOUNLOCK) echo "the IPC unlock() is still a no-op" ;;
        RESUME)   echo "resume() cancels a release and engages at once, unconditionally; only LockKeeper calls it" ;;
        RELOADS)  echo "only LockKeeper reloads or touches the file watcher, and never while a lock is held" ;;
        PROMPT)   echo "a correct password releases the lock at once, or at the Enter's key-up (<= 300 ms)" ;;
        INPUT)    echo "the exit over the desktop takes no input (empty mask, no keyboard focus)" ;;
        CHECKING) echo "keys typed while PAM checks reach neither the field nor the password" ;;
        ONLYPAM)  echo "only PAM success starts a release; a key-up cannot (enterUp writes no lock state)" ;;
        KEYUP)    echo "the key-up handler is connected, and ends the wait only for the key that submitted" ;;
        EXIT)     echo "the curtain comes down when the last output's exit has finished, not the first" ;;
        MOBILE)   echo "the phone's lock keeps the same rules (PAM alone releases, a new lock cancels, wrong tries are counted)" ;;
        EDGES)    echo "the exit's blurred backdrop has no padding (no light frame at the screen edge)" ;;
    esac
}

echo "── lock writes ──"
verdicts="$(check_tree .)"
while read -r rule verdict detail; do
    [ -n "$rule" ] || continue
    if [ "$verdict" = PASS ]; then ok "$(label "$rule")"; else bad "$(label "$rule") — $detail"; fi
done <<<"$verdicts"
[ "$(grep -c . <<<"$verdicts")" -eq 16 ] && ok "all sixteen rules were evaluated" || bad "expected sixteen verdicts, got: $verdicts"

echo "── self-test: can these checks fail? ──"
MW="$(mktemp -d)"; trap 'rm -rf "$MW"' EXIT INT TERM
mutant() {   # mutant <label> <file> <old> <new> <rule that must FAIL>
    rm -rf "$MW/t"; mkdir -p "$MW/t"; cp -r src "$MW/t/src"
    if ! python3 - "$MW/t/$2" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(3)
open(p, "w").write(s.replace(old, new, 1))
PY
    then bad "self-test $1: the mutation did not apply"; return; fi
    if grep -q "^$5 FAIL" < <(check_tree "$MW/t"); then ok "self-test $1: caught"
    else bad "self-test $1: SURVIVED"; fi
}
mutant "a direct write from IPC" src/state/IpcManager.qml "LockState.lock()" "LockState.locked = true" WRITERS
mutant "the power menu bypassing lock()" src/services/PowerActions.qml "LockState.lock()" "LockState.locked = true" CALLERS
mutant "an unguarded release" src/windows/Lockscreen.qml "if (!LockState.unlocking) return" "if (false) return" CANCEL
mutant "lock() not cancelling" src/state/LockState.qml "        root.unlocking = false
        root.lockStarting()" "        root.lockStarting()" CANCEL
mutant "a lock while locked waiting for a picture" src/state/LockState.qml "if (root.locked || root.capturing ||" "if (root.capturing ||" IMMEDIATE
mutant "a second request made to wait" src/state/LockState.qml "if (root.locked || root.capturing ||" "if (root.locked ||" IMMEDIATE
mutant "an engage with a condition" src/state/LockState.qml "        root._captureCap.stop()
        root.locked = true" "        root._captureCap.stop()
        if (root.captureSeq > 0) root.locked = true" IMMEDIATE
mutant "an unbounded wait" src/state/LockState.qml "interval: 120" "interval: 5000" BOUNDED
mutant "a cap that does not engage" src/state/LockState.qml "onTriggered: root._engage()" "onTriggered: {}" BOUNDED
mutant "a wait with no cap armed" src/state/LockState.qml "        root._captureCap.restart()
" "" BOUNDED
mutant "resume() waiting for a picture" src/state/LockState.qml "        root.lockStarting()
        root._engage()" "        root.lockStarting()
        root.lock()" RESUME
mutant "resume() not cancelling a release" src/state/LockState.qml "    function resume() {
        root.unlocking = false
" "    function resume() {
" RESUME
mutant "resume() with a condition" src/state/LockState.qml "        root.lockStarting()
        root._engage()" "        root.lockStarting()
        if (root.captureSeq > 0) root._engage()" RESUME
mutant "resume() from IPC" src/state/IpcManager.qml "LockState.lock()" "LockState.resume()" RESUME
mutant "a reload button that bypasses LockKeeper" src/services/config_tab/pages/MiscPage.qml "onClicked: LockKeeper.reload(true)" "onClicked: Quickshell.reload(true)" RELOADS
mutant "the file watcher turned on elsewhere" src/state/IpcManager.qml "LockState.lock()" "Quickshell.watchFiles = true; LockState.lock()" RELOADS
mutant "a reload() that does not defer" src/services/system/LockKeeper.qml "        if (root.holding) {
            root._pending = true" "        if (false) {
            root._pending = true" RELOADS
mutant "an after-unlock reload that does not re-check" src/services/system/LockKeeper.qml "        onTriggered: {
            if (root.holding) return" "        onTriggered: {" RELOADS
mutant "the exit played on the lock again (the 640 ms hold)" src/windows/Lockscreen.qml "sessionLock._release.interval = sessionLock.enterHeld ? sessionLock._enterCap : 0" "sessionLock._release.interval = Math.max(1, Motion.hero)" PROMPT
mutant "a key-up that does not release" src/windows/Lockscreen.qml "            sessionLock._release.interval = 0
            sessionLock._release.start()" "            sessionLock._release.start()" PROMPT
mutant "a long wait for the key-up" src/windows/Lockscreen.qml "readonly property int _enterCap: 300" "readonly property int _enterCap: 640" PROMPT
mutant "an exit that takes clicks" src/windows/UnlockCurtain.qml "        mask: Region {}
" "" INPUT
mutant "an exit that takes the keyboard" src/windows/UnlockCurtain.qml "WlrKeyboardFocus.None" "WlrKeyboardFocus.OnDemand" INPUT
mutant "keys forwarded to the field during the check" src/windows/Lockscreen.qml "Keys.forwardTo: surface.checking ? [] : [passwordInput]" "Keys.forwardTo: [passwordInput]" CHECKING
mutant "a key-up that starts a release" src/windows/Lockscreen.qml "        sessionLock.enterHeld = false
        if (LockState.unlocking" "        sessionLock.enterHeld = false
        sessionLock.release()
        if (LockState.unlocking" ONLYPAM
mutant "a release from the failure path" src/windows/Lockscreen.qml "surface.fail(\"Wrong password\")" "surface.fail(\"Wrong password\"); sessionLock.release()" ONLYPAM
mutant "a key-up that marks the release as authenticated" src/windows/Lockscreen.qml "        sessionLock.enterHeld = false
        if (LockState.unlocking" "        sessionLock.enterHeld = false
        LockState.unlocking = true
        if (LockState.unlocking" ONLYPAM
mutant "the key-up handler disconnected" src/windows/Lockscreen.qml "if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()" "if (sessionLock.isSubmitKeyUp(event)) {}" KEYUP
mutant "any Enter's key-up ends the wait" src/windows/Lockscreen.qml "if (sessionLock.isSubmitKeyUp(event)) sessionLock.enterUp()" "if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat) sessionLock.enterUp()" KEYUP
mutant "the same key on another position ends the wait" src/windows/Lockscreen.qml "
            && event.key === sessionLock._enterKey && event.nativeScanCode === sessionLock._enterCode" "
            && event.key === sessionLock._enterKey" KEYUP
mutant "a second Enter's press taken for the submitting key" src/windows/Lockscreen.qml "
                                    && !sessionLock.enterHeld)" ")" KEYUP
mutant "the first output to finish takes the curtain down" src/windows/UnlockCurtain.qml "onFinished: win._ended()" "onFinished: { win._ended(); if (!LockState.locked) LockState.curtain = false }" EXIT
mutant "an unplugged output holds the curtain up" src/windows/UnlockCurtain.qml "        Component.onDestruction: win._ended()
" "" EXIT
mutant "the exit's blur padded again" src/windows/UnlockCurtain.qml "                    autoPaddingEnabled: false
" "" EDGES
mutant "an unlock over IPC" src/state/IpcManager.qml "            // Deliberately does nothing. See note above." "            LockState.unlocking = true" NOUNLOCK
M=src/mobile/MobileLock.qml
mutant "phone: a release from a wrong PIN" $M "                    sessionLock.failed()
" "                    sessionLock.failed(); sessionLock.release()
" ONLYPAM
mutant "phone: a wrong PIN that is not counted" $M "                    sessionLock.failed()
" "" MOBILE
mutant "phone: an unguarded release" $M "if (!LockState.unlocking) return" "" MOBILE
mutant "phone: a PIN tried during the wait" $M "!surface.checking && sessionLock.waiting === 0" "!surface.checking" MOBILE
mutant "phone: keys taken during the check" $M "function add(t) { if (surface.ready) {" "function add(t) { if (true) {" MOBILE
mutant "phone: an unlock over IPC" src/mobile/MobileIpc.qml "function unlock(): void { }" "function unlock(): void { LockState.unlocking = false }" MOBILE
mutant "phone: a lock that writes the flag" src/mobile/PowerSheet.qml "LockState.lock()" "LockState.locked = true" WRITERS

echo
echo "check-lock-writes: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
