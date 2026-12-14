import Foundation
import AVFoundation

/// Options for slowed + reverb, volume leveling and resume. Saved automatically.
@MainActor
final class PlaybackSettings: ObservableObject {
    enum LevelMode: Int, CaseIterable, Identifiable {
        case quiet, normal, loud
        var id: Int { rawValue }
        var name: String { ["Quiet", "Normal", "Loud"][rawValue] }
        /// Target loudness in dB (unweighted, close to LUFS for music)
        var target: Double { [-20, -16, -12][rawValue] }
    }

    @Published var slowed: Bool {
        didSet {
            if slowed && nightcore { nightcore = false }     // only one of the two at a time
            save("slowed", slowed)
        }
    }
    @Published var nightcore: Bool {
        didSet {
            if nightcore && slowed { slowed = false }
            save("nightcore", nightcore)
        }
    }
    @Published var nightcoreSpeed: Double { didSet { save("nightcoreSpeed", nightcoreSpeed) } }   // 1.10 … 1.50
    @Published var sparkle: Double { didSet { save("sparkle", sparkle) } }                         // 0 … 1
    @Published var speed: Double { didSet { save("speed", speed) } }          // 0.70 … 1.25
    @Published var reverb: Double { didSet { save("reverb", reverb) } }       // 0 … 1
    @Published var leveling: Bool { didSet { save("leveling", leveling) } }
    @Published var levelMode: LevelMode { didSet { save("levelMode", levelMode.rawValue) } }
    @Published var resume: Bool { didSet { save("resume", resume) } }
    @Published var autoPlay: Bool { didSet { save("autoPlay", autoPlay) } }
    @Published var gapless: Bool { didSet { save("gapless", gapless) } }
    @Published var smoothPause: Bool { didSet { save("smoothPause", smoothPause) } }
    @Published var smartShuffle: Bool { didSet { save("smartShuffle", smartShuffle) } }
    @Published var headphoneAutoPlay: Bool { didSet { save("headphoneAutoPlay", headphoneAutoPlay) } }
    @Published var eightD: Bool { didSet { save("eightD", eightD) } }
    @Published var eightDPeriod: Double { didSet { save("eightDPeriod", eightDPeriod) } }   // seconds per circle
    @Published var boostDB: Double { didSet { save("boostDB", boostDB) } }                  // 0 … 6 dB
    @Published var stereoWidth: Double { didSet { save("stereoWidth", stereoWidth) } }      // 0 mono … 1 … 2 wide
    @Published var vinyl: Bool { didSet { save("vinyl", vinyl) } }

    /// Called after any change so the player can apply it.
    var onChange: (() -> Void)?

    var levelTarget: Double { levelMode.target }

    init() {
        let d = UserDefaults.standard
        slowed = d.object(forKey: "pb.slowed") as? Bool ?? false
        nightcore = d.object(forKey: "pb.nightcore") as? Bool ?? false
        nightcoreSpeed = d.object(forKey: "pb.nightcoreSpeed") as? Double ?? 1.3
        sparkle = d.object(forKey: "pb.sparkle") as? Double ?? 0.5
        speed = d.object(forKey: "pb.speed") as? Double ?? 0.85
        reverb = d.object(forKey: "pb.reverb") as? Double ?? 0.4
        leveling = d.object(forKey: "pb.leveling") as? Bool ?? false
        levelMode = LevelMode(rawValue: d.object(forKey: "pb.levelMode") as? Int ?? 1) ?? .normal
        resume = d.object(forKey: "pb.resume") as? Bool ?? true
        autoPlay = d.object(forKey: "pb.autoPlay") as? Bool ?? false
        gapless = d.object(forKey: "pb.gapless") as? Bool ?? true
        smoothPause = d.object(forKey: "pb.smoothPause") as? Bool ?? true
        smartShuffle = d.object(forKey: "pb.smartShuffle") as? Bool ?? true
        headphoneAutoPlay = d.object(forKey: "pb.headphoneAutoPlay") as? Bool ?? true
        eightD = d.object(forKey: "pb.eightD") as? Bool ?? false
        eightDPeriod = d.object(forKey: "pb.eightDPeriod") as? Double ?? 8
        boostDB = d.object(forKey: "pb.boostDB") as? Double ?? 0
        stereoWidth = d.object(forKey: "pb.stereoWidth") as? Double ?? 1
        vinyl = d.object(forKey: "pb.vinyl") as? Bool ?? false
    }

