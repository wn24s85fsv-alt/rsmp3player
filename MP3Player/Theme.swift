import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers
import AVFoundation

enum AppTheme: String, CaseIterable, Identifiable {
    case oled, liquidGlass, image, video, aurora, city, clawd
    var id: String { rawValue }
    var name: String {
        switch self {
        case .oled: return "OLED"
        case .liquidGlass: return "Liquid Glass"
        case .image: return "Image"
        case .video: return "Video"
        case .aurora: return "Northern Lights"
        case .city: return "Neon Rain"
        case .clawd: return "Clawd"
        }
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: "theme")
            listenIfNeeded()
        }
    }
    /// The user's own short video for the Video theme, and its first picture (shown until it plays).
    @Published private(set) var videoURL: URL?
    @Published private(set) var videoPoster: UIImage?
    @Published private(set) var backgroundImage: UIImage?
    /// Exclusive glass colours, free for everyone since 9.0.
    static let exclusiveTints: [(hex: String, emoji: String)] = [
        ("D4AF37", "👑"), ("39FF14", "☢️"), ("8A0303", "🩸"), ("4B0082", "🌌"),
        ("B76E79", "🌹"), ("FFB7C5", "🌸"), ("003B5C", "🌊"), ("FF10F0", "💖"),
        ("FF5E3A", "🌅"), ("046307", "💚"), ("A5F2F3", "🧊"), ("8B5A2B", "🥙"),
        ("7851A9", "👑"), ("FFFDE7", "✨")
    ]

    /// Liquid Glass tint as hex ("CF6B55"), nil = untinted glass.
    @Published var glassTintHex: String? {
        didSet { UserDefaults.standard.set(glassTintHex, forKey: "glassTint") }
    }

    /// Glass takes its colour from the playing song's cover.
    @Published var autoGlass: Bool {
        didSet {
            UserDefaults.standard.set(autoGlass, forKey: "glassAuto")
            if autoGlass { updateCoverTint(from: lastArtwork) }
        }
    }
    @Published private(set) var coverTint: Color?
    private var lastArtwork: UIImage?
    private var tintTask: Task<Void, Never>?

    var glassTint: Color? {
        if autoGlass, let coverTint { return coverTint }
        return glassTintHex.flatMap { Color(hex: $0) }
    }

    func updateCoverTint(from image: UIImage?) {
        lastArtwork = image
        tintTask?.cancel()
        guard autoGlass, let image else {
            withAnimation(.easeInOut(duration: 0.6)) { coverTint = nil }
            return
        }
        tintTask = Task {
            let color = await Task.detached(priority: .utility) { ImageTools.dominantColor(of: image) }.value
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.8)) { coverTint = color.map(Color.init(uiColor:)) }
        }
    }
    /// Tint used for surfaces in the current theme.
    var surfaceTint: Color? {
        switch theme {
        case .liquidGlass: return glassTint
        case .aurora: return Color(red: 0.59, green: 0.92, blue: 0.88).opacity(0.25)
        case .city: return Color(red: 0.16, green: 0.07, blue: 0.24)
        default: return nil
        }
    }

    /// Northern Lights, Neon Rain and Clawd move with the music.
    private func listenIfNeeded() { MusicEars.shared.enabled = [.aurora, .city, .clawd].contains(theme) }

    static let glassPresets: [(name: String, hex: String)] = [
        ("Coral", "CF6B55"), ("Rose", "E84393"), ("Crimson", "C0392B"), ("Peach", "FAB1A0"),
        ("Gold", "F1C40F"), ("Lime", "A3CB38"), ("Forest", "27AE60"), ("Mint", "1ABC9C"),
        ("Ice", "74B9FF"), ("Ocean", "2E86DE"), ("Violet", "8E44AD"), ("Lavender", "A29BFE"),
        ("Midnight", "2C3E50"), ("Silver", "B2BEC3")
    ]

    private let backgroundURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("background.jpg")
    }()

    init() {
        theme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .oled
        backgroundImage = UIImage(contentsOfFile: backgroundURL.path)
        glassTintHex = UserDefaults.standard.string(forKey: "glassTint")
        autoGlass = UserDefaults.standard.bool(forKey: "glassAuto")
        if let name = UserDefaults.standard.string(forKey: "themeVideo") {
            let url = backgroundURL.deletingLastPathComponent().appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) {
                videoURL = url
                videoPoster = UIImage(contentsOfFile: Self.posterURL(for: url).path)
            }
        }
        listenIfNeeded()
    }

    enum VideoProblem: LocalizedError {
        case unplayable, tooLong, copy
        var errorDescription: String? {
            switch self {
            case .unplayable: return "This video can't be played here. Try an MP4."
            case .tooLong: return "This video is too long. Pick one under a minute."
            case .copy: return "This video couldn't be copied."
            }
        }
    }

    private static func posterURL(for video: URL) -> URL {
        video.deletingPathExtension().appendingPathExtension("jpg")
    }

    /// Checks that the clip plays and is short, keeps a copy of it and turns the Video theme on.
    func setVideo(url: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let (playable, duration) = try? await asset.load(.isPlayable, .duration), playable,
              let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty
        else { throw VideoProblem.unplayable }
        guard duration.seconds <= 60 else { throw VideoProblem.tooLong }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1400, height: 1400)
        let poster = (try? await generator.image(at: .zero)).map { UIImage(cgImage: $0.image) }

        // a new name each time, so the player notices the new clip
        let ending = url.pathExtension.isEmpty ? "mp4" : url.pathExtension.lowercased()
        let copy = backgroundURL.deletingLastPathComponent()
            .appendingPathComponent("theme-\(UUID().uuidString)").appendingPathExtension(ending)
        do {
            try await Task.detached { try FileManager.default.copyItem(at: url, to: copy) }.value
        } catch { throw VideoProblem.copy }
        try? poster?.jpegData(compressionQuality: 0.85)?.write(to: Self.posterURL(for: copy), options: .atomic)

        let old = videoURL
        UserDefaults.standard.set(copy.lastPathComponent, forKey: "themeVideo")
        videoPoster = poster
        videoURL = copy
        theme = .video
        if let old {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: Self.posterURL(for: old))
        }
    }

    /// Accepts "CF6B55", "#cf6b55" or "F65". Returns false if it isn't a valid hex colour.
    @discardableResult
    func setGlassTint(hex input: String) -> Bool {
        guard let hex = Color.normalizedHex(input) else { return false }
        glassTintHex = hex
        return true
    }

    func setBackground(data: Data) {
        guard let image = ImageTools.downsample(data: data, maxPixel: 2400),
              let jpeg = image.jpegData(compressionQuality: 0.9) else { return }
        try? jpeg.write(to: backgroundURL, options: .atomic)
        backgroundImage = image
        theme = .image
    }

    func setBackground(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let data = try? Data(contentsOf: url) { setBackground(data: data) }
    }
}

