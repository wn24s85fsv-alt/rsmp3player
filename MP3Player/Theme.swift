import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

enum AppTheme: String, CaseIterable, Identifiable {
    case oled, liquidGlass, image
    var id: String { rawValue }
    var name: String {
        switch self {
        case .oled: return "OLED"
        case .liquidGlass: return "Liquid Glass"
        case .image: return "Image"
        }
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    @Published var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }
    @Published private(set) var backgroundImage: UIImage?

    private let backgroundURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("background.jpg")
    }()

    init() {
        theme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .oled
        backgroundImage = UIImage(contentsOfFile: backgroundURL.path)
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
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Card / control surface that matches the theme. Uses real Liquid Glass on iOS 26.
    @ViewBuilder
    func themedSurface(_ theme: AppTheme, cornerRadius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch theme {
        case .oled:
            self.background(Color.white.opacity(0.07), in: shape)
        case .liquidGlass, .image:
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                self.glassEffect(.regular, in: shape)
            } else {
                self.background(.ultraThinMaterial, in: shape)
            }
            #else
            self.background(.ultraThinMaterial, in: shape)
            #endif
        }
    }
}

enum ImageTools {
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
