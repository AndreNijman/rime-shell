// ─── players.js ──────────────────────────────────────────────────────────────
// Which MPRIS players are this computer's own, and which one the notch shows.
//
// Rime Remote shows what a paired phone is playing as an MPRIS player named
// org.mpris.MediaPlayer2.rime_phone.<id> (rime-os, docs/remote-live-contract.md
// §2.8). It is read-only unless the phone allows control: then CanControl,
// CanGoNext and the rest turn true for exactly what the phone allows, and the
// PlayerCard's buttons and seek bar work through them with no code of their
// own (a method the phone did not allow is refused). Its sound comes out of
// the phone, not this computer. So:
//
//   - the audio visualiser must not run for it: cava would capture this
//     computer's silence and the bars would only cost power (CavaService);
//   - the notch shows a computer player ahead of a phone one, because the
//     computer's player is the one the media keys act on (CenterContent;
//     rime-os's /usr/libexec/rime-media-key reaches a phone only when the
//     computer has no player at all).
//
// And only music is shown. A film in a browser tab is an MPRIS player like any
// other, usually with a title and nothing else, and it put an empty record in the
// notch. No field says "music", so isMusic() goes by the file or site when the
// player names it, then the kind of app, then the album. Media keys and
// `playerctl` still reach every player.
//
// Lives in its own file so tests/players-test.js drives the code the Shell
// loads.

var PHONE_NAME = "org.mpris.MediaPlayer2.rime_phone";

// True for a phone's player. Quickshell's dbusName is the bus name; the short
// form ("rime_phone.<id>", as playerctl spells it) is accepted too.
function isPhone(player) {
    if (!player) return false;
    var n = player.dbusName ? String(player.dbusName) : "";
    return n.indexOf(PHONE_NAME + ".") === 0 || n.indexOf("rime_phone.") === 0;
}

// True if one of this computer's own players is playing. `playing` is the
// MprisPlaybackState.Playing value (passed in: this file has no QML imports).
function localPlaying(players, playing) {
    if (!players) return false;
    for (var i = 0; i < players.length; i++) {
        var p = players[i];
        if (p && !isPhone(p) && p.playbackState === playing) return true;
    }
    return false;
}

// The player the notch shows: the first computer player, else the first
// phone player, else null. Order within each kind is the list's own.
function preferLocal(players) {
    if (!players || players.length === 0) return null;
    for (var i = 0; i < players.length; i++)
        if (players[i] && !isPhone(players[i])) return players[i];
    return players[0] || null;
}

var MUSIC_APP = /spotify|spotube|ncspot|psst|rhythmbox|elisa|lollypop|amberol|strawberry|clementine|audacious|tauon|quod ?libet|deadbeef|tidal|deezer|\bcider\b|feishin|supersonic|sonixd|nuclear|plexamp|youtube.?music|ytmdesktop|gnome.?music|decibels|gapless|cantata|musikcube|\bcmus\b|\bmpd\b|mopidy|\bmocp?\b|termusic|\bkew\b|\bjuk\b|sayonara|exaile|gmusicbrowser|harmonoid|finamp|soundcloud/i;
// These play either; without a name for the file only an album says music.
var EITHER_APP = /chrom|firefox|helium|brave|vivaldi|\bopera\b|\bedge\b|\bzen\b|librewolf|waterfox|floorp|epiphany|falkon|qutebrowser|browser|mpv|vlc|celluloid|totem|showtime|haruna|smplayer|clapper|\bdragon\b|kodi|stremio|jellyfin|plex|freetube|gstreamer/i;
var MUSIC_SITE = /^https?:\/\/([^\/]*\.)?(music\.youtube\.com|spotify\.com|soundcloud\.com|bandcamp\.com|music\.apple\.com|tidal\.com|deezer\.com)(\/|$)/i;
var AUDIO_FILE = /\.(mp3|flac|ogg|oga|opus|m4a|m4b|aac|wav|wma|aif|aiff|alac|ape|wv|mka)$/i;
var VIDEO_FILE = /\.(mp4|m4v|mkv|webm|avi|mov|wmv|flv|mpg|mpeg|ts|m2ts|ogv|3gp)$/i;

// True when what this player is playing is music (or other audio), not video.
function isMusic(player) {
    if (!player) return false;
    var meta = player.metadata || {};
    var url = String(meta["xesam:url"] || "").replace(/[?#].*$/, "");
    if (MUSIC_SITE.test(url) || AUDIO_FILE.test(url)) return true;
    if (VIDEO_FILE.test(url)) return false;
    var album = String(player.trackAlbum || "").trim();
    if (album !== "") return true;
    // Not a phone's player: its name is the phone's.
    var app = isPhone(player) ? "" : [player.identity, player.desktopEntry,
        String(player.dbusName || "").replace("org.mpris.MediaPlayer2.", "")].join(" ");
    if (EITHER_APP.test(app) && !/youtube.?music/i.test(app)) return false;
    if (MUSIC_APP.test(app)) return true;
    return String(player.trackArtist || "").trim() !== "";
}

// The players in a list that are playing music, in its order.
function music(players) {
    var out = [];
    for (var i = 0; players && i < players.length; i++)
        if (isMusic(players[i])) out.push(players[i]);
    return out;
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = { PHONE_NAME: PHONE_NAME, isPhone: isPhone, localPlaying: localPlaying, preferLocal: preferLocal,
                       isMusic: isMusic, music: music };
}
