import SwiftUI

/// Every version of the app, newest first. New versions get added at the top.
struct ChangelogEntry: Identifiable {
    let version: String
    let date: String
    let new: [String]
    var changed: [String] = []
    var fixed: [String] = []
    var removed: [String] = []
    var id: String { version }
}

enum Changelog {
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(version: "9.2", date: "Dec 30, 2026",
            new: ["Neon Rain theme: a rainy city at night behind a wet window. The windows and neon tubes light up with the music, and big drops and new songs bring soft lightning"]),
        ChangelogEntry(version: "9.1", date: "Dec 30, 2026",
            new: ["Clawd theme: he walks along the mini player with the song, hops to the bass and watches your finger. Tap him, drag him to skip, or circle him until he's dizzy. A second one peeks over the big cover",
                  "Northern Lights theme: a night sky that moves with the music, with a shooting star for every new song",
                  "Video theme: your own short MP4 (up to a minute) as a looping background"]),
        ChangelogEntry(version: "9.0", date: "Dec 29, 2026",
            new: [],
            changed: ["All 14 exclusive glass colours and all intro styles are free now (Settings › Themes)",
                      "The diary moved to Settings › Diary. Your entries stay"],
            removed: ["The whole games screen: every game, coins, levels and XP, shop, VIP, missions, pet, boss fights, stocks, bank, lotto, real estate, crypto, rivals and heists. All saved progress on this device is deleted",
                      "Sync, because it only synced the games. The Quest app keeps its games and its save"]),
        ChangelogEntry(version: "8.4", date: "Dec 24, 2026",
            new: ["Formatter: pink Add to playlist button. Pick a playlist and every song you saved moves there in one tap, with its lyrics and animated cover. Songs you haven't saved stay in RSFormat"]),
        ChangelogEntry(version: "8.3", date: "Dec 23, 2026",
            new: ["Formatter: new File name field that renames the file itself. Lyrics and an animated cover with the same name are renamed too"]),
        ChangelogEntry(version: "8.2.1", date: "Dec 23, 2026",
            new: [],
            fixed: ["The song position no longer jumps to the end when you lock the phone and open the app again",
                    "Pausing with the AirPods stem and pressing again now resumes the music"]),
        ChangelogEntry(version: "8.2", date: "Dec 23, 2026",
            new: ["Formatter: converts M4A songs to MP3. Tap Convert, and title, artist, album and cover come along. You choose if the M4A files are deleted or kept"]),
        ChangelogEntry(version: "8.1.3", date: "Dec 22, 2026",
            new: [],
            changed: ["Formatter: tells you when files are skipped because they aren't MP3 or FLAC"],
            fixed: ["Formatter: MP3 and FLAC songs without .mp3 or .flac in their name now show up. Saving one adds the ending, so it also works in playlists",
                    "Formatter: songs inside a folder in RSFormat now show up",
                    "Formatter: songs you add in the Files app show up as soon as you come back, without pressing Refresh"]),
        ChangelogEntry(version: "8.1.2", date: "Dec 22, 2026",
            new: [],
            fixed: ["Adding or removing a favourite in a playlist works while music is playing. Before, the hold menu flickered and could ignore your tap"]),
        ChangelogEntry(version: "8.1", date: "Dec 15, 2026",
            new: ["5 new VIP tiers after Diamond: Ruby, Emerald, Black card, Royal döner and ♿ Legend (1 billion bet, 25 % cashback, 10 million daily gift)",
                  "6 more properties after Planet Döner: Döner Sun, Döner Galaxy, Black hole, Döner time machine, Döner multiverse and The first spit (level 50)"],
            changed: ["Skill games that paid 100 coins now pay 25,000: Flappy (per pipe), Döner stack (per layer), Döner catch (per catch), Döner drop (per line, combo +2,500) and Endless roller (per coin)",
                      "Every other skill game pays 70 times more (Snake, Döner rush, Meat slicer, Cover memory, Lock picker, Basketball, Sauce aim, Onion juggling, Tilt maze, Spit spinner, Onion invaders, Perfect pour, Döner 2048, Döner jumper, Guess the song)",
                      "Knoblauch Kevin's duel scores and the skill-game goals in Bet on yourself grow to match"]),
        ChangelogEntry(version: "8.0.1", date: "Dec 15, 2026",
            new: ["6 new properties after the Private island: Döner Arena (level 30), Kebab Tower (32), Döner Air (34), Cruise ship (36), Moon base (38) and Planet Döner (40, 2 billion coins, 650 million rent an hour)"]),
        ChangelogEntry(version: "8.0", date: "Dec 15, 2026",
            new: ["Plinko auto drop: hold Drop for 3 seconds and it turns green Liquid Glass and keeps dropping balls at your bet until you tap Drop again. The bet and risk are locked while it runs",
                  "Plinko big wins: a ball in the far left or far right slot shakes the board and sprays graffiti on it",
                  "Plinko themes (🎨 top right): change the background, balls and pins. Each has presets (Neon night, Space, Döner shop, 8-ball, ♿ coin, onion pins …), coloured Liquid Glass like the home screen, or your own picture from Photos or Files"]),
        ChangelogEntry(version: "7.9", date: "Dec 15, 2026",
            new: ["Duel (games screen): your new rival Knoblauch Kevin 🧄 picks 3 skill games every day and posts a score in each. His scores grow through the day and are final at 8 pm. Beat 2 of 3 to win 2,000+ coins (more with a win streak), beat all 3 for 1,000 extra. Every win makes him stronger, and you can trash-talk him",
                  "Bet on yourself (games screen): bet coins on your own goal for today, like listening for 1 hour, earning 4,000 in skill games or beating Kevin. Make it before midnight and win your stake ×1.5, ×2 or ×3. Up to 3 bets a day",
                  "Tap a game in the Duel screen to play it straight away"]),
        ChangelogEntry(version: "7.8", date: "Dec 15, 2026",
            new: ["Rent pays out every real hour, straight into your wallet. You don't have to press Collect any more (it's still there for the part of an hour that's not done yet)"],
            changed: ["Rent is now per hour instead of per day: the Döner stand pays 700 an hour, the Private island 850,000 an hour. It still piles up for at most 3 days"]),
        ChangelogEntry(version: "7.7.1", date: "Dec 15, 2026",
            new: [],
            changed: ["Rent is 10 times higher on every property: the Döner stand now pays 700 a day, the Private island 850,000. A property pays itself back in about 3 days"]),
        ChangelogEntry(version: "7.7", date: "Dec 15, 2026",
            new: [],
            changed: ["House luck: every gambling win pays 5 % more and every gambling game is about 10 % more likely to win (casino games, scratch cards; lotto wins pay 5 % more)",
                      "Everything you buy costs 15 % more: shop, black market, houses and upgrades, heist crews, lotto tickets, scratch cards",
                      "Leveling is harder: you get 40 % less XP. The levels you already have stay"]),
        ChangelogEntry(version: "7.6.2", date: "Dec 14, 2026",
            new: ["Döner drop combo bonus: clear lines with pieces in a row and every line pays 10 more (110, 120, 130 …)",
                  "A one-time sorry gift of 5,000 ♿ for the Döner drop payout bug, waiting on the games screen"]),
        ChangelogEntry(version: "7.6.1", date: "Dec 14, 2026",
            new: [],
            fixed: ["Döner drop now pays the 100 coins the moment you clear a line. Before, leaving with the back arrow lost them"]),
        ChangelogEntry(version: "7.6", date: "Dec 14, 2026",
            new: ["6 new casino games: Döner derby (horse race), Pachinko with a tulip jackpot screen, Craps, Street crossing (cash out before you get run over), Giant slots (a huge machine with a real lever) and Multi slots (3 to 5 machines at once)",
                  "5 new skill games: Onion invaders, Döner catch (100 coins per ingredient), Perfect pour, Döner 2048 and Döner jumper",
                  "The games screen is split into Casino, Skill and Just for fun"],
            changed: ["Flappy shows the coins you won on the game-over card"]),
        ChangelogEntry(version: "7.5", date: "Dec 14, 2026",
            new: ["Missions (games screen): 3 small missions every day, plus a daily, a weekly and a monthly challenge with big rewards (1,500 / 10,000 / 50,000 coins)",
                  "Casino VIP card: every coin you bet moves you up from Bronze to Silver, Gold, Platinum and Diamond. Higher tiers give more cashback on your losses (up to 10 %) and a daily gift (up to 2,000 coins)",
                  "A red dot on Missions when something is ready to claim",
                  "New achievement: Mission maniac"]),
        ChangelogEntry(version: "7.4.2", date: "Dec 14, 2026",
            new: [],
            changed: ["Döner drop: 100 coins for every line you clear (a 4-line clear is 400), shown right as you clear them"]),
        ChangelogEntry(version: "7.4.1", date: "Dec 14, 2026",
            new: ["Games that pay ♿ coins now show a little coin next to their title"],
            changed: ["Flappy: 100 coins per pipe (was 10)",
                      "Döner stack: 100 coins per layer (was 10)",
                      "Endless roller: 100 coins per coin picked up (was 2)",
                      "Every coin in the app is now the golden ♿ coin, including in the Endless roller, the snake food, scratch cards and the shop",
                      "Crypto got its own 💹 icon so it isn't mixed up with ♿ coins"]),
        ChangelogEntry(version: "7.4", date: "Dec 14, 2026",
            new: ["Döner drop: falling-block puzzle with the handheld rules (hold, 5 next pieces, ghost piece, hard drop, T-spins, back-to-back) and a d-pad with A/B buttons under the screen",
                  "Sauce aim, Onion juggling, Tilt maze (tilt the phone) and Spit spinner: 4 new skill games that pay coins",
                  "Small titles under every game on the games screen, in the \"have fun\" font",
                  "Games titles (Settings): pick the colour of those titles",
                  "New achievement: Line chef"]),
        ChangelogEntry(version: "7.3", date: "Dec 14, 2026",
            new: ["Nightcore (Settings): faster and higher, with Light, Classic and Extreme presets and a Sparkle slider for bright highs",
                  "10 new gambling games: Hi-Lo, Onion tower, Limbo, Dice, Plinko, Video poker, Shell game, Hot potato (outlast Zoran for a bonus), Wheel with a ⭐ bonus spin up to 50× and a Coin pusher",
                  "6 new skill games that pay coins: Döner rush, Meat slicer, Endless roller, Cover memory (with your playlist covers), Lock picker (tilt and feel the clicks) and Basketball",
                  "6 new achievements, including Royal flush and Safecracker"]),
        ChangelogEntry(version: "7.2", date: "Dec 14, 2026",
            new: ["Real estate: 8 properties from a döner stand to a private island, with daily rent, upgrades and a moving property market",
                  "Crypto: ♿COIN, DönerDoge and Zwiebel Inu with pumps, crashes, billionaire tweets, hacks, whales and rug pulls",
                  "Rivals: Zwiebel Zoran and 4 others on a net worth leaderboard, a 14-day race chart and a weekly duel",
                  "Trophy room: your best records on golden shelves",
                  "Random events: döner truck crashes, mystery boxes, sabotage, housing booms, Zoran's bets and more",
                  "Heists: crack the code, dodge the lasers, grab the loot. 3 targets, hire a crew"]),
        ChangelogEntry(version: "7.1", date: "Dec 14, 2026",
            new: ["Stocks: 8 döner-themed stocks with live charts, a 30-minute forecast, dividends and a portfolio",
                  "Bank: savings with 1 % daily interest, fixed deposits, loans and a credit score",
                  "Lotto: daily draw at 20:00 with a growing jackpot, plus instant scratch cards",
                  "Mines and Crash: two new gambling games",
                  "Döner stack: stack the döner as high as you can, 10 coins per layer",
                  "Black market: a secret shop with rare items. Its key hides somewhere new every day",
                  "Pet evolution: Kit → Fox → Royal fox → Mystic fox → Nine-tailed kitsune"],
            changed: ["Flappy now pays 10 coins per pipe"]),
        ChangelogEntry(version: "7.0.1", date: "Dec 14, 2026",
            new: [],
            removed: ["Döner Clicker is no longer part of the economy: no döner exchange, no XP, no clicker skins, no Frenzy in a can"]),
        ChangelogEntry(version: "7.0", date: "Dec 14, 2026",
            new: ["♿ coin economy: one wallet for the whole app, with income, spending, charts and every transaction",
                  "Earn coins by listening to music, playing games, daily bonuses, level ups, achievements and the döner exchange",
                  "Every gambling game now costs coins and pays out coins (blackjack, coin flip, roulette, Russian roulette, slots, double or nothing)",
                  "Shop: pet food, outfits, rooms, game skins, exclusive glass colours, intro styles, boss gear and boosts",
                  "XP & levels with ranks from Imbiss trainee to Eternal habibi, level rewards and 60+ achievements",
                  "Pet fox 🦊: feed, wash, pet, put to bed, dress up, keep healthy, and it dances to your music",
                  "Boss fight: three bosses (Giant Onion, Garlic King, Zwiebel Supreme) with phases, gear and items",
                  "Diary: journal entries with moods, pinned songs and how they make you feel, optional Face ID lock",
                  "Gravity mode: tap the home screen 5 times and the covers fall and roll as you tilt your phone"],
            removed: ["The secret slots jackpot trick"]),
        ChangelogEntry(version: "6.6.1", date: "Dec 14, 2026",
            new: [],
            changed: ["Snake glides smoothly between cells instead of jumping",
                      "Snake reacts while you're still swiping (no more waiting for your finger to lift)",
                      "Snake goes through walls and comes out the other side; only biting yourself ends the game"]),
        ChangelogEntry(version: "6.6", date: "Dec 14, 2026",
            new: ["Döner Clicker: 12 buildings, 74 upgrades, golden döner, 70+ trophies, news ticker and selling your empire for golden spits",
                  "Snake: ♿ eats 🥙, swipe to steer",
                  "Daily fortune: crack one fortune cookie a day, with a song of the day picked from your listening",
                  "Ghost mode: double-tap with three fingers on the home screen to hide every playlist (and again to bring them back)",
                  "Dynamic intro: greets you by time of day, with your most played song's cover behind it"]),
        ChangelogEntry(version: "6.5.1", date: "Dec 14, 2026",
            new: [],
            fixed: ["Pulling the home screen down now reliably opens search"]),
        ChangelogEntry(version: "6.5", date: "Dec 14, 2026",
            new: ["Search: pull the home screen down to find any song, artist or playlist",
                  "Color from cover: Liquid Glass takes the colour of the song that's playing (Themes › Glass color)",
                  "Animated covers: put \"Song.mp4\" next to \"Song.mp3\" and it loops as the cover in the player"],
            removed: ["Pull to refresh on the home screen (the library still refreshes every time you open the app)"]),
        ChangelogEntry(version: "6.4", date: "Dec 14, 2026",
            new: ["Real iPad app: fills the whole screen and turns with the iPad"],
            changed: ["Home shows more playlist covers per row on bigger screens",
                      "Player controls keep a comfortable width on iPad"]),
        ChangelogEntry(version: "6.3", date: "Dec 14, 2026",
            new: ["Swipe right on the home screen to open Settings (shaking still works)"],
            changed: ["EQ per playlist has its own screen (Equalizer › Per playlist)"],
            fixed: ["You couldn't scroll to every playlist in EQ per playlist"]),
        ChangelogEntry(version: "6.2", date: "Dec 14, 2026",
            new: [],
            changed: ["Formatter: \"Artist & album to all songs\" now copies only artist and album; titles and covers stay per song",
                      "That button is now purple Liquid Glass"]),
        ChangelogEntry(version: "6.1", date: "Dec 14, 2026",
            new: ["Formatter (Settings › Formatter): edit cover, title, artist and album of MP3 and FLAC files",
                  "New RSFormat folder: files in it show up in the formatter only",
                  "Save & next song, or save artist, album and cover to all songs at once"]),
        ChangelogEntry(version: "6.0", date: "Dec 14, 2026",
            new: ["Vocals & instrumental: split any song into just the voice or just the beat with an on-device AI model",
                  "8D audio: the music travels around your head",
                  "Volume boost up to +6 dB",
                  "Stereo width: mono, normal or wide",
                  "Vinyl mode: the cover spins as a record while playing"]),
        ChangelogEntry(version: "5.7", date: "Dec 14, 2026",
            new: [],
            changed: ["Shuffle and repeat menus are now Liquid Glass (tinted with your glass colour if you picked one)"]),
        ChangelogEntry(version: "5.6", date: "Dec 14, 2026",
            new: ["Shuffle and repeat in the player open a small menu: Off / Shuffle / Smart shuffle and Off / Repeat all / Repeat one"],
            changed: ["Smart shuffle shows a small sparkle on the shuffle button"]),
        ChangelogEntry(version: "5.5", date: "Dec 13, 2026",
            new: ["Gapless playback: songs flow into each other with no gap",
                  "Smooth pause: pause and play fade instead of cutting hard",
                  "Smart shuffle: favourites and most-played songs come up more, skipped songs less",
                  "Auto-play when headphones or AirPods connect",
                  "EQ per playlist: every playlist can have its own preset",
                  "\"Heart current song\" for Siri, the Action Button and Back Tap",
                  "Settings › Playback"]),
        ChangelogEntry(version: "5.4", date: "Dec 12, 2026",
            new: [],
            removed: ["Settings › Dynamic Island (the custom Live Activity needs a second signing profile that isn't available)"]),
        ChangelogEntry(version: "5.3", date: "Dec 12, 2026",
            new: ["Guess the song: choose to play from all songs or only the playlists you pick"],
            fixed: ["Guess the song: the next song's title flashed on screen when moving on"]),
        ChangelogEntry(version: "5.2", date: "Dec 12, 2026",
            new: ["RSMP3 Live Activity in the Dynamic Island: cover, title, progress, previous / play / next",
                  "Lock screen and StandBy version of the Live Activity, glowing in the cover's colour",
                  "Settings › Dynamic Island to turn it on or off"]),
        ChangelogEntry(version: "5.1", date: "Dec 12, 2026",
            new: ["Favourites: double-tap the cover or tap the heart in the player",
                  "Heart button next to Play in every playlist: plays only that playlist's favourites",
                  "Hold a song in a playlist to add or remove it from favourites",
                  "RSMP3 Wrapped for every month: tap the glowing ❤️ on the home screen",
                  "Game: Guess the song (5-second clips from 30 s in, replay as often as you want)",
                  "Game: Flappy ♿ with döner spit pipes",
                  "Game: Double or nothing",
                  "Game: Tic-tac-toe for 2 players (♿ vs 🥙)"],
            changed: ["Stats now also keep track of each month for Wrapped"]),
        ChangelogEntry(version: "5.0", date: "Dec 12, 2026",
            new: ["Slowed + reverb: speed 0.70×–1.25× and reverb amount, with Slowed, Slowed + reverb and Sped up presets",
                  "Volume leveling: every song is measured once and played at the same loudness (Quiet, Normal, Loud)",
                  "Sleep timer: 5, 15, 30, 45 or 60 minutes or end of song, with a 10-second fade out",
                  "Resume: the last song is ready where you left off when you open the app, with optional auto-play",
                  "Update log (this screen)"],
            changed: ["Lock screen and crossfade follow the slowed / sped up speed",
                      "A limiter protects against distortion when songs are boosted"]),
        ChangelogEntry(version: "4.9", date: "Dec 12, 2026",
            new: ["Slots: hidden jackpot test (5 quick taps in the top-right corner)"],
            changed: ["Russian roulette uses the iOS 🔫 emoji",
                      "Magic mirror smoke now covers the whole mirror"]),
        ChangelogEntry(version: "4.8", date: "Dec 12, 2026",
            new: ["Magic 8-ball: shake to get an answer (20 classic answers + 3 extras)",
                  "Roulette: European wheel with Red, Black, Even, Odd, 1–18, 19–36 and 0 bets",
                  "Russian roulette: 1 in 6 chance with every pull",
                  "Slots: lever, spinning reels and an exploding ♿♿♿ jackpot",
                  "Magic mirror: smoke and a random message",
                  "123: choose 1-10, 1-100 or 1-1000"],
            changed: ["Settings can't be opened by shaking while in the games screen"]),
        ChangelogEntry(version: "4.7", date: "Dec 12, 2026",
            new: ["Games screen with tiles",
                  "123: random number with the ♿ button",
                  "Blackjack against the dealer with real rules (hit or stand)",
                  "Gold $7 coin flip with three flips"]),
        ChangelogEntry(version: "4.6", date: "Dec 12, 2026",
            new: ["Triple-tap the home screen: knocked-out intro, heart confetti and \"have fun!!!\"",
                  "New hidden screen behind the intro"]),
        ChangelogEntry(version: "4.5", date: "Dec 12, 2026",
            new: [],
            fixed: ["Themes could get stuck on Image: the background preview was blocking taps",
                    "Covers and artwork can no longer catch taps outside their frame"]),
        ChangelogEntry(version: "4.4", date: "Dec 11, 2026",
            new: ["Stats: Forgotten favourites (tap one to play it)"],
            removed: ["Reset stats button"]),
        ChangelogEntry(version: "4.3", date: "Dec 11, 2026",
            new: ["Stats screen: hold the home screen for 3 seconds",
                  "Most and least listened songs, top album, app time, last 7 days, listening hours, top artists, top playlists, most skipped, day streak"]),
        ChangelogEntry(version: "4.2", date: "Dec 11, 2026",
            new: ["Crossfade up to 15 seconds, with start volume and smooth curve options"],
            changed: ["MP4 now opens Apple's video player in landscape"]),
        ChangelogEntry(version: "4.1", date: "Dec 11, 2026",
            new: [],
            changed: ["Playlists start at the top of the screen"],
            removed: ["Folder icon and hint text when there are no playlists"]),
        ChangelogEntry(version: "4.0", date: "Dec 11, 2026",
            new: ["App renamed to RSMP3 with a new icon",
                  "\"welcome back.\" intro",
                  "Shake the iPhone to open Settings",
                  "MP4: play a video from the Files app"],
            removed: ["Settings gear icon"]),
        ChangelogEntry(version: "3.2", date: "Dec 11, 2026",
            new: ["One-tap updates from Settings › Updates", "Signed builds with your developer certificate"]),
        ChangelogEntry(version: "3.1", date: "Dec 11, 2026",
            new: ["Previous button in the mini player",
                  "Liquid Glass colors: presets, color picker and hex codes",
                  "10-band equalizer with presets, including Lana and Juice"],
            changed: ["Settings use dropdown menus with a plop animation",
                      "New audio engine"],
            fixed: ["Glass effect cutting off the play button"]),
        ChangelogEntry(version: "3.0", date: "Dec 11, 2026",
            new: ["Minimal home screen with playlist covers",
                  "Folder image becomes the playlist cover",
                  "Full player with cover art, shuffle, repeat and stop",
                  "Lyrics from .lrc / .lyric / .txt files",
                  "Themes: OLED, Liquid Glass, Image"],
            removed: ["In-app import, + and folder buttons", "Songs outside playlist folders"]),
        ChangelogEntry(version: "2.0", date: "Dec 11, 2026",
            new: ["RSMP3 folder visible in the Files app",
                  "Playlists as folders", "Version number in the app"]),
        ChangelogEntry(version: "1.0", date: "Dec 11, 2026",
            new: ["First version: MP3 list, playback in the background, lock screen controls, shuffle and repeat"],
            fixed: ["Import from the Files app (1.1, 1.2)"])
    ]
}

struct UpdateLogView: View {
    @Environment(\.dismiss) private var dismiss
    private let installed = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    BackArrow { dismiss() }
                    Text("Update log").font(.title2.weight(.bold))
                }
                .padding(.bottom, 6)

                ForEach(Changelog.entries) { entry in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Version \(entry.version)").font(.headline)
                            if entry.version == installed {
                                Text("installed")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.15), in: Capsule())
                            }
                            Spacer()
                            Text(entry.date).font(.caption).foregroundStyle(.secondary)
                        }
                        section("New", entry.new)
                        section("Changed", entry.changed)
                        section("Fixed", entry.fixed)
                        section("Removed", entry.removed)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .themedSurface(cornerRadius: 20)
                }
            }
            .padding(16)
        }
        .background(ThemeBackground())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(title.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                        Text(item).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}
