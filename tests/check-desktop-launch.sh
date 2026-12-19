#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check-desktop-launch.sh — src/scripts/desktop-launch.sh starts an entry on
#  the discrete GPU exactly when its desktop file asks, and otherwise runs the
#  command untouched.
#
#  The GPU is a stub: `switcherooctl` here records its argv and exports the one
#  variable the real one would on katana, then execs. The program is a recorder
#  that writes down its argv and whether that variable reached it. So "was it
#  offloaded" is graded on the launched process's own environment, the same
#  signal the Mesa/NVIDIA loaders read, not on which branch the script took.
#
#  A program that is not on PATH is told to the person (a stub notify-send
#  records it) and to the journal (a stub logger), instead of an exec that fails
#  where nobody sees it.
#
#  No compositor, no GPU, no D-Bus. Runs anywhere bash does.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
script="${DESKTOP_LAUNCH:-$root/src/scripts/desktop-launch.sh}"

w="$(mktemp -d)"
trap 'rm -rf "$w"' EXIT

pass=0; fail=0
ok()  { printf '  PASS  %s\n' "$1"; pass=$((pass+1)); }
bad() { printf '  FAIL  %s\n' "$1"; fail=$((fail+1)); }

mkdir -p "$w/bin" "$w/home/applications" "$w/sys/applications/vendor" "$w/out"

cat > "$w/bin/switcherooctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$OUT/switcheroo.calls"
[ "$1" = "launch" ] && shift
export __NV_PRIME_RENDER_OFFLOAD=1
exec "$@"
STUB
cat > "$w/bin/probe" <<'REC'
#!/usr/bin/env bash
tag="$1"; shift
{
    printf 'prime=%s\n' "${__NV_PRIME_RENDER_OFFLOAD:-}"
    printf 'argc=%s\n' "$#"
    for a in "$@"; do printf 'arg=%s\n' "$a"; done
} > "$OUT/$tag"
REC
# Stands in for /usr/bin/steam: records like probe, into $OUT/steam.last.
cat > "$w/bin/steam" <<'REC'
#!/usr/bin/env bash
{
    printf 'prime=%s\n' "${__NV_PRIME_RENDER_OFFLOAD:-}"
    for a in "$@"; do printf 'arg=%s\n' "$a"; done
} > "$OUT/steam.last"
REC
# The notification and the journal line a launch that cannot start leaves.
cat > "$w/bin/notify-send" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$OUT/notify.calls"
STUB
cat > "$w/bin/logger" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$OUT/logger.calls"
STUB
chmod +x "$w/bin/switcherooctl" "$w/bin/probe" "$w/bin/steam" "$w/bin/notify-send" "$w/bin/logger"

entry() {  # entry <dir> <file-id> <body…>
    local d="$1" f="$2"; shift 2
    { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=probe %s\n' "$f" "$f"
      printf '%s\n' "$@"; } > "$d/$f.desktop"
}
H="$w/home/applications"; S="$w/sys/applications"
entry "$H" wants-dgpu    'PrefersNonDefaultGPU=true'
entry "$H" says-false    'PrefersNonDefaultGPU=false'
entry "$H" no-key
entry "$H" kde-only      'X-KDE-RunOnDiscreteGpu=true'
entry "$H" std-wins      'PrefersNonDefaultGPU=false' 'X-KDE-RunOnDiscreteGpu=true'
entry "$H" spaced        'PrefersNonDefaultGPU = true  '
entry "$H" shadowed      'PrefersNonDefaultGPU=false'
entry "$S" shadowed      'PrefersNonDefaultGPU=true'
entry "$S" system-only   'PrefersNonDefaultGPU=true'
entry "$S/vendor" app    'PrefersNonDefaultGPU=true'
printf '[Desktop Entry]\r\nType=Application\r\nName=crlf\r\nExec=probe crlf\r\nPrefersNonDefaultGPU=true\r\n' \
    > "$H/crlf.desktop"
# Steam's own entry, as /usr/share/applications/steam.desktop ships it, and the
# shortcuts Steam writes for a game, which state no GPU.
printf '[Desktop Entry]\nType=Application\nName=Steam\nExec=steam %%U\nPrefersNonDefaultGPU=true\n' \
    > "$S/steam.desktop"
