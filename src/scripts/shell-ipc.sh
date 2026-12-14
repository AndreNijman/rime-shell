#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  shell-ipc.sh — toggle a Rime Shell panel from a keybind without starting
#  quickshell.
#
#      shell-ipc.sh <path-id> <target>
#
#  What niri's and labwc's keybinds run for an untyped shell action (Hyprland
#  uses a global shortcut instead, see KeybindService._genLua). It makes the
#  call `qs -p <shell> ipc call <target> toggle` makes, but writes it to the
#  running shell's IPC socket itself: `qs` is the Qt-linked quickshell binary,
#  and starting it took 26 ms before it said a word (`qs --version`), 33-46 ms
#  per press with the call (measured 2026-12-14, 12th-gen i7). This costs a
#  bash, a fork and a socat.
#
#  ── What is written, and where ──────────────────────────────────────────────
#  Quickshell 0.3's IPC: a Unix stream socket per instance at
#  $XDG_RUNTIME_DIR/quickshell/by-id/<instance>/ipc.sock, reached for a config
#  through by-path/<md5 of the config file's absolute path>/<instance>. One
#  call per connection, no handshake: a QDataStream (big-endian) of
#  quint8 3 (StringCall), QString target, QString function, QVector<QString>
#  arguments, a QString being a quint32 byte length and UTF-16BE. The reply is
#  not read: the call is complete when the bytes are in, and the server reads
#  the whole message before acting on it. <path-id> is that md5, computed by
#  the generator that wrote the keybind (it knows the shell's path), so no
#  md5sum runs per press.
#
#  ── What it will send ───────────────────────────────────────────────────────
#  Only `toggle`, with no arguments, to a target made of letters, digits, `-`
#  and `_`: the same call the keybind made before, to the same socket, which
#  is the user's own (its directory is the user's 0700 runtime directory). An
#  unknown target is answered "not found" by the shell and does nothing.
#
#  ── When it cannot ──────────────────────────────────────────────────────────
#  No socat, no runtime directory, no instance, or an instance that refuses
#  the connection (a dead shell's socket stays behind): it runs the old
#  `qs ipc call`, which says what is wrong as it always did. Nothing here
#  waits on the shell: connecting to a live socket and writing 59 bytes does
#  not block, and a dead one refuses at once.
# ─────────────────────────────────────────────────────────────────────────────
set -u

pathid="${1:-}"
target="${2:-}"

case "$pathid" in *[!0-9a-f]*|"") pathid="" ;; esac
case "$target" in
    ""|*[!A-Za-z0-9_-]*)
        echo "shell-ipc: not a shell target: '${target}'" >&2
        exit 2
        ;;
esac

# The shell's directory, only for the fallback: this file is
# <shell>/src/scripts/shell-ipc.sh. Parameter expansion, not dirname: a
# keybind's path should not cost a process.
fallback() {
    local dir="${BASH_SOURCE[0]%/*}"
    [ "$dir" = "${BASH_SOURCE[0]}" ] && dir=.
    exec qs -p "$(cd "$dir/../.." && pwd)" ipc call "$target" toggle
}

[ -n "$pathid" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] || fallback
command -v socat >/dev/null 2>&1 || fallback

# QString: quint32 byte length, then each character as two UTF-16BE bytes.
# The characters are ASCII (checked above), so each is a NUL then itself.
# Appended to $message as printf escapes: built in this shell, no subshell.
message='\x03'
qstring() {
    local s="$1" n=$(( ${#1} * 2 )) i len
    printf -v len '\\x%02x\\x%02x\\x%02x\\x%02x' $(( n >> 24 & 255 )) $(( n >> 16 & 255 )) $(( n >> 8 & 255 )) $(( n & 255 ))
    message+="$len"
    for (( i = 0; i < ${#s}; i++ )); do
        message+="\\x00${s:i:1}"
    done
}
qstring "$target"
qstring toggle
message+='\x00\x00\x00\x00'   # no arguments

# The key a keybind carries is the one its generator computed from the path it
# knew the shell by. A shell started from another spelling of that path (NixOS's
# profile path where the seeded config was written with /usr/share) is filed
# under another key: then the key is computed once from where this script sits,
# <shell>/src/scripts, which is the spelling the keybind used (one md5sum).
deliver() {
    local sock
    for sock in "${XDG_RUNTIME_DIR}/quickshell/by-path/$1"/*/ipc.sock; do
        [ -S "$sock" ] || continue
        # shellcheck disable=SC2059  # the format IS the message, built above from checked characters
        if printf "$message" | socat -u STDIN "UNIX-CONNECT:${sock}" 2>/dev/null; then
            exit 0
        fi
    done
}
shopt -s nullglob
deliver "$pathid"
if [ ! -d "${XDG_RUNTIME_DIR}/quickshell/by-path/${pathid}" ]; then
    here="${BASH_SOURCE[0]%/*}"
    case "$here" in /*) ;; *) here="$PWD/$here" ;; esac
    own="$(printf '%s' "${here%/src/scripts}/shell.qml" | md5sum 2>/dev/null)"
    own="${own%% *}"
    [ -n "$own" ] && [ "$own" != "$pathid" ] && deliver "$own"
fi
fallback
