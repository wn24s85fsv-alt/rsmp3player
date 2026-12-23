import Foundation
import UIKit

/// Title, artist, album and cover of one file.
struct SongTags: Equatable {
    var title = ""
    var artist = ""
    var album = ""
    var cover: Data?          // JPEG / PNG bytes
}

enum TagError: LocalizedError {
    case unsupported, damaged, writeFailed, nameTaken
    var errorDescription: String? {
        switch self {
        case .unsupported: return "Only MP3 and FLAC files can be edited."
        case .damaged: return "This file's tags couldn't be read."
        case .writeFailed: return "Saving failed. The original file wasn't changed."
        case .nameTaken: return "Another file already has that name."
        }
    }
}

/// Reads and writes ID3v2 (MP3) and Vorbis comments + PICTURE (FLAC).
/// Everything else in the file (audio and other tags) stays untouched.
enum TagEditor {
    enum Kind: String { case mp3, flac }

    /// What a file really is, judged by its first bytes. Downloads often have no ".mp3" ending or a wrong one.
    /// `kind` is nil for files that can't be edited; `label` names the type for the screen.
    static func identify(_ url: URL) -> (kind: Kind?, label: String) {
        let ending = url.pathExtension.lowercased()
        var head: [UInt8] = []
        if let handle = try? FileHandle(forReadingFrom: url) {
            head = [UInt8]((try? handle.read(upToCount: 12)) ?? Data())
            try? handle.close()
        }
        func has(_ text: String, at offset: Int = 0) -> Bool {
            let bytes = Array(text.utf8)
            return head.count >= offset + bytes.count && Array(head[offset..<(offset + bytes.count)]) == bytes
        }
        if has("fLaC") { return (.flac, "FLAC") }
        if has("ID3") { return ending == "flac" ? (.flac, "FLAC") : (.mp3, "MP3") }
        if has("ftyp", at: 4) { return (nil, ending == "mp4" ? "MP4" : "M4A") }
        if has("RIFF") { return (nil, "WAV") }
        if has("OggS") { return (nil, "OGG") }
        if head.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) { return (nil, "WEBM") }
        // MPEG audio frame: sync bits, a valid version, Layer III, valid bitrate and sample rate
        if head.count >= 3, head[0] == 0xFF, head[1] & 0xE0 == 0xE0, head[1] & 0x18 != 0x08,
           head[1] & 0x06 == 0x02, head[2] & 0xF0 != 0xF0, head[2] & 0x0C != 0x0C { return (.mp3, "MP3") }
        if let kind = Kind(rawValue: ending) { return (kind, ending.uppercased()) }
        let plainEnding = (1...5).contains(ending.count) && ending.allSatisfy { $0.isLetter || $0.isNumber }
        return (nil, plainEnding ? ending.uppercased() : "unknown type")
    }

    /// File name without ".mp3" / ".flac" / ".m4a". Other dots ("Mr. Brightside") are part of the name.
    static func baseName(_ url: URL) -> String {
        ["mp3", "flac", "m4a"].contains(url.pathExtension.lowercased())
            ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
    }

    static func read(_ url: URL) throws -> SongTags {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        switch identify(url).kind {
        case .mp3: return ID3.read(data)
        case .flac: return try FLAC.read(data)
        case nil: throw TagError.unsupported
        }
    }

    /// Writes to a copy next to the file, then swaps it in, so a failed save never damages the song.
    /// A song without a ".mp3" / ".flac" ending gets one, because playlists only show files that have it.
    /// Returns where the song is now.
    @discardableResult
    static func write(_ tags: SongTags, to url: URL) throws -> URL {
        guard let kind = identify(url).kind else { throw TagError.unsupported }
        let data = try Data(contentsOf: url)
        let output: Data
        switch kind {
        case .mp3: output = try ID3.write(tags, into: data)
        case .flac: output = try FLAC.write(tags, into: data)
        }
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(".rsformat-\(UUID().uuidString).\(kind.rawValue)")
        do {
            try output.write(to: temp)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw TagError.writeFailed
        }
        guard Kind(rawValue: url.pathExtension.lowercased()) == nil else { return url }
        let named = url.appendingPathExtension(kind.rawValue)
        // Fails if that name is taken; the tags are saved either way, so the song just keeps its old name
        do { try FileManager.default.moveItem(at: url, to: named); return named } catch { return url }
    }

    /// Gives a song a new file name (without ending) and returns where it is now.
    /// Lyrics, an animated cover and a kept M4A with the same name move along, so they still belong to the song.
    static func rename(_ url: URL, to newName: String) throws -> URL {
        let old = baseName(url)
        guard newName != old else { return url }
        let ending = url.pathExtension.lowercased()
        // "/" separates folders, and a leading dot would hide the file
        var name = newName.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        if Kind(rawValue: ending) != nil, name.lowercased().hasSuffix("." + ending) { name.removeLast(ending.count + 1) }
        while name.hasPrefix(".") { name.removeFirst() }
        guard !name.isEmpty, name != old else { return url }

        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let suffix: String
        if Kind(rawValue: ending) != nil {
            suffix = url.pathExtension
        } else {
            guard let kind = identify(url).kind else { throw TagError.unsupported }
            suffix = kind.rawValue
        }
        let target = folder.appendingPathComponent("\(name).\(suffix)")
        guard !fm.fileExists(atPath: target.path) else { throw TagError.nameTaken }
        try fm.moveItem(at: url, to: target)

        for file in companions(of: old, in: folder) {
            try? fm.moveItem(at: file, to: folder.appendingPathComponent("\(name).\(file.pathExtension)"))
        }
        return target
    }

    /// Lyrics, animated cover and kept M4A that belong to the song with this name.
    private static func companions(of name: String, in folder: URL) -> [URL] {
        let endings = Lyrics.fileExtensions.union(["mp4", "m4a"])
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter {
            endings.contains($0.pathExtension.lowercased())
                && $0.deletingPathExtension().lastPathComponent.lowercased() == name.lowercased()
        }
    }

    /// Moves a finished song into a playlist folder, together with its lyrics and animated cover.
    /// Never replaces a song that's already there. A kept M4A goes to `originals` instead,
    /// because next to the MP3 it would show up in the playlist as a second song.
    static func move(_ url: URL, toPlaylist playlist: URL, originals: URL) throws {
        let fm = FileManager.default
        let target = playlist.appendingPathComponent(url.lastPathComponent)
        guard !fm.fileExists(atPath: target.path) else { throw TagError.nameTaken }
        let others = companions(of: baseName(url), in: url.deletingLastPathComponent()).filter { $0.path != url.path }
        try fm.moveItem(at: url, to: target)
        for file in others {
            let isM4A = file.pathExtension.lowercased() == "m4a"
            if isM4A { try? fm.createDirectory(at: originals, withIntermediateDirectories: true) }
            try? fm.moveItem(at: file, to: (isM4A ? originals : playlist).appendingPathComponent(file.lastPathComponent))
        }
    }

    /// Makes a cover small enough for tags (max 1000 px, JPEG).
    static func prepareCover(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 1000
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }
}

