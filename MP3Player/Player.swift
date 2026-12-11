import Foundation
import AVFoundation
import MediaPlayer
import Combine
import UIKit

struct Track: Identifiable, Hashable {
    let url: URL
    init(url: URL) { self.url = url.resolvingSymlinksInPath() }
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

struct Playlist: Identifiable, Hashable {
    let folder: URL
    let tracks: [Track]
    let cover: UIImage?
    var id: URL { folder }
    var name: String { folder.lastPathComponent }

    static func == (a: Playlist, b: Playlist) -> Bool { a.folder == b.folder }
    func hash(into hasher: inout Hasher) { hasher.combine(folder) }
}

enum RepeatMode: String {
    case off, all, one
    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
    var icon: String { self == .one ? "repeat.1" : "repeat" }
}

@MainActor
final class Player: NSObject, ObservableObject {
    // Library
    @Published private(set) var playlists: [Playlist] = []

    // Now playing
    @Published private(set) var current: Track?
    @Published private(set) var currentPlaylist: Playlist?
    @Published private(set) var title = ""
    @Published private(set) var artist: String?
    @Published private(set) var artwork: UIImage?
    @Published private(set) var lyrics: Lyrics?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var shuffle = false
    @Published var repeatMode: RepeatMode = .all

    /// The app's folder: Files › On My iPhone › MP3 Player. Every subfolder is a playlist.
    let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()

    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf"]
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "webp"]

    // Audio engine: player node → 10-band EQ → output
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    private var file: AVAudioFile?
    private var seekFrame: AVAudioFramePosition = 0
    private var generation = 0

    private var bag = Set<AnyCancellable>()
    private var infoTask: Task<Void, Never>?
    private var coverCache: [String: (Date, UIImage)] = [:]

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        prepareFolder()
        engine.attach(node)
        engine.attach(eqNode)
        engine.connect(node, to: eqNode, format: nil)
        engine.connect(eqNode, to: engine.mainMixerNode, format: nil)
        setupRemoteControls()
        observeSession()
        reload()

