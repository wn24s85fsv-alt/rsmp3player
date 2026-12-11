import SwiftUI

@main
struct MP3PlayerApp: App {
    @StateObject private var player = Player()
    @StateObject private var themes = ThemeStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(themes)
                .preferredColorScheme(.dark)
                .tint(.white)
        }
    }
}