// MARK: - Byte helpers

private extension Data {
    func uint32BE(_ at: Int) -> Int {
        Int(self[at]) << 24 | Int(self[at + 1]) << 16 | Int(self[at + 2]) << 8 | Int(self[at + 3])
    }
    func uint24BE(_ at: Int) -> Int {
        Int(self[at]) << 16 | Int(self[at + 1]) << 8 | Int(self[at + 2])
    }
    func uint32LE(_ at: Int) -> Int {
        Int(self[at]) | Int(self[at + 1]) << 8 | Int(self[at + 2]) << 16 | Int(self[at + 3]) << 24
    }
    func syncsafe(_ at: Int) -> Int {
        Int(self[at] & 0x7F) << 21 | Int(self[at + 1] & 0x7F) << 14 | Int(self[at + 2] & 0x7F) << 7 | Int(self[at + 3] & 0x7F)
    }
    mutating func appendBE32(_ v: Int) { append(contentsOf: [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]) }
    mutating func appendBE24(_ v: Int) { append(contentsOf: [UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]) }
    mutating func appendLE32(_ v: Int) { append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24 & 0xFF)]) }
    mutating func appendSyncsafe(_ v: Int) { append(contentsOf: [UInt8(v >> 21 & 0x7F), UInt8(v >> 14 & 0x7F), UInt8(v >> 7 & 0x7F), UInt8(v & 0x7F)]) }
}

