#!/usr/bin/env bash
# mutate-guard.sh: run-guard-test.sh must fail when a part of the guard is taken
# out. Each mutant is a copy of the tree, built and run on its own (about three
# minutes each), so this is run by hand when the guard or its suite changes.
#   mutate-guard.sh <scratch dir> <moc> [mutant...]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
W="$1" moc="$2"; shift 2
P=src/native/rime-guard-plugin.cpp
bad=0
mutant() { # name file python-expression on s
    [ "${#only[@]}" -gt 0 ] && [[ " ${only[*]} " != *" $1 "* ]] && return
    local t="$W/$1"; rm -rf "$t"; mkdir -p "$t"
    cp -r src tests ./*.qml "$t/"
    python3 - "$t/$2" "$3" <<'PY' || { echo "MUTANT $1: no longer applies"; bad=1; return; }
import sys
p, e = sys.argv[1:]
s = open(p).read(); n = eval(e)
if n == s: sys.exit(1)
open(p, "w").write(n)
PY
    sh "$t/src/native/build-guard.sh" "$t/imports" "$moc" > "$t/build.log" 2>&1 || { echo "MUTANT $1: does not build"; tail -5 "$t/build.log"; bad=1; return; }
    RIME_GUARD_IMPORTS="$t/imports" "$t/tests/run-guard-test.sh" > "$t/log" 2>&1
    local n; n="$(grep -c '^  FAIL' "$t/log")"
    if [ "$n" -gt 0 ]; then echo "MUTANT $1: caught ($n)"; grep '^  FAIL' "$t/log" | cut -c1-140 | head -3
    else echo "MUTANT $1: SURVIVED"; tail -2 "$t/log"; bad=1; fi
}
only=("$@")
mutant keys        $P 's.replace("const std::unique_ptr<QEvent> copy", "return false;\n    const std::unique_ptr<QEvent> copy")'
mutant order       $P 's.replace("QCoreApplication::instance()->installEventFilter(this);", "static bool once = false; if (!once) { once = true; QCoreApplication::instance()->installEventFilter(this); }")'
mutant events      $P 's.replace("if (isSecret(event->object() ?", "if (false && isSecret(event->object() ?")'
mutant field       $P 's.replace("if (iface && iface->isValid() && isSecret(iface->object())", "if (false && isSecret(iface->object())")'
mutant windows     $P 's.replace("if (item && item->window() == w)", "if (item)")'
mutant reveal      $P 's.replace("o->setProperty(kSecretMark, true);", "")'
mutant hints       $P 's.replace(" && !(hints & (Qt::ImhHiddenText | Qt::ImhSensitiveData))", "")'
mutant neverclosed src/services/system/SessionGuard.qml 's.replace("LockState.sealed !== false", "false")'
mutant neveropen   src/services/system/SessionGuard.qml 's.replace("LockState.sealed !== false", "true")'
mutant focus       src/windows/Lockscreen.qml 's.replace("Qt.callLater(content.keepFocus)", "")'
exit "$bad"
