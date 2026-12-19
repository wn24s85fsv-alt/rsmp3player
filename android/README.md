# RSMP3 for Android / Meta Quest

Native Kotlin + Jetpack Compose port of the iOS app. It runs as a 2D window on the Quest 3S
(controller ray or hand pinch = tap). Build: `.github/workflows/build-apk.yml` (every push
that touches `android/`). Pushes to `main` publish the APK at
`releases/download/android-latest/rsmp3-quest.apk`.

## What stage 1 has
- Music: pick a music folder (Android file picker); every folder in it is a playlist, the
  first image is the cover. Media3 ExoPlayer in a background `MediaSessionService`
  (`playback/PlaybackService.kt`), system media controls, resume, favourites, shuffle, repeat.
- Economy: `economy/` is a port of Economy.swift (wallet, history, XP/levels/ranks,
  achievements, shop catalogue, `Luck`, `Prices`, `GamePay`). Saved in `saves/economy.json`
  with the iOS field names (dates = seconds since 2001, like Swift).
- Listening pays 1 ♿ a minute (from the service, so also with the window closed).
- Screens: home (covers), playlist, player + mini player, games hub, wallet, settings.
  Shake-to-settings is the gear button; games are the controller button on the home screen.

## Where later stages plug in
| Stage | Files to touch |
|---|---|
| Shop & full economy | `feature/shop/ShopScreen.kt` (done), `feature/vip/VIPScreen.kt` (data in `Quests`), `feature/empire/` (real estate, `empire.json`; crypto/rivals/heists add fields to `EmpireState`), `feature/profile/`, `feature/wallet/`; black-market items via `Shop.register(...)`. Coin amounts are `Long` (balance, transactions); `earn`/`spend`/`CoinAmount` take Int or Long |
| Pet & quests | `feature/pet/`, `feature/quests/`; quests listen to the economy with `Economy.addListener(EconomyListener)`; own save file with `JsonFile("quests.json", …)` |
| Tap games | add `GameEntry`s to `games/casino/CasinoGames.kt`, `games/skill/SkillGames.kt`, `games/justforfun/FunGames.kt` |
| Audio effects | `playback/AudioEffects.kt` (Media3 `AudioProcessor` chain), speed/pitch via `playbackParameters`, settings cards in `ui/settings/SettingsScreen.kt` (`SettingsCards.list`) |

Rules from the iOS app still hold: every coin is the ♿ `CoinIcon` (never 🪙), Döner clicker
stays outside the economy, gambling games use `Luck`, and never add a field without a default
to an existing saved class.

## Updates
`update/Updater.kt` checks `releases/download/android-latest/version.json` at every app start
(and from Settings › Updates). If `build` is higher than the app's versionCode, it downloads
`rsmp3-quest.apk`, checks it is the same app with a higher build, and installs it with
`PackageInstaller`. The first time, Android asks to allow "install unknown apps" for RSMP3;
after that each update is one tap on Update (Android 12+ may skip even that once the app has
installed itself). Auto update can be turned off in Settings › Updates.
## Live sync with the iPhone
`data/CloudSync.kt` (same protocol as `MP3Player/CloudSync.swift`): Firebase Realtime Database
over REST + server-sent events. Settings › Sync: type the code from the iPhone. Every
`JsonFile` registers itself in `Stores.files`; its writes are uploaded a few seconds later.
`JsonFile.writeNow` keeps JSON fields the Quest doesn't know, so iPhone-only progress survives.
A store shows a save from the other device live if it sets `file.onRemote = { state = it; refresh UI }`
(Economy does). Stores without it get the save on the next app start (`saves/sync-inbox/`).

## Signing
`keystore/sideload.jks` (password `rsmp3sideload`) signs every build so updates install over
the old app. To use a private key instead, add the secrets `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD` (and optionally `ANDROID_KEY_ALIAS`). Changing the key once means
uninstalling the app first.

## Mini games (stage: games)
- `games/GameKit.kt`: shared pieces for every game: `SkillPay` (skill games pay **1,000,000 ♿ per
  point** on the Quest), `GameFrame`, `Playfield`, `FrameLoop`, `HoldPad`/`TapPad`, `RoundOver`,
  `Best` scores, `pointerAll` (the controller ray hovers, so pointing works without pressing).
- Skill (`games/skill/`): Flappy, Döner stack, Endless roller, Döner drop, Döner catch, Snake,
  Guess the song, Döner rush, Meat slicer, Cover memory, Lock picker, Basketball, Sauce aim,
  Onion juggling, Tilt maze, Spit spinner, Onion invaders, Perfect pour, Döner 2048, Döner jumper,
  plus the daily Fortune cookie (a bonus, not a skill payout).
  The phone's tilt games work by pointing: Lock picker (point around the lock), Tilt maze (the
  ball rolls towards where you point), Döner jumper (the döner follows your pointer).
- Just for fun (`games/justforfun/`): 123, 8-ball, Magic mirror, Tic-tac-toe, Döner clicker
  (outside the economy).
- Casino: Plinko (`games/casino/Plinko.kt`, with `BetChips`).
- Apps row: Duel vs Knoblauch Kevin (`feature/duel/`, `duel.json`) and Bet on me
  (`feature/selfbet/`, `selfbets.json`, keeps its own daily tally from economy events).

## Look settings (themes)
`ui/theme/ThemeStore.kt` (iOS: `ThemeStore` in Theme.swift) holds the look, saved in SharedPreferences
`look`: theme (OLED, Liquid Glass, Image), glass colour (presets, shop colours, rainbow slider, hex,
"Color from cover"), background picture (`files/background.jpg`), games title colour and vinyl mode.
`ui/theme/ThemeBackground.kt` draws the background behind every screen; `Palette.glass` follows the
theme, so every `Modifier.glass()` card is tinted. Settings cards: `ui/settings/LookCards.kt`.

## See-through theme and mixed-reality mode
- **See-through** (Settings › Themes): `ThemeBackground` draws nothing and `MainActivity.useSeeThroughWindow`
  clears the window (the activity theme is translucent). Whether Horizon OS shows the room behind a normal
  2D window is up to the system.
- **Mixed reality** (Settings › Themes › Open in my room): `mr/MixedRealityActivity.kt`, an immersive
  Meta Spatial SDK activity (`com.oculus.intent.category.VR`) with passthrough on. It shows `PlayerScreen`
  on one transparent, grabbable panel placed in front of you. The back arrow returns to the 2D window
  through the Quest home (`extra_launch_in_home_pending_intent`).
