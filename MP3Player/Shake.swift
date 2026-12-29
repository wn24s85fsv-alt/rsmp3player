import SwiftUI
import UIKit

extension Notification.Name {
    static let deviceDidShake = Notification.Name("deviceDidShake")
    static let ghostToggle = Notification.Name("ghostToggle")
}

/// Ghost mode: double-tap with three fingers anywhere. Installed on the window,
/// so it never blocks normal taps.
final class GhostGesture: NSObject, UIGestureRecognizerDelegate {
    static let shared = GhostGesture()
    private weak var window: UIWindow?

    @MainActor func install() {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        guard let target = windows.first(where: \.isKeyWindow) ?? windows.first, target !== window else { return }
        let tap = UITapGestureRecognizer(target: self, action: #selector(fire))
        tap.numberOfTouchesRequired = 3
        tap.numberOfTapsRequired = 2
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        tap.delegate = self
        target.addGestureRecognizer(tap)
        window = target
    }

    @objc private func fire() {
        NotificationCenter.default.post(name: .ghostToggle, object: nil)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

extension UIWindow {
    /// Forwards the system shake gesture to SwiftUI.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}

extension View {
    func onShake(perform action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in action() }
    }
}

/// Text styles of the intro (Settings › Themes › Intro).
enum IntroStyle: String, CaseIterable, Identifiable {
    case classic = "intro.classic", rounded = "intro.rounded", mono = "intro.mono"
    case bold = "intro.bold", gold = "intro.gold", rainbow = "intro.rainbow"

    static let key = "introStyle"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .classic: return "Classic"
        case .rounded: return "Rounded"
        case .mono: return "Typewriter"
        case .bold: return "Bold"
        case .gold: return "Golden"
        case .rainbow: return "Rainbow"
        }
    }
}

/// "welcome back." intro: blurred app behind, text fades in and out, then the app appears.
struct WelcomeOverlay: View {
    @Binding var isShowing: Bool
    @EnvironmentObject private var player: Player
    @State private var textOpacity = 0.0
    @State private var textScale = 0.97
    @State private var line = WelcomeOverlay.greeting()
    @State private var cover: UIImage?
    @State private var coverOpacity = 0.0

    @AppStorage(IntroStyle.key) private var intro = IntroStyle.classic

    private var introFont: Font {
        switch intro {
        case .rounded: return .system(size: 36, weight: .light, design: .rounded)
        case .mono: return .system(size: 30, weight: .regular, design: .monospaced)
        case .bold: return .system(size: 38, weight: .black, design: .default)
        case .gold: return .system(size: 36, weight: .semibold, design: .serif)
        case .rainbow: return .system(size: 38, weight: .heavy, design: .rounded)
        case .classic: return .system(size: 34, weight: .light, design: .serif)
        }
    }

    private var introItalic: Bool { intro == .classic || intro == .gold }

    private var introStyle: AnyShapeStyle {
        switch intro {
        case .gold:
            return AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.5), Color(red: 0.8, green: 0.55, blue: 0.1)],
                                                startPoint: .top, endPoint: .bottom))
        case .rainbow:
            return AnyShapeStyle(LinearGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple],
                                                startPoint: .leading, endPoint: .trailing))
        default:
            return AnyShapeStyle(Color.white)
        }
    }

    /// Changes with the time of day (and notices when you've been gone a while).
    static func greeting(now: Date = Date()) -> String {
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: "lastOpen") as? Date
        defaults.set(now, forKey: "lastOpen")
        if let last, now.timeIntervalSince(last) > 3 * 24 * 3600 { return "missed you." }
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let weekday = cal.component(.weekday, from: now)   // 6 = Friday
        switch hour {
        case 5..<11: return "good morning."
        case 11..<17: return "welcome back."
        case 17..<22: return weekday == 6 ? "happy friday." : "good evening."
        case 22..<24, 0..<2: return "good night."
        default: return "late again?"
        }
    }

    var body: some View {
        ZStack {
            // your most played song's cover, softly blurred behind the text
            Color.clear
                .overlay {
                    if let cover {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 45)
                            .opacity(coverOpacity)
                    }
                }
                .clipped()
            Color.black.opacity(0.35)
            Text(line)
                .font(introFont)
                .italic(introItalic)
                .foregroundStyle(introStyle)
                .tracking(1.5)
                .opacity(textOpacity)
                .scaleEffect(textScale)
        }
        .ignoresSafeArea()
        .allowsHitTesting(isShowing)
        .task {
            loadCover()
            withAnimation(.easeInOut(duration: 1.1)) {
                textOpacity = 1
                textScale = 1
            }
            try? await Task.sleep(nanoseconds: 1_900_000_000)
            withAnimation(.easeInOut(duration: 1.0)) {
                textOpacity = 0
                textScale = 1.02
                coverOpacity = 0
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            withAnimation(.easeInOut(duration: 0.8)) { isShowing = false }
        }
    }

    private func loadCover() {
        guard let top = player.stats.topSongs.first else { return }
        let url = player.root.appendingPathComponent(top.id).resolvingSymlinksInPath()
        let fallback = player.playlists.first { $0.name == top.playlist }?.cover
        Task {
            let art = await TrackMetadata.load(url: url).artwork ?? fallback
            guard let art else { return }
            cover = art
            withAnimation(.easeInOut(duration: 0.9)) { coverOpacity = 0.6 }
        }
    }
}