    private func save(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: "pb." + key)
        onChange?()
    }

    func applyPreset(speed: Double, reverb: Double) {
        self.speed = speed
        self.reverb = reverb
        slowed = true
    }

    var slowedSummary: String {
        guard slowed else { return "Off" }
        return String(format: "%.2f×", speed)
    }

    func applyNightcore(speed: Double, sparkle: Double) {
        nightcoreSpeed = speed
        self.sparkle = sparkle
        nightcore = true
    }

    var nightcoreSummary: String {
        guard nightcore else { return "Off" }
        return String(format: "%.2f×", nightcoreSpeed)
    }

    /// Speed the player should run at right now.
    var effectiveSpeed: Double { nightcore ? nightcoreSpeed : (slowed ? speed : 1) }
}

/// Measures how loud each song is (once) and remembers it.
@MainActor
final class LoudnessStore {
    private struct Entry: Codable {
        let modified: Date
        let loudness: Double
    }

    private var cache: [String: Entry] = [:]
    private var queue: [URL] = []
    private var running = false
    var onMeasured: ((URL) -> Void)?

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("loudness.json")
    }()

    init() {
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: Entry].self, from: raw) {
            cache = decoded
        }
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    func loudness(for url: URL) -> Double? {
        guard let entry = cache[url.path], entry.modified == Self.modified(url) else { return nil }
        return entry.loudness
    }

    func request(_ urls: [URL]) {
        for url in urls where loudness(for: url) == nil && !queue.contains(url) {
            queue.append(url)
        }
        runNext()
    }

    private func runNext() {
        guard !running, !queue.isEmpty else { return }
        running = true
        let url = queue.removeFirst()
        Task.detached(priority: .utility) {
            let value = LoudnessStore.measure(url: url)
            await MainActor.run {
                if let value {
                    self.cache[url.path] = Entry(modified: LoudnessStore.modified(url), loudness: value)
                    if let raw = try? JSONEncoder().encode(self.cache) {
                        try? raw.write(to: self.fileURL, options: .atomic)
                    }
                    self.onMeasured?(url)
                }
                self.running = false
                self.runNext()
            }
        }
    }

    /// Gated average loudness of the whole song in dB (similar to how streaming apps measure it).
    nonisolated static func measure(url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let blockFrames = AVAudioFrameCount(max(1, format.sampleRate * 0.4))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: blockFrames) else { return nil }
        let channels = Int(format.channelCount)
        var blocks: [Double] = []

        while file.framePosition < file.length {
            do { try file.read(into: buffer, frameCount: blockFrames) } catch { break }
            let n = Int(buffer.frameLength)
            guard n > 0, let data = buffer.floatChannelData else { break }
            var sum = 0.0
            var count = 0
            for c in 0..<channels {
                let samples = data[c]
                var i = 0
                while i < n {
                    let v = Double(samples[i])
                    sum += v * v
                    count += 1
                    i += 2            // every other sample is plenty for loudness
                }
            }
            if count > 0 { blocks.append(sum / Double(count)) }
        }

        func db(_ ms: Double) -> Double { 10 * log10(ms + 1e-12) }
        let audible = blocks.filter { db($0) > -70 }
        guard !audible.isEmpty else { return nil }
        let firstMean = audible.reduce(0, +) / Double(audible.count)
        let gate = db(firstMean) - 10
        let gated = audible.filter { db($0) > gate }
        let mean = gated.isEmpty ? firstMean : gated.reduce(0, +) / Double(gated.count)
        return db(mean)
    }
}
