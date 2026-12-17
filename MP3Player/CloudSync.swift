import Foundation
import CryptoKit
import SwiftUI
import UIKit

/// Live sync of the game save (coins, XP, items, quests/VIP, real estate, stocks, pet …) between
/// iPhone, iPad and the Quest app (`android/`).
///
/// Backend: Firebase Realtime Database over plain REST + server-sent events, no SDK.
/// Layout: `<db>/sync/<CODE>/<name> = { json: String, at: ms, by: deviceID, xp: Int }`.
/// `json` is the save file exactly as the app writes it (the Quest app uses the same field names).
///
/// Conflict rule: a change from the other device is taken over, unless this device also changed
/// the same save since the last sync and has more total XP; then this device's save wins.
@MainActor
final class CloudSync: ObservableObject {
    static let shared = CloudSync()

    struct Channel {
        let name: String
        let read: @MainActor () -> Data?
        /// Decodes and takes over a save from the other device. Returns it re-encoded, or nil if it doesn't decode.
        let apply: @MainActor (Data) -> Data?
    }

    /// Economy comes first: its XP decides conflicts for the rest.
    static let channels: [Channel] = [
        Channel(name: "economy", read: { Economy.shared.syncData() }, apply: { Economy.shared.applySynced($0) }),
        Channel(name: "quests", read: { Quests.shared.syncData() }, apply: { Quests.shared.applySynced($0) }),
        Channel(name: "empire", read: { EmpireStore.shared.syncData() }, apply: { EmpireStore.shared.applySynced($0) }),
        Channel(name: "finance", read: { FinanceStore.shared.syncData() }, apply: { FinanceStore.shared.applySynced($0) }),
        Channel(name: "pet", read: { PetStore.shared.syncData() }, apply: { PetStore.shared.applySynced($0) }),
        Channel(name: "duel", read: { DuelStore.shared.syncData() }, apply: { DuelStore.shared.applySynced($0) }),
        Channel(name: "selfbets", read: { SelfBetStore.shared.syncData() }, apply: { SelfBetStore.shared.applySynced($0) }),
    ]

    enum Status: Equatable { case off, notSetUp, connecting, live, offline(String) }

    @Published private(set) var status: Status = .off
    @Published private(set) var lastSync: Date?
    @Published private(set) var problem: String?

    @Published private(set) var code = UserDefaults.standard.string(forKey: "sync.code") ?? "" {
        didSet { UserDefaults.standard.set(code, forKey: "sync.code") }
    }
    @Published private(set) var isOn = UserDefaults.standard.bool(forKey: "sync.on") {
        didSet { UserDefaults.standard.set(isOn, forKey: "sync.on") }
    }
    /// Typed-in database URL, used when the build has none (GitHub secret SYNC_DB_URL).
    @Published var typedURL = UserDefaults.standard.string(forKey: "sync.url") ?? "" {
        didSet { UserDefaults.standard.set(typedURL, forKey: "sync.url") }
    }

    private let defaults = UserDefaults.standard
    private var streamTask: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?
    private var pending = Set<String>()
    private var backoff: Double = 2
    private var ready = false   // first snapshot from the server handled

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 90       // Firebase sends a keep-alive every ~30 s
        c.timeoutIntervalForResource = 60 * 60 * 24 * 7
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    /// Must not touch any store: the stores call `touch` while they are being created.
    private init() {}

    // MARK: Setup

