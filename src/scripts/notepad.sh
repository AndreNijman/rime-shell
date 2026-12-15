#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  notepad.sh — the notepad's file and clipboard work (NotepadEditor.qml).
#
#  One short process per user action (a paste, a drop, Open, Save, Copy of a
#  picture) and per write of the note (at most one each 100 ms while it
#  changes); nothing runs while nothing changes. Every answer starts
#  with one line on stdout that src/services/notepad.js parses; `paste` of
#  text, `read-state` and `import-html` follow it with content.
#
#    probe <path>                    missing | dir | special | unreadable |
#                                    file <bytes> <binary 0|1>
#    exists <path>…                  one line per path: 1 or 0
#    store <dir> <path> <cap>        copy a picture into <dir> by content:
#                                    image <sha256>.<ext> <bytes> | big <bytes> | missing | error
#    paste <dir> <cap> <textcap> [<room 0|1>]
#                                    what the clipboard holds: files + the
#                                    uri-list | image … (as store) | text + the
#                                    text | big-text <bytes> | full (a picture,
#                                    with room 0: not stored)
#    copy-image <file> <mime>        put a stored picture on the clipboard
#    list <dir>                      "<mtime> <name>" for each file in <dir>
#    remove <dir> <name>…            delete stored pictures; any other name is refused
#    read-state <dir> <file>         make <dir> (0700), then: missing <copies>
#                                    <pictures> | error <reason> | ok <copies>
#                                    + the file. <copies>: kept unreadable
#                                    notes in <dir>; <pictures>: stored ones
#    keep-unreadable <file> [--empty]
#                                    copy <file>, byte for byte (--empty: an
#                                    empty marker), to a new
#                                    <file>.unreadable-<time>, keeping the
#                                    newest 5: ok <name> <copies> | error.
#                                    A copy already kept byte for byte is
#                                    named instead of making another
#    discard-unreadable <file>       delete every kept copy: ok <count>
#    sweep <dir> <file>              at the pad's start: import staging folders
#                                    and, older than an hour, temporary files
#                                    of killed writes: ok <count>
#    save-text <out> <new|replace|state> [<mode>] [<gen>]
#                                    stdin, as it is, to <out> (<mode>: octal,
#                                    instead of what the umask gives). `state`
#                                    is replace for the notepad's own state
#                                    file, whose JSON carries the generation of
#                                    the write ("gen", in its first 64 bytes):
#                                    when the file there has a generation at
#                                    least <gen> (a later write landed first,
#                                    such as the shell's synchronous write as
#                                    it quits), it stays, and this prints
#                                    `superseded <the file's generation>`. Replace through a symlink
#                                    writes the file it names, except someone
#                                    else's link in a sticky folder (/tmp),
#                                    which is refused, as the kernel's
#                                    protected_symlinks would.
#    save-html <dir> <out> <new|replace>
#                                    a page skeleton on stdin (notepad.js), each
#                                    `<@img <name>>` line written as that stored
#                                    picture's data. Both: ok <bytes> | exists | error <reason>
#    import-html <dir> <file> <cap> <total> <textcap> <maxpics>
#                                    a saved page's pictures decoded and checked
#                                    into a staging folder in <dir>, nothing
#                                    stored yet: ok <stage> + the page skeleton |
#                                    foreign | toobig <bytes> | big <bytes> |
#                                    total <bytes> | long <bytes> | many <n> |
#                                    bad | missing | error
#    import-commit <dir> <stage>     move a staged import's pictures into <dir>
#    import-drop <dir> <stage>       delete a staged import
#
#  A picture is copied, never moved, and named by its content, so the same
#  picture pasted twice is stored once and a note never depends on where the
#  original was. A picture is stored under the extension its first bytes
#  say, whatever its name or type claimed. Writes go to a temporary file in
#  the same directory, flushed to disk, renamed into place, and the directory
#  flushed after.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

