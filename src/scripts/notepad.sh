#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  notepad.sh — the notepad's file and clipboard work (NotepadEditor.qml).
#
#  One short process per user action (a paste, a drop, Open, Save, Copy of a
#  picture); nothing runs while the pad is idle or closed. Every answer is one
#  line on stdout that src/services/notepad.js parses, except `paste` of text,
#  whose first line says `text` and whose rest is the text.
#
#    probe <path>                    missing | dir | file <bytes> <binary 0|1>
#    exists <path>…                  one line per path: 1 or 0
#    store <dir> <path> <cap>        copy a picture into <dir> by content:
#                                    image <sha256>.<ext> <bytes> | big <bytes> | missing | error
#    paste <dir> <cap>               what the clipboard holds:
#                                    files + the uri-list | image … (as store) | text + the text
#    copy-image <file> <mime>        put a stored picture on the clipboard
#    list <dir>                      the names in <dir>, one per line
#    remove <dir> <name>…            delete stored pictures; any other name is refused
#
#  A picture is copied, never moved, and named by its content, so the same
#  picture pasted twice is stored once and a note never depends on where the
#  original was. Writes go to a temporary file in the same directory and are
#  renamed into place.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

STORED_RE='^[0-9a-f]{64}\.(png|jpg|jpeg|gif|webp|bmp)$'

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

cmd="${1:-}"
shift || true

case "$cmd" in
probe)
    p="${1:-}"
    if [ -d "$p" ]; then echo dir
    elif [ -f "$p" ] && [ -r "$p" ]; then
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
    dir="${1:-}" cap="${2:-0}"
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
    # come in with it.
    printf 'text\n'
    for m in 'text/plain;charset=utf-8' text/plain UTF8_STRING STRING TEXT; do
        if grep -qxF "$m" <<<"$types"; then
            wl-paste --no-newline --type "$m" 2>/dev/null
            exit 0
        fi
    done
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
    find "$dir" -mindepth 1 -maxdepth 1 -type f -printf '%f\n'
    ;;
remove)
    dir="${1:-}"
    shift || true
    for n in "$@"; do
        [[ "$n" =~ $STORED_RE ]] || { echo "refused $n" >&2; continue; }
        rm -f -- "$dir/$n"
    done
    ;;
*)
    echo "usage: notepad.sh probe|exists|store|paste|copy-image|list|remove …" >&2
    exit 2
    ;;
esac