    var builtInURL: String {
        (Bundle.main.infoDictionary?["SyncDatabaseURL"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    }

    var databaseURL: String {
        var u = builtInURL.isEmpty || builtInURL.hasPrefix("$(") ? typedURL : builtInURL
        u = u.trimmingCharacters(in: .whitespacesAndNewlines)
        while u.hasSuffix("/") { u.removeLast() }
        if !u.isEmpty && !u.hasPrefix("http") { u = "https://" + u }
        return u
    }

    var displayCode: String {
        stride(from: 0, to: code.count, by: 4).map { i -> String in
            let a = code.index(code.startIndex, offsetBy: i)
            let b = code.index(a, offsetBy: min(4, code.count - i))
            return String(code[a..<b])
        }.joined(separator: "-")
    }

    private var deviceID: String {
        if let id = defaults.string(forKey: "sync.device") { return id }
        let id = UIDevice.current.userInterfaceIdiom == .pad ? "ipad-" : "iphone-"
        let full = id + UUID().uuidString.prefix(8).lowercased()
        defaults.set(full, forKey: "sync.device")
        return full
    }

    static let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// Makes a fresh pairing code and turns sync on. This device's save goes up first.
    func createCode() {
        var rng = SystemRandomNumberGenerator()
        code = String((0..<12).map { _ in Self.alphabet.randomElement(using: &rng)! })
        forgetHistory()
        isOn = true
        restart()
    }

    /// Joins the code shown on the other device. Returns false if it doesn't look like a code.
    @discardableResult
    func join(_ typed: String) -> Bool {
        let clean = typed.uppercased().filter { Self.alphabet.contains($0) }
        guard clean.count == 12 else { return false }
        code = clean
        forgetHistory()
        isOn = true
        restart()
        return true
    }

    func setOn(_ on: Bool) {
        isOn = on
        on ? restart() : stop()
    }

    func leave() {
        stop()
        code = ""
        isOn = false
        forgetHistory()
    }

    /// After pairing nothing counts as synced yet, so both sides compare XP once.
    private func forgetHistory() {
        for c in Self.channels {
            defaults.removeObject(forKey: "sync.known.\(c.name)")
            defaults.removeObject(forKey: "sync.hash.\(c.name)")
        }
        lastSync = nil
    }

    // MARK: Lifecycle

    /// Called when the app comes to the front.
    func wake() {
        guard isOn else { status = .off; return }
        if streamTask == nil { backoff = 2; restart() }
        flushSoon(0.5)
    }

    /// Called when the app goes to the back: push what changed right away.
    func goingToBackground() {
        guard isOn, !pending.isEmpty else { return }
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(bg) }
        Task {
            await flush()
            UIApplication.shared.endBackgroundTask(bg)
        }
    }

    func restart() {
        stop()
        guard isOn, !code.isEmpty else { status = isOn ? .notSetUp : .off; return }
        guard !databaseURL.isEmpty else { status = .notSetUp; return }
        problem = nil
        streamTask = Task { await self.runStream() }
    }

    private func stop() {
        streamTask?.cancel()
        streamTask = nil
        ready = false
        status = isOn ? .offline("paused") : .off
    }

    // MARK: Local changes

    /// Stores call this from `save()`.
    func touch(_ name: String) {
        guard isOn, !code.isEmpty else { return }
        pending.insert(name)
        flushSoon(3)
    }

    func syncNow() {
        guard isOn else { return }
        for c in Self.channels { pending.insert(c.name) }
        if streamTask == nil { restart() }
        flushSoon(0)
    }

    private func flushSoon(_ seconds: Double) {
        guard ready || seconds > 0 else { return }
        flushTask?.cancel()
        flushTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self.flush()
        }
    }

    private func flush() async {
        // Wait for the server's copy first, so an old local save never overwrites a newer one.
        guard ready else { return }
        for c in Self.channels where pending.contains(c.name) {
            pending.remove(c.name)
            if await !upload(c) { pending.insert(c.name) }
        }
    }

