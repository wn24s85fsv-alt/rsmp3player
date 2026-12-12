import Foundation
import ActivityKit
import UIKit

/// Starts, updates and ends the Now Playing Live Activity (Dynamic Island, lock screen, StandBy).
@MainActor
final class LiveActivityManager {
    private var activity: Activity<NowPlayingAttributes>?
    private var lastArtwork: UIImage?
    private var artworkData: Data?
    private var accentHex: String?
    private var lastState: NowPlayingAttributes.ContentState?

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "liveActivity") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "liveActivity")
            if !newValue { end() }
        }
    }

    init() {
        // Clear activities left over from a previous launch
        for old in Activity<NowPlayingAttributes>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func update(title: String, subtitle: String, playlist: String, isPlaying: Bool,
                elapsed: Double, duration: Double, rate: Double, artwork: UIImage?) {
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if artwork !== lastArtwork {
            lastArtwork = artwork
            artworkData = artwork.flatMap(Self.thumbnail)
            accentHex = artwork.flatMap(Self.averageColor)
        }

        let speed = max(rate, 0.1)
        let state = NowPlayingAttributes.ContentState(
            title: title,
            subtitle: subtitle,
            isPlaying: isPlaying,
            elapsed: elapsed / speed,
            duration: duration / speed,
            updatedAt: Date(),
            artwork: artworkData,
            accent: accentHex)

        // Skip updates that wouldn't change anything visible
        if let last = lastState, last.title == state.title, last.isPlaying == state.isPlaying,
           last.artwork == state.artwork, last.subtitle == state.subtitle,
           abs(last.start.timeIntervalSince(state.start)) < 1.5, last.duration == state.duration {
            return
        }
        lastState = state
        let content = ActivityContent(state: state, staleDate: nil)

        if let activity, activity.activityState == .active {
            Task { await activity.update(content) }
        } else if isPlaying, UIApplication.shared.applicationState == .active {
            // iOS only lets an app start a Live Activity while it's open
            activity = try? Activity.request(attributes: NowPlayingAttributes(playlist: playlist),
                                             content: content, pushType: nil)
        }
    }

    func end() {
        let current = activity
        activity = nil
        lastState = nil
        Task { await current?.end(nil, dismissalPolicy: .immediate) }
    }

    /// Small cover that fits into the Live Activity's size limit.
    private static func thumbnail(_ image: UIImage) -> Data? {
        let side: CGFloat = 60
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let scale = max(side / image.size.width, side / image.size.height)
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
        for quality in [0.7, 0.5, 0.3] {
            if let data = small.jpegData(compressionQuality: quality), data.count < 2_400 { return data }
        }
        return nil
    }

    /// Average colour of the cover as hex, brightened a little so it glows on black.
    private static func averageColor(_ image: UIImage) -> String? {
        guard let cg = image.cgImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        var r = CGFloat(pixel[0]) / 255, g = CGFloat(pixel[1]) / 255, b = CGFloat(pixel[2]) / 255
        let brightest = max(r, g, b, 0.01)
        let lift = min(1 / brightest, 2.2) * 0.9
        r = min(1, r * lift); g = min(1, g * lift); b = min(1, b * lift)
        return String(format: "%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
