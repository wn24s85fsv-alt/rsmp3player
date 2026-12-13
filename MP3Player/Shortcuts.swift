import AppIntents

/// "Heart current song" for Siri, the Action Button, Back Tap and the Shortcuts app.
/// (iOS no longer shows like buttons on the lock screen player, so this is the way to heart from there.)
struct HeartCurrentSongIntent: AppIntent {
    static var title: LocalizedStringResource = "Heart current song"
    static var description = IntentDescription("Adds the song playing in RSMP3 to your favourites, or removes it if it's already hearted.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let player = Player.shared, let track = player.current else {
            return .result(dialog: IntentDialog(stringLiteral: "Nothing is playing in RSMP3."))
        }
        player.toggleFavourite(track)
        let text = player.isFavourite(track)
            ? "❤️ \(player.title) added to favourites."
            : "\(player.title) removed from favourites."
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct RSMP3Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: HeartCurrentSongIntent(),
                    phrases: ["Heart this song in \(.applicationName)",
                              "Favourite this song in \(.applicationName)",
                              "Like this song in \(.applicationName)"],
                    shortTitle: "Heart song",
                    systemImageName: "heart.fill")
    }
}
