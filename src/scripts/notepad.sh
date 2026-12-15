#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  notepad.sh — the notepad's file and clipboard work (NotepadEditor.qml).
#
#  One short process per user action (a paste, a drop, Open, Save, Copy of a
#  picture) and per write of the note (at most one each 300 ms while it
#  changes); nothing runs while nothing changes. Every answer starts
#  with one line on stdout that src/services/notepad.js parses; `paste` of
#  text, `read-state` and `import-html` follow it with content.
#
#    probe <path>                    missing | dir | special | unreadable |
#                                    file <bytes> <binary 0|1>
#    exists <path>…                  one line per path: 1 or 0
#    store <dir> <path> <cap>        copy a picture into <dir> by content:
#                                    image <sha256>.<ext> <bytes> | big <bytes> | missing | error
#    paste <dir> <cap> <textcap>     what the clipboard holds: files + the
#                                    uri-list | image … (as store) | text + the
#                                    text | big-text <bytes>
#    copy-image <file> <mime>        put a stored picture on the clipboard
#    list <dir>                      "<mtime> <name>" for each file in <dir>
#    remove <dir> <name>…            delete stored pictures; any other name is refused
#    read-state <dir> <file>         make <dir> (0700), then: missing <copies> |
#                                    error <reason> | ok <copies> + the file.
#                                    <copies>: kept unreadable notes in <dir>
#    keep-unreadable <file>          copy <file>, byte for byte, to a new
#                                    <file>.unreadable-<time>: ok <name> | error
#    save-text <out> <new|replace> [<mode>]
#                                    stdin, as it is, to <out> (<mode>: octal,
#                                    instead of what the umask gives)
#    save-html <dir> <out> <new|replace>
#                                    a page skeleton on stdin (notepad.js), each
#                                    `<@img <name>>` line written as that stored
#                                    picture's data. Both: ok <bytes> | exists | error <reason>
#    import-html <dir> <file> <cap> <total> <textcap>
#                                    a saved page's pictures stored as by
#                                    `store`: ok + the page skeleton | foreign |
#                                    big <bytes> | total <bytes> | long <bytes> |
#                                    bad | missing | error
#
#  A picture is copied, never moved, and named by its content, so the same
#  picture pasted twice is stored once and a note never depends on where the
#  original was. Writes go to a temporary file in the same directory and are
#  renamed into place.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

STORED_RE='^[0-9a-f]{64}\.(png|jpg|jpeg|gif|webp|bmp)$'
# The first five lines of a page notepad.js writes (PAGE_HEAD there).
PAGE_HEAD='<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="generator" content="rime-notepad 1">'

ext_for() {   # ext_for <name or mime> — a stored picture's extension, or nothing
    local s="${1,,}"
    case "$s" in
        image/png|*.png) echo png ;;
        image/jpeg|*.jpg|*.jpeg) echo jpg ;;
        image/gif|*.gif) echo gif ;;
        image/webp|*.webp) echo webp ;;
        image/bmp|*.bmp) echo bmp ;;
        *) return 1 ;;
    esac
}

# Move a finished temporary file into <dir> under its content's name.
commit_image() {   # commit_image <dir> <tmp> <ext>
    local dir="$1" tmp="$2" ext="$3" sum size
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
# same folder, renamed over <out>, so a failure leaves the old file whole.
# The new file gets the mode the umask gives, as any program's would, unless
# SAVE_PERM names one.
save_to() {   # save_to <out> <new|replace> <producer…>
    local out="$1" mode="$2" dir tmp perm err
    shift 2
    dir="$(dirname -- "$out")"
    [ -d "$dir" ] || { echo "error There is no folder $dir."; return; }
    perm="${SAVE_PERM:-$(printf '%o' $(( 0666 & ~$(umask) )))}"
    if [ "$mode" = new ]; then
        if ! ( set -C; : > "$out" ) 2>/dev/null; then
            if [ -e "$out" ]; then echo exists; else echo "error That folder cannot be written to."; fi
            return
        fi
        if "$@" >> "$out"; then echo "ok $(stat -c %s -- "$out")"
        else rm -f -- "$out"; echo "error The file could not be written."
        fi
        return
    fi
    if ! tmp="$(mktemp -- "$dir/.${out##*/}.XXXXXX" 2>&1)"; then
        echo "error ${tmp##*: }"
        return
    fi
    if "$@" > "$tmp" && chmod "$perm" -- "$tmp" && err="$(mv -f -- "$tmp" "$out" 2>&1)"; then
        echo "ok $(stat -c %s -- "$out")"
    else
        rm -f -- "$tmp"; echo "error ${err:-The file could not be written.}"
    fi
}

# A page skeleton on stdin, each `<@img <name>>` line as `src="data:…"` with
# the stored picture's bytes in base64, unchanged. Run in <dir>, so the name
# (checked to be a stored picture's) is all the command line holds.
page_out() {   # page_out <dir>
    cd -- "$1" || return 1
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
    ;;
exists)
    for p in "$@"; do if [ -e "$p" ]; then echo 1; else echo 0; fi; done
    ;;
store)
    dir="${1:-}" src="${2:-}" cap="${3:-0}"
    [ -f "$src" ] && [ -r "$src" ] || { echo missing; exit 0; }
    ext="$(ext_for "$src")" || { echo error; exit 0; }
    size="$(stat -c %s -- "$src")"
    [ "$size" -le "$cap" ] || { echo "big $size"; exit 0; }
    mkdir -p -- "$dir" || { echo error; exit 0; }
    tmp="$(mktemp -- "$dir/.store.XXXXXX")" || { echo error; exit 0; }
    cp -- "$src" "$tmp" || { rm -f -- "$tmp"; echo error; exit 0; }
    commit_image "$dir" "$tmp" "$ext"
    ;;
paste)
    dir="${1:-}" cap="${2:-0}" tcap="${3:-1048576}"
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
        mkdir -p -- "$dir" || { echo error; exit 0; }
        tmp="$(mktemp -- "$dir/.paste.XXXXXX")" || { echo error; exit 0; }
        # One byte over the cap is enough to know it is too big, and it stops
        # a huge clipboard from being written out whole.
        wl-paste --type "$mime" 2>/dev/null | head -c "$((cap + 1))" > "$tmp"
        size="$(stat -c %s -- "$tmp")"
        if [ "$size" -gt "$cap" ]; then rm -f -- "$tmp"; echo "big $size"; exit 0; fi
        if [ "$size" -eq 0 ]; then rm -f -- "$tmp"; echo error; exit 0; fi
        commit_image "$dir" "$tmp" "$(ext_for "$mime")"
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
    find "$dir" -mindepth 1 -maxdepth 1 -type f -printf '%T@ %f\n'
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
    copies="$(find "$dir" -mindepth 1 -maxdepth 1 -type f -name "${f##*/}.unreadable*" | wc -l)"
    if ! [ -e "$f" ]; then echo "missing $copies"; exit 0; fi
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
    f="${1:-}"
    base="$f.unreadable-$(date +%Y%m%d-%H%M%S)"
    for i in "" -1 -2 -3 -4 -5 -6 -7 -8 -9; do
        # Exclusive create: an earlier copy is never written over.
        if ( set -C; cat -- "$f" > "$base$i" ) 2>/dev/null; then
            chmod 600 -- "$base$i"
            echo "ok ${base##*/}$i"
            exit 0
        fi
    done
    echo error
    ;;
save-text)
    SAVE_PERM="${3:-}" save_to "${1:-}" "${2:-new}" cat
    ;;
