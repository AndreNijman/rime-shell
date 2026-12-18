#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-declutter-routes.sh — Declutter shell turns things off, never a way in.
#
#  With the setting on, the frame's click zones and the bar's hidden gestures
#  do nothing (src/windows/Border.qml, src/modules/Left|Right). The rule is
#  that what each of them did stays reachable. tests/declutter-routes.tsv names
#  every one and the way that stays; this check holds the two together:
#
#   MARKED     every line in the frame and the bar's side modules that reads
#              SettingsService.declutterShell carries `// declutter-route: <id>`
#   KNOWN      every marker's id is a row of the registry, and every row's id
#              is marked in its own file
#   ROUTED     every row names a keybind action or a visible control
#   BINDABLE   a named keybind action is in KeybindService._defaults, so it is
#              listed in Settings → Keybinds and on the shortcut sheet
#   VISIBLE    a named control's literal is still in its file
#
#  Static: runs on every CI runner. The behaviour behind the routes is
#  asserted by run-declutter-test.sh (the More menu row opens the panel) and
#  run-declutter-shell-test.sh (the keybind targets open their surfaces).
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec python3 - "$root" <<'PY'
import os, re, sys, glob
root = sys.argv[1]
passed = failed = 0
def ok(m):
    global passed; passed += 1; print(f"  PASS  {m}")
def bad(m, why):
    global failed; failed += 1; print(f"  FAIL  {m}\n        {why}")

rows = {}
with open(os.path.join(root, "tests/declutter-routes.tsv"), encoding="utf-8") as fh:
    for line in fh:
        if not line.strip() or line.startswith("#"):
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) != 5:
            bad("registry row has five columns", repr(line)); continue
        rows[f[0]] = dict(file=f[1], what=f[2], keybind=f[3], control=f[4])

files = [os.path.join(root, "src/windows/Border.qml")]
for side in ("Left", "Right"):
    files += sorted(glob.glob(os.path.join(root, f"src/modules/{side}/*.qml")))

marked = {}
unmarked = []
for path in files:
    rel = os.path.relpath(path, root)
    with open(path, encoding="utf-8") as fh:
        for n, line in enumerate(fh, 1):
            if "declutterShell" not in line or line.lstrip().startswith("//"):
                continue
            m = re.search(r"//\s*declutter-route:\s*([\w-]+)", line)
            if m:
                marked.setdefault(m.group(1), set()).add(rel)
            else:
                unmarked.append(f"{rel}:{n}: {line.strip()}")
if unmarked:
    bad("MARKED: every gate on the frame and the bar names its route", "\n        ".join(unmarked))
else:
    ok(f"MARKED: every gate on the frame and the bar names its route ({sum(len(v) for v in marked.values())} files, {len(marked)} ids)")

unknown = sorted(set(marked) - set(rows))
unused = sorted(i for i, r in rows.items() if r["file"] not in marked.get(i, set()))
if unknown or unused:
    bad("KNOWN: markers and registry rows match", f"marked but not in the registry: {unknown}; in the registry but not marked in its file: {unused}")
else:
    ok(f"KNOWN: markers and registry rows match ({len(rows)} rows)")

with open(os.path.join(root, "src/services/config_tab/KeybindService.qml"), encoding="utf-8") as fh:
    ks = fh.read()
defaults = set(re.findall(r'^\s*"([\w-]+)":\s*\{\s*mods:', ks, re.M))
if not defaults:
    bad("the keybind table was read", "no entries found in KeybindService._defaults")
for i, r in sorted(rows.items()):
    kb = r["keybind"] if r["keybind"] != "-" else ""
    ctl = r["control"] if r["control"] != "-" else ""
    if not kb and not ctl:
        bad(f"ROUTED: {i} ({r['what']}) has a way that stays", "neither a keybind action nor a visible control")
        continue
    ok(f"ROUTED: {i} has a way that stays ({', '.join(x for x in (kb, ctl) if x)})")
    if kb:
        (ok if kb in defaults else lambda m: bad(m, "not in KeybindService._defaults"))(
            f"BINDABLE: {i} → {kb} is a keybind action")
    if ctl:
        cf, _, lit = ctl.partition(":")
        try:
            with open(os.path.join(root, cf), encoding="utf-8") as fh:
                there = lit in fh.read()
        except OSError:
            there = False
        (ok if there else lambda m: bad(m, f"'{lit}' is not in {cf}"))(f"VISIBLE: {i} → {cf}")

print(f"declutter-routes: passed={passed} failed={failed}")
sys.exit(1 if failed else 0)
PY