// MARK: - MP3 (ID3v2.3 / 2.4)

private enum ID3 {
    struct Frame {
        let id: String
        let raw: Data        // complete frame incl. header, copied as-is
        let body: Data
    }

    struct Parsed {
        var version: UInt8 = 3
        var frames: [Frame] = []
        var audioStart = 0
        var keepFrames = true
    }

    static func parse(_ data: Data) -> Parsed {
        var result = Parsed()
        guard data.count >= 10, data[0] == 0x49, data[1] == 0x44, data[2] == 0x33 else { return result }   // "ID3"
        let version = data[3]
        let flags = data[5]
        let size = data.syncsafe(6)
        let footer = (version == 4 && flags & 0x10 != 0) ? 10 : 0
        result.audioStart = min(data.count, 10 + size + footer)
        guard version == 3 || version == 4 else {
            result.keepFrames = false     // ID3v2.2: we write a fresh v2.3 tag instead
            return result
        }
        result.version = version
        if flags & 0x80 != 0 { result.keepFrames = false; return result }   // unsynchronised tag: start fresh

        var pos = 10
        if flags & 0x40 != 0, pos + 4 <= data.count {   // extended header
            pos += version == 4 ? data.syncsafe(pos) : data.uint32BE(pos) + 4
        }
        let end = min(10 + size, data.count)
        while pos + 10 <= end {
            guard data[pos] != 0 else { break }          // padding
            let id = String(bytes: data[pos..<pos + 4], encoding: .ascii) ?? ""
            let length = version == 4 ? data.syncsafe(pos + 4) : data.uint32BE(pos + 4)
            guard length >= 0, pos + 10 + length <= end else { break }
            let raw = data.subdata(in: pos..<(pos + 10 + length))
            let body = data.subdata(in: (pos + 10)..<(pos + 10 + length))
            result.frames.append(Frame(id: id, raw: raw, body: body))
            pos += 10 + length
        }
        return result
    }

    static func read(_ data: Data) -> SongTags {
        let parsed = parse(data)
        var tags = SongTags()
        for frame in parsed.frames {
            switch frame.id {
            case "TIT2": tags.title = text(frame.body)
            case "TPE1": tags.artist = text(frame.body)
            case "TALB": tags.album = text(frame.body)
            case "APIC" where tags.cover == nil: tags.cover = picture(frame.body)
            default: break
            }
        }
        return tags
    }

    static func write(_ tags: SongTags, into data: Data) throws -> Data {
        let parsed = parse(data)
        let version: UInt8 = parsed.keepFrames ? parsed.version : 3
        var frames = Data()
        if parsed.keepFrames {
            for frame in parsed.frames where !["TIT2", "TPE1", "TALB", "APIC"].contains(frame.id) {
                frames.append(frame.raw)
            }
        }
        for (id, value) in [("TIT2", tags.title), ("TPE1", tags.artist), ("TALB", tags.album)] where !value.isEmpty {
            frames.append(frame(id, textBody(value, version: version), version: version))
        }
        if let cover = tags.cover {
            var body = Data([0x00])                          // Latin-1 description
            body.append(contentsOf: Array((isPNG(cover) ? "image/png" : "image/jpeg").utf8))
            body.append(0x00)
            body.append(0x03)                                // front cover
            body.append(0x00)                                // empty description
            body.append(cover)
            frames.append(frame("APIC", body, version: version))
        }
        let padding = Data(count: 1024)
        var out = Data([0x49, 0x44, 0x33, version, 0x00, 0x00])
        out.appendSyncsafe(frames.count + padding.count)
        out.append(frames)
        out.append(padding)
        out.append(data.subdata(in: parsed.audioStart..<data.count))
        return out
    }