/// Full-screen background for the current theme.
struct ThemeBackground: View {
    @EnvironmentObject private var themes: ThemeStore
    var artwork: UIImage? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                switch themes.theme {
                case .oled:
                    EmptyView()
                case .liquidGlass:
                    if let artwork {
                        Image(uiImage: artwork)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .blur(radius: 70)
                            .opacity(0.85)
                        if let tint = themes.glassTint {
                            tint.opacity(0.3).blendMode(.color)
                        }
                    } else if let tint = themes.glassTint {
                        ZStack {
                            Circle().fill(tint).frame(width: 440).offset(x: -140, y: -260)
                            Circle().fill(tint.opacity(0.55)).frame(width: 380).offset(x: 170, y: 40)
                            Circle().fill(tint.opacity(0.8)).frame(width: 360).offset(x: -100, y: 330)
                        }
                        .blur(radius: 90)
                        .opacity(0.8)
                    } else {
                        ZStack {
                            Circle().fill(Color.indigo).frame(width: 420).offset(x: -140, y: -260)
                            Circle().fill(Color.teal).frame(width: 380).offset(x: 160, y: 40)
                            Circle().fill(Color.purple).frame(width: 360).offset(x: -100, y: 320)
                        }
                        .blur(radius: 90)
                        .opacity(0.75)
                    }
                case .image:
                    if let image = themes.backgroundImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                        Color.black.opacity(0.35)
                    }
                case .video:
                    if let url = themes.videoURL {
                        if let poster = themes.videoPoster {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .clipped()
                        }
                        LoopingVideo(url: url, playing: true)
                        LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0),
                                               .init(color: .black.opacity(0.28), location: 0.4),
                                               .init(color: .black.opacity(0.42), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                case .aurora:
                    NorthernLightsBackground()
                case .city:
                    NeonRainBackground()
                case .clawd:
                    ClawdBackground()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    /// Card / control surface that matches the theme (real Liquid Glass on iOS 26).
    /// Drawn as a background, so the content itself is never clipped or distorted.
    /// `accent` is for the one main button: the Clawd theme fills it with his colour.
    func themedSurface(cornerRadius: CGFloat = 20, accent: Bool = false) -> some View {
        modifier(ThemedSurface(cornerRadius: cornerRadius, accent: accent))
    }

    /// Rounded cover, with little pixel steps as corners in the Clawd theme.
    func coverShape(cornerRadius: CGFloat) -> some View {
        modifier(CoverShape(cornerRadius: cornerRadius))
    }
}

private struct CoverShape: ViewModifier {
    @EnvironmentObject private var themes: ThemeStore
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        // small covers and the round vinyl label keep their shape
        let pixels = themes.theme == .clawd && (16...30).contains(cornerRadius)
        let shape = pixels ? AnyShape(PixelCorners()) : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        content.clipShape(shape).contentShape(shape)
    }
}

