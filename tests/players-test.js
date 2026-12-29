#!/usr/bin/env node
// players-test.js — what src/services/players.js decides about a phone's player.
//
//      node tests/players-test.js
//
// Rime Remote shows a paired phone's media as org.mpris.MediaPlayer2.rime_phone.<id>
// (rime-os docs/remote-live-contract.md §2.8). The visualiser must not run for it
// and the notch prefers the computer's own player. The real-Quickshell half is in
// tests/run-visualiser-battery-test.sh (section 3).
const P = require("../src/services/players.js");

let pass = 0, fail = 0;
function is(name, got, want) {
    const g = JSON.stringify(got), w = JSON.stringify(want);
    if (g === w) { console.log("PASS  " + name); pass++; }
    else { console.log("FAIL  " + name + "\n      want " + w + "\n      got  " + g); fail++; }
}

const PLAYING = 1, PAUSED = 2;
const phone = (id, st) => ({ dbusName: "org.mpris.MediaPlayer2.rime_phone." + id, playbackState: st, id: "phone-" + id });
const local = (n, st) => ({ dbusName: "org.mpris.MediaPlayer2." + n, playbackState: st, id: n });

is("a phone's bus name is a phone's", P.isPhone(phone("d0102", PLAYING)), true);
is("playerctl's short spelling is a phone's too", P.isPhone({ dbusName: "rime_phone.d01" }), true);
is("spotify is the computer's", P.isPhone(local("spotify", PLAYING)), false);
is("a name merely containing rime_phone later is not a phone's",
   P.isPhone(local("vlc.rime_phone.x", PLAYING)), false);
is("a player with no bus name is the computer's", P.isPhone({}), false);
is("null is not a phone", P.isPhone(null), false);

is("only a phone playing: nothing local plays", P.localPlaying([phone("a", PLAYING)], PLAYING), false);
is("a local player paused and a phone playing: nothing local plays",
   P.localPlaying([local("spotify", PAUSED), phone("a", PLAYING)], PLAYING), false);
is("a local player playing counts", P.localPlaying([phone("a", PLAYING), local("mpv", PLAYING)], PLAYING), true);
is("no players: nothing plays", P.localPlaying([], PLAYING), false);
is("a missing list: nothing plays", P.localPlaying(undefined, PLAYING), false);

is("the notch prefers the computer's player listed after a phone's",
   P.preferLocal([phone("a", PLAYING), local("mpv", PAUSED)]).id, "mpv");
is("the first computer player wins among computer players",
   P.preferLocal([local("spotify", PAUSED), phone("a", PLAYING), local("mpv", PLAYING)]).id, "spotify");
is("a phone's player alone is shown", P.preferLocal([phone("a", PLAYING), phone("b", PAUSED)]).id, "phone-a");
is("no players: none", P.preferLocal([]), null);
is("a missing list: none", P.preferLocal(undefined), null);

// ── music, not video ────────────────────────────────────────────────────────
const m = (identity, o) => Object.assign({ identity, dbusName: "org.mpris.MediaPlayer2.x", desktopEntry: "" }, o);
const yes = (n, p) => is("music: " + n, P.isMusic(p), true), no = (n, p) => is("not music: " + n, P.isMusic(p), false);
no("a film in a browser app: a title and nothing else", m("Watch", { dbusName: "org.mpris.MediaPlayer2.chromium.instance1", trackTitle: "A Film" }));
no("a browser video with a channel for an artist", m("Chromium", { trackTitle: "A video", trackArtist: "A channel" }));
no("the same in Firefox, with its address", m("Mozilla Firefox", { trackArtist: "A channel", metadata: { "xesam:url": "https://www.youtube.com/watch?v=1" } }));
yes("a song in a browser: it has an album", m("Chromium", { trackArtist: "A", trackAlbum: "B" }));
yes("a music site in a browser", m("Mozilla Firefox", { metadata: { "xesam:url": "https://soundcloud.com/a/b" } }));
no("a site whose name only ends like one", m("Mozilla Firefox", { metadata: { "xesam:url": "https://notsoundcloud.com/a" } }));
no("a film in mpv", m("mpv", { metadata: { "xesam:url": "file:///v/film.mkv" } }));
no("a film with an album tag", m("mpv", { trackAlbum: "Films", metadata: { "xesam:url": "file:///v/film.mkv" } }));
yes("a song in mpv", m("mpv", { metadata: { "xesam:url": "file:///m/song.flac" } }));
no("a stream in VLC with no album", m("VLC media player", { trackArtist: "x" }));
yes("Spotify before its metadata arrives", m("Spotify", {}));
yes("an unknown player that names an artist", m("Some Player", { trackArtist: "x" }));
no("an unknown player with a title alone", m("Some Player", { trackTitle: "x" }));
yes("a phone called Chrome playing a song", { identity: "chrome", dbusName: "org.mpris.MediaPlayer2.rime_phone.a", trackArtist: "x" });
no("nothing", null);
is("only the music is kept, in order", P.music([m("mpv", {}), m("Spotify", {}), m("Elisa", {})]).map(p => p.identity), ["Spotify", "Elisa"]);
is("a missing list has no music", P.music(undefined), []);

console.log("players-test: passed=" + pass + " failed=" + fail);
process.exit(fail ? 1 : 0);
