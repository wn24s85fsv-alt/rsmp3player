# RSMP3: project notes for Claude

A private, minimalist iOS MP3 player (iPhone + iPad). The games live only in the Quest app and the web preview.
It is sideloaded by its owner only. Claude writes all the code. The owner talks in English (sometimes German), is not a
developer, and reads replies on a phone, so keep replies short, plain and in English.

## Owner's rules (always follow)

- **Don't change the repo when the owner says "just a question", "don't do anything" or "just answer".** Answer only.
- **Never ask for, receive or handle the .p12, provisioning profiles or passwords in chat.** The owner adds them as
  GitHub secrets himself.
- **No YouTube (or other protected-site) downloader.** It was declined for legal reasons (German OLG Hamburg ruling on
  YouTube's "rolling cipher"). Offering legal alternatives is fine.
- **Rejected ideas, don't suggest again:** karaoke mode, music visualizer, Live Activity / Dynamic Island (no second
  profile possible with his iOSRocket cert), stable/experimental channels, a public signing website.
- **Quest app: Döner Clicker must stay outside the economy:** no coins, no XP, no shop items for it (it was "way too OP").
- **Release without asking:** once a fix or feature is done and its test build passes, merge it to `main` yourself and
  tell him the build number. He doesn't want to be asked first.
- **Small fixes:** if he says "don't log this" or "don't change the version", leave `MARKETING_VERSION` and
  Changelog.swift alone.
- **Settings:** settings open by shaking the phone or swiping right on the home screen.
- **Home screen stays clean, with no buttons.**
  - Hold 3 s → stats.
  - 5 taps → gravity mode.
  - Pull down → search.
  - Three-finger double-tap → ghost mode.
  - Glowing ❤️ top right → Wrapped.

## How a release works

1. Change code in `MP3Player/` (SwiftUI, iOS 17+, Swift 5 language mode, built with the Xcode 26 / iOS 26 SDK).
2. For a real update:
   - Bump `MARKETING_VERSION` in `project.yml`.
   - Add an entry at the top of `entries` in `MP3Player/Changelog.swift`, with `new` / `changed` / `fixed` / `removed`.
3. Commit as `-c user.name="Claude" -c user.email="noreply@anthropic.com"` and push to `main`.
   - Every push triggers `.github/workflows/build-ipa.yml`.
   - For doc-only commits, put `[skip ci]` in the message so no new build or update appears.
4. Watch the build with `gh run list -L1` and `gh run view <id>`. It takes about 8–12 minutes.
   - On failure: `gh run view <id> --log-failed | grep error:`.
   - A common error is calling `@MainActor` APIs (`StatsStore.dayKey` …) from a nonisolated
     static/default argument. Mark those `@MainActor`.
5. Tell the owner the build number and: shake → Settings › Updates › Install update.
   - iPad has its own signed copy and update link (`/ipad/`).
   - The in-app updater compares `version.json` `build` with `CFBundleVersion` (= GitHub run number).

CI details:
- Unsigned xcodebuild on `macos-15-intel`, then codesign with the secrets.
  - Secrets: `P12_BASE64`, `P12_PASSWORD`, `PROVISION_BASE64`, plus `IPAD_P12_BASE64`, `IPAD_P12_PASSWORD`,
    `IPAD_PROVISION_BASE64`.
  - The .p12 is re-packed with openssl@3 to PBE-SHA1-3DES.
  - The LiveActivity appex is dropped (no profile for it).
- ONNX Runtime 1.32.0 comes from the NuGet package. The ObjC wrapper is vendored in `Vendor/ORTObjC`.
- GitHub Pages serves the IPA, the manifest, `version.json` and the install page:
  https://wn24s85fsv-alt.github.io/rsmp3player/ (iPad: `/ipad/`).
- Shell network from Claude's sandbox is limited, so don't rely on curl to github.io.

## Files

**Music player**
- **Player.swift:** library (folders = playlists, the image in a folder = its cover; `Inbox` and `RSFormat` are
  ignored). It also contains:
  - The AVAudioEngine chain: 2 decks → mixer → boost → varispeed → 10-band EQ → nightcore sparkle EQ → reverb →
    StereoFX → limiter. Speed comes from `PlaybackSettings.effectiveSpeed` (nightcore and slowed are exclusive).
  - Crossfade, gapless, smooth pause, smart shuffle, sleep timer, resume, favourites, remote commands, animated covers.
- **Sound.swift:** PlaybackSettings and loudness leveling.
- **StereoFX.swift:** custom AUAudioUnit for 8D, width and boost.
- **Separation.swift:** on-device Spleeter (vocals and instrumental).
- **Equalizer.swift:** presets and per-playlist EQ.
- **Crossfade.swift**, **Lyrics.swift**, **Stats.swift** (StatsStore, stats screen) and **Wrapped.swift**.
- **ContentView.swift:** root view.
  - Covers the home screen gestures, ghost and gravity flags, the search overlay,
    PlaylistView, MiniPlayer, ArtworkView and CoverTile.
