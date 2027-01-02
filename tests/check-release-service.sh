#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-release-service.sh — after an update the Shell shows what that
#  release changed once, and only once its notes are here (src/services/ReleaseService.qml).
#
#  In a window of the shell's own (ReleaseNotesService), never the browser.
#  rimeos.com master spec §7. The decisions are release.js (node
#  tests/release-test.js); the service end to end is run-release-service-test.
#  These are the properties a later edit would break without either noticing:
#
#   ONCE      it is started once, from shell.qml's start-up scope, never inside
#             the per-screen Variants (one per monitor = asked once per monitor)
#   HELD      the window is only ever opened with the release's notes here; until
#             then it stays pending, and nothing opens the browser by itself
#   DETACHED  "On the web" opens the user's default browser: the opener is detached (setsid -f), so the browser does not die
#             with a shell restart, and it is the user's default browser
#   SETTLED   it decides only after SettingsService has read settings.json:
#             before that, a user who turned it off reads as on (measured)
#   SETTING   "Open what's new after an update" is a saved setting, default on,
#             with its switch on the Misc page's Updates section
#   ROLLBACK  booting an older release shows a notice and never the window
#   PRIVATE   the only network use is plain https GETs of rimeos.com's public
#             files by ReleaseNotesService: no data is sent (no POST, no upload
#             flags) — spec §7.5 "No state is uploaded"
#
#  Each rule is mutated on a copy to prove it can fail.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fail=$((fail + 1)); }

check_tree() {   # check_tree <root> — "RULE PASS|FAIL detail" per rule
    python3 - "$1" <<'PY'
import re, sys, pathlib
root = pathlib.Path(sys.argv[1])
def code(p):
    return "\n".join(l.split("//", 1)[0] for l in (root / p).read_text().split("\n"))
def code_all(p):   # with what follows // in an address
    return "\n".join(l for l in (root / p).read_text().split("\n") if not l.strip().startswith("//"))
def verdict(rule, good, detail=""):
    print(rule, "PASS" if good else "FAIL", detail)

sh = code("shell.qml")
ref = re.search(r'property var _release\s*:\s*ReleaseService', sh)
var = sh.find("Variants {")
verdict("ONCE", bool(ref) and var > 0 and ref.start() < var and sh.count("ReleaseService") == 1,
        "referenced %d time(s), before the Variants: %s" % (sh.count("ReleaseService"), bool(ref) and ref.start() < var))

rs = code("src/services/ReleaseService.qml")
show = re.search(r'function _show\([^)]*\)\s*\{(.*?)\n    \}', rs, re.S)
p = show.group(1) if show else ""
autos = len(re.findall(r'ReleaseNotesService\.show\([^)]*true\)', rs))
verdict("HELD", re.search(r'if \(ReleaseNotesService\.has\(root\.booted\.id\)[^{]*&& ReleaseNotesService\.show\(url, "", true\)\)', p, re.S) is not None
        and autos == 1 and len(re.findall(r'_openArgv\(', rs)) == 2,
        "opened by itself in %d place(s)" % autos)

verdict("DETACHED", 'setsid -f' in rs and '/usr/libexec/rime-open-browser' in rs, "opener launch")

ck = re.search(r'function check\(\)\s*\{(.*?)\n    \}', rs, re.S)
verdict("SETTLED", bool(ck) and re.search(r'if\s*\(\s*!SettingsService\._loaded\s*\)', ck.group(1)) is not None
        and "on_LoadedChanged" in rs, "check() waits for the settings file")

st = code("src/services/SettingsService.qml")
misc = code("src/services/config_tab/pages/MiscPage.qml")
verdict("SETTING", re.search(r'property bool\s+openReleaseNotes\s*:\s*true', st) is not None
        and re.search(r'openReleaseNotes\s*:\s*true', re.search(r'_defaults\s*:\s*\(\{(.*?)\}\)', st, re.S).group(1)) is not None
        and '"openReleaseNotes"' in re.search(r'_keys\s*:\s*\[(.*?)\]', st, re.S).group(1)
        and re.search(r'checked\s*:\s*SettingsService\.openReleaseNotes', misc) is not None,
        "setting + switch")

dec = re.search(r'function _decide\(\)\s*\{(.*?)\n    \}', rs, re.S)
d = dec.group(1) if dec else ""
rb = re.search(r'if \(d\.action === "rollback"\)\s*\{(.*?)\}', d, re.S)
verdict("ROLLBACK", bool(rb) and "_show" not in rb.group(1) and "ReleaseNotesService" not in rb.group(1)
        and "_notify(" in rb.group(1), "rollback branch")

ns = code_all("src/services/ReleaseNotesService.qml")
verdict("PRIVATE", not re.search(r'"(curl|wget|http)', rs) and ns.count('"curl"') == 1 and '"--proto", "=https"' in ns
        and 'site: "https://rimeos.com/updates"' in ns and not re.search(r'"(wget|-d|--data[^"]*|-F|--form|-T|--upload-file|-X)"', ns),
        "network use")
PY
}

label() {
    case "$1" in
        ONCE)     echo "started once, outside the per-screen Variants" ;;
        HELD)     echo "the window opens by itself only with the notes here" ;;
        DETACHED) echo "the default browser, detached from the shell" ;;
        SETTLED)  echo "it decides only once the settings file has been read" ;;
        SETTING)  echo "\"Open what's new after an update\" is a saved setting, default on, with its switch" ;;
        ROLLBACK) echo "a rollback gets a notice, never the window" ;;
        PRIVATE)  echo "the only network use is GETs of public files; nothing is sent" ;;
    esac
}

echo "── the release service ──"
verdicts="$(check_tree .)"
while read -r rule verdict detail; do
    [ -n "$rule" ] || continue
    if [ "$verdict" = PASS ]; then ok "$(label "$rule")"; else bad "$(label "$rule") — $detail"; fi
done <<<"$verdicts"
[ "$(grep -c . <<<"$verdicts")" -eq 7 ] && ok "all seven rules were evaluated" || bad "expected seven verdicts, got: $verdicts"

echo "── self-test: can these checks fail? ──"
MW="$(mktemp -d)"; trap 'rm -rf "$MW"' EXIT INT TERM
mutant() {   # mutant <label> <file> <old> <new> <rule that must FAIL>
    rm -rf "$MW/t"; mkdir -p "$MW/t"; cp -r src "$MW/t/src"; cp shell.qml "$MW/t/"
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
mutant "a second reference inside the per-screen Variants" shell.qml \
    'Variants {' $'Variants {\n                property var _again: ReleaseService' ONCE
mutant "opening without the notes" src/services/ReleaseService.qml \
    'ReleaseNotesService.has(root.booted.id) && ' '' HELD
mutant "a launch the shell owns" src/services/ReleaseService.qml \
    'setsid -f \"$h\" \"$2\"' '\"$h\" \"$2\"' DETACHED
mutant "deciding before the settings are read" src/services/ReleaseService.qml \
    'if (!SettingsService._loaded) { root._wantCheck = true; return }' '' SETTLED
mutant "the setting off by default" src/services/SettingsService.qml \
    'property bool   openReleaseNotes:   true' 'property bool   openReleaseNotes:   false' SETTING
mutant "a rollback that opens the window" src/services/ReleaseService.qml \
    $'        if (d.action === "rollback") {\n' $'        if (d.action === "rollback") {\n            root._show(d.url, d.state)\n' ROLLBACK
mutant "a fetch that posts" src/services/ReleaseNotesService.qml \
    '"--compressed",' '"--compressed", "--data", "x",' PRIVATE

echo
echo "check-release-service: passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
