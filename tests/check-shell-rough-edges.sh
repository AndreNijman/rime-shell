#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-shell-rough-edges.sh — controls that did nothing, and the things that
#  were simply wrong next to them, stay fixed.
#
#  Static: it reads the shipped QML and JS, so it runs on every CI runner,
#  including the ones with no compositor where the behavioural half
#  (tests/run-rough-edges-test.sh) skips. One rule per fix:
#
#   NO-DEAD-BAR  no settings page offers a control for `barEnabled`, which
#                nothing that draws reads (the top bar is always shown). The
#                key itself stays in SettingsService: settings.json files and
#                the tools that write them name it.
#   NO-DEAD-HOVER  the hover flags that only the removed strip hovers wrote
#                (and nothing read) stay gone, with the two unused popup
#                components and the power menu's two pages that no control
#                could ever open.
#   DND-HOME     Do Not Disturb and the notification history live with the
#                shell's behaviour (Layout & Behavior), not under Data &
#                Storage, and the settings search still finds them there.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

out="$(python3 - <<'PY'
import re, pathlib
root = pathlib.Path(".")

def code(p):
    """The file with // comments removed; string literals kept."""
    out = []
    for line in (root / p).read_text().split("\n"):
        # Cut at a // that is not inside a string (good enough for QML here:
        # the rules below never need a // inside a literal).
        q = None
        cut = len(line)
        for i, ch in enumerate(line):
            if q:
                if ch == q and line[i - 1] != "\\":
                    q = None
            elif ch in "\"'":
                q = ch
            elif line.startswith("//", i):
                cut = i
                break
        out.append(line[:cut])
    return "\n".join(out)

def verdict(rule, good, detail=""):
    print(rule, "PASS" if good else "FAIL", detail)

# ── NO-DEAD-BAR ──────────────────────────────────────────────────────────────
pages = sorted((root / "src/services/config_tab/pages").glob("*.qml"))
writers = [p.name for p in pages if re.search(r'barEnabled', code(p.relative_to(root)))]
svc = code("src/services/SettingsService.qml")
verdict("NO-DEAD-BAR", not writers and re.search(r'property bool barEnabled', svc) is not None,
        "pages naming barEnabled: " + str(writers))

# ── DND-HOME ─────────────────────────────────────────────────────────────────
layout = code("src/services/config_tab/pages/LayoutPage.qml")
data = code("src/services/config_tab/pages/DataPage.qml")
search = code("src/services/search.js")
row = re.search(r'\{\s*page:\s*"(\w+)",\s*name:\s*"Do Not Disturb",\s*keywords:\s*"([^"]*)"', search)
verdict("DND-HOME",
        "ShellState.dnd = v" in layout and "dismissAll" in layout
        and "ShellState.dnd" not in data and "dismissAll" not in data
        and row is not None and row.group(1) == "layout" and "dnd" in row.group(2).split(),
        "search row: " + (row.group(0) if row else "none"))

# ── NO-DEAD-HOVER ────────────────────────────────────────────────────────────
popups = code("src/state/Popups.qml")
dead = [n for n in ("archMenuTriggerHovered", "audioTriggerHovered", "networkTriggerHovered",
                    "notificationsTriggerHovered", "wallpaperTriggerHovered") if n in popups]
gone = [f for f in ("src/components/PopupSlide.qml", "src/shapes/PopupShape.qml") if (root / f).exists()]
arch = code("src/popups/ArchMenu.qml")
verdict("NO-DEAD-HOVER",
        not dead and not gone and '"performance"' not in arch and '"stats"' not in arch
        and "quickTriggerHovered" in popups,
        "flags " + ",".join(dead) + " files " + ",".join(gone))
PY
)"

pass=0; fail=0
while read -r rule res detail; do
    [ -n "$rule" ] || continue
    if [ "$res" = PASS ]; then
        echo "  ok   $rule"; pass=$((pass + 1))
    else
        echo "  FAIL $rule  $detail"; fail=$((fail + 1))
    fi
done <<<"$out"

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