    /// Returns false when it should be tried again later.
    private func upload(_ c: Channel) async -> Bool {
        guard let data = c.read(), let text = String(data: data, encoding: .utf8) else { return true }
        let h = Self.hash(data)
        if h == defaults.string(forKey: "sync.hash.\(c.name)") { return true }
        let at = max(Date().timeIntervalSince1970 * 1000, known(c.name) + 1).rounded()
        let node: [String: Any] = ["json": text, "at": at, "by": deviceID, "xp": Economy.shared.totalXP]
        guard let url = URL(string: "\(databaseURL)/sync/\(code)/\(c.name).json"),
              let body = try? JSONSerialization.data(withJSONObject: node) else { return true }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            let (_, resp) = try await session.data(for: req)
            let codeHTTP = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard codeHTTP == 200 else {
                problem = Self.explain(codeHTTP)
                return false
            }
            setKnown(c.name, at)
            defaults.set(h, forKey: "sync.hash.\(c.name)")
            lastSync = Date()
            return true
        } catch {
            return false
        }
    }

    // MARK: Remote changes

    private func runStream() async {
        while !Task.isCancelled {
            guard let url = URL(string: "\(databaseURL)/sync/\(code).json") else {
                status = .offline("bad database URL"); return
            }
            status = .connecting
            var req = URLRequest(url: url)
            req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            do {
                let (bytes, resp) = try await session.bytes(for: req)
                let codeHTTP = (resp as? HTTPURLResponse)?.statusCode ?? 0
                guard codeHTTP == 200 else {
                    problem = Self.explain(codeHTTP)
                    throw URLError(.badServerResponse)
                }
                var event = ""
                for try await line in bytes.lines {
                    if Task.isCancelled { break }
                    if line.hasPrefix("event:") {
                        event = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                    } else if line.hasPrefix("data:") {
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if event == "cancel" || event == "auth_revoked" {
                            problem = "The database refused access. Check the rules (setup step 4)."
                            throw URLError(.userAuthenticationRequired)
                        }
                        if event == "put" || event == "patch" { await handle(event, payload) }
                    }
                }
            } catch {
                if Task.isCancelled { break }
            }
            if Task.isCancelled { break }
            ready = false
            status = .offline(problem == nil ? "no connection" : "error")
            try? await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
            backoff = min(backoff * 2, 120)
        }
    }

    private func handle(_ event: String, _ payload: String) async {
        guard let raw = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: raw, options: .fragmentsAllowed) as? [String: Any],
              let path = obj["path"] as? String else { return }
        let data = obj["data"]
        let parts = path.split(separator: "/").map(String.init)

        if parts.isEmpty {
            let dict = data as? [String: Any] ?? [:]
            for c in Self.channels {
                if let node = dict[c.name] { receive(c, node) }
            }
            if event == "put" {
                // First snapshot: from now on local changes may go up.
                ready = true
                backoff = 2
                status = .live
                problem = nil
                for c in Self.channels { pending.insert(c.name) }
                await flush()
            }
        } else if let c = Self.channels.first(where: { $0.name == parts[0] }) {
            if parts.count == 1 {
                if let data, !(data is NSNull) { receive(c, data) }
            } else {
                await refetch(c)
            }
        }
    }

    private func refetch(_ c: Channel) async {
        guard let url = URL(string: "\(databaseURL)/sync/\(code)/\(c.name).json"),
              let data = try? await session.data(from: url).0,
              let node = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return }
        receive(c, node)
    }

    private func receive(_ c: Channel, _ node: Any) {
        guard let n = node as? [String: Any], let json = n["json"] as? String,
              let at = (n["at"] as? NSNumber)?.doubleValue else { return }
        let by = n["by"] as? String ?? ""
        let theirXP = (n["xp"] as? NSNumber)?.intValue ?? 0

        if by == deviceID { setKnown(c.name, max(at, known(c.name))); return }
        if at <= known(c.name) { return }

        // Changed here too since the last sync? Then the device with more XP wins.
        let local = c.read()
        let changedHere = local.map { Self.hash($0) != defaults.string(forKey: "sync.hash.\(c.name)") } ?? false
        if changedHere && Economy.shared.totalXP > theirXP {
            setKnown(c.name, at)
            pending.insert(c.name)
            flushSoon(1)
            return
        }

        setKnown(c.name, at)
        guard let data = json.data(using: .utf8), let mine = c.apply(data) else {
            problem = "Couldn't read the \(c.name) save from the other device (different app version?)."
            return
        }
        defaults.set(Self.hash(mine), forKey: "sync.hash.\(c.name)")
        pending.remove(c.name)
        lastSync = Date()
    }

    private func known(_ name: String) -> Double { defaults.double(forKey: "sync.known.\(name)") }
    private func setKnown(_ name: String, _ at: Double) { defaults.set(at, forKey: "sync.known.\(name)") }

    private static func explain(_ http: Int) -> String {
        switch http {
        case 401, 403: return "The database refused access. Check the rules (setup step 4)."
        case 404: return "Database not found. Check the database URL."
        case 0: return "No connection."
        default: return "Server error \(http)."
        }
    }

    // MARK: Hashing

    /// Hash of the save's content, ignoring key order and number spelling, so a save that was only
    /// re-encoded doesn't count as changed.
    static func hash(_ data: Data) -> String {
        let text: String
        if let obj = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) {
            var out = ""
            canonical(obj, into: &out)
            text = out
        } else {
            text = String(decoding: data, as: UTF8.self)
        }
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func canonical(_ v: Any, into out: inout String) {
        switch v {
        case let d as [String: Any]:
            out += "{"
            for (i, k) in d.keys.sorted().enumerated() {
                if i > 0 { out += "," }
                out += "\"\(k)\":"
                canonical(d[k]!, into: &out)
            }
            out += "}"
        case let a as [Any]:
            out += "["
            for (i, x) in a.enumerated() {
                if i > 0 { out += "," }
                canonical(x, into: &out)
            }
            out += "]"
        case let s as String:
            out += "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                out += n.boolValue ? "true" : "false"
            } else {
                let d = n.doubleValue
                if d == d.rounded(), abs(d) < 1e15 { out += String(Int64(d)) } else { out += String(d) }
            }
        default:
            out += "null"
        }
    }
}