printf '[Desktop Entry]\nType=Application\nName=tModLoader\nExec=steam steam://rungameid/1281930\n' \
    > "$H/tModLoader.desktop"
printf '[Desktop Entry]\nType=Application\nName=g\nExec=steam steam://rungameid/1\nPrefersNonDefaultGPU=false\n' \
    > "$H/game-says-false.desktop"
mkdir -p "$w/sys2/applications"
printf '[Desktop Entry]\nType=Application\nName=Steam\nExec=steam %%U\n' > "$w/sys2/applications/steam.desktop"
{ printf '[Desktop Entry]\nType=Application\nName=action\nExec=probe action-key\n\n'
  printf '[Desktop Action big]\nName=Big\nExec=probe x\nPrefersNonDefaultGPU=true\n'; } \
    > "$H/action-key.desktop"

run() {  # run <id> <argv…>   (PATH carries the stub)
    OUT="$w/out" PATH="$w/bin:/usr/bin:/bin" \
    XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys" \
        bash "$script" "$@"
}
prime() { sed -n 's/^prime=//p' "$w/out/$1" 2>/dev/null; }
calls() { grep -c . "$w/out/switcheroo.calls" 2>/dev/null || echo 0; }

expect() {  # expect <id> <tag> <want-prime: 1|""> <description>
    local id="$1" tag="$2" want="$3" what="$4" before
    before="$(calls)"
    run "$id" -- probe "$tag"
    if [ ! -f "$w/out/$tag" ]; then bad "$what (the program never ran)"; return; fi
    if [ "$(prime "$tag")" = "$want" ]; then ok "$what"; else
        bad "$what (prime='$(prime "$tag")', wanted '$want')"; fi
    local grew=$(( $(calls) - before ))
    if [ -n "$want" ] && [ "$grew" -ne 1 ]; then bad "$what: switcherooctl called $grew times"; fi
    if [ -z "$want" ] && [ "$grew" -ne 0 ]; then bad "$what: switcherooctl was called"; fi
}

echo "── which entries go to the discrete GPU ──"
expect wants-dgpu   wants-dgpu   1  "PrefersNonDefaultGPU=true is offloaded"
expect says-false   says-false   "" "PrefersNonDefaultGPU=false is not"
expect no-key       no-key       "" "an entry without the key is not"
expect kde-only     kde-only     1  "the older X-KDE-RunOnDiscreteGpu=true is honoured"
expect std-wins     std-wins     "" "the standard key wins over the KDE one"
expect spaced       spaced       1  "whitespace around = and after the value is ignored"
expect crlf         crlf         1  "a CRLF file is read"
expect action-key   action-key   "" "the key inside a [Desktop Action] group does not count"
expect shadowed     shadowed     "" "XDG_DATA_HOME shadows XDG_DATA_DIRS, as the spec orders it"
expect system-only  system-only  1  "an entry found only in XDG_DATA_DIRS is read"
expect vendor-app   vendor-app   1  "id vendor-app resolves to applications/vendor/app.desktop"
expect wants-dgpu.desktop dotted 1  "an id given with its .desktop suffix still resolves"
expect no-such-id   unknown      "" "an id with no file still launches, untouched"

echo
echo "── game shortcuts follow Steam's own entry ──"
steam_prime() { sed -n 's/^prime=//p' "$w/out/steam.last" 2>/dev/null; }
steam_case() {  # steam_case <want-prime> <description> <run args…>
    local want="$1" what="$2"; shift 2
    rm -f "$w/out/steam.last"
    "$@"
    if [ ! -f "$w/out/steam.last" ]; then bad "$what (Steam never ran)"; return; fi
    if [ "$(steam_prime)" = "$want" ]; then ok "$what"; else
        bad "$what (prime='$(steam_prime)', wanted '$want')"; fi
}
steam_case 1  "a shortcut running 'steam steam://rungameid/…' with no key is offloaded (katana 09-30)" \
    run tModLoader -- steam steam://rungameid/1281930
if grep -qx 'arg=steam://rungameid/1281930' "$w/out/steam.last"; then
    ok "the steam:// URL reaches Steam unchanged"; else bad "the steam:// URL reaches Steam unchanged"; fi
steam_case 1  "Steam given by its full path counts as Steam" \
    run tModLoader -- "$w/bin/steam" steam://rungameid/1281930
