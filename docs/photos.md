# Photos

`bin/rime-photos` is Rime's app for the pictures and films on the phone. `bin/rime-photos-backup` sends them to the owner's own Google Photos. The two only meet in a small status file, and neither keeps anything running.

## What goes where

| File | Goes to |
| --- | --- |
| JPEG, HEIC, AVIF, PNG, WebP, GIF, BMP, TIFF, camera raws up to 200 MB | Google Photos, as it is |
| MP4, MOV, MKV, 3GP, AVI up to 20 GB | Google Photos, as it is |
| JPEG XL, WebM, and what Google Photos refuses | Google Drive, in a folder called Rime Photos |
| Darkroom's folders, and what came from Google Photos | nowhere |

Originals are sent and they count towards the Google storage. By default files go on Wi-Fi while the phone charges. The phone says so at 85 % and 95 % of the storage used.

## What Google doesn't allow an app

Google's Library API lets an app add pictures and see only the ones it added. It has no way to delete one. Its rules also forbid an app that takes Google Photos' place. So:

- the whole library, its albums, faces and search are Google's own site, which the app opens;
- deleting in the app takes a picture from the phone alone, into the phone's bin, and the app says so. For one that was sent it offers to open it in Google Photos, to delete it there too;
- pictures come from the library to the phone by Google's own picker, one choice at a time.

## Connecting

Rime has no key of its own to give out. The owner makes one that works for their account alone. Google's Personal mode needs no review.

1. Open <https://console.cloud.google.com/auth/overview/personal>, choose **Desktop app** and download the key. It is a file called `client_secret_….json`, and Google shows it once.
2. In the same project, turn on [Photos Library](https://console.cloud.google.com/apis/library/photoslibrary.googleapis.com), [Photos Picker](https://console.cloud.google.com/apis/library/photospicker.googleapis.com) and [Drive](https://console.cloud.google.com/apis/library/drive.googleapis.com).
   The same project can serve mail notifications: turn on Gmail too and make a second Desktop app key for them. Use the account the mail comes to. The rest of that is in rime-os, `docs/mobile/push.md`.
3. In Photos, under Google, press Connect and then Sign in with Google. Tick every box.

A project in Personal mode can't become another kind later. Google decides who may use its console, and it may refuse an account under its minimum age. The app then still shows and shares pictures and opens Google Photos, and only the backup is missing.

The key and the sign-in are kept in the keyring, and the downloaded file is deleted. What is asked for: `photoslibrary.appendonly` (add), `photospicker.mediaitems.readonly` (what is picked) and `drive.file` (its own files, and how much storage is left). Disconnect tells Google to forget the sign-in. Whether that also ends another sign-in of the same project isn't known yet.

## Installing

- `src/native/photos/build-photos.sh <import root> <moc>` builds the plugin; the app finds it by `QML_IMPORT_PATH`. HEIC, AVIF, JPEG XL and raws need KDE's kimageformats.
- On the `PATH`: ffmpeg, `secret-tool`, `busctl`, `gio`, `wl-copy`, `notify-send`, `systemd-inhibit`.
- `dots-extra/photos-app` has the desktop entry, the icon and the user units. Enable `rime-photos-backup.timer`; it does nothing until backup is on.
- `RIME_PHOTOS_OPEN` names a command that opens a page of Google's, `RIME_PHOTOS_EDIT` one that edits a picture.

## Tests

`tests/photos-backup-test.py` and `tests/run-photos-app-test.sh` run against `tests/photos-google-fake.py`, written from Google's documentation. They show what Rime does, not what Google does.
