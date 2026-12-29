#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-layout-routes.sh — what the layout keeps out of sight stays reachable.
#
#  The Dashboard, the settings list and the bar show the common things and put
#  the rest one click or key away. tests/layout-routes.tsv names each thing that
#  is not on show and the way to it. This check holds the list to the source:
#
#   ROUTED     every row has a way, which is one of:
#              - a keybind action in KeybindService._defaults WITH a default
#                key (an action that ships unbound reaches nobody), or
#              - a visible control whose literal is still in its file
#   BINDABLE   a named keybind action exists in KeybindService._defaults
#   VISIBLE    a named control's literal is still in its file
#
#  Static: runs on every CI runner. The behaviour behind the routes is
#  asserted by run-layout-test.sh (the More menu row opens the panel) and
#  run-layout-shell-test.sh (the keybind targets open their surfaces).
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec python3 - "$root" <<'PY'
import os, re, sys
root = sys.argv[1]
passed = failed = 0
def ok(m):
    global passed; passed += 1; print(f"  PASS  {m}")
def bad(m, why):
    global failed; failed += 1; print(f"  FAIL  {m}\n        {why}")

def tsv(name, cols):
    out = []
    with open(os.path.join(root, "tests", name), encoding="utf-8") as fh:
        for line in fh:
            if not line.strip() or line.startswith("#"):
                continue
            f = line.rstrip("\n").split("\t")
            if len(f) != cols:
                bad(f"{name}: a row has {cols} columns", repr(line)); continue
            out.append(f)
    return out

rows = {f[0]: dict(what=f[1], keybind=f[2], control=f[3]) for f in tsv("layout-routes.tsv", 4)}

with open(os.path.join(root, "src/services/config_tab/KeybindService.qml"), encoding="utf-8") as fh:
    ks = fh.read()
start = ks.index("_defaults"); end = ks.find("\n    })", start)
defaults = {}
for m in re.finditer(r'"([\w-]+)":\s*\{([^}]*)\}', ks[start:end]):
    k = re.search(r'\bkey:\s*"([^"]*)"', m.group(2))
    defaults[m.group(1)] = k.group(1) if k else ""
if not defaults:
    bad("the keybind table was read", "no entries found in KeybindService._defaults")
for i, r in sorted(rows.items()):
    kb = r["keybind"] if r["keybind"] != "-" else ""
    ctl = r["control"] if r["control"] != "-" else ""
    bound = bool(kb) and defaults.get(kb, "") != ""
    seen = False
    if ctl:
        cf, _, lit = ctl.partition(":")
        try:
            with open(os.path.join(root, cf), encoding="utf-8") as fh:
                seen = lit in fh.read()
        except OSError:
            seen = False
        (ok if seen else lambda m: bad(m, f"'{lit}' is not in {cf}"))(f"VISIBLE: {i} → {cf}")
    if kb:
        (ok if kb in defaults else lambda m: bad(m, "not in KeybindService._defaults"))(
            f"BINDABLE: {i} → {kb} is a keybind action")
    if bound or seen:
        ok(f"ROUTED: {i} has a way that stays ({', '.join(x for x in ((kb + ' (bound)') if bound else '', ctl if seen else '') if x)})")
    else:
        bad(f"ROUTED: {i} ({r['what']}) has a way that stays",
            "no keybind action with a default key, and no visible control" + (f" ({kb} ships unbound)" if kb in defaults else ""))

print(f"layout-routes: passed={passed} failed={failed}")
sys.exit(1 if failed else 0)
PY
