import SwiftUI
import AVFoundation

/// A short muted MP4 that loops as the cover ("Money hunt.mp4" next to "Money hunt.mp3").
/// It plays while the music plays and pauses with it.
struct AnimatedCover: View {
    let url: URL
    let playing: Bool
    var cornerRadius: CGFloat = 24

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { LoopingVideo(url: url, playing: playing).allowsHitTesting(false) }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

private struct LoopingVideo: UIViewRepresentable {
    let url: URL
    let playing: Bool

    func makeUIView(context: Context) -> LoopingVideoView {
        let view = LoopingVideoView()
        view.load(url)
        return view
    }

    func updateUIView(_ view: LoopingVideoView, context: Context) {
        if view.url != url { view.load(url) }
        view.setPlaying(playing)
    }

    static func dismantleUIView(_ view: LoopingVideoView, coordinator: ()) {
        view.stop()
    }
}

final class LoopingVideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private(set) var url: URL?
    private var wantsPlay = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) { fatalError() }

    func load(_ url: URL) {
        self.url = url
        looper?.disableLooping()
        player.removeAllItems()
        let item = AVPlayerItem(url: url)
        looper = AVPlayerLooper(player: player, templateItem: item)
        if wantsPlay { player.play() }
    }

    func setPlaying(_ playing: Bool) {
        wantsPlay = playing
        if playing { if player.rate == 0 { player.play() } } else { player.pause() }
    }

    func stop() {
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }
}
