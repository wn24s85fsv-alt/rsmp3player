import SwiftUI
import AVFoundation
import Combine

/// Hidden side feature: plays a single video file picked from the Files app.
@MainActor
final class VideoModel: ObservableObject {
    let player: AVPlayer
    let title: String
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var fill = false

    private var timeObserver: Any?
    private var bag = Set<AnyCancellable>()

    init(url: URL) {
        title = url.deletingPathExtension().lastPathComponent
        player = AVPlayer(url: url)
        try? AVAudioSession.sharedInstance().setActive(true)

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                                                      queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite { self.duration = d }
                self.isPlaying = self.player.timeControlStatus != .paused
            }
        }

        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: player.currentItem)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.isPlaying = false
                self?.player.seek(to: .zero)
            }
            .store(in: &bag)
    }

    func togglePlayPause() {
        if player.timeControlStatus == .paused { player.play() } else { player.pause() }
        isPlaying = player.timeControlStatus != .paused
    }

    func stop() {
        player.pause()
        player.seek(to: .zero)
        isPlaying = false
        currentTime = 0
    }

    func seek(to time: TimeInterval) {
        let t = max(0, min(time, duration))
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = t
    }

    func skip(_ seconds: TimeInterval) { seek(to: currentTime + seconds) }

    func tearDown() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
    }
}

struct VideoPlayerView: View {
    @StateObject private var video: VideoModel
    @Environment(\.dismiss) private var dismiss
    @State private var scrubbing = false
    @State private var scrubValue: TimeInterval = 0

    init(url: URL) {
        _video = StateObject(wrappedValue: VideoModel(url: url))
    }

    private var shownTime: TimeInterval { scrubbing ? scrubValue : video.currentTime }

    var body: some View {
        VStack(spacing: 22) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            // Video
            PlayerLayerView(player: video.player, fill: video.fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
                .onTapGesture(count: 2) { withAnimation(.easeInOut(duration: 0.25)) { video.fill.toggle() } }
                .onTapGesture { video.togglePlayPause() }

            // Title
            Text(video.title)
                .font(.title2.weight(.bold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Progress
            VStack(spacing: 6) {
                Slider(
                    value: Binding(get: { shownTime }, set: { scrubValue = $0 }),
                    in: 0...max(video.duration, 1),
                    onEditingChanged: { editing in
                        if editing { scrubValue = video.currentTime } else { video.seek(to: scrubValue) }
                        scrubbing = editing
                    }
                )
                HStack {
                    Text(format(shownTime))
                    Spacer()
                    Text("-" + format(video.duration - shownTime))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            // Controls
            HStack {
                Button { video.stop() } label: {
                    Image(systemName: "stop.fill")
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .themedSurface(cornerRadius: 24)
                }
                Spacer()
                Button { video.skip(-10) } label: {
                    Image(systemName: "gobackward.10").font(.system(size: 28))
                }
                Spacer()
                Button { video.togglePlayPause() } label: {
                    Image(systemName: video.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 34))
                        .frame(width: 78, height: 78)
                        .themedSurface(cornerRadius: 39)
                }
                Spacer()
                Button { video.skip(10) } label: {
                    Image(systemName: "goforward.10").font(.system(size: 28))
                }
                Spacer()
                Button { withAnimation(.easeInOut(duration: 0.25)) { video.fill.toggle() } } label: {
                    Image(systemName: video.fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .themedSurface(cornerRadius: 24)
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 26)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .background(ThemeBackground())
        .onAppear { video.player.play() }
        .onDisappear { video.tearDown() }
    }

    private func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.isFinite ? t : 0))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Bare video surface (no system controls), so the player can match the music player's look.
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let fill: Bool

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.player = player
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}