    private static func frame(_ id: String, _ body: Data, version: UInt8) -> Data {
        var d = Data(id.utf8)
        if version == 4 { d.appendSyncsafe(body.count) } else { d.appendBE32(body.count) }
        d.append(contentsOf: [0x00, 0x00])
        d.append(body)
        return d
    }

    private static func textBody(_ value: String, version: UInt8) -> Data {
        if version == 4 {
            var d = Data([0x03])
            d.append(contentsOf: Array(value.utf8))
            return d
        }
        var d = Data([0x01, 0xFF, 0xFE])                     // UTF-16 with BOM
        for unit in value.utf16 { d.append(contentsOf: [UInt8(unit & 0xFF), UInt8(unit >> 8)]) }
        d.append(contentsOf: [0x00, 0x00])
        return d
    }

    private static func isPNG(_ data: Data) -> Bool {
        data.count > 4 && data[0] == 0x89 && data[1] == 0x50
    }

    static func text(_ body: Data) -> String {
        guard let encoding = body.first else { return "" }
        let content = body.dropFirst()
        let string: String?
        switch encoding {
        case 0: string = String(bytes: content, encoding: .isoLatin1)
        case 1: string = String(bytes: content, encoding: .utf16)
        case 2: string = String(bytes: content, encoding: .utf16BigEndian)
        default: string = String(bytes: content, encoding: .utf8)
        }
        return (string ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\u{0}").union(.whitespacesAndNewlines))
    }

    static func picture(_ body: Data) -> Data? {
        guard body.count > 4 else { return nil }
        let encoding = body[body.startIndex]
        var pos = body.startIndex + 1
        while pos < body.endIndex, body[pos] != 0 { pos += 1 }      // MIME type
        pos += 1                                                    // its terminator
        pos += 1                                                    // picture type
        if encoding == 1 || encoding == 2 {                         // UTF-16 description, ends with 00 00
            while pos + 1 < body.endIndex, !(body[pos] == 0 && body[pos + 1] == 0) { pos += 2 }
            pos += 2
        } else {
            while pos < body.endIndex, body[pos] != 0 { pos += 1 }
            pos += 1
        }
        guard pos < body.endIndex else { return nil }
        return body.subdata(in: pos..<body.endIndex)
    }
}

// MARK: - FLAC (Vorbis comments + PICTURE block)

private enum FLAC {
    struct Block {
        let type: UInt8
        let body: Data
    }

    static func parse(_ data: Data) throws -> (blocks: [Block], audioStart: Int) {
        guard data.count > 8, data[0] == 0x66, data[1] == 0x4C, data[2] == 0x61, data[3] == 0x43 else {   // "fLaC"
            throw TagError.damaged
        }
        var pos = 4
        var blocks: [Block] = []
        var last = false
        while !last {
            guard pos + 4 <= data.count else { throw TagError.damaged }
            let header = data[pos]
            last = header & 0x80 != 0
            let length = data.uint24BE(pos + 1)
            guard pos + 4 + length <= data.count else { throw TagError.damaged }
            blocks.append(Block(type: header & 0x7F, body: data.subdata(in: (pos + 4)..<(pos + 4 + length))))
            pos += 4 + length
        }
        return (blocks, pos)
    }

    static func comments(_ body: Data) -> (vendor: Data, list: [String]) {
        guard body.count >= 8 else { return (Data(), []) }
        let vendorLength = body.uint32LE(0)
        guard 4 + vendorLength + 4 <= body.count else { return (Data(), []) }
        let vendor = body.subdata(in: 4..<(4 + vendorLength))
        var pos = 4 + vendorLength
        let count = body.uint32LE(pos)
        pos += 4
        var list: [String] = []
        for _ in 0..<count {
            guard pos + 4 <= body.count else { break }
            let length = body.uint32LE(pos)
            pos += 4
            guard pos + length <= body.count else { break }
            if let s = String(data: body.subdata(in: pos..<(pos + length)), encoding: .utf8) { list.append(s) }
            pos += length
        }
        return (vendor, list)
    }