steam_case "" "a shortcut that says PrefersNonDefaultGPU=false keeps its own answer" \
    run game-says-false -- steam steam://rungameid/1
steam_case "" "no answer from Steam's entry means no offload" \
    env OUT="$w/out" PATH="$w/bin:/usr/bin:/bin" XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys2" \
        bash "$script" tModLoader -- steam steam://rungameid/1281930
rm -f "$w/out/viaurl"
run no-key -- probe viaurl steam://rungameid/1
if [ "$(prime viaurl)" = "1" ]; then ok "any program handed a steam:// URL is offloaded too"
else bad "any program handed a steam:// URL is offloaded too (prime='$(prime viaurl)')"; fi
rm -f "$w/out/plainword"
run no-key -- probe plainword steam
if [ "$(prime plainword)" = "" ]; then ok "the bare word 'steam' as an argument is not a Steam launch"
else bad "the bare word 'steam' as an argument is not a Steam launch"; fi

echo
echo "── the argv arrives intact ──"
run wants-dgpu -- probe argv "a b" '$HOME' '*'
if [ "$(sed -n 's/^argc=//p' "$w/out/argv")" = "3" ] \
   && grep -qx 'arg=a b' "$w/out/argv" && grep -qx 'arg=$HOME' "$w/out/argv" \
   && grep -qx 'arg=\*' "$w/out/argv"; then
    ok "spaces, \$ and globs reach the program as-is through switcherooctl"
else bad "spaces, \$ and globs reach the program as-is through switcherooctl"; sed 's/^/        /' "$w/out/argv"; fi
if tail -n1 "$w/out/switcheroo.calls" | grep -q '^launch probe argv'; then
    ok "switcherooctl is handed 'launch <argv>' with no '--' it would exec"
else bad "switcherooctl is handed 'launch <argv>' with no '--' it would exec"; tail -n1 "$w/out/switcheroo.calls"; fi

echo
echo "── a machine without switcherooctl ──"
before="$(calls)"
OUT="$w/out" PATH="/usr/bin:/bin" XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys" \
    bash "$script" wants-dgpu -- "$w/bin/probe" nosw
if [ -f "$w/out/nosw" ] && [ -z "$(prime nosw)" ] && [ "$(calls)" = "$before" ]; then
    ok "PrefersNonDefaultGPU=true still launches, unoffloaded"
else bad "PrefersNonDefaultGPU=true still launches, unoffloaded"; fi

echo
echo "── refusals ──"
if run wants-dgpu -- 2>/dev/null; then bad "no command is refused"; else
    [ $? -eq 2 ] && ok "no command is refused with status 2" || bad "no command is refused with status 2"; fi

echo
echo "── a program that is not on PATH is said, not swallowed ──"
if [ -e "$w/out/notify.calls" ] || [ -e "$w/out/logger.calls" ]; then
    bad "no launch above notified or logged (they all found their program)"
else ok "no launch above notified or logged (they all found their program)"; fi
printf '[Desktop Entry]\nType=Application\nName=Claude\nExec=rime-not-installed %%U\nPrefersNonDefaultGPU=true\n' \
    > "$H/com.example.Missing.desktop"
before="$(calls)"
rc=0; err="$(run com.example.Missing -- rime-not-installed 2>&1 >/dev/null)" || rc=$?
[ "$rc" -eq 127 ] && ok "the launch exits 127" || bad "the launch exits 127 (got $rc)"
[ "$(calls)" = "$before" ] && ok "switcherooctl is not asked to run it" || bad "switcherooctl is not asked to run it"
if [ "$(grep -c . "$w/out/notify.calls" 2>/dev/null)" = 1 ] \
   && grep -qF -- "-a Rime Shell -i dialog-error -- Could not open Claude 'rime-not-installed' was not found on this session's PATH." \
        "$w/out/notify.calls"; then
    ok "one notification names the entry (its Name=) and the program"
else bad "one notification names the entry (its Name=) and the program"; sed 's/^/        /' "$w/out/notify.calls" 2>/dev/null; fi
if grep -qF "desktop-launch: cannot open 'com.example.Missing': 'rime-not-installed' was not found on this session's PATH ($w/bin:/usr/bin:/bin)" \
        "$w/out/logger.calls" 2>/dev/null && grep -q '^-t rime-shell -p user.warning -- ' "$w/out/logger.calls"; then
    ok "the journal line names the id, the program and the PATH it was looked up in"