save-html)
    dir="${1:-}"
    save_to "${2:-}" "${3:-new}" page_out "$dir"
    ;;
import-html)
    dir="${1:-}" src="${2:-}" cap="${3:-0}" total="${4:-0}" tcap="${5:-0}"
    [ -e "$src" ] || { echo missing; exit 0; }
    [ -f "$src" ] && [ -r "$src" ] || { echo error; exit 0; }
    # Only a page this notepad wrote, by its first lines; and never one that
    # already holds the markers the skeleton uses.
    [ "$(head -n 5 -- "$src")" = "$PAGE_HEAD" ] || { echo foreign; exit 0; }
    grep -q '^<@img ' -- "$src" && { echo foreign; exit 0; }
    mkdir -p -- "$dir" || { echo error; exit 0; }
    work="$(mktemp -d -- "$dir/.import.XXXXXX")" || { echo error; exit 0; }
    trap 'rm -rf -- "$work"' EXIT
    # One pass: each data line is checked, measured against the caps BEFORE
    # anything is decoded, and its base64 written to a file of its own; the
    # skeleton gets a numbered marker in its place.
    awk -v work="$work" -v cap="$cap" -v total="$total" '
        /^src="data:/ {
            if ($0 !~ /^src="data:image\/(png|jpeg|gif|webp|bmp);base64,[A-Za-z0-9+\/]*=*"$/) { print "bad" > (work "/status"); exit 5 }
            p = index($0, ",")
            data = substr($0, p + 1, length($0) - p - 1)
            mime = substr($0, 11, index($0, ";") - 11)
            est = int(length(data) * 3 / 4)
            if (est > cap + 0) { print "big " est > (work "/status"); exit 6 }
            sum += est
            if (sum > total + 0) { print "total " sum > (work "/status"); exit 7 }
            n++
            f = work "/" n ".b64"
            printf "%s", data > f
            close(f)
            print mime > (work "/" n ".mime")
            close(work "/" n ".mime")
            print "<@img #" n ">"
            next
        }
        { print }' "$src" > "$work/skel"
    rc=$?
    if [ "$rc" -ne 0 ]; then
        if [ -s "$work/status" ]; then head -n 1 -- "$work/status"; else echo error; fi
        exit 0
    fi
    size="$(stat -c %s -- "$work/skel")"
    [ "$size" -le "$tcap" ] || { echo "long $size"; exit 0; }
    : > "$work/names"
    i=1
    while [ -f "$work/$i.b64" ]; do
        base64 -d < "$work/$i.b64" > "$work/$i.bin" 2>/dev/null || { echo bad; exit 0; }
        bytes="$(stat -c %s -- "$work/$i.bin")"
        [ "$bytes" -le "$cap" ] || { echo "big $bytes"; exit 0; }
        # It has to be a picture; it keeps the type the page gave it, so a
        # page saved again names the same file.
        magic_ext "$work/$i.bin" >/dev/null || { echo bad; exit 0; }
        ext="$(ext_for "$(cat -- "$work/$i.mime")")" || { echo bad; exit 0; }
        r="$(commit_image "$dir" "$work/$i.bin" "$ext")"
        case "$r" in image\ *) ;; *) echo error; exit 0 ;; esac
        name="${r#image }"; name="${name%% *}"
        printf '%s\n' "$name" >> "$work/names"
        i=$((i + 1))
    done
    echo ok
    awk -v names="$work/names" '
        BEGIN { while ((getline l < names) > 0) a[++n] = l }
        /^<@img #[0-9]+>$/ { k = substr($0, 8, length($0) - 8) + 0; print "<@img " a[k] ">"; next }
        { print }' "$work/skel"
    ;;
*)
    echo "usage: notepad.sh probe|exists|store|paste|copy-image|list|remove|read-state|keep-unreadable|save-text|save-html|import-html …" >&2
    exit 2
    ;;
esac