STORED_RE='^[0-9a-f]{64}\.(png|jpg|jpeg|gif|webp|bmp)$'
# The first five lines of a page notepad.js writes (PAGE_HEAD there).
PAGE_HEAD='<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="generator" content="rime-notepad 1">'

# Move a finished temporary file into <dir> under its content's name and the
# extension its first bytes give. Not a picture by its bytes: "notimage".
commit_image() {   # commit_image <dir> <tmp>
    local dir="$1" tmp="$2" ext sum size
    ext="$(magic_ext "$tmp")" || { rm -f -- "$tmp"; echo notimage; return; }
    size="$(stat -c %s -- "$tmp" 2>/dev/null)" || { rm -f -- "$tmp"; echo error; return; }
    sum="$(sha256sum -- "$tmp" | cut -d' ' -f1)" || { rm -f -- "$tmp"; echo error; return; }
    [[ "$sum" =~ ^[0-9a-f]{64}$ ]] || { rm -f -- "$tmp"; echo error; return; }
    chmod 600 -- "$tmp"
    mv -f -- "$tmp" "$dir/$sum.$ext" || { rm -f -- "$tmp"; echo error; return; }
    echo "image $sum.$ext $size"
}

# What a picture's first bytes say it is, as a stored extension.
magic_ext() {   # magic_ext <file>
    local h
    h="$(head -c 12 -- "$1" | od -An -tx1 | tr -d ' \n')"
    case "$h" in
        89504e470d0a1a0a*) echo png ;;
        ffd8ff*) echo jpg ;;
        47494638*) echo gif ;;
        52494646????????57454250*) echo webp ;;
        424d*) echo bmp ;;
        *) return 1 ;;
    esac
}

# Write a producer's output to <out>. `new`: <out> is created exclusively
# (O_EXCL, bash's noclobber), so a file that appeared since the user was
# asked is never written over; it is written in place, and removed again if
# the producer fails. `replace` (the user said so): a temporary file in the
# same folder, renamed over <out>, so a failure leaves the old file whole. A
# symlink is written through to the file it names, and a replaced file keeps
# its mode. A new file gets the mode the umask gives, as any program's would.
# SAVE_PERM names a mode for both (the state file: 600). The data is flushed
# to disk before the rename and the folder after it: a crash then leaves the
# old file or the new one, never an empty one.
_tmp=""
_child=""
trap '[ -n "$_child" ] && kill "$_child" 2>/dev/null; [ -n "$_tmp" ] && rm -f -- "$_tmp"' EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
# The producer runs in the background and is waited for: a signal then ends
# the helper at once (bash runs a trap only after a foreground child exits,
# and a `cat` waiting on its input never does). Its input is given to it
# explicitly, or bash would hand a background job /dev/null.
produce() {   # produce <out-redirect-file> <append 0|1> <producer…>
    local f="$1" app="$2" rc
    shift 2
    if [ "$app" = 1 ]; then "$@" 0<&0 >> "$f" & else "$@" 0<&0 > "$f" & fi
    _child=$!
    wait "$_child"; rc=$?
    _child=""
    return "$rc"
}
# The generation a state file was written with (0 when it has none, or is
# not there). The field is second in what notepad.js writes; a file that
# was re-serialised elsewhere may have spaces around the colon.
state_gen() {
    local g
    g="$(head -c 64 -- "$1" 2>/dev/null | grep -oE '"gen"[[:space:]]*:[[:space:]]*[0-9]+' | head -n 1)"
    g="${g##*[!0-9]}"
    echo "${g:-0}"
}

# Whether a symlink may be followed: not someone else's link in a sticky
# folder, unless the folder is theirs (fs.protected_symlinks' rule).
link_ok() {
    local d lu
    d="$(dirname -- "$1")"
    [ -k "$d" ] || return 0
    lu="$(stat -c %u -- "$1")"
    [ "$lu" = "$(id -u)" ] || [ "$lu" = "$(stat -L -c %u -- "$d")" ]
}

