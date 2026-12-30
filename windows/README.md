# RSMP3 for Windows

Electron app in plain HTML/CSS/JS (no framework, no build step for the UI). A simple player like the Quest one:
no games, and settings are only themes, EQ and crossfade (the owner's request).

- `main.js`: windows, dialogs, the `rsmp3://app/` pages (songs and covers are served from there), updater.
- `library.js`: every folder with songs in the added music folders (`config.roots`) is a playlist, a picture in it is the cover (without one there is no cover, like on the iPhone).
  `Inbox` and `RSFormat` are ignored. Tags are cached in `library.json`.
- `tags.js`: read and write tags (node-taglib-sharp), rename and move songs. Writes go to a copy that replaces the song.
- `ui/player.js`: two decks → crossfade → EQ → limiter. `ui/app.js`: the main window's screens.
- `ui/clawd.js`: the Clawd theme's pet. Walks along the player bar with the song (drag = seek), hops to the bass,
  watches the mouse, naps when idle, gets dizzy when circled. Only runs while the theme is on.
- `ui/scenes.js`: the moving backgrounds. Northern Lights and Neon Rain (WebGL, move with the music) and Video (the user's own clip
  under a minute, copied to `video` in the settings folder). They pause while the window is minimized.
- `ui/convert.js`: the formatter's "Convert to .mp3". Chromium decodes, LAME (`wasm-media-encoders`) encodes at 256 kbps, `tags.saveMp3` copies tags and cover.
  Old files go to the recycle bin or, if kept, into `RSMP3 originals`, which the library and the formatter ignore.
- `ui/formatter.*`: the formatter is its own window that looks 1:1 like Ear Tag (Linux), with the iPhone
  formatter's fields (file name, title, artist, album) and buttons (save & next, artist & album to all songs,
  add saved songs to a playlist). It doesn't use the app's themes.

Run: `npm install && npm start`. Test: `npm test` (tags test needs ffmpeg).
Build: `.github/workflows/build-exe.yml` on pushes that touch `windows/`. Pushes to `main` publish
`releases/download/windows-latest/RSMP3-Setup.exe`; installed apps update themselves from there (checked at
start and every hour; a green "Update & restart" button shows at the top, closing the app installs it too; log: `%APPDATA%/RSMP3/update.log`). The installer isn't code-signed, so Windows SmartScreen warns once.
