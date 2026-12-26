# RSMP3: project notes for Claude

A private, minimalist iOS MP3 player (iPhone + iPad) with a hidden "fun" side: games, a pet, a full coin economy.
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
- **Döner Clicker must stay outside the economy:** no coins, no XP, no shop items for it (it was "way too OP").
- **Release without asking:** once a fix or feature is done and its test build passes, merge it to `main` yourself and
  tell him the build number. He doesn't want to be asked first.
- **Small fixes:** if he says "don't log this" or "don't change the version", leave `MARKETING_VERSION` and
  Changelog.swift alone.
- **Settings:** settings open by shaking the phone or swiping right on the home screen, and are disabled inside the
  games screen.
- **Home screen stays clean, with no buttons.**
  - Triple-tap → games screen.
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
   - A common error is calling `@MainActor` APIs (`StatsStore.dayKey`, `Economy.shared` …) from a nonisolated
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
  - It calls `Economy.shared.listened(seconds:)`.
- **Sound.swift:** PlaybackSettings and loudness leveling.
- **StereoFX.swift:** custom AUAudioUnit for 8D, width and boost.
- **Separation.swift:** on-device Spleeter (vocals and instrumental).
- **Equalizer.swift:** presets and per-playlist EQ.
- **Crossfade.swift**, **Lyrics.swift**, **Stats.swift** (StatsStore, stats screen) and **Wrapped.swift**.
- **ContentView.swift:** root view.
  - Covers the home screen gestures, ghost and gravity flags, the search overlay, the games screen overlay,
    PlaylistView, MiniPlayer, ArtworkView and CoverTile.
- **PlayerView.swift:** full player with shuffle and repeat glass popovers and vinyl mode.
- **AnimatedCover.swift:** `Song.mp4` next to `Song.mp3` loops as the cover.
- **Search.swift**, **Gravity.swift** (tilt physics home screen), **Shake.swift** (shake, ghost gesture, dynamic
  "welcome back." intro), **Theme.swift** (themes, Liquid Glass, `LiquidGlassBackground`, colour from cover).
- **SettingsView.swift:** dropdown cards in this order: Updates (+ update log), Sync, Themes, EQ, Crossfade, Slowed+reverb,
  Nightcore, Leveling, Sleep timer, Resume, Playback, 8D, Boost, Width, Vinyl, Vocals, Games titles, Formatter, MP4.
- **FormatterView.swift** + **TagEditor.swift:** ID3/FLAC tag editor for files in `RSFormat`.
  - **MP3Converter.swift** converts M4A files in `RSFormat` to MP3 (256 kbps) with LAME from `Vendor/lame`.
  - The pink "Add to playlist" button moves the songs saved in the formatter (`formatter.edited`) into one playlist.
    M4A files kept after converting go to `RSFormat/M4A originals`, which the formatter ignores.
  - The purple "Artist & album to all songs" button copies only artist and album.