save_to() {   # save_to <out> <new|replace|state> <producer…>
    local out="$1" mode="$2" dir perm err guard=0
    shift 2
    if [ "$mode" = state ]; then guard=1; mode=replace; fi
    if [ "$mode" = replace ] && [ -L "$out" ]; then
        link_ok "$out" || { echo "error The link belongs to someone else in a shared folder; it was not followed."; return; }
        out="$(readlink -f -- "$out")" || { echo "error The link points nowhere that can be written."; return; }
    fi
    dir="$(dirname -- "$out")"
    [ -d "$dir" ] || { echo "error There is no folder $dir."; return; }
    perm="${SAVE_PERM:-}"
    if [ -z "$perm" ]; then
        if [ "$mode" = replace ] && [ -f "$out" ]; then perm="$(stat -c %a -- "$out")"
        else perm="$(printf '%o' $(( 0666 & ~$(umask) )))"
        fi
    fi
    if [ "$mode" = new ]; then
        if ! ( set -C; : > "$out" ) 2>/dev/null; then
            if [ -e "$out" ] || [ -L "$out" ]; then echo exists; else echo "error That folder cannot be written to."; fi
            return
        fi
        _tmp="$out"
        if produce "$out" 1 "$@" && chmod "$perm" -- "$out" && sync -- "$out"; then
            _tmp=""
            sync -- "$dir" 2>/dev/null
            echo "ok $(stat -c %s -- "$out")"
        else
            rm -f -- "$out"; _tmp=""; echo "error The file could not be written."
        fi
        return
    fi
    if ! _tmp="$(mktemp -- "$dir/.${out##*/}.XXXXXX" 2>&1)"; then
        echo "error ${_tmp##*: }"; _tmp=""
        return
    fi
    if produce "$_tmp" 0 "$@" && chmod "$perm" -- "$_tmp" && sync -- "$_tmp"; then
        if [ "$guard" = 1 ] && [ -n "${SAVE_GEN:-}" ] && [ "$(state_gen "$out")" -ge "$SAVE_GEN" ]; then
            rm -f -- "$_tmp"; _tmp=""; echo "superseded $(state_gen "$out")"
            return
        fi
        if err="$(mv -f -- "$_tmp" "$out" 2>&1)"; then
            _tmp=""
            sync -- "$dir" 2>/dev/null
            echo "ok $(stat -c %s -- "$out")"
            return
        fi
    fi
    rm -f -- "$_tmp"; _tmp=""; echo "error ${err:-The file could not be written.}"
}

# A page skeleton on stdin, each `<@img <name>>` line as `src="data:…"` with
# the stored picture's bytes in base64, unchanged. Run in <dir>, so the name
# (checked to be a stored picture's) is all the command line holds.
page_out() {   # page_out <dir>
    # A note without pictures has never made the folder; any marker then
    # fails below, and from / the name cannot reach a file of the same name.
    cd -- "$1" 2>/dev/null || cd / || return 1
    awk '
        /^<@img [0-9a-f]+\.(png|jpg|jpeg|gif|webp|bmp)>$/ {
            name = substr($0, 7, length($0) - 7)
            if (index(name, ".") != 65) exit 3   # 64 hex digits, as STORED_RE
            ext = name; sub(/^.*\./, "", ext)
            mime = (ext == "jpg" || ext == "jpeg") ? "image/jpeg" : "image/" ext
            printf "src=\"data:%s;base64,", mime
            fflush()
            if (system("base64 -w0 -- " name) != 0) exit 4
            printf "\"\n"
            next
        }
        { print }'
}

cmd="${1:-}"
shift || true

case "$cmd" in
probe)
    p="${1:-}"
    if [ -d "$p" ]; then echo dir
    elif [ -e "$p" ] && ! [ -f "$p" ]; then echo special
    elif [ -f "$p" ] && ! [ -r "$p" ]; then echo unreadable
    elif [ -f "$p" ]; then
        size="$(stat -c %s -- "$p" 2>/dev/null || echo 0)"
        # A NUL in the first 64 KiB: binary. Text files do not contain one.
        whole="$(head -c 65536 -- "$p" | wc -c)"
        nonul="$(head -c 65536 -- "$p" | tr -d '\000' | wc -c)"
        if [ "$whole" -ne "$nonul" ]; then echo "file $size 1"; else echo "file $size 0"; fi
    else echo missing
    fi
    # A symlink: whether Save would follow it, and where it leads.
    if [ -L "$p" ]; then
        if link_ok "$p"; then ok=1; else ok=0; fi
        echo "link $ok $(readlink -f -- "$p" 2>/dev/null || readlink -- "$p")"
    fi
    ;;