    static func read(_ data: Data) throws -> SongTags {
        let (blocks, _) = try parse(data)
        var tags = SongTags()
        for block in blocks {
            if block.type == 4 {
                for entry in comments(block.body).list {
                    let parts = entry.split(separator: "=", maxSplits: 1).map(String.init)
                    guard parts.count == 2 else { continue }
                    switch parts[0].uppercased() {
                    case "TITLE": tags.title = parts[1]
                    case "ARTIST": tags.artist = parts[1]
                    case "ALBUM": tags.album = parts[1]
                    default: break
                    }
                }
            } else if block.type == 6, tags.cover == nil {
                tags.cover = pictureData(block.body)
            }
        }
        return tags
    }

    static func write(_ tags: SongTags, into data: Data) throws -> Data {
        let (blocks, audioStart) = try parse(data)
        guard let streamInfo = blocks.first, streamInfo.type == 0 else { throw TagError.damaged }

        var vendor = Data("RSMP3".utf8)
        var others: [String] = []
        if let old = blocks.first(where: { $0.type == 4 }) {
            let parsed = comments(old.body)
            if !parsed.vendor.isEmpty { vendor = parsed.vendor }
            others = parsed.list.filter { entry in
                let key = entry.split(separator: "=", maxSplits: 1).first.map { $0.uppercased() } ?? ""
                return !["TITLE", "ARTIST", "ALBUM"].contains(key)
            }
        }
        var list = others
        if !tags.title.isEmpty { list.append("TITLE=\(tags.title)") }
        if !tags.artist.isEmpty { list.append("ARTIST=\(tags.artist)") }
        if !tags.album.isEmpty { list.append("ALBUM=\(tags.album)") }
        var commentBody = Data()
        commentBody.appendLE32(vendor.count)
        commentBody.append(vendor)
        commentBody.appendLE32(list.count)
        for entry in list {
            let bytes = Data(entry.utf8)
            commentBody.appendLE32(bytes.count)
            commentBody.append(bytes)
        }

        var newBlocks: [Block] = [streamInfo]
        newBlocks += blocks.dropFirst().filter { ![1, 4, 6].contains($0.type) }   // drop padding, comments, pictures
        newBlocks.append(Block(type: 4, body: commentBody))
        if let cover = tags.cover, let picture = pictureBlock(cover) {
            newBlocks.append(Block(type: 6, body: picture))
        }
        newBlocks.append(Block(type: 1, body: Data(count: 1024)))

        var out = Data([0x66, 0x4C, 0x61, 0x43])
        for (index, block) in newBlocks.enumerated() {
            guard block.body.count < 1 << 24 else { throw TagError.writeFailed }
            let isLast = index == newBlocks.count - 1
            out.append((isLast ? 0x80 : 0x00) | block.type)
            out.appendBE24(block.body.count)
            out.append(block.body)
        }
        out.append(data.subdata(in: audioStart..<data.count))
        return out
    }

    static func pictureData(_ body: Data) -> Data? {
        guard body.count > 32 else { return nil }
        var pos = 4                                          // picture type
        let mimeLength = body.uint32BE(pos); pos += 4 + mimeLength
        guard pos + 4 <= body.count else { return nil }
        let descLength = body.uint32BE(pos); pos += 4 + descLength
        pos += 16                                            // width, height, depth, colours
        guard pos + 4 <= body.count else { return nil }
        let length = body.uint32BE(pos); pos += 4
        guard pos + length <= body.count else { return nil }
        return body.subdata(in: pos..<(pos + length))
    }

    static func pictureBlock(_ image: Data) -> Data? {
        let isPNG = image.count > 4 && image[0] == 0x89 && image[1] == 0x50
        let mime = Data((isPNG ? "image/png" : "image/jpeg").utf8)
        let size = UIImage(data: image)?.cgImage.map { ($0.width, $0.height) } ?? (0, 0)
        var d = Data()
        d.appendBE32(3)                                      // front cover
        d.appendBE32(mime.count); d.append(mime)
        d.appendBE32(0)                                      // no description
        d.appendBE32(size.0); d.appendBE32(size.1)
        d.appendBE32(24); d.appendBE32(0)
        d.appendBE32(image.count); d.append(image)
        return d
    }
}
