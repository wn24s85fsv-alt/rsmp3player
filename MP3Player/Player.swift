import Foundation
import AVFoundation
import MediaPlayer
import Combine

struct Track: Identifiable, Hashable {
    let url: URL
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var shuffle = false
    @Published var repeatAll = true
    @Published var alertMessage: String?

    private var audio: AVAudioPlayer?
    private var bag = Set<AnyCancellable>()
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "flac"]

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        setupRemoteControls()
        observeSession()
        reload()

        Timer.publish(every: 0.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, let audio = self.audio else { return }
                self.currentTime = audio.currentTime
            }
            .store(in: &bag)
    }

    // MARK: - Library

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        tracks = files
            .filter { audioExtensions.contains($0.pathExtension.lowercased()) }
            .map(Track.init)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func importFiles(_ urls: [URL]) {
        var failed: [String] = []
        for url in urls {
            let name = url.lastPathComponent
            guard audioExtensions.contains(url.pathExtension.lowercased()) else {
                failed.append("\(name) (kein Audioformat)")
                continue
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let target = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) { continue }

            // Coordinated read: also pulls files from iCloud/OneDrive etc. that aren't downloaded yet
            var coordError: NSError?
            var copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
                do { try FileManager.default.copyItem(at: readURL, to: target) }
                catch { copyError = error }
            }
            if let err = coordError ?? copyError {
                failed.append("\(name): \(err.localizedDescription)")
            }
        }
        reload()
        if !failed.isEmpty {
            alertMessage = "Nicht importiert:\n" + failed.joined(separator: "\n")
        }
    }

    func delete(at offsets: IndexSet) {
        for index in offsets {
            let track = tracks[index]
            if track == current { stop() }
            try? FileManager.default.removeItem(at: track.url)
        }
        reload()
    }

    // MARK: - Playback

    func play(_ track: Track) {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: track.url)
            newPlayer.delegate = self
            newPlayer.prepareToPlay()
            newPlayer.play()
            audio = newPlayer
            current = track
            duration = newPlayer.duration
            currentTime = 0
            isPlaying = true
            updateNowPlaying()
        } catch {
            print("Konnte \(track.title) nicht abspielen: \(error)")
        }
    }

    func togglePlayPause() {
        guard let audio else {
            if let first = tracks.first { play(first) }
            return
        }
        if audio.isPlaying { audio.pause() } else { audio.play() }
        isPlaying = audio.isPlaying
        updateNowPlaying()
    }

    func stop() {
        audio?.stop()
        audio = nil
        current = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func seek(to time: TimeInterval) {
        guard let audio else { return }
        audio.currentTime = max(0, min(time, audio.duration))
        currentTime = audio.currentTime
        updateNowPlaying()
    }

    func next() {
        guard !tracks.isEmpty else { return }
        if shuffle {
            let others = tracks.filter { $0 != current }
            play(others.randomElement() ?? tracks[0])
            return
        }
        guard let current, let i = tracks.firstIndex(of: current) else {
            play(tracks[0]); return
        }
        if i + 1 < tracks.count {
            play(tracks[i + 1])
        } else if repeatAll {
            play(tracks[0])
        } else {
            stop()
        }
    }

    func previous() {
        guard !tracks.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        guard let current, let i = tracks.firstIndex(of: current) else {
            play(tracks[0]); return
        }
        play(tracks[i > 0 ? i - 1 : tracks.count - 1])
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.next() }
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
        guard let current, let audio else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyPlaybackDuration: audio.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: audio.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: audio.isPlaying ? 1.0 : 0.0
        ]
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
                    self.isPlaying = false
                } else if let optRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                          AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume) {
                    self.audio?.play()
                    self.isPlaying = self.audio?.isPlaying ?? false
                }
                self.updateNowPlaying()
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self,
                      let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                      AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
                self.audio?.pause()
                self.isPlaying = false
                self.updateNowPlaying()
            }
            .store(in: &bag)
    }
}