exists)
    for p in "$@"; do if [ -e "$p" ]; then echo 1; else echo 0; fi; done
    ;;
store)
    dir="${1:-}" src="${2:-}" cap="${3:-0}"
    [ -f "$src" ] && [ -r "$src" ] || { echo missing; exit 0; }
    size="$(stat -c %s -- "$src")"
    [ "$size" -le "$cap" ] || { echo "big $size"; exit 0; }
    mkdir -p -- "$dir" || { echo error; exit 0; }
    tmp="$(mktemp -- "$dir/.store.XXXXXX")" || { echo error; exit 0; }
    cp -- "$src" "$tmp" || { rm -f -- "$tmp"; echo error; exit 0; }
    commit_image "$dir" "$tmp"
    ;;
paste)
    # <pictures>: 0 when the note already holds as many as it may; a picture
    # on the clipboard is then refused (`full`) without being stored.
    dir="${1:-}" cap="${2:-0}" tcap="${3:-1048576}" room="${4:-1}"
    types="$(wl-paste --list-types 2>/dev/null)" || { printf 'text\n'; exit 0; }
    # Files, as a file manager copies them. A uri-list of web links (a
    # browser's copied link) is not files: that falls through to its text.
    if grep -qxF 'text/uri-list' <<<"$types"; then
        uris="$(wl-paste --no-newline --type text/uri-list 2>/dev/null)"
        if grep -q '^file://' <<<"$uris"; then
            printf 'files\n%s' "$uris"
            exit 0
        fi
    fi
    mime=""
    for m in image/png image/jpeg image/webp image/gif image/bmp; do
        grep -qxF "$m" <<<"$types" && { mime="$m"; break; }
    done
    if [ -n "$mime" ]; then
        [ "$room" = 0 ] && { echo full; exit 0; }
        mkdir -p -- "$dir" || { echo error; exit 0; }
        tmp="$(mktemp -- "$dir/.paste.XXXXXX")" || { echo error; exit 0; }
        # One byte over the cap is enough to know it is too big, and it stops
        # a huge clipboard from being written out whole.
        wl-paste --type "$mime" 2>/dev/null | head -c "$((cap + 1))" > "$tmp"
        size="$(stat -c %s -- "$tmp")"
        if [ "$size" -gt "$cap" ]; then rm -f -- "$tmp"; echo "big $size"; exit 0; fi
        if [ "$size" -eq 0 ]; then rm -f -- "$tmp"; echo error; exit 0; fi
        commit_image "$dir" "$tmp"
        exit 0
    fi
    # Plain text only, named exactly: never text/html, whose styling would
    # come in with it. More than <textcap> is refused, not handed over: laying
    # out megabytes at once would hold the shell.
    for m in 'text/plain;charset=utf-8' text/plain UTF8_STRING STRING TEXT; do
        if grep -qxF "$m" <<<"$types"; then
            tmp="$(mktemp)" || { printf 'text\n'; exit 0; }
            wl-paste --no-newline --type "$m" 2>/dev/null | head -c "$((tcap + 1))" > "$tmp"
            size="$(stat -c %s -- "$tmp")"
            if [ "$size" -gt "$tcap" ]; then echo "big-text $size"
            else printf 'text\n'; cat -- "$tmp"
            fi
            rm -f -- "$tmp"
            exit 0
        fi
    done
    printf 'text\n'
    exit 0
    ;;
