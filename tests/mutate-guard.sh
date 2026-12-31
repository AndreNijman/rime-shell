#!/usr/bin/env bash
# mutate-guard.sh: run-guard-test.sh must fail when a part of the guard is taken
# out. Each mutant is a copy of the tree, built and run on its own (JOBS at a
# time), so this is run by hand when the guard or its suite changes.
#   mutate-guard.sh <scratch dir> <moc> [mutant...]
set -uo pipefail
# GUARD_BUILD: what runs the build script, when the compiler lives somewhere else (nix develop ... -c sh)
cd "$(dirname "$0")/.." || exit 1
W="$1" moc="$2"; shift 2
P=src/native/rime-guard-plugin.cpp
rm -f "$W/bad"
mutant() { # name sections file python-expression on s; JOBS at once
    while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-1}" ]; do wait -n; done
    one "$@" &
}
one() {
    [ "${#only[@]}" -gt 0 ] && [[ " ${only[*]} " != *" $1 "* ]] && return
    local t="$W/$1"; rm -rf "$t"; mkdir -p "$t"
    cp -r src tests ./*.qml "$t/"
    python3 - "$t/$3" "$4" <<'PY' || { echo "MUTANT $1: no longer applies"; touch "$W/bad"; return; }
import sys
p, e = sys.argv[1:]
s = open(p).read(); n = eval(e)
if n == s: sys.exit(1)
open(p, "w").write(n)
PY
    # shellcheck disable=SC2086  # words
    ${GUARD_BUILD:-sh} "$t/src/native/build-guard.sh" "$t/imports" "$moc" > "$t/build.log" 2>&1 || { echo "MUTANT $1: does not build"; tail -5 "$t/build.log"; touch "$W/bad"; return; }
    GUARD_ONLY="$2" RIME_GUARD_IMPORTS="$t/imports" "$t/tests/run-guard-test.sh" > "$t/log" 2>&1
    local n; ! grep -q "^run-guard-test: passed" "$t/log" && { echo "MUTANT $1: the suite did not finish"; tail -3 "$t/log"; touch "$W/bad"; return; }
    n="$(grep -c '^  FAIL' "$t/log")"
    if [ "$n" -gt 0 ]; then echo "MUTANT $1: caught ($n)"; grep '^  FAIL' "$t/log" | cut -c1-140 | head -3
    else echo "MUTANT $1: SURVIVED"; tail -2 "$t/log"; touch "$W/bad"; fi
}
only=("$@")
#      name        section         file  what is taken out
mutant keys        "lock fields"   $P 's.replace("    const std::unique_ptr<QEvent> copy", "    return false;\n    const std::unique_ptr<QEvent> copy")'
mutant order       "lock"          $P 's.replace("QCoreApplication::instance()->installEventFilter(this);", "static bool once = false; if (!once) { once = true; QCoreApplication::instance()->installEventFilter(this); }")'
mutant redirect    "fields"        $P 's.replace("if (QWindow *lock = lockWindow())", "if (QWindow *lock = nullptr)")'
mutant silent      "lock fields"   $P 's.replace("if (isSecret(event->object() ?", "if (false && isSecret(event->object() ?")'
mutant clearing    "lock fields"   $P 's.replace("        case QAccessible::TextRemoved:\n        case QAccessible::TextUpdated:\n", "")'
mutant reading     "lock fields"   $P 's.replace("(interface == kText || ", "(")'
mutant writing     "lock fields"   $P 's.replace(" || interface == kEditable", "")'
mutant windows     "lock"          $P 's.replace("if (item && item->window() == w)", "if (item)")'
mutant requests    "lock"          $P 's.replace("if (!guard->mayShow(iface))", "if (false)")'
mutant published   "lock"          $P 's.replace("if (guard->closed() && !guard->mayShow(iface))\n            return;", "")'
mutant startsopen  "restart"       $P 's.replace("bool m_closed = true;", "bool m_closed = false;").replace("bool closed() const { return m_closed; }", "bool closed() const { return m_closed && !m_admitted.isEmpty(); }")'
mutant reveal      "fields"        $P 's.replace("o->setProperty(kSecretMark, true);", "")'
mutant hints       "fields"        $P 's.replace(" && !(hints & (Qt::ImhHiddenText | Qt::ImhSensitiveData))", "")'
mutant neverclosed "lock"          src/services/system/SessionGuard.qml 's.replace("LockState.sealed !== false", "false")'
mutant neveropen   "lock"          src/services/system/SessionGuard.qml 's.replace("LockState.sealed !== false", "true")'
mutant focus       "lock"          src/windows/Lockscreen.qml 's.replace("Qt.callLater(content.keepFocus)", "")'
mutant ipc         "lock"          src/state/IpcManager.qml 's.replace("if (LockState.sealed) return root.sealedAnswer", "")'
mutant power       "module"        src/services/PowerMenu.qml 's.replace("LockState.sealed", "false")'
wait
[ ! -e "$W/bad" ]
