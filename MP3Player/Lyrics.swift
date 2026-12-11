import Foundation

struct LyricLine: Identifiable, Hashable {
    let id: Int
    let time: TimeInterval
    let text: String
}

enum Lyrics {
    case synced([LyricLine])
    case plain(String)

    var isEmpty: Bool {
        switch self {
        case .synced(let lines): return lines.isEmpty
        case .plain(let text): return text.isEmpty
        }
    }

    static let fileExtensions: Set<String> = ["lyric", "lyrics", "lrc", "txt"]

    /// Looks next to the song for a lyrics file with the same name, e.g. "Song.mp3" → "Song.lrc".
    static func load(for audio: URL) -> Lyrics? {
        let folder = audio.deletingLastPathComponent()
        let base = audio.deletingPathExtension().lastPathComponent.lowercased()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let file = files.first(where: {
            fileExtensions.contains($0.pathExtension.lowercased())
                && $0.deletingPathExtension().lastPathComponent.lowercased() == base
        }) else { return nil }

        guard let text = (try? String(contentsOf: file, encoding: .utf8))
                ?? (try? String(contentsOf: file, encoding: .isoLatin1)) else { return nil }
        let lyrics = parse(text)
        return lyrics.isEmpty ? nil : lyrics
    }

    /// Understands LRC timestamps ("[01:23.45] line"); anything else is shown as plain text.
    static func parse(_ text: String) -> Lyrics {
        let pattern = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)
        var timed: [(TimeInterval, String)] = []

        for raw in text.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = pattern.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let line = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for match in matches {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2))
                    .replacingOccurrences(of: ":", with: ".")) ?? 0
                timed.append((minutes * 60 + seconds, line))
            }
        }

        if timed.isEmpty {
            return .plain(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let lines = timed.sorted { $0.0 < $1.0 }
            .enumerated()
            .map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
        return .synced(lines)
    }
}
