# Rime brand masters (copies)

`rime-drift-symbol.svg` and `rime-drift-symbol-small.svg` are byte-for-byte copies of the masters in
rime-os `files/branding/ridge/src/` (the Drift mark: a hexagon cut on its 30 degree line, the top plate slid one
lattice step along the cut; rime-os `docs/branding.md` has the rationale). The shell does not load them:
`src/components/RimeMark.qml` draws the same two plates as vectors, and `tests/run-rime-mark-test.sh` fails if its
corners and these files disagree. Change the mark in rime-os first, copy both files here, then update RimeMark.qml.
