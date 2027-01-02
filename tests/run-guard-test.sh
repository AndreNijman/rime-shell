#!/usr/bin/env bash
# run-guard-test.sh: what other programs can learn from the Shell, and do in it,
# through the accessibility bus and `ipc call`, while the session is locked and
# while a password is typed. The real Shell on a private labwc, read over a
# private AT-SPI bus, with marked text behind the lock and a throwaway password
# checked by a PAM directory of this run's own. Nobody's account is asked.
#
#   RIME_GUARD_IMPORTS   where Rime.Guard was built (src/native/build-guard.sh);
#                        unset: the one QML_IMPORT_PATH already has
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
from="${GUARD_TREE:-$(cd "$here/.." && pwd)}"
# shellcheck source=tests/lib/headless.sh
. "$here/lib/headless.sh"
# shellcheck source=tests/lib/atspi.sh
. "$here/lib/atspi.sh"
for t in quickshell wtype dbus-monitor python3; do
    command -v "$t" >/dev/null || { echo "SKIP: no $t"; echo "run-guard-test: passed=0 failed=0"; exit 0; }
done
atspi_require || { echo "run-guard-test: passed=0 failed=0"; exit 0; }
# shellcheck disable=SC2329  # the trap calls it
cleanup() { atspi_cleanup; headless_cleanup; return 0; }
trap cleanup EXIT INT TERM
headless_begin
export QML_IMPORT_PATH="${RIME_GUARD_IMPORTS:+$RIME_GUARD_IMPORTS:}${QML_IMPORT_PATH:-}"

# logind and the power commands only write down that they were asked.
export GUARD_RAN="$HEADLESS_W/ran.log"; : > "$GUARD_RAN"
for n in loginctl busctl systemctl; do
    rm -f "$HEADLESS_W/bin/$n"
    # shellcheck disable=SC2016
    printf '#!/usr/bin/env bash\ncase "$*" in *poweroff*|*reboot*|*suspend*|*terminate*|*hibernate*) echo "%s $*" >> "$GUARD_RAN";; esac\nexit 0\n' "$n" > "$HEADLESS_W/bin/$n"
    chmod +x "$HEADLESS_W/bin/$n"
done
headless_start || { echo "SKIP: no compositor"; echo "run-guard-test: passed=0 failed=0"; exit 0; }
comp="$XDG_RUNTIME_DIR"
atspi_start || { echo "SKIP: no accessibility bus"; echo "run-guard-test: passed=0 failed=0"; exit 0; }
export XDG_RUNTIME_DIR="$comp" HEADLESS_W

# The tree, with that PAM directory, recorders for the power scripts, and a way
# to take the focus from the password field.
T="$HEADLESS_W/tree"; mkdir -p "$T/pam.d"
cp -r "$from/src" "$from"/*.qml "$T/"
cp "$here/guard-fields.qml" "$T/"
cat > "$T/pam.d/check-pw" <<CHECK
#!/bin/sh
pw="\$(head -c 512 | tr -d '\\000\\n')"
printf '%s\\n' "\$pw" >> "$T/pam.d/received"
sleep 0.2
[ "\$pw" = "\$(cat "$T/pam.d/right")" ]
CHECK
chmod +x "$T/pam.d/check-pw"; : > "$T/pam.d/received"
printf 'auth required pam_exec.so expose_authtok quiet %s\naccount required pam_permit.so\n' "$T/pam.d/check-pw" > "$T/pam.d/system-auth"
for s in PowerControl GfxSwitch; do
    # shellcheck disable=SC2016
    printf '#!/usr/bin/env bash\n[ "$1" = windows-check ] && exit 1\necho "%s $*" >> "$GUARD_RAN"\n' "$s" > "$T/src/scripts/$s.sh"
done
python3 - "$T/src/windows/Lockscreen.qml" "$T/pam.d" <<'PY' || exit 1
import sys
p, d = sys.argv[1:3]
s = open(p).read()
for old, new in (('config: "system-auth"\n', 'config: "system-auth"\n            configDirectory: "%s"\n' % d),
                 ("            id: content\n", '''            id: content
            Item { id: thief }
            IpcHandler { target: "thief"; function steal(): void { thief.forceActiveFocus() } }
''')):
    if s.count(old) != 1: sys.exit("Lockscreen.qml: not where it was: " + old)
    s = s.replace(old, new)
if "import Quickshell.Io" not in s: s = s.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
open(p, "w").write(s)
PY
# A tree from before the guard has no loader (GUARD_TREE, to see the difference).
[ -f "$T/src/services/system/GuardLoader.qml" ] || sed -i '/GuardLoader {/d; s/guard\.start()/{}/; /surfaceMade/d' "$T/guard-fields.qml"
timeout "${GUARD_TIMEOUT:-600}" python3 "$here/guard-probe.py" "$T" "$here"
rc=$?
[ "$rc" = 124 ] && echo "FAIL the probe did not finish"
[ -n "${GUARD_KEEP:-}" ] && cp "$HEADLESS_W"/*.log "$HEADLESS_W"/*.bus "$GUARD_KEEP/" 2>/dev/null
exit "$rc"