copy-image)
    file="${1:-}" mime="${2:-image/png}"
    [ -f "$file" ] || exit 1
    # wl-copy must own the selection until something else claims it, so it
    # stays resident, detached (screenshot.sh does the same).
    setsid wl-copy --type "$mime" < "$file" >/dev/null 2>&1 &
    ;;
list)
    dir="${1:-}"
    [ -d "$dir" ] || exit 0
    find -H "$dir" -mindepth 1 -maxdepth 1 -type f -printf '%T@ %f\n'
    ;;
remove)
    dir="${1:-}"
    shift || true
    for n in "$@"; do
        [[ "$n" =~ $STORED_RE ]] || { echo "refused $n" >&2; continue; }
        rm -f -- "$dir/$n"
    done
    ;;
read-state)
    dir="${1:-}" f="${2:-}"
    { mkdir -p -- "$dir" && chmod 700 -- "$dir"; } 2>/dev/null || { echo "error $dir cannot be created"; exit 0; }
    copies="$(find -H "$dir" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable*" | wc -l)"
    if ! [ -e "$f" ]; then
        # No note, but stored pictures: what named them is not known.
        pics=0
        if [ -d "$dir/images" ]; then
            while IFS= read -r n; do [[ "$n" =~ $STORED_RE ]] && pics=$((pics + 1)); done \
                < <(find -H "$dir/images" -mindepth 1 -maxdepth 1 -type f -printf '%f\n')
        fi
        echo "missing $copies $pics"
        exit 0
    fi
    [ -f "$f" ] || { echo "error it is not a regular file"; exit 0; }
    tmp="$(mktemp)" || { echo "error no temporary file"; exit 0; }
    if ! err="$(cat -- "$f" 2>&1 > "$tmp")"; then
        rm -f -- "$tmp"
        echo "error ${err##*: }"
        exit 0
    fi
    # A note is private: the file is 0600 (an older one may be 0644).
    chmod 600 -- "$f" 2>/dev/null
    echo "ok $copies"
    cat -- "$tmp"
    rm -f -- "$tmp"
    ;;
