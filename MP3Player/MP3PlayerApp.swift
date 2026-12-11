import SwiftUI

@main
struct MP3PlayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                .environmentObject(player.crossfade)
                .environmentObject(player.stats)
                .preferredColorScheme(.dark)
                .tint(.white)
        }
    }
}
