import SwiftUI
import UIKit

/// Checks the GitHub Pages update site for a newer signed build and installs it over the air.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate, available(build: Int, version: String), notConfigured, failed
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastChecked: Date?

    private let baseURL: String? = {
        let value = (Bundle.main.infoDictionary?["UpdateBaseURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        return value.hasPrefix("https://") ? value : nil
    }()

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    var currentBuild: Int { Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0 }

    var updateAvailable: Bool {
        if case .available = state { return true }
        return false
    }

    var summary: String {
        switch state {
        case .idle, .checking: return "Checking…"
        case .upToDate: return "Up to date"
        case .available(_, let version): return "\(version) available"
        case .notConfigured: return "Not set up"
        case .failed: return "Offline"
        }
    }

    func check() async {
        guard let baseURL else { state = .notConfigured; return }
        guard state != .checking else { return }
        state = .checking
        let stamp = Int(Date().timeIntervalSince1970)
        guard let url = URL(string: "\(baseURL)/version.json?t=\(stamp)") else { state = .failed; return }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                state = .notConfigured   // no signed build published yet
                return
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let build = json["build"] as? Int else { state = .failed; return }
            let version = json["version"] as? String ?? "?"
            state = build > currentBuild ? .available(build: build, version: version) : .upToDate
            lastChecked = Date()
        } catch {
            state = .failed
        }
    }

    func install() {
        guard let baseURL,
              let manifest = "\(baseURL)/manifest.plist"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "itms-services://?action=download-manifest&url=\(manifest)")
        else { return }
        UIApplication.shared.open(url)
    }
}