struct ThemedSurface: ViewModifier {
    @EnvironmentObject private var themes: ThemeStore
    let cornerRadius: CGFloat
    var accent = false

    func body(content: Content) -> some View {
        content.background {
            SurfaceBackground(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                              theme: themes.theme,
                              tint: themes.surfaceTint,
                              accent: accent)
        }
    }
}

private struct SurfaceBackground<S: Shape>: View {
    let shape: S
    let theme: AppTheme
    let tint: Color?
    let accent: Bool

    var body: some View {
        switch theme {
        case .clawd:
            PixelCorners().fill(accent ? Color.clawdClay : Color.clawdSurface)
        case .oled:
            shape.fill(Color.white.opacity(0.08))
        case .liquidGlass, .image, .video, .aurora, .city:
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                shape.fill(Color.white.opacity(0.001))
                    .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.5)) } ?? .regular, in: shape)
            } else {
                fallback
            }
            #else
            fallback
            #endif
        }
    }

    private var fallback: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill((tint ?? .clear).opacity(0.3)))
            .overlay(shape.stroke(Color.white.opacity(0.15), lineWidth: 0.5))
    }
}

extension Color {
    static func normalizedHex(_ input: String) -> String? {
        var hex = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return hex
    }

    init?(hex input: String) {
        guard let hex = Color.normalizedHex(input), let v = UInt32(hex, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    var hexString: String? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func c(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}

enum ImageTools {
    /// The cover's main colour, made bright and saturated enough to show as a glass tint.
    static func dominantColor(of image: UIImage) -> UIColor? {
        guard let cg = image.cgImage else { return nil }
        let side = 32
        var px = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(data: &px, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

        // 12 hue buckets, weighted by how colourful each pixel is
        var weight = [Double](repeating: 0, count: 12)
        var sums = [(Double, Double, Double)](repeating: (0, 0, 0), count: 12)
        var all = (0.0, 0.0, 0.0)
        for i in stride(from: 0, to: px.count, by: 4) {
            let r = Double(px[i]) / 255, g = Double(px[i + 1]) / 255, b = Double(px[i + 2]) / 255
            all.0 += r; all.1 += g; all.2 += b
            let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
            guard mx > 0.15, d > 0.08 else { continue }
            let s = d / mx
            var h: Double
            if mx == r { h = (g - b) / d } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
            h = (h / 6).truncatingRemainder(dividingBy: 1); if h < 0 { h += 1 }
            let k = min(11, Int(h * 12))
            let w = s * mx
            weight[k] += w
            sums[k].0 += r * w; sums[k].1 += g * w; sums[k].2 += b * w
        }
        let color: UIColor
        if let best = weight.indices.max(by: { weight[$0] < weight[$1] }), weight[best] > 4 {
            let w = weight[best]
            color = UIColor(red: sums[best].0 / w, green: sums[best].1 / w, blue: sums[best].2 / w, alpha: 1)
        } else {
            let n = Double(side * side)
            color = UIColor(red: all.0 / n, green: all.1 / n, blue: all.2 / n, alpha: 1)
        }
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        if s > 0.12 { s = min(max(s, 0.45), 0.9) }
        v = min(max(v, 0.55), 0.9)
        return UIColor(hue: h, saturation: s, brightness: v, alpha: 1)
    }

    static func downsample(url: URL, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return thumbnail(source, maxPixel)
    }

    static func downsample(data: Data, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return thumbnail(source, maxPixel)
    }

    private static func thumbnail(_ source: CGImageSource, _ maxPixel: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// System file picker presented straight from UIKit, in copy mode.
@MainActor
final class Importer: NSObject, UIDocumentPickerDelegate {
    static let shared = Importer()
    private var completion: (([URL]) -> Void)?

    func present(types: [UTType], completion: @escaping ([URL]) -> Void) {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }

        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        self.completion = completion
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        completion?(urls)
        completion = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion = nil
    }
}


/// Liquid Glass on iOS 26 (frosted glass before), regardless of theme. Optional colour tint.
struct LiquidGlassBackground: View {
    let cornerRadius: CGFloat
    let tint: Color?
    var strong: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            shape.fill(Color.white.opacity(0.001))
                .glassEffect(glass, in: shape)
        } else {
            fallback(shape)
        }
        #else
        fallback(shape)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint.opacity(strong ? 0.6 : 0.3)) }
        return g.interactive()
    }
    #endif

    private func fallback(_ shape: RoundedRectangle) -> some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill((tint ?? .white).opacity(tint == nil ? 0.06 : (strong ? 0.45 : 0.25))))
            .overlay(shape.stroke(Color.white.opacity(0.2), lineWidth: 0.5))
    }
}

// MARK: - Shared controls

/// The round back button.
struct BackArrow: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left")
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .themedSurface(cornerRadius: 22)
        }
        .buttonStyle(.plain)
    }
}

/// Buttons shrink a little and bounce back.
struct PlopButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
    }
}
