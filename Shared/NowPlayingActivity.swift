import Foundation
import ActivityKit
import AppIntents

/// Shared between the app and the Live Activity extension.
struct NowPlayingAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var subtitle: String
        var isPlaying: Bool
        /// Song position at `updatedAt` (seconds, already scaled to real time)
        var elapsed: Double
        var duration: Double
        var updatedAt: Date
        /// Tiny JPEG of the cover (Live Activities only allow small payloads)
        var artwork: Data?
        /// Main colour of the cover as hex, used for glows and the progress bar
        var accent: String?

        var start: Date { updatedAt.addingTimeInterval(-elapsed) }
        var end: Date { start.addingTimeInterval(max(duration, 1)) }
    }

    var playlist: String
}

extension Notification.Name {
    /// Buttons in the Live Activity send their command to the app with this.
    static let rsmp3Command = Notification.Name("rsmp3.command")
}

struct TogglePlaybackIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Play or pause"
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .rsmp3Command, object: "toggle") }
        return .result()
    }
}

struct NextTrackIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Next song"
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .rsmp3Command, object: "next") }
        return .result()
    }
}

struct PreviousTrackIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Previous song"
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .rsmp3Command, object: "previous") }
        return .result()
    }
}