- **PlayerView.swift:** full player with shuffle and repeat glass popovers and vinyl mode.
- **Clawd.swift** (Clawd theme: the pet, finger watching, pixel corners), **NorthernLights.swift** (+ Neon Rain; Metal shaders compiled
  on the device, the city one is in **NeonRainShader.swift**) and **MusicPulse.swift** (bass/mids/treble for both, from a render notify on `boostNode`). They match the
  Windows app's `clawd.js` and `scenes.js`. The Video theme lives in Theme.swift.
- **AnimatedCover.swift:** `Song.mp4` next to `Song.mp3` loops as the cover.
- **Search.swift**, **Gravity.swift** (tilt physics home screen), **Shake.swift** (shake, ghost gesture, dynamic
  "welcome back." intro), **Theme.swift** (themes, Liquid Glass, `LiquidGlassBackground`, colour from cover).
- **SettingsView.swift:** dropdown cards in this order: Updates (+ update log), Themes (+ intro style), EQ, Crossfade, Slowed+reverb,
  Nightcore, Leveling, Sleep timer, Resume, Playback, 8D, Boost, Width, Vinyl, Vocals, Diary, Formatter, MP4.
- **FormatterView.swift** + **TagEditor.swift:** ID3/FLAC tag editor for files in `RSFormat`.
  - **MP3Converter.swift** converts M4A files in `RSFormat` to MP3 (256 kbps) with LAME from `Vendor/lame`.
  - The pink "Add to playlist" button moves the songs saved in the formatter (`formatter.edited`) into one playlist.
    M4A files kept after converting go to `RSFormat/M4A originals`, which the formatter ignores.
  - The purple "Artist & album to all songs" button copies only artist and album.
- **Updater.swift**, **Changelog.swift**, **VideoPlayer.swift** (MP4 player, AppDelegate orientation),
  **Shortcuts.swift** (Siri "heart current song").

- **Diary.swift:** entries, pinned songs, Face ID lock. Opens from Settings › Diary and from a song's hold menu.
- **GamesRemoval.swift:** 9.0 removed the whole games screen, coins, levels and the sync from the iPhone/iPad app at the
  owner's request. This deletes their saves once, on the first start. Don't bring any of it back unless he asks.
  The Quest app (`android/`) keeps its games, save and sync.

## Style

- **Look:** dark, minimal. Glass cards via `.themedSurface(cornerRadius:)`, buttons with `PlopButtonStyle()`, the back
  arrow is `BackArrow`.
- **Feel:** haptics on actions. Serif italic lowercase for little status lines ("welcome back.").
- **Humour:** döner, ♿ and onion jokes are part of the app's humour. Keep the owner's tone.
- **Device:** you can't test on a device, so be careful, and ask the owner to report bugs.

## Web preview (for friends)

- `web/` is a playable demo of the app in plain HTML/CSS/JS (no build step, no framework), made for PC browsers.
  Link: https://wn24s85fsv-alt.github.io/rsmp3player/preview/
- The iOS build copies it to `/preview/` with `web/tools/publish.sh`, so it goes online with each push to `main`.
- `core.js` (helpers, icons, coins, stats), `player.js` (songs, audio chain), `games.js` (the 12 playable games and the
  dimmed "only in the real app" tiles), `app.js` (screens, gestures, keyboard).
- It is a separate copy, so app changes don't show up there by themselves. It still has its demo games.
- The songs are original and made by `web/tools/make_songs.py`. Never put real (copyrighted) songs or covers in `web/`.
- To try it locally, use a server that supports range requests, or skipping inside songs won't work.

## Android / Meta Quest port

- Lives in `android/` (Kotlin + Jetpack Compose, Media3). See `android/README.md` for the
  layout and where each feature plugs in.
- Built by `.github/workflows/build-apk.yml` on pushes that touch `android/`; the iOS build
  ignores those paths. Pushes to `main` publish `releases/download/android-latest/rsmp3-quest.apk`.
- Claude's sandbox has no Android SDK, so the CI build is the compile check.

## Windows app

- Lives in `windows/` (Electron, plain HTML/CSS/JS). See `windows/README.md`.
- No games. Settings are only themes, EQ and crossfade. The formatter is a separate window that looks 1:1 like Ear Tag.
- Built by `.github/workflows/build-exe.yml` on pushes that touch `windows/`; the iOS build ignores those paths.
  Pushes to `main` publish `releases/download/windows-latest/RSMP3-Setup.exe`, and installed apps update themselves.
- `node test/smoke.js` clicks through the real app and also runs here (with `xvfb-run`).