keep-unreadable)
    # --empty: no note to copy (it is missing, but stored pictures are
    # there): an empty copy marks that what named them is unknown.
    f="${1:-}" empty="${2:-}"
    # Already kept, byte for byte (the same note read again at the next
    # start, before anything was written over it): that copy is the answer.
    # A new one would only push an older, different copy out of the newest 5.
    if [ "$empty" != --empty ]; then
        while IFS= read -r -d '' k; do
            if cmp -s -- "$k" "$f"; then
                echo "ok ${k##*/} $(find -H "$(dirname -- "$f")" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable*" | wc -l)"
                exit 0
            fi
        done < <(find -H "$(dirname -- "$f")" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable-*" -print0)
    fi
    base="$f.unreadable-$(date +%Y%m%d-%H%M%S)"
    for i in "" -1 -2 -3 -4 -5 -6 -7 -8 -9; do
        # Exclusive create: an earlier copy is never written over. A name
        # that is taken is skipped; a copy that fails is removed again, so
        # no empty file is left to count as a kept note.
        ( set -C; : > "$base$i" ) 2>/dev/null || continue
        if { [ "$empty" = --empty ] || cat -- "$f" >> "$base$i" 2>/dev/null; } && chmod 600 -- "$base$i" && sync -- "$base$i"; then
            # The newest 5 are kept. The timestamped names sort by time.
            mapfile -t kept < <(find -H "$(dirname -- "$f")" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable-*" | sort)
            for ((j = 0; j < ${#kept[@]} - 5; j++)); do rm -f -- "${kept[j]}"; done
            echo "ok ${base##*/}$i $(find -H "$(dirname -- "$f")" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable*" | wc -l)"
        else
            rm -f -- "$base$i"
            echo error
        fi
        exit 0
    done
    echo error
    ;;
discard-unreadable)
    f="${1:-}"
    n=0
    while IFS= read -r -d '' k; do rm -f -- "$k" && n=$((n + 1)); done \
        < <(find -H "$(dirname -- "$f")" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable*" -print0)
    echo "ok $n"
    ;;
sweep)
    # At the pad's start: what an earlier shell left. Import staging folders
    # (none can be in flight before the first open), and temporary files of
    # writes killed before their rename, older than an hour. Only this
    # helper's own names, only in the notepad's folders.
    sd="${1:-}" f="${2:-}" n=0
    while IFS= read -r -d '' x; do rm -rf -- "$x" && n=$((n + 1)); done \
        < <(find -H "$sd/images" -mindepth 1 -maxdepth 1 -type d -name '.import.??????' -print0 2>/dev/null)
    while IFS= read -r -d '' x; do rm -f -- "$x" && n=$((n + 1)); done \
        < <(find -H "$sd/images" -mindepth 1 -maxdepth 1 -type f \( -name '.store.??????' -o -name '.paste.??????' \) -mmin +60 -print0 2>/dev/null)
    while IFS= read -r -d '' x; do rm -f -- "$x" && n=$((n + 1)); done \
        < <(find -H "$sd" -mindepth 1 -maxdepth 1 -type f -name ".${f##*/}.??????" -mmin +60 -print0 2>/dev/null)
    echo "ok $n"
    ;;
save-text)
    SAVE_PERM="${3:-}" SAVE_GEN="${4:-}" save_to "${1:-}" "${2:-new}" cat
    ;;
save-html)
    dir="${1:-}"
    save_to "${2:-}" "${3:-new}" page_out "$dir"
    ;;
import-html)
    dir="${1:-}" src="${2:-}" cap="${3:-0}" total="${4:-0}" tcap="${5:-0}" maxpics="${6:-200}"
    [ -e "$src" ] || { echo missing; exit 0; }
    [ -f "$src" ] && [ -r "$src" ] || { echo error; exit 0; }
    # By its size first, before a byte is read: every picture's base64 at the
    # total cap, and the text (notepad.js PAGE_FILE_CAP).
    size="$(stat -c %s -- "$src")" || { echo error; exit 0; }
    # The base64 of `total` bytes (4 characters for every 3, rounded up) plus the text.
    b64=$(( (total + 2) / 3 ))
    [ "$size" -le $(( b64 * 4 + tcap )) ] || { echo "toobig $size"; exit 0; }
    # Only a page this notepad wrote, by its first bytes (a bounded read: a
    # file with no line break is not pulled into the shell); and never one
    # that already holds the markers the skeleton uses.
    [ "$(head -c $(( ${#PAGE_HEAD} + 1 )) -- "$src")" = "$PAGE_HEAD" ] || { echo foreign; exit 0; }
    grep -q '^<@img ' -- "$src" && { echo foreign; exit 0; }
    mkdir -p -- "$dir" || { echo error; exit 0; }
    # An import that never finished (the shell went away between the two
    # steps) left its staging folder: older than an hour, it goes.
    find -H "$dir" -mindepth 1 -maxdepth 1 -type d -name '.import.??????' -mmin +60 -exec rm -rf -- {} + 2>/dev/null
    work="$(mktemp -d -- "$dir/.import.XXXXXX")" || { echo error; exit 0; }
    trap 'rm -rf -- "$work"' EXIT
    # One pass, in bytes: each data line is checked, measured against the
    # caps BEFORE anything is decoded, and its base64 written to a file of its
    # own; the skeleton gets a numbered marker in its place. The skeleton and
    # the number of pictures are counted as they go, so a page of tiny
    # pictures or of text stops at its cap, not after it was written out.
    LC_ALL=C awk -v work="$work" -v cap="$cap" -v total="$total" -v tcap="$tcap" -v maxpics="$maxpics" '
        /^src="data:/ {
            if ($0 !~ /^src="data:image\/(png|jpeg|gif|webp|bmp);base64,[A-Za-z0-9+\/]*=*"$/) { print "bad" > (work "/status"); exit 5 }
            if (++n > maxpics + 0) { print "many " n > (work "/status"); exit 9 }
            p = index($0, ",")
            data = substr($0, p + 1, length($0) - p - 1)
            est = int(length(data) * 3 / 4)
            if (est > cap + 0) { print "big " est > (work "/status"); exit 6 }
            sum += est
            if (sum > total + 0) { print "total " sum > (work "/status"); exit 7 }
            f = work "/" n ".b64"
            printf "%s", data > f
            close(f)
            line = "<@img #" n ">"
        }
        !/^src="data:/ { line = $0 }
        {
            sk += length(line) + 1
            if (sk > tcap + 0) { print "long " sk > (work "/status"); exit 8 }
            print line
        }' "$src" > "$work/skel"
    rc=$?
    if [ "$rc" -ne 0 ]; then
        if [ -s "$work/status" ]; then head -n 1 -- "$work/status"; else echo error; fi
        exit 0
    fi
    # Every picture decoded and checked before any is kept anywhere: a page
    # with one damaged picture leaves nothing behind.
    mkdir -- "$work/stage" || { echo error; exit 0; }
    : > "$work/names"
    i=1
    while [ -f "$work/$i.b64" ]; do
        base64 -d < "$work/$i.b64" > "$work/$i.bin" 2>/dev/null || { echo bad; exit 0; }
        rm -f -- "$work/$i.b64"
        bytes="$(stat -c %s -- "$work/$i.bin")"
        [ "$bytes" -le "$cap" ] || { echo "big $bytes"; exit 0; }
        r="$(commit_image "$work/stage" "$work/$i.bin")"
        case "$r" in image\ *) ;; notimage) echo bad; exit 0 ;; *) echo error; exit 0 ;; esac
        name="${r#image }"; name="${name%% *}"
        printf '%s\n' "$name" >> "$work/names"
        i=$((i + 1))
    done
    # Staged, not stored: notepad.js checks the skeleton, then import-commit
    # or import-drop. The folder stays for that.
    trap - EXIT
    echo "ok ${work##*/}"
    awk -v names="$work/names" '
        BEGIN { while ((getline l < names) > 0) a[++n] = l }
        /^<@img #[0-9]+>$/ { k = substr($0, 8, length($0) - 8) + 0; print "<@img " a[k] ">"; next }
        { print }' "$work/skel"
    ;;
import-commit|import-drop)
    dir="${1:-}" stage="${2:-}"
    [[ "$stage" =~ ^\.import\.[A-Za-z0-9]{6}$ ]] && [ -d "$dir/$stage" ] || { echo error; exit 0; }
    if [ "$cmd" = import-commit ]; then
        for f in "$dir/$stage/stage/"*; do
            [ -e "$f" ] || continue
            [[ "${f##*/}" =~ $STORED_RE ]] || continue
            mv -f -- "$f" "$dir/${f##*/}" || { rm -rf -- "${dir:?}/$stage"; echo error; exit 0; }
        done
    fi
    rm -rf -- "${dir:?}/$stage"
    echo ok
    ;;
*)
    echo "usage: notepad.sh probe|exists|store|paste|copy-image|list|remove|read-state|keep-unreadable|discard-unreadable|save-text|save-html|import-html|import-commit|import-drop …" >&2
    exit 2
    ;;
esac
