import Foundation
import AVFoundation
import MediaPlayer
import Combine
import UIKit
import UniformTypeIdentifiers

struct Track: Identifiable, Hashable {
    let url: URL
    init(url: URL) { self.url = url.resolvingSymlinksInPath() }
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

struct Playlist: Identifiable, Hashable {
    let folder: URL
    let tracks: [Track]
    var id: URL { folder }
    var name: String { folder.lastPathComponent }
}

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    // Library
    @Published private(set) var allTracks: [Track] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var status: String?

    // Playback
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var shuffle = false
    @Published var repeatAll = true

    /// The app's folder. Visible in the Files app under "Auf meinem iPhone › MP3 Player".
    let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()

    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf"]

    private var queue: [Track] = []
    private var audio: AVAudioPlayer?
    private var bag = Set<AnyCancellable>()
    private var statusTask: Task<Void, Never>?

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        prepareFolder()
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

    // MARK: - Folder

    /// iOS only shows an app's folder in the Files app once it contains something,
    /// so we always put a short guide file in it.
    private func prepareFolder() {
        let guide = root.appendingPathComponent("Anleitung.txt")
        guard !FileManager.default.fileExists(atPath: guide.path) else { return }
        let text = """
        MP3 Player

        Songs: Lege MP3-Dateien direkt in diesen Ordner.
        Playlists: Lege hier einen Unterordner an (z. B. "Gym") und kopiere Songs hinein.
        Jeder Unterordner erscheint in der App als Playlist.

        Nach dem Kopieren die App öffnen, die Liste aktualisiert sich automatisch.
        """
        try? text.write(to: guide, atomically: true, encoding: .utf8)
    }

    static func isAudio(_ url: URL) -> Bool {
        audioExtensions.contains(url.pathExtension.lowercased())
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private static func sorted(_ tracks: [Track]) -> [Track] {
        tracks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private func audioFiles(in folder: URL) -> [Track] {
        var result: [Track] = []
        let walker = FileManager.default.enumerator(at: folder,
                                                    includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])
        while let url = walker?.nextObject() as? URL {
            if url.lastPathComponent == "Inbox" { walker?.skipDescendants(); continue }
            if Self.isAudio(url) { result.append(Track(url: url)) }
        }
        return Self.sorted(result)
    }

    func reload() {
        allTracks = audioFiles(in: root)

        let entries = (try? FileManager.default.contentsOfDirectory(at: root,
                                                                    includingPropertiesForKeys: [.isDirectoryKey],
                                                                    options: [.skipsHiddenFiles])) ?? []
        playlists = entries
            .filter { Self.isDirectory($0) && $0.lastPathComponent != "Inbox" }
            .map { Playlist(folder: $0.resolvingSymlinksInPath(), tracks: audioFiles(in: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        if let current, !FileManager.default.fileExists(atPath: current.url.path) { stop() }
    }

    func tracks(in folder: URL?) -> [Track] {
        guard let folder else { return allTracks }
        return playlists.first { $0.folder == folder }?.tracks ?? []
    }

    // MARK: - Import / manage

    func importFiles(_ urls: [URL], into folder: URL? = nil) {
        let dest = folder ?? root
        var imported = 0
        var skipped = 0
        var failed: [String] = []

        for url in urls {
            let name = url.lastPathComponent
            guard Self.isAudio(url) else { failed.append("\(name) (kein Audio)"); continue }

            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let source = url.resolvingSymlinksInPath()
            let isInbox = source.path.contains("/Inbox/")
            if source.path.hasPrefix(root.path) && !isInbox { skipped += 1; continue }

            let target = dest.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) {
                skipped += 1
            } else {
                var coordError: NSError?
                var copyError: Error?
                NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
                    do { try FileManager.default.copyItem(at: readURL, to: target) }
                    catch { copyError = error }
                }
                if let err = coordError ?? copyError {
                    failed.append("\(name): \(err.localizedDescription)")
                } else {
                    imported += 1
                }
            }
            if isInbox { try? FileManager.default.removeItem(at: url) }
        }

        reload()
        var message = "\(imported) importiert"
        if skipped > 0 { message += ", \(skipped) schon vorhanden" }
        if !failed.isEmpty { message += "\nFehler: " + failed.joined(separator: "; ") }
        showStatus(message)
    }

    func createPlaylist(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        guard !name.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name),
                                                    withIntermediateDirectories: true)
            reload()
            showStatus("Playlist „\(name)“ angelegt")
        } catch {
            showStatus("Fehler: \(error.localizedDescription)")
        }
    }

    func delete(_ track: Track) {
        if track == current { stop() }
        try? FileManager.default.removeItem(at: track.url)
        reload()
    }

    func deletePlaylist(_ playlist: Playlist) {
        if let current, current.url.path.hasPrefix(playlist.folder.path) { stop() }
        try? FileManager.default.removeItem(at: playlist.folder)
        reload()
    }

    func clearStatus() { statusTask?.cancel(); status = nil }

    var versionText: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(v) (Build \(b))"
    }

    func showStatus(_ message: String) {
        status = message
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled { self?.status = nil }
        }
    }

    // MARK: - Playback

    func play(_ track: Track, queue newQueue: [Track]? = nil) {
        if let newQueue { queue = newQueue }
        if queue.isEmpty { queue = allTracks }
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
            showStatus("„\(track.title)“ kann nicht abgespielt werden: \(error.localizedDescription)")
        }
    }

    func togglePlayPause() {
        guard let audio else {
            if let first = allTracks.first { play(first, queue: allTracks) }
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
        let list = queue.isEmpty ? allTracks : queue
        guard !list.isEmpty else { return }
        if shuffle {
            let others = list.filter { $0 != current }
            play(others.randomElement() ?? list[0])
            return
        }
        guard let current, let i = list.firstIndex(of: current) else { play(list[0]); return }
        if i + 1 < list.count {
            play(list[i + 1])
        } else if repeatAll {
            play(list[0])
        } else {
            stop()
        }
    }

    func previous() {
        let list = queue.isEmpty ? allTracks : queue
        guard !list.isEmpty else { return }
        if currentTime > 3 { seek(to: 0); return }
        guard let current, let i = list.firstIndex(of: current) else { play(list[0]); return }
        play(list[i > 0 ? i - 1 : list.count - 1])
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

/// Presents the system document picker directly from UIKit (no SwiftUI sheet in between)
/// in import mode, so iOS hands the app a local copy of each picked file.
@MainActor
final class Importer: NSObject, UIDocumentPickerDelegate {
    static let shared = Importer()
    private var completion: (([URL]) -> Void)?

    func present(completion: @escaping ([URL]) -> Void) {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }

        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .mp3, .item], asCopy: true)
        picker.allowsMultipleSelection = true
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
