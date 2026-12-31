.pragma library

// The clipboard's list, for both views of it: what is pinned first, then the
// history without what is pinned already.
function rows(pins, hist) {
    var result = []

    // Build fast-lookup set of pinned previews/texts for O(1) dedup
    var lookup = {}
    for (var k = 0; k < pins.length; k++) {
        if (pins[k].preview) lookup[pins[k].preview] = true
        if (pins[k].text)    lookup[pins[k].text]    = true
    }

    // Pinned section (top)
    for (var pi = 0; pi < pins.length; pi++) {
        result.push({
            kind:     "pinned",
            text:     pins[pi].text    ?? "",
            preview:  pins[pi].preview ?? pins[pi].text ?? "",
            storedId: pins[pi].id      ?? "",
            pinIndex: pi,
            isImage:  false,
            // Stable across other pins being pinned/unpinned — pinIndex is
            // NOT: unpinning an earlier pin renumbers every pin after it
            // (UI/UX roadmap v3 Phase 21). Falls back to pi only for a
            // pin persisted before `timestamp` existed.
            key: "p:" + (pins[pi].timestamp ?? pi)
        })
    }

    // History section
    for (var hi = 0; hi < hist.length; hi++) {
        var e = hist[hi]
        if (!e.isImage && (lookup[e.preview] || lookup[(e.preview ?? "").trim()])) continue
        result.push({
            kind:    "entry",
            id:      e.id,
            preview: e.preview,
            isImage: e.isImage ?? false,
            key:     "e:" + e.id
        })
    }

    return result
}
