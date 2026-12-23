import AVFoundation
import UIKit

/// Turns M4A songs into MP3 for the formatter. iOS can't write MP3 itself, so this uses LAME (Vendor/lame).
enum MP3Converter {
    enum Failure: LocalizedError {
        case unreadable, nameTaken, encoder, incomplete
        var errorDescription: String? {
            switch self {
            case .unreadable: return "The audio couldn't be read."
            case .nameTaken: return "A song with that name is already there."
            case .encoder: return "The MP3 couldn't be made."
            case .incomplete: return "The MP3 came out shorter than the song."
            }
        }
    }

    /// Kilobits per second. Well above what M4A downloads use, so the second compression isn't audible.
    private static let bitrate: Int32 = 256

    /// Makes "Song.mp3" next to the M4A, with the same title, artist, album and cover.
    /// The M4A is only deleted once the whole MP3 is finished and in place.
    @discardableResult
    static func convert(_ url: URL, deleteOriginal: Bool) async throws -> URL {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        let name = TagEditor.baseName(url)
        let target = folder.appendingPathComponent(name + ".mp3")
        let mislabelled = target.path == url.path          // an M4A that is called "Song.mp3"
        guard mislabelled || !fm.fileExists(atPath: target.path) else { throw Failure.nameTaken }

        // iOS goes by the file ending when it opens media, and these songs often have none or a wrong one
        let input = fm.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        do { try fm.linkItem(at: url, to: input) } catch { try fm.copyItem(at: url, to: input) }
        let output = folder.appendingPathComponent(".rsformat-\(UUID().uuidString).mp3")
        defer {
            try? fm.removeItem(at: input)
            try? fm.removeItem(at: output)
        }

        let asset = AVURLAsset(url: input, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        try await encode(asset, to: output)
        var tags = await readTags(asset)
        if tags.title.isEmpty { tags.title = name }
        try TagEditor.write(tags, to: output)

        var original = url
        if mislabelled {
            original = folder.appendingPathComponent(name + ".m4a")
            guard !fm.fileExists(atPath: original.path) else { throw Failure.nameTaken }
            try fm.moveItem(at: url, to: original)
        }
        try fm.moveItem(at: output, to: target)
        if deleteOriginal { try? fm.removeItem(at: original) }
        return target
    }

    private static func encode(_ asset: AVURLAsset, to output: URL) async throws {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Failure.unreadable }
        let duration = try await asset.load(.duration).seconds
        let format = try await track.load(.formatDescriptions).first
        let sourceRate = format.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mSampleRate } ?? 44_100
        // MP3 at this bitrate only allows a few sample rates: stay in the source's family (48 or 44.1 kHz)
        let rate = Int(sourceRate) % 8_000 == 0 ? 48_000 : 44_100

        let reader = try AVAssetReader(asset: asset)
        let samples = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        guard reader.canAdd(samples) else { throw Failure.unreadable }
        reader.add(samples)

        guard let lame = lame_init() else { throw Failure.encoder }
        defer { lame_close(lame) }
        lame_set_in_samplerate(lame, Int32(rate))
        lame_set_out_samplerate(lame, Int32(rate))
        lame_set_num_channels(lame, 2)
        lame_set_brate(lame, bitrate)
        lame_set_quality(lame, 2)
        lame_set_write_id3tag_automatic(lame, 0)           // TagEditor writes the tags
        guard lame_init_params(lame) >= 0 else { throw Failure.encoder }

        guard FileManager.default.createFile(atPath: output.path, contents: nil) else { throw Failure.encoder }
        let file = try FileHandle(forWritingTo: output)
        defer { try? file.close() }

        guard reader.startReading() else { throw Failure.unreadable }
        var frames = 0
        while let buffer = samples.copyNextSampleBuffer() {
            try autoreleasepool {
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { return }
                var pcm = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size)
                let status = pcm.withUnsafeMutableBytes { raw -> OSStatus in
                    guard let base = raw.baseAddress else { return noErr }
                    return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: raw.count, destination: base)
                }
                guard status == noErr else { throw Failure.unreadable }
                let count = pcm.count / 2
                guard count > 0 else { return }
                var mp3 = [UInt8](repeating: 0, count: count * 5 / 4 + 7_200)      // size LAME asks for
                let written = lame_encode_buffer_interleaved_ieee_float(lame, pcm, Int32(count), &mp3, Int32(mp3.count))
                guard written >= 0 else { throw Failure.encoder }
                try file.write(contentsOf: mp3.prefix(Int(written)))
                frames += count
            }
        }
        guard reader.status == .completed, frames > 0 else { throw Failure.unreadable }
        if duration.isFinite, Double(frames) / Double(rate) < duration - 2 { throw Failure.incomplete }

        var rest = [UInt8](repeating: 0, count: 7_200)
        let flushed = lame_encode_flush(lame, &rest, Int32(rest.count))
        guard flushed >= 0 else { throw Failure.encoder }
        try file.write(contentsOf: rest.prefix(Int(flushed)))

        // LAME leaves an empty first frame for the song's exact length; players use it for seeking and gapless
        var info = [UInt8](repeating: 0, count: 4_096)
        let infoSize = lame_get_lametag_frame(lame, &info, info.count)
        if infoSize > 0, infoSize <= info.count {
            try file.seek(toOffset: 0)
            try file.write(contentsOf: info.prefix(infoSize))
        }
    }

    private static func readTags(_ asset: AVURLAsset) async -> SongTags {
        var tags = SongTags()
        for item in (try? await asset.load(.commonMetadata)) ?? [] {
            switch item.commonKey {
            case .commonKeyTitle?: tags.title = (try? await item.load(.stringValue)) ?? tags.title
            case .commonKeyArtist?: tags.artist = (try? await item.load(.stringValue)) ?? tags.artist
            case .commonKeyAlbumName?: tags.album = (try? await item.load(.stringValue)) ?? tags.album
            case .commonKeyArtwork? where tags.cover == nil:
                guard let data = try? await item.load(.dataValue) else { continue }
                let isJPEG = data.starts(with: [0xFF, 0xD8])
                let isPNG = data.starts(with: [0x89, 0x50])
                tags.cover = isJPEG || isPNG ? data : UIImage(data: data).flatMap(TagEditor.prepareCover)
            default: break
            }
        }
        return tags
    }
}
