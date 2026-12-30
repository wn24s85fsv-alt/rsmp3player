import Foundation
import AVFoundation
import AudioToolbox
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
    @Published private(set) var current: Track? {
        didSet { if current != oldValue { animatedCover = current.flatMap(Self.animatedCoverURL(for:)) } }
    }
    /// "Song.mp4" next to "Song.mp3": a short looping video shown as the cover.
    @Published private(set) var animatedCover: URL?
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
    static let videoExtensions = ["mp4", "MP4", "Mp4", "mov", "MOV", "m4v", "M4V"]

    static func animatedCoverURL(for track: Track) -> URL? {
        let base = track.url.deletingPathExtension()
        for ext in videoExtensions {
            let url = base.appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    // Audio engine:
    // two decks (crossfade) → deck mixer → leveling boost → speed → 10-band EQ → nightcore shine → reverb → limiter → output
    private let engine = AVAudioEngine()
    private let decks = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private let deckMixer = AVAudioMixerNode()
    private let boostNode = AVAudioUnitEQ(numberOfBands: 1)
    private let varispeed = AVAudioUnitVarispeed()
    let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    /// Nightcore shine: a little bass punch and bright highs.
    private let sparkleNode = AVAudioUnitEQ(numberOfBands: 2)
    private let reverb = AVAudioUnitReverb()
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))

    // Sound / playback options (slowed + reverb, leveling, resume)
    let settings = PlaybackSettings()
    let loudness = LoudnessStore()
    @Published private(set) var playbackRate: Double = 1
    private var rateTask: Task<Void, Never>?
    private var deckFade: [Double] = [1, 1]          // crossfade volume per deck
    private var deckLevel: [Double] = [0, 0]         // current leveling correction (dB)
    private var deckLevelTarget: [Double] = [0, 0]
    private var deckURL: [URL?] = [nil, nil]

    // Sleep timer
    @Published private(set) var sleepEnd: Date?
    @Published private(set) var sleepAtEndOfSong = false

    // Resume
    private var lastResumeSave = Date.distantPast

    // 8D / stereo width / volume boost
    private var stereoFX: StereoFXUnit?
    private var busFormat: AVAudioFormat?
    private var eightDTimer: AnyCancellable?
    private let eightDStart = Date()

    // Vocals only / instrumental
    enum StemMode: String { case original, vocals, instrumental }
    let separator = StemSeparator()
    @Published private(set) var stemMode: StemMode = .original

    /// Lets Siri / Shortcuts reach the player.
    static weak var shared: Player?
    /// Tells the equalizer which playlist is playing (for per-playlist EQ).
    var onPlaylistChange: ((String?) -> Void)?

    // Master volume = sleep-timer fade × smooth pause fade
    private var sleepVolume: Float = 1 { didSet { applyMasterVolume() } }
    private var pauseVolume: Float = 1 { didSet { applyMasterVolume() } }
    private var pauseTask: Task<Void, Never>?

    // Gapless: the next song waiting on the other deck
    private var gaplessNext: (deck: Int, track: Track)?
    // Smart shuffle: recently played songs
    private var recent: [String] = []

    // Live Activity (Dynamic Island, lock screen, StandBy)
    let liveActivity = LiveActivityManager()

    // Favourites (stored as "Playlist/Song.mp3")
    @Published private(set) var favourites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "favourites") ?? [])
    /// Playing only the favourites of the current playlist
    @Published private(set) var favouritesOnly = false
    private var files: [AVAudioFile?] = [nil, nil]
    private var deckFormats: [AVAudioFormat?] = [nil, nil]
    private var seekFrames: [AVAudioFramePosition] = [0, 0]
    private var clocks = [DeckClock(), DeckClock()]
    private var active = 0
    private var generation = 0

    private var node: AVAudioPlayerNode { decks[active] }
    private var file: AVAudioFile? { files[active] }

    // Crossfade
    let crossfade = CrossfadeSettings()
    // Listening stats
    let stats = StatsStore()
    private var lastTick = Date()
    private struct Fade { let from: Int; let length: TimeInterval }
    private var fade: Fade?
    private var fadeTimer: AnyCancellable?

    private var bag = Set<AnyCancellable>()
    private var infoTask: Task<Void, Never>?
    private var coverCache: [String: (Date, UIImage)] = [:]

    override init() {
        super.init()
        Player.shared = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        prepareFolder()
        [deckMixer, boostNode, varispeed, eqNode, sparkleNode, reverb, limiter].forEach { engine.attach($0) }
        decks.forEach { engine.attach($0) }
        let hw = engine.mainMixerNode.outputFormat(forBus: 0).sampleRate
        let busFormat = AVAudioFormat(standardFormatWithSampleRate: hw > 0 ? hw : 44_100, channels: 2)
        self.busFormat = busFormat
        engine.connect(deckMixer, to: boostNode, format: busFormat)
        engine.connect(boostNode, to: varispeed, format: busFormat)
        engine.connect(varispeed, to: eqNode, format: busFormat)
        engine.connect(eqNode, to: sparkleNode, format: busFormat)
        engine.connect(sparkleNode, to: reverb, format: busFormat)
        engine.connect(reverb, to: limiter, format: busFormat)
        engine.connect(limiter, to: engine.mainMixerNode, format: busFormat)
        for (i, deck) in decks.enumerated() {
            engine.connect(deck, to: deckMixer, fromBus: 0, toBus: i, format: busFormat)
        }
        boostNode.bands[0].bypass = true
        // the Northern Lights and Clawd themes listen here, before EQ and volume
        MusicEars.shared.attach(to: boostNode.audioUnit)
        let bass = sparkleNode.bands[0]
        bass.filterType = .lowShelf
        bass.frequency = 90
        bass.bypass = false
        let air = sparkleNode.bands[1]
        air.filterType = .highShelf
        air.frequency = 7500
        air.bypass = false
        reverb.loadFactoryPreset(.largeHall2)
        settings.onChange = { [weak self] in self?.applyEffects() }
        loudness.onMeasured = { [weak self] url in self?.loudnessMeasured(url) }
        applyEffects()
        loadStereoFX()

        setupRemoteControls()
        observeSession()
        // Buttons in the Live Activity
        NotificationCenter.default.publisher(for: .rsmp3Command)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self, let command = note.object as? String else { return }
                switch command {
                case "toggle": self.togglePlayPause()
                case "next": self.next()
                case "previous": self.previous()
                default: break
                }
            }
            .store(in: &bag)
        reload()
        restoreResume()

        Timer.publish(every: 0.25, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                let now = Date()
                let dt = min(now.timeIntervalSince(self.lastTick), 1)
                self.lastTick = now
                self.glideLevels()
                guard self.isPlaying else { return }
                self.currentTime = self.nodeTime
                self.stats.listened(dt)
                self.checkSleepTimer()
                self.checkCrossfade()
                self.checkGapless()
                if now.timeIntervalSince(self.lastResumeSave) > 5 { self.saveResume() }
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
        try? fm.createDirectory(at: root.appendingPathComponent("RSFormat"), withIntermediateDirectories: true)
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
        // RSFormat is the formatter's folder, not a playlist
        for folder in entries where Self.isDirectory(folder)
            && folder.lastPathComponent != "Inbox" && folder.lastPathComponent != "RSFormat" {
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

    private var queue: [Track] {
        guard let playlist = currentPlaylist else { return [] }
        return favouritesOnly ? favouriteTracks(in: playlist) : playlist.tracks
    }

    // MARK: - Favourites

    func isFavourite(_ track: Track) -> Bool { favourites.contains(statsKey(track)) }

    func toggleFavourite(_ track: Track) { setFavourite(track, !isFavourite(track)) }

    func setFavourite(_ track: Track, _ on: Bool) {
        let key = statsKey(track)
        if on { favourites.insert(key) } else { favourites.remove(key) }
        UserDefaults.standard.set(Array(favourites), forKey: "favourites")
    }

    func favouriteTracks(in playlist: Playlist) -> [Track] {
        playlist.tracks.filter { favourites.contains(statsKey($0)) }
    }

    /// Plays only the hearted songs of one playlist.
    func playFavourites(_ playlist: Playlist) {
        let favs = favouriteTracks(in: playlist)
        guard let first = favs.first else { return }
        currentPlaylist = playlist
        favouritesOnly = true
        play(shuffle ? (shufflePick(from: favs) ?? first) : first)
    }

    func play(_ track: Track, in playlist: Playlist? = nil) {
        if let playlist {
            currentPlaylist = playlist
            favouritesOnly = false
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            cancelFade()
            cancelGapless()
            pauseTask?.cancel()
            pauseVolume = 1
            generation += 1
            decks.forEach { $0.stop() }
            try load(track, into: active)
            if !engine.isRunning { try engine.start() }
            deckFade[active] = 1
            applyDeckVolumes()
            schedule(active, from: 0)
            node.play()
            begin(track)
            isPlaying = true
            updateNowPlaying()
            saveResume()
        } catch {
            print("Cannot play \(track.title): \(error)")
        }
    }

    /// Opens a song on a deck, re-wiring the deck if the file's format differs.
    private func load(_ track: Track, into i: Int, url: URL? = nil) throws {
        let source = url ?? track.url
        let newFile = try AVAudioFile(forReading: source)
        let format = newFile.processingFormat
        if deckFormats[i]?.sampleRate != format.sampleRate || deckFormats[i]?.channelCount != format.channelCount {
            decks[i].stop()
            engine.disconnectNodeOutput(decks[i])
            engine.connect(decks[i], to: deckMixer, fromBus: 0, toBus: i, format: format)
            deckFormats[i] = format
        }
        files[i] = newFile
        deckURL[i] = source
        // Leveling: use the measured loudness (or measure it now)
        deckLevelTarget[i] = levelCorrection(for: source)
        deckLevel[i] = deckLevelTarget[i]
    }

    /// Makes `track` the current song in the UI / lock screen.
    private func begin(_ track: Track) {
        current = track
        duration = file.map { Double($0.length) / $0.processingFormat.sampleRate } ?? 0
        currentTime = 0
        stats.begin(key: statsKey(track), title: track.title,
                    playlist: currentPlaylist?.name ?? "", duration: duration)
        stemMode = .original
        recent.append(statsKey(track))
        if recent.count > 8 { recent.removeFirst() }
        onPlaylistChange?(currentPlaylist?.name)
        loadInfo(for: track)
    }

    func statsKey(_ track: Track) -> String {
        track.url.path.replacingOccurrences(of: root.path + "/", with: "")
    }

    private func schedule(_ i: Int, from frame: AVAudioFramePosition) {
        guard let file = files[i] else { return }
        let start = max(0, min(frame, file.length))
        seekFrames[i] = start
        clocks[i] = DeckClock()
        let count = AVAudioFrameCount(file.length - start)
        guard count > 0 else { return }
        let gen = generation
        decks[i].scheduleSegment(file, startingFrame: start, frameCount: count, at: nil,
                                 completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, gen == self.generation, i == self.active else { return }
                self.next(auto: true)
            }
        }
    }

    private var sampleRate: Double { file?.processingFormat.sampleRate ?? 44_100 }

    private var nodeTime: TimeInterval {
        guard let last = node.lastRenderTime, let t = node.playerTime(forNodeTime: last) else { return currentTime }
        return max(0, min(Double(seekFrames[active] + playedFrames(t)) / sampleRate, duration))
    }

    /// Frames of the active deck played since it was scheduled, without jumps of the audio clock.
    private func playedFrames(_ t: AVAudioTime) -> AVAudioFramePosition {
        clocks[active].played(raw: t.sampleTime, framesPerSecond: sampleRate * playbackRate)
    }

    /// Restart the current song at a given time (seek / after interruptions).
    private func restart(at time: TimeInterval, playing: Bool) {
        guard file != nil else { return }
        cancelFade()
        cancelGapless()
        pauseTask?.cancel()
        pauseVolume = 1
        generation += 1
        decks.forEach { $0.stop() }
        if playing, !engine.isRunning { try? engine.start() }
        if !playing, engine.isRunning { engine.pause() }
        deckFade[active] = 1
        applyDeckVolumes()
        schedule(active, from: AVAudioFramePosition(max(0, time) * sampleRate))
        currentTime = max(0, min(time, duration))
        if playing { node.play() }
        isPlaying = playing
        updateNowPlaying()
        saveResume()
    }

    // MARK: - Crossfade

    private func checkCrossfade() {
        let length = crossfade.seconds
        guard length >= 1, fade == nil, current != nil, !sleepAtEndOfSong else { return }
        // crossfade length is in real seconds; convert to song time when slowed / sped up
        let songLength = length * playbackRate
        guard duration > songLength * 2 + 2 else { return }
        let remaining = duration - currentTime
        guard remaining <= songLength, remaining > 0.4, let upcoming = upcoming(auto: true) else { return }
        beginCrossfade(to: upcoming, length: remaining)
    }

    private func beginCrossfade(to track: Track, length: TimeInterval) {
        let from = active
        let to = 1 - active
        do { try load(track, into: to) } catch { return }

        generation += 1          // the outgoing song's "finished" callback is ignored from now on
        active = to
        deckFade[to] = crossfade.startVolume
        applyDeckVolumes()
        schedule(to, from: 0)
        decks[to].play()
        fade = Fade(from: from, length: max(length, 0.5))
        begin(track)
        updateNowPlaying()

        fadeTimer = Timer.publish(every: 1.0 / 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.stepFade() }
    }

    private func stepFade() {
        guard let fade else { fadeTimer = nil; return }
        guard isPlaying else { return }
        let progress = min(max(nodeTime / fade.length, 0), 1)
        let fadeIn = crossfade.smooth ? sin(progress * .pi / 2) : progress
        let fadeOut = crossfade.smooth ? cos(progress * .pi / 2) : 1 - progress
        let start = crossfade.startVolume
        deckFade[active] = start + (1 - start) * fadeIn
        deckFade[fade.from] = fadeOut
        applyDeckVolumes()
        if progress >= 1 { cancelFade() }
    }

    /// Ends a running crossfade immediately: outgoing song stops, incoming song at full volume.
    private func cancelFade() {
        guard let fade else { return }
        decks[fade.from].stop()
        deckFade = [1, 1]
        applyDeckVolumes()
        self.fade = nil
        fadeTimer = nil
    }

    // MARK: - Effects (slowed + reverb, volume leveling)

    private func applyEffects() {
        cancelGapless()
        let target = settings.effectiveSpeed
        playbackRate = target
        rampRate(to: Float(target))
        reverb.wetDryMix = Float(settings.reverb * 60)
        reverb.bypass = !settings.slowed || settings.reverb < 0.01
        // nightcore shine; the gain drop keeps it from getting louder overall
        let shine = Float(settings.sparkle)
        sparkleNode.bands[0].gain = 3 * shine
        sparkleNode.bands[1].gain = 6 * shine
        sparkleNode.globalGain = -2.5 * shine
        sparkleNode.bypass = !settings.nightcore || settings.sparkle < 0.01
        boostNode.globalGain = settings.leveling ? 9 : 0
        if let fx = stereoFX {
            fx.params[0] = Float(settings.stereoWidth)
            fx.params[1] = Float(pow(10, settings.boostDB / 20))
            fx.params[3] = settings.eightD ? 0.9 : 0
        }
        if settings.eightD {
            if eightDTimer == nil {
                eightDTimer = Timer.publish(every: 1.0 / 30, on: .main, in: .common)
                    .autoconnect()
                    .sink { [weak self] now in self?.stepEightD(now) }
            }
        } else {
            eightDTimer = nil
        }
        for i in 0..<2 {
            if let url = deckURL[i] {
                deckLevelTarget[i] = levelCorrection(for: url)
                deckLevel[i] = deckLevelTarget[i]
            }
        }
        applyDeckVolumes()
        updateNowPlaying()
    }

    /// Glides the speed over ~0.5 s instead of jumping.
    private func rampRate(to target: Float) {
        rateTask?.cancel()
        let startRate = varispeed.rate
        rateTask = Task { [weak self] in
            for step in 1...15 {
                try? await Task.sleep(nanoseconds: 33_000_000)
                guard let self, !Task.isCancelled else { return }
                let p = Float(step) / 15
                self.varispeed.rate = startRate + (target - startRate) * p
            }
        }
    }

    /// dB correction for a song so it plays at the chosen loudness (±9 dB).
    private func levelCorrection(for url: URL) -> Double {
        guard settings.leveling else { return 0 }
        guard let measured = loudness.loudness(for: url) else {
            loudness.request([url])
            return 0
        }
        return min(9, max(-9, settings.levelTarget - measured))
    }

    private func loudnessMeasured(_ url: URL) {
        for i in 0..<2 where deckURL[i] == url {
            deckLevelTarget[i] = levelCorrection(for: url)   // glides there in glideLevels()
        }
    }

    /// Moves the leveling correction smoothly towards its target (called 4×/s).
    private func glideLevels() {
        var changed = false
        for i in 0..<2 where deckLevel[i] != deckLevelTarget[i] {
            let diff = deckLevelTarget[i] - deckLevel[i]
            deckLevel[i] += max(-1, min(1, diff))
            changed = true
        }
        if changed { applyDeckVolumes() }
    }

    /// Deck volume = crossfade position × leveling correction (the boost node adds +9 dB headroom).
    private func applyDeckVolumes() {
        for i in 0..<2 {
            let level = settings.leveling ? pow(10, (deckLevel[i] - 9) / 20) : 1
            decks[i].volume = Float(max(0, min(1, deckFade[i] * level)))
        }
    }

    /// Measure a whole playlist in the background so it's ready before you play it.
    func prescan(_ playlist: Playlist) {
        guard settings.leveling else { return }
        loudness.request(playlist.tracks.map(\.url))
    }

    // MARK: - 8D / width / boost effect

    private func loadStereoFX() {
        StereoFXUnit.register()
        AVAudioUnit.instantiate(with: StereoFXUnit.componentDescription, options: []) { [weak self] unit, _ in
            guard let unit else { return }
            Task { @MainActor in self?.insertStereoFX(unit) }
        }
    }

    /// Puts the effect between the reverb and the limiter (the limiter catches any boost peaks).
    private func insertStereoFX(_ unit: AVAudioUnit) {
        guard let fx = unit.auAudioUnit as? StereoFXUnit, let busFormat else { return }
        let wasRunning = engine.isRunning
        let wasPlaying = isPlaying
        let time = isPlaying ? nodeTime : currentTime
        if wasRunning { engine.stop() }
        engine.attach(unit)
        engine.disconnectNodeOutput(reverb)
        engine.connect(reverb, to: unit, format: busFormat)
        engine.connect(unit, to: limiter, format: busFormat)
        stereoFX = fx
        applyEffects()
        if wasRunning {
            try? engine.start()
            if current != nil { restart(at: time, playing: wasPlaying) }
        }
    }

    /// Moves the 8D position around your head.
    private func stepEightD(_ now: Date) {
        guard let fx = stereoFX else { return }
        let period = max(settings.eightDPeriod, 2)
        let t = now.timeIntervalSince(eightDStart)
        fx.params[2] = Float(sin(2 * .pi * t / period))
    }

    // MARK: - Vocals only / instrumental

    func stems(for track: Track) -> (vocals: URL, instrumental: URL)? {
        separator.stems(for: statsKey(track), source: track.url)
    }

    func separateCurrent() {
        guard let current else { return }
        separator.separate(key: statsKey(current), source: current.url) { [weak self] in
            self?.objectWillChange.send()
        }
    }

    func setStemMode(_ mode: StemMode) {
        guard let current, mode != stemMode else { return }
        let url: URL
        switch mode {
        case .original: url = current.url
        case .vocals:
            guard let stems = stems(for: current) else { return }
            url = stems.vocals
        case .instrumental:
            guard let stems = stems(for: current) else { return }
            url = stems.instrumental
        }
        let time = isPlaying ? nodeTime : currentTime
        let playing = isPlaying
        cancelFade()
        cancelGapless()
        do { try load(current, into: active, url: url) } catch { return }
        stemMode = mode
        restart(at: time, playing: playing)
    }

    // MARK: - Sleep timer

    func setSleepTimer(minutes: Int?) {
        sleepAtEndOfSong = false
        sleepEnd = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
        sleepVolume = 1
    }

    func setSleepAtEndOfSong() {
        sleepEnd = nil
        sleepAtEndOfSong = true
        sleepVolume = 1
        cancelGapless()
    }

    private func checkSleepTimer() {
        guard let end = sleepEnd else { return }
        let remaining = end.timeIntervalSinceNow
        if remaining <= 0 {
            togglePlayPause(smooth: false)
            sleepEnd = nil
            sleepVolume = 1
        } else if remaining < 10 {
            sleepVolume = Float(remaining / 10)   // fade out over the last 10 s
        }
    }

    // MARK: - Resume

    func saveResume() {
        lastResumeSave = Date()
        guard let current, let playlist = currentPlaylist else { return }
        let state: [String: Any] = [
            "track": statsKey(current),
            "playlist": playlist.name,
            "position": currentTime,
            "shuffle": shuffle,
            "favouritesOnly": favouritesOnly,
            "repeat": repeatMode.rawValue
        ]
        UserDefaults.standard.set(state, forKey: "resume")
    }

    private func restoreResume() {
        guard settings.resume,
              let state = UserDefaults.standard.dictionary(forKey: "resume"),
              let key = state["track"] as? String,
              let playlistName = state["playlist"] as? String,
              let playlist = playlists.first(where: { $0.name == playlistName }),
              let track = playlist.tracks.first(where: { statsKey($0) == key }) else { return }
        do {
            currentPlaylist = playlist
            shuffle = state["shuffle"] as? Bool ?? false
            favouritesOnly = state["favouritesOnly"] as? Bool ?? false
            repeatMode = RepeatMode(rawValue: state["repeat"] as? String ?? "") ?? .all
            try load(track, into: active)
            begin(track)
            var position = state["position"] as? Double ?? 0
            if position > duration - 5 { position = 0 }
            // Get the song ready without starting the audio engine,
            // so opening the app doesn't stop music from other apps.
            generation += 1
            deckFade[active] = 1
            applyDeckVolumes()
            schedule(active, from: AVAudioFramePosition(position * sampleRate))
            currentTime = position
            isPlaying = false
            if settings.autoPlay {
                try? AVAudioSession.sharedInstance().setActive(true)
                try engine.start()
                node.play()
                isPlaying = true
            }
            updateNowPlaying()
        } catch {
            return
        }
    }

    func playPlaylist(_ playlist: Playlist, shuffled: Bool = false) {
        guard let first = playlist.tracks.first else { return }
        shuffle = shuffled
        play(shuffled ? (shufflePick(from: playlist.tracks) ?? first) : first, in: playlist)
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
            if let current = self.current {
                self.stats.updateInfo(key: self.statsKey(current), title: meta.title,
                                      artist: meta.artist, album: meta.album)
            }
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

    func togglePlayPause() { togglePlayPause(smooth: true) }

    /// smooth = fade out/in over ~0.35 s (Settings › Playback › Smooth pause)
    func togglePlayPause(smooth: Bool) {
        guard current != nil else { return }
        let fadeOn = smooth && settings.smoothPause
        pauseTask?.cancel()
        if isPlaying {
            currentTime = nodeTime
            isPlaying = false
            cancelGapless()
            saveResume()
            if fadeOn {
                pauseTask = Task { [weak self] in
                    guard let self else { return }
                    await self.rampPause(to: 0, over: 0.35)
                    guard !Task.isCancelled, !self.isPlaying else { return }
                    self.decks.forEach { $0.pause() }
                    self.engine.pause()
                }
            } else {
                decks.forEach { $0.pause() }
                // Stop the engine too: while it runs (even silent) iOS tells the AirPods
                // we're still playing, so the next stem press sends "pause" again, not "play".
                engine.pause()
            }
        } else {
            if let end = sleepEnd, end <= Date() { sleepEnd = nil }
            if sleepEnd == nil { sleepVolume = 1 }
            if !engine.isRunning {
                try? AVAudioSession.sharedInstance().setActive(true)
                try? engine.start()
            }
            clocks[active].resume()   // the time spent paused doesn't count
            if fadeOn && pauseVolume >= 0.99 { pauseVolume = 0 }
            if !fadeOn { pauseVolume = 1 }
            node.play()
            if let fade { decks[fade.from].play() }
            isPlaying = true
            if fadeOn {
                pauseTask = Task { [weak self] in await self?.rampPause(to: 1, over: 0.35) }
            }
        }
        updateNowPlaying()
    }

    private func rampPause(to target: Float, over seconds: Double) async {
        let start = pauseVolume
        let steps = 14
        for i in 1...steps {
            try? await Task.sleep(nanoseconds: UInt64(seconds / Double(steps) * 1_000_000_000))
            if Task.isCancelled { return }
            pauseVolume = start + (target - start) * Float(i) / Float(steps)
        }
    }

    private func applyMasterVolume() {
        engine.mainMixerNode.outputVolume = sleepVolume * pauseVolume
    }

    // MARK: - Gapless

    private func checkGapless() {
        guard settings.gapless, crossfade.seconds < 1, gaplessNext == nil, fade == nil,
              !sleepAtEndOfSong, current != nil, isPlaying else { return }
        let remaining = (duration - currentTime) / max(playbackRate, 0.1)
        guard remaining < 2, remaining > 0.25, let upcoming = upcoming(auto: true) else { return }
        prepareGapless(upcoming)
    }

    /// Loads the next song on the other deck and starts it exactly when the current one ends.
    private func prepareGapless(_ track: Track) {
        guard let file, let last = node.lastRenderTime, last.isHostTimeValid,
              let t = node.playerTime(forNodeTime: last) else { return }
        let framesLeft = Double(file.length - (seekFrames[active] + playedFrames(t)))
        guard framesLeft > 0 else { return }
        let to = 1 - active
        do { try load(track, into: to) } catch { return }
        let seconds = framesLeft / sampleRate / max(playbackRate, 0.1)
        let startTime = AVAudioTime(hostTime: last.hostTime + AVAudioTime.hostTime(forSeconds: seconds))
        deckFade[to] = 1
        applyDeckVolumes()
        schedule(to, from: 0)
        decks[to].play(at: startTime)
        gaplessNext = (to, track)
    }

    /// Called when the current song ends: the next one is already playing.
    private func finishGapless(_ next: (deck: Int, track: Track)) {
        gaplessNext = nil
        let from = active
        active = next.deck
        decks[from].stop()
        begin(next.track)
        updateNowPlaying()
        saveResume()
    }

    private func cancelGapless() {
        guard let next = gaplessNext else { return }
        gaplessNext = nil
        decks[next.deck].stop()
    }

    // MARK: - Smart shuffle

    /// Random pick; with Smart shuffle, songs you play a lot and favourites come up more,
    /// songs you skip and songs you just heard come up less.
    private func shufflePick(from list: [Track]) -> Track? {
        let others = list.filter { $0 != current }
        let pool = others.isEmpty ? list : others
        guard settings.smartShuffle, pool.count > 1 else { return pool.randomElement() }
        let weights = pool.map(shuffleWeight)
        let total = weights.reduce(0, +)
        var roll = Double.random(in: 0..<total)
        for (track, weight) in zip(pool, weights) {
            roll -= weight
            if roll < 0 { return track }
        }
        return pool.last
    }

    private func shuffleWeight(_ track: Track) -> Double {
        let key = statsKey(track)
        var weight = 1.0
        if let song = stats.data.songs[key] {
            weight += min(Double(song.plays), 20) * 0.1
            weight -= min(Double(song.skips), 10) * 0.07
        }
        if favourites.contains(key) { weight *= 1.6 }
        if recent.suffix(5).contains(key) { weight *= 0.15 }
        return max(weight, 0.15)
    }

    /// Stop: halts playback and rewinds to the start of the song.
    func stop() {
        guard current != nil else { return }
        restart(at: 0, playing: false)
    }

    private func unload() {
        cancelFade()
        cancelGapless()
        generation += 1
        decks.forEach { $0.stop() }
        files = [nil, nil]
        current = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        liveActivity.end()
    }

    /// Re-sends the current song to the Live Activity (e.g. when the app comes back to the front).
    func refreshLiveActivity() { updateNowPlaying() }

    func seek(to time: TimeInterval) {
        guard current != nil else { return }
        restart(at: time, playing: isPlaying)
    }

    /// The song that would play next. nil = end of the playlist (repeat off).
    private func upcoming(auto: Bool) -> Track? {
        if auto, repeatMode == .one, let current { return current }
        let list = queue
        guard !list.isEmpty else { return nil }
        if shuffle { return shufflePick(from: list) ?? list[0] }
        guard let current, let i = list.firstIndex(of: current) else { return list[0] }
        if i + 1 < list.count { return list[i + 1] }
        if repeatMode != .off || !auto { return list[0] }
        return nil
    }

    func next(auto: Bool = false) {
        if auto, let waiting = gaplessNext {
            finishGapless(waiting)
            return
        }
        if auto && sleepAtEndOfSong {
            sleepAtEndOfSong = false
            stop()
            return
        }
        if !auto { stats.markSkipIfNeeded() }
        if let track = upcoming(auto: auto) {
            play(track)
        } else if auto {
            stop()
        }
    }

    func previous() {
        let list = queue
        guard !list.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        stats.markSkipIfNeeded()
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
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0.0
        ]
        if let artist { info[MPMediaItemPropertyArtist] = artist }
        if let name = currentPlaylist?.name { info[MPMediaItemPropertyAlbumTitle] = name }
        if let artwork { info[MPMediaItemPropertyArtwork] = Self.makeArtwork(artwork) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        let subtitle = [artist, currentPlaylist?.name].compactMap { $0 }.joined(separator: " · ")
        liveActivity.update(title: title, subtitle: subtitle, playlist: currentPlaylist?.name ?? "",
                            isPlaying: isPlaying, elapsed: currentTime, duration: duration,
                            rate: playbackRate, artwork: artwork)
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
                      let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
                if reason == .oldDeviceUnavailable {
                    // headphones removed: stop right away, no fade on the speaker
                    if self.isPlaying { self.togglePlayPause(smooth: false) }
                } else if reason == .newDeviceAvailable, self.settings.headphoneAutoPlay,
                          !self.isPlaying, self.current != nil {
                    let headphones: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE,
                                                                .bluetoothHFP, .usbAudio, .carAudio]
                    if AVAudioSession.sharedInstance().currentRoute.outputs.contains(where: { headphones.contains($0.portType) }) {
                        self.togglePlayPause()
                    }
                }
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

/// Counts how much of a song has been played.
/// iOS can move the audio engine's clock while music keeps playing (e.g. when the phone is locked and
/// unlocked). Used as it is, that makes the song position leap to the end. A step that doesn't fit the
/// real time that passed is replaced by the real time.
struct DeckClock {
    private var lastRaw: AVAudioFramePosition = 0
    private var correction: AVAudioFramePosition = 0
    private var lastCheck = ProcessInfo.processInfo.systemUptime

    mutating func resume() { lastCheck = ProcessInfo.processInfo.systemUptime }

    mutating func played(raw: AVAudioFramePosition, framesPerSecond: Double) -> AVAudioFramePosition {
        let now = ProcessInfo.processInfo.systemUptime
        let expected = (now - lastCheck) * framesPerSecond
        let step = Double(raw - lastRaw)
        // Up to a second off is normal (buffers, speed changes). Too few frames just means playback stalled.
        if step < -framesPerSecond || step > expected * 1.1 + framesPerSecond {
            correction += AVAudioFramePosition(expected - step)
        }
        lastRaw = raw
        lastCheck = now
        return raw + correction
    }
}

/// Title, artist, embedded cover and embedded lyrics from the file's tags.
struct TrackMetadata {
    var title: String?
    var artist: String?
    var album: String?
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
            case .commonKeyAlbumName?:
                meta.album = try? await item.load(.stringValue)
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