else bad "the journal line names the id, the program and the PATH"; sed 's/^/        /' "$w/out/logger.calls" 2>/dev/null; fi
grep -qF "cannot open 'com.example.Missing'" <<<"$err" && ok "stderr says it too" || bad "stderr says it too ($err)"
rm -f "$w/out/notify.calls" "$w/out/logger.calls"
run no-such-id -- rime-not-installed 2>/dev/null
grep -qF -- "Could not open no-such-id " "$w/out/notify.calls" 2>/dev/null \
    && ok "with no desktop file, the notification names the id" || bad "with no desktop file, the notification names the id"
rm -f "$w/out/notify.calls" "$w/out/logger.calls"
rm -f "$w/out/abs"
run no-key -- "$w/bin/probe" abs
[ -f "$w/out/abs" ] && [ ! -e "$w/out/notify.calls" ] && ok "a program given by its full path is found" \
    || bad "a program given by its full path is found"

mutant3="$w/mutant3.sh"
sed 's/^if ! command -v -- "\$1" >\/dev\/null 2>&1; then$/if false; then/' "$script" > "$mutant3"
if cmp -s "$script" "$mutant3"; then
    bad "the not-found mutation applied (the check line moved; update the sed)"
else
    OUT="$w/out" PATH="$w/bin:/usr/bin:/bin" XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys" \
        bash "$mutant3" com.example.Missing -- rime-not-installed 2>/dev/null
    if [ ! -e "$w/out/notify.calls" ]; then ok "a launcher without the check is caught (nothing tells the person)"
    else bad "a launcher without the check is caught (nothing tells the person)"; fi
fi

echo
echo "── the suite fails against a launcher that ignores the key ──"
mutant="$w/mutant.sh"
sed 's/^    exec switcherooctl launch "\$@"$/    exec "$@"/' "$script" > "$mutant"
if cmp -s "$script" "$mutant"; then
    bad "the mutation applied (the exec line moved; update the sed)"
else
    rm -f "$w/out/wants-dgpu"
    OUT="$w/out" PATH="$w/bin:/usr/bin:/bin" XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys" \
        bash "$mutant" wants-dgpu -- probe wants-dgpu
    if [ "$(prime wants-dgpu)" = "" ]; then ok "the mutant is caught by the first check"
    else bad "the mutant is caught by the first check"; fi
fi


mutant2="$w/mutant2.sh"
sed 's/^if \[ -z "\$want" \] && runs_steam "\$@"; then$/if false; then/' "$script" > "$mutant2"
if cmp -s "$script" "$mutant2"; then
    bad "the Steam mutation applied (the runs_steam line moved; update the sed)"
else
    rm -f "$w/out/steam.last"
    OUT="$w/out" PATH="$w/bin:/usr/bin:/bin" XDG_DATA_HOME="$w/home" XDG_DATA_DIRS="$w/sys" \
        bash "$mutant2" tModLoader -- steam steam://rungameid/1281930
    if [ "$(steam_prime)" = "" ]; then ok "a launcher without the Steam rule is caught (Steam starts on the iGPU)"
    else bad "a launcher without the Steam rule is caught (Steam starts on the iGPU)"; fi
fi

echo
# The launch is announced to the compositor before the program is started:
# on Hyprland that is the rime-launch event rime ui hypr-boost boosts on. Its
# order inside launch() is what matters, so the two lines are compared by
# position in the function, comments left out.
exec_qml="$root/src/services/DesktopExec.qml"
body="$(sed -n '/^    function launch(entry) {/,/^    }/p' "$exec_qml" | grep -v '^[[:space:]]*//')"
ann="$(grep -n 'CompositorService.announceLaunch()' <<<"$body" | head -n1 | cut -d: -f1)"
ex="$(grep -n 'Quickshell.execDetached\|entry.execute()' <<<"$body" | head -n1 | cut -d: -f1)"
[ -n "$ann" ] && [ -n "$ex" ] && [ "$ann" -lt "$ex" ] \
    && ok "DesktopExec.launch announces the launch before it starts anything" \
    || bad "DesktopExec.launch announces the launch before it starts anything (announce at ${ann:-none}, first start at ${ex:-none})"

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
