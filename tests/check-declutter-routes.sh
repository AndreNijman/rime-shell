#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-declutter-routes.sh — Declutter shell turns things off, never a way in.
#
#  Every place in src/ that reads SettingsService.declutterShell, directly or
#  through a property bound from it, hides or turns off something. The rule is
#  that what it hides stays reachable. tests/declutter-routes.tsv names each
#  thing and the way that stays; tests/declutter-aliases.tsv lists the
#  properties bound from the setting. This check holds them to the source:
#
#   ALIASES    every property bound from declutterShell, or from another such
#              property, is listed in declutter-aliases.tsv (and nothing
#              listed there is gone)
#   MARKED     every line in src/ (QML and JS, but not SettingsService.qml,
#              which defines it) that reads declutterShell or uses one of
#              those properties carries `// declutter-route: <id>`
#   KNOWN      every marker's id is a row of the registry, and every row's id
#              is marked in each file it names
#   ROUTED     every row has a way that stays, which is one of:
#              - a keybind action in KeybindService._defaults WITH a default
#                key (an action that ships unbound reaches nobody), or
#              - a visible control whose literal is still in its file
#   BINDABLE   a named keybind action exists in KeybindService._defaults
#   VISIBLE    a named control's literal is still in its file
#
#  Static: runs on every CI runner. The behaviour behind the routes is
#  asserted by run-declutter-test.sh (the More menu row opens the panel) and
#  run-declutter-shell-test.sh (the keybind targets open their surfaces).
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

rows = {f[0]: dict(files=f[1].split(","), what=f[2], keybind=f[3], control=f[4])
        for f in tsv("declutter-routes.tsv", 5)}
listed_aliases = {(f[0], f[1]) for f in tsv("declutter-aliases.tsv", 2)}

# Every QML and JS file under src/, the setting's own definition aside.
sources = {}
for d, _, names in os.walk(os.path.join(root, "src")):
    for n in names:
        if n.endswith((".qml", ".js")):
            rel = os.path.relpath(os.path.join(d, n), root)
            if rel == "src/services/SettingsService.qml":
                continue
            with open(os.path.join(root, rel), encoding="utf-8") as fh:
                sources[rel] = fh.read().split("\n")

singletons = set()
for qd in ("src/qmldir", "src/nexus/qmldir"):
    try:
        with open(os.path.join(root, qd), encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r"\s*singleton\s+(\w+)\s+(\S+)", line)
                if m:
                    singletons.add((m.group(1), os.path.normpath(os.path.join(os.path.dirname(qd), m.group(2)))))
    except OSError:
        pass
singleton_of = {path: name for name, path in singletons}

def code(line):
    """The line without its comment and string literals."""
    t = re.sub(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'', '""', line)
    return t.split("//", 1)[0]

# Aliases, to a fixpoint: a property of any type whose binding reads the
# setting itself, and a BOOL property whose binding reads another alias (a
# switch derived from the setting: NavPane.searching). A model or a number
# computed from an alias is data, not a switch; the lines that compute it are
# marked, its uses are not.
aliases = set()   # (file, name)
def reads(rel, text):
    if "declutterShell" in text:
        return True
    for af, an in aliases:
        if af == rel and re.search(rf"(?<![\w.])(?:root\.)?{an}\b", text):
            return True
        s = singleton_of.get(af)
        if s and re.search(rf"\b{s}\.{an}\b", text):
            return True
    return False
changed = True
while changed:
    changed = False
    for rel, lines in sources.items():
        for line in lines:
            c = code(line)
            m = re.match(r"\s*(?:readonly\s+)?property\s+(\w+)\s+(\w+)\s*:(.*)", c)
            if not m or (rel, m.group(2)) in aliases:
                continue
            direct = "declutterShell" in m.group(3)
            if direct or (m.group(1) == "bool" and reads(rel, m.group(3))):
                m = (None, None, m.group(2))
                aliases.add((rel, m[2])); changed = True
missing = sorted(aliases - listed_aliases)
gone = sorted(listed_aliases - aliases)
if missing or gone:
    bad("ALIASES: every property bound from declutterShell is listed",
        f"not in tests/declutter-aliases.tsv: {missing}; listed but not found: {gone}")
else:
    ok(f"ALIASES: every property bound from declutterShell is listed ({len(aliases)})")

marked = {}
unmarked = []
for rel, lines in sources.items():
    for n, line in enumerate(lines, 1):
        if not reads(rel, code(line)):
            continue
        m = re.search(r"//\s*declutter-route:\s*([\w-]+)", line)
        if m:
            marked.setdefault(m.group(1), set()).add(rel)
        else:
            unmarked.append(f"{rel}:{n}: {line.strip()}")
if unmarked:
    bad("MARKED: every read of the setting in src/ names its route", "\n        ".join(unmarked))
else:
    ok(f"MARKED: every read of the setting in src/ names its route ({len(marked)} ids)")

unknown = sorted(set(marked) - set(rows))
unused = sorted(f"{i} in {f}" for i, r in rows.items() for f in r["files"] if f not in marked.get(i, set()))
if unknown or unused:
    bad("KNOWN: markers and registry rows match", f"marked but not in the registry: {unknown}; in the registry but not marked: {unused}")
else:
    ok(f"KNOWN: markers and registry rows match ({len(rows)} rows)")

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

print(f"declutter-routes: passed={passed} failed={failed}")
sys.exit(1 if failed else 0)
PY