        Timer.publish(every: 0.25, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, self.isPlaying else { return }
                self.currentTime = self.nodeTime
            }
            .store(in: &bag)
    }

    var versionText: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(v) (Build \(b))"
    }

    // MARK: - Library

    /// iOS only shows an app's folder in the Files app once it contains something.
    private func prepareFolder() {
        let fm = FileManager.default
        try? fm.removeItem(at: root.appendingPathComponent("Anleitung.txt"))
        let readme = root.appendingPathComponent("README.txt")
        guard !fm.fileExists(atPath: readme.path) else { return }
        let text = """
        RSMP3

        Every folder in here is a playlist.
        Put your music files into a folder, e.g. "Gym/".
        Add one image (png/jpg) to a folder to use it as the playlist cover.
        Lyrics: put a file with the same name as the song next to it,
        e.g. "Song.mp3" + "Song.lrc" (or .lyric / .txt).
        """
        try? text.write(to: readme, atomically: true, encoding: .utf8)
    }

    static func isAudio(_ url: URL) -> Bool { audioExtensions.contains(url.pathExtension.lowercased()) }
    static func isImage(_ url: URL) -> Bool { imageExtensions.contains(url.pathExtension.lowercased()) }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    func reload() {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(at: root,
                                                   includingPropertiesForKeys: [.isDirectoryKey],
                                                   options: [.skipsHiddenFiles])) ?? []
        var result: [Playlist] = []
        for folder in entries where Self.isDirectory(folder) && folder.lastPathComponent != "Inbox" {
            let files = (try? fm.contentsOfDirectory(at: folder,
                                                     includingPropertiesForKeys: [.contentModificationDateKey],
                                                     options: [.skipsHiddenFiles])) ?? []
            let tracks = files.filter(Self.isAudio).map(Track.init)
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            let coverURL = files.filter(Self.isImage)
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .first
            result.append(Playlist(folder: folder.resolvingSymlinksInPath(),
                                   tracks: tracks,
                                   cover: coverURL.flatMap(cover(at:))))
        }
        playlists = result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        if let pl = currentPlaylist { currentPlaylist = playlists.first { $0 == pl } ?? pl }
        if let current, !fm.fileExists(atPath: current.url.path) { unload() }
    }

    private func cover(at url: URL) -> UIImage? {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        if let cached = coverCache[url.path], cached.0 == date { return cached.1 }
        guard let image = ImageTools.downsample(url: url, maxPixel: 1000) else { return nil }
        coverCache[url.path] = (date, image)
        return image
    }

    // MARK: - Playback

    private var queue: [Track] { currentPlaylist?.tracks ?? [] }

    func play(_ track: Track, in playlist: Playlist? = nil) {
        if let playlist { currentPlaylist = playlist }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            let newFile = try AVAudioFile(forReading: track.url)
            generation += 1
            node.stop()

            let format = newFile.processingFormat
            if file?.processingFormat.sampleRate != format.sampleRate
                || file?.processingFormat.channelCount != format.channelCount {
                engine.stop()
                engine.disconnectNodeOutput(node)
                engine.disconnectNodeOutput(eqNode)
                engine.connect(node, to: eqNode, format: format)
                engine.connect(eqNode, to: engine.mainMixerNode, format: format)
            }
            file = newFile
            if !engine.isRunning { try engine.start() }

            duration = Double(newFile.length) / format.sampleRate
            schedule(from: 0)
            node.play()
            current = track
            currentTime = 0
            isPlaying = true
            loadInfo(for: track)
        } catch {
            print("Cannot play \(track.title): \(error)")
        }
    }

    private func schedule(from frame: AVAudioFramePosition) {
        guard let file else { return }
        let start = max(0, min(frame, file.length))
        seekFrame = start
        let count = AVAudioFrameCount(file.length - start)
        guard count > 0 else { return }
        let gen = generation
        node.scheduleSegment(file, startingFrame: start, frameCount: count, at: nil,
                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, gen == self.generation else { return }
                self.next(auto: true)
            }
        }
    }

    private var sampleRate: Double { file?.processingFormat.sampleRate ?? 44_100 }

    private var nodeTime: TimeInterval {
        guard let last = node.lastRenderTime, let t = node.playerTime(forNodeTime: last) else { return currentTime }
        return min(Double(seekFrame + t.sampleTime) / sampleRate, duration)
    }

    /// Restart the node at a given time (seek / after interruptions).
    private func restart(at time: TimeInterval, playing: Bool) {
        guard file != nil else { return }
        generation += 1
        node.stop()
        if !engine.isRunning { try? engine.start() }
        schedule(from: AVAudioFramePosition(max(0, time) * sampleRate))
        currentTime = max(0, min(time, duration))
        if playing { node.play() }
        isPlaying = playing
        updateNowPlaying()
    }

    func playPlaylist(_ playlist: Playlist, shuffled: Bool = false) {
        guard let first = playlist.tracks.first else { return }
        shuffle = shuffled
        play(shuffled ? (playlist.tracks.randomElement() ?? first) : first, in: playlist)
    }

    private func loadInfo(for track: Track) {
        title = track.title
        artist = nil
        artwork = currentPlaylist?.cover
        lyrics = Lyrics.load(for: track.url)
        updateNowPlaying()

        infoTask?.cancel()
        let url = track.url
        infoTask = Task { [weak self] in
            let meta = await TrackMetadata.load(url: url)
            guard let self, !Task.isCancelled, self.current?.url == url else { return }
            if let t = meta.title, !t.isEmpty { self.title = t }
            self.artist = meta.artist
            if let art = meta.artwork { self.artwork = art }
            if self.lyrics == nil, let text = meta.lyrics, !text.isEmpty {
                let parsed = Lyrics.parse(text)
                if !parsed.isEmpty { self.lyrics = parsed }
            }
            self.updateNowPlaying()
        }
    }

    func pause() {
        if isPlaying { togglePlayPause() }
    }

    func togglePlayPause() {
        guard current != nil else { return }
        if isPlaying {
            currentTime = nodeTime
            node.pause()
            isPlaying = false
        } else {
            if !engine.isRunning { try? engine.start() }
            node.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    /// Stop: halts playback and rewinds to the start of the song.
    func stop() {
        guard current != nil else { return }
        restart(at: 0, playing: false)
    }

    private func unload() {
        generation += 1
        node.stop()
        file = nil
        current = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func seek(to time: TimeInterval) {
        guard current != nil else { return }
        restart(at: time, playing: isPlaying)
    }

    func next(auto: Bool = false) {
        if auto, repeatMode == .one, let current { play(current); return }
        let list = queue
        guard !list.isEmpty else { return }
        if shuffle {
            let others = list.filter { $0 != current }
            play(others.randomElement() ?? list[0])
            return
        }
        guard let current, let i = list.firstIndex(of: current) else { play(list[0]); return }
        if i + 1 < list.count {
            play(list[i + 1])
        } else if repeatMode != .off || !auto {
            play(list[0])
        } else {
            stop()
        }
    }

    func previous() {
        let list = queue
        guard !list.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        guard let current, let i = list.firstIndex(of: current) else { play(list[0]); return }
        play(list[i > 0 ? i - 1 : list.count - 1])
    }

    // MARK: - Lock screen / control center

    private func setupRemoteControls() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return .commandFailed }
                if !self.isPlaying { self.togglePlayPause() }
                return .success
            }
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return .commandFailed }
                if self.isPlaying { self.togglePlayPause() }
                return .success
            }
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                self?.togglePlayPause()
                return .success
            }
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                self?.next()
                return .success
            }
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                self?.previous()
                return .success
            }
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            MainActor.assumeIsolated {
                guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
                self?.seek(to: event.positionTime)
                return .success
            }
        }
    }

    private func updateNowPlaying() {
        guard current != nil else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let artist { info[MPMediaItemPropertyArtist] = artist }
        if let name = currentPlaylist?.name { info[MPMediaItemPropertyAlbumTitle] = name }
        if let artwork { info[MPMediaItemPropertyArtwork] = Self.makeArtwork(artwork) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Built outside the main actor: iOS calls the handler on a background queue.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    // MARK: - Interruptions (calls, headphones unplugged)

    private func observeSession() {
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self,
                      let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
                if type == .began {
                    if self.isPlaying { self.currentTime = self.nodeTime }
                    self.isPlaying = false
                    self.updateNowPlaying()
                } else if let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                          AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume) {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    self.restart(at: self.currentTime, playing: true)
                }
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self,
                      let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                      AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
                if self.isPlaying { self.togglePlayPause() }
            }
            .store(in: &bag)

        // Engine stops itself when the audio route/format changes (e.g. Bluetooth connects)
        NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange, object: engine)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.current != nil else { return }
                let wasPlaying = self.isPlaying
                let time = self.currentTime
                self.restart(at: time, playing: wasPlaying)
            }
            .store(in: &bag)
    }
}

/// Title, artist, embedded cover and embedded lyrics from the file's tags.
struct TrackMetadata {
    var title: String?
    var artist: String?
    var artwork: UIImage?
    var lyrics: String?

    static func load(url: URL) async -> TrackMetadata {
        let asset = AVURLAsset(url: url)
        var meta = TrackMetadata()
        let items = (try? await asset.load(.commonMetadata)) ?? []
        for item in items {
            switch item.commonKey {
            case .commonKeyTitle?:
                meta.title = try? await item.load(.stringValue)
            case .commonKeyArtist?:
                meta.artist = try? await item.load(.stringValue)
            case .commonKeyArtwork?:
                if let data = try? await item.load(.dataValue) {
                    meta.artwork = ImageTools.downsample(data: data, maxPixel: 1200)
                }
            default:
                break
            }
        }
        meta.lyrics = try? await asset.load(.lyrics)
        return meta
    }
}
