#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  ci-build-shell.sh: build this checkout as Rime installs it, for ci.yml.
#
#  The shell has no flake of its own: rime-os's flake builds it
#  (nix/pkgs/rime-shell.nix), with this checkout standing in for its rime-shell
#  input. RIME_OS_FLAKE names that flake. Leaves the result in ./result.
#
#  Nix only warns about an override for an input that is not there. Had rime-os
#  renamed its input, this would build the shell rime-os pins, and every suite
#  after it would pass or fail on somebody else's code. So the lock is read back
#  first: rime-shell must be this directory, by content.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")/.."
flake="${RIME_OS_FLAKE:?}"
over=(--override-input rime-shell "path:$PWD")

want="path $(nix hash path "$PWD")"
lock="$(nix flake metadata "$flake" "${over[@]}" --no-write-lock-file --json)"
said="$(jq -r '.locks as $l | $l.nodes[$l.root].inputs as $i
    | ($l.nodes[$i["rime-shell"] // ""].locked | "\(.type) \(.narHash)"), .revision, $l.nodes[$i.nixpkgs].locked.rev' <<<"$lock")"
{ read -r got; read -r rime_os; read -r nixpkgs; } <<<"$said"
echo "Built from rime-shell $(git rev-parse HEAD), rime-os $rime_os, nixpkgs $nixpkgs" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "$got" = "$want" ] || { echo "FAIL: rime-os's rime-shell input is '$got', not this checkout, '$want'"; exit 1; }

nix build "$flake#rime-shell" "${over[@]}" -L --print-out-paths