- **CloudSync.swift:** live sync of the game save with the iPad and the Quest app (Firebase Realtime Database via
  REST + server-sent events, no SDK). Path `sync/<CODE>/<name>` holds `{json, at, by, xp}`; `json` is the store's
  save as-is. Synced stores: economy, quests, empire, finance, pet, duel, selfbets. Each store calls
  `CloudSync.shared.touch("<name>")` in `save()` and has `syncData()` / `applySynced(_:)` at the end of its file.
  A new synced store needs both plus an entry in `CloudSync.channels` (and the name in Android's `CloudSync.names`).
  Conflict rule: the other device's save wins unless this one changed too and has more XP.
  DB URL: GitHub secret `SYNC_DB_URL` (Info.plist `SyncDatabaseURL`) or typed in Settings › Sync.
- **Updater.swift**, **Changelog.swift**, **VideoPlayer.swift** (MP4 player, AppDelegate orientation),
  **Shortcuts.swift** (Siri "heart current song").

**Games screen (FunMode.swift hub)**
- **Hub layout:** an "apps" grid, then the games in three sections: 🎰 casino (`casinoTiles`), 🕹️ skill
  (`skillTiles`) and 🎈 just for fun (`funTiles`, no coins).
  - Navigation is the `Game` enum: add a case, a `switch` branch and a tile in the right section.
  - `EconomyOverlay`, `EventOverlay` and `FinanceNotice` are layered on top.
- **Games.swift:** 123, blackjack, coin flip. Also holds `secureRandom`, `delay()` and `CoinFace` (the ♿ coin art).
- **Games2.swift:** 8-ball, roulette. **Games3.swift:** Russian roulette, slots, magic mirror.
- **Games4.swift:** guess the song, Flappy, double or nothing, tic-tac-toe. Also holds `GameButton`.
- **Games5.swift:** Snake (smooth, wraps through walls), daily fortune cookie, `SeededRandom`.
- **Games6.swift:** Mines, Crash, Döner stack. **DonerClicker.swift:** Cookie-Clicker-style, outside the economy.
- **Games7.swift:** gambling: Hi-Lo, Onion tower, Limbo, Dice, Plinko, Video poker (`PokerHand`), Shell game, Hot
  potato, Wheel (`MultiplierWheel`), Coin pusher (pile saved in `pusher.pile`). Also holds `hapticTap`, `hapticNote`,
  `OptionPill`, `RoundResult`. `CardFace` / `CardBack` from Games.swift are shared.
- **Games8.swift:** skill games that `earn(…, .games, …)`: Döner rush, Meat slicer, Endless roller, Cover memory, Lock
  picker (CoreMotion tilt + haptics), Basketball.
- **Games9.swift:** more skill games: Sauce aim, Onion juggling, Tilt maze (CoreMotion), Spit spinner, Döner drop
  (falling blocks with handheld rules: 7-bag, hold, 5 next, ghost, SRS kicks, T-spins, B2B; d-pad + A/B under it).
- **Games10.swift:** casino: Döner derby, Pachinko, Craps, Street crossing, Giant slots, Multi slots. `SlotMath.spin()`
  shares the classic Slots odds (`Reel`, `slotReel`, `jackpotSymbol` and `SlotsGame.payout` live in Games3.swift).
- **Games11.swift:** skill: Onion invaders, Döner catch (100 per catch, a comeback game), Perfect pour, Döner 2048,
  Döner jumper (tilt).
- **Tile titles:** every game tile has a title (`GameTile("Name") { … }`) in light serif italic like the "have fun!!!"
  intro. The colour is `@AppStorage("games.titleColor")` (hex, default white), set in Settings › Games titles.
  Tiles of games that pay coins show a small `CoinIcon` after the title; pass `coins: false` for games that don't
  (123, 8-ball, magic mirror, tic-tac-toe, Döner clicker).
- **Quests.swift:** Missions (3 a day), daily/weekly/monthly challenge and the casino VIP card (tiers by lifetime coins
  bet, cashback on net gambling losses, daily gift). Own store `quests.json`. Economy reports into it from `earn`
  (.games only), `bet`, `payout`, `played`, `count` and `listened`. New trackable things go in `QuestMetric`.
- **Coins:** every coin in the app is the golden ♿ coin (`CoinIcon` / `CoinFace`). Never use the 🪙 emoji or an SF
  coin symbol. In a Canvas or plain text use `CoinGlyph.image(size)` / `CoinGlyph.text(string)`.
- **Canvas gotcha:** a nested func inside a `Canvas` closure is nonisolated. Copy `@MainActor` model values into
  locals first, or mark static constants `nonisolated static let`.
- **BossFight.swift:** three onion bosses, bullet-hell, gear from the shop. **Pet.swift:** 🦊 pet with rooms, needs,
  5 evolution stages. **Diary.swift:** entries, pinned songs, Face ID lock.

**Economy** (♿ coins; separate JSON files in Application Support)
- **Economy.swift:** wallet, transactions (`CoinCategory`), XP and levels, ranks, `AppAchievements`, shop catalogue
  (`Shop.items`), `BetBar`, `CoinAmount`, level-up card.
  - Persisted in `economy.json`.
  - Gambling games call `bet()`, then `payout()` or `lost()`.
  - `Luck` (v7.7): `payout` adds 5 % to wins. Each game makes its win chance ~10 % higher with `Luck.win(p)`,
    `Luck.retry(p)` (roll a losing round once more) or `Luck.rescue(p)` (turn a hidden loss into a win).
    New gambling games must use these too.
  - `Prices.up()` adds 15 % to everything you buy: `ShopItem.price` / `PropertyType.price` are computed from
    `basePrice`. XP gains are ×0.6 (`Economy.xpRate`); levels come from total XP, so never change `xpNeeded`.
  - Normal games call `earn(…, .games, …)` and `played()`.
  - The `Saved` struct uses synthesized Codable. **Never add non-optional fields to a saved struct that already
    exists**, or old saves stop decoding and get reset. Use optionals or a new store.
- **EconomyViews.swift:** Wallet, Shop, Profile.
- **SecretShop.swift:** black market and the daily hidden 🗝️ (`SecretKey(spot:)` placed in screens).
- **Finance.swift:** stocks (deterministic price formula, so it has a forecast), bank, lotto + scratch cards.
  Persisted in `finance.json`.
- **Empire.swift** + **EmpireViews.swift:** real estate, crypto (random-walk with events and rug pulls), rivals
  (Zwiebel Zoran), trophy room, heists, random events. Persisted in `empire.json`.

## Style

- **Look:** dark, minimal. Glass cards via `.themedSurface(cornerRadius:)`, buttons with `PlopButtonStyle()`, the back
  arrow is `BackArrow`.
- **Feel:** haptics on actions. Serif italic lowercase for little status lines ("you won!!!", "you lost.").
- **Humour:** döner, ♿ and onion jokes are part of the app's humour. Keep the owner's tone.
- **Device:** you can't test on a device, so be careful, and ask the owner to report bugs.

## Web preview (for friends)

- `web/` is a playable demo of the app in plain HTML/CSS/JS (no build step, no framework), made for PC browsers.
  Link: https://wn24s85fsv-alt.github.io/rsmp3player/preview/
- The iOS build copies it to `/preview/` with `web/tools/publish.sh`, so it goes online with each push to `main`.
- `core.js` (helpers, icons, coins, stats), `player.js` (songs, audio chain), `games.js` (the 12 playable games and the
  dimmed "only in the real app" tiles), `app.js` (screens, gestures, keyboard).
- It is a separate copy, so app changes don't show up there by themselves. Keep odds and pay-outs equal to the app.
- The songs are original and made by `web/tools/make_songs.py`. Never put real (copyrighted) songs or covers in `web/`.
- To try it locally, use a server that supports range requests, or skipping inside songs won't work.

## Android / Meta Quest port

- Lives in `android/` (Kotlin + Jetpack Compose, Media3). See `android/README.md` for the
  layout and where each feature plugs in.
- Built by `.github/workflows/build-apk.yml` on pushes that touch `android/`; the iOS build
  ignores those paths. Pushes to `main` publish `releases/download/android-latest/rsmp3-quest.apk`.
- Claude's sandbox has no Android SDK, so the CI build is the compile check.
