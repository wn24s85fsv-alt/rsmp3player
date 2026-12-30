import SwiftUI

@main
struct MP3PlayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var player: Player
    @StateObject private var themes = ThemeStore()
    @StateObject private var equalizer: EqualizerStore
    @StateObject private var updater = Updater()

    init() {
        GamesRemoval.runOnce()
        let player = Player()
        _player = StateObject(wrappedValue: player)
        let equalizer = EqualizerStore(node: player.eqNode)
        _equalizer = StateObject(wrappedValue: equalizer)
        player.onPlaylistChange = { [weak equalizer] name in equalizer?.setActivePlaylist(name) }
        equalizer.setActivePlaylist(player.currentPlaylist?.name)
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
                .environmentObject(player.separator)
                .preferredColorScheme(.dark)
                .tint(themes.theme == .clawd ? Color.clawdClay : .white)
                .onReceive(player.$artwork) { themes.updateCoverTint(from: $0) }
        }
    }
}
