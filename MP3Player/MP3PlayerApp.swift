import SwiftUI

@main
struct MP3PlayerApp: App {
    @StateObject private var player: Player
    @StateObject private var themes = ThemeStore()
    @StateObject private var equalizer: EqualizerStore
    @StateObject private var updater = Updater()

    init() {
        let player = Player()
        _player = StateObject(wrappedValue: player)
        _equalizer = StateObject(wrappedValue: EqualizerStore(node: player.eqNode))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(themes)
                .environmentObject(equalizer)
                .environmentObject(updater)
                .preferredColorScheme(.dark)
                .tint(.white)
        }
    }
}
