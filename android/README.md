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
| Shop & full economy | `feature/shop/ShopScreen.kt`, `feature/profile/ProfileScreen.kt`, `feature/wallet/`; black-market items via `Shop.register(...)` |
| Pet & quests | `feature/pet/`, `feature/quests/`; quests listen to the economy with `Economy.addListener(EconomyListener)`; own save file with `JsonFile("quests.json", …)` |
| Tap games | add `GameEntry`s to `games/casino/CasinoGames.kt`, `games/skill/SkillGames.kt`, `games/justforfun/FunGames.kt` |
| Audio effects | `playback/AudioEffects.kt` (Media3 `AudioProcessor` chain), speed/pitch via `playbackParameters`, settings cards in `ui/settings/SettingsScreen.kt` (`SettingsCards.list`) |

Rules from the iOS app still hold: every coin is the ♿ `CoinIcon` (never 🪙), Döner clicker
stays outside the economy, gambling games use `Luck`, and never add a field without a default
to an existing saved class.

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