// MARK: - Settings card

struct SyncSettingsContent: View {
    @ObservedObject private var sync = CloudSync.shared
    @State private var typed = ""
    @State private var wrongCode = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(statusLine)
                .font(.system(.subheadline, design: .serif).italic())
                .foregroundStyle(statusColor)
            if let p = sync.problem {
                Text(p).font(.caption).foregroundStyle(.orange)
            }

            if sync.builtInURL.isEmpty || sync.builtInURL.hasPrefix("$(") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Database URL").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    TextField("https://…firebasedatabase.app", text: $sync.typedURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.footnote.monospaced())
                        .padding(10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onSubmit { sync.restart() }
                }
            }

            if sync.code.isEmpty {
                pillButton("Create a sync code", "plus.circle") { sync.createCode() }
                Text("or type the code from your other device:").font(.caption).foregroundStyle(.secondary)
                codeField
            } else {
                HStack {
                    Text(sync.displayCode)
                        .font(.system(.title3, design: .monospaced).weight(.semibold))
                    Spacer()
                    Button {
                        UIPasteboard.general.string = sync.displayCode
                        copied = true
                        hapticTap()
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                }
                Toggle("Sync on", isOn: Binding(get: { sync.isOn }, set: { sync.setOn($0) }))
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: 8) {
                    pillButton("Sync now", "arrow.triangle.2.circlepath") { sync.syncNow() }
                    pillButton("Leave", "xmark") { sync.leave() }
                }
                Text("Type this code on the Quest (Settings › Sync) to link it.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Text("Coins, level, items, missions and VIP, real estate, stocks, pet, duels and self-bets sync live. If both devices changed something while offline, the one with more XP wins.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var codeField: some View {
        HStack(spacing: 8) {
            TextField("XXXX-XXXX-XXXX", text: $typed)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Button("Join") {
                wrongCode = !sync.join(typed)
                if !wrongCode { typed = ""; hapticTap() }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .overlay(alignment: .bottomLeading) {
            if wrongCode { Text("that's not a code.").font(.caption2).foregroundStyle(.orange).offset(y: 16) }
        }
    }

    private func pillButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PlopButtonStyle())
    }

    private var statusLine: String {
        switch sync.status {
        case .off: return "sync is off."
        case .notSetUp: return "waiting for setup."
        case .connecting: return "connecting…"
        case .live:
            if let d = sync.lastSync { return "live. last sync \(d.formatted(date: .omitted, time: .shortened))" }
            return "live."
        case .offline(let why): return "offline (\(why)). retrying…"
        }
    }

    private var statusColor: Color {
        switch sync.status {
        case .live: return .green
        case .offline: return .orange
        default: return .secondary
        }
    }
}

extension CloudSync {
    /// Short value for the settings row.
    var summary: String {
        switch status {
        case .off: return "Off"
        case .notSetUp: return "Setup"
        case .connecting: return "…"
        case .live: return "Live"
        case .offline: return "Offline"
        }
    }
}
