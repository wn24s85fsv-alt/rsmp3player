import AVFoundation
import AudioToolbox
import UIKit

/// Listens to the music inside the audio engine (before EQ and volume) for the themes that move with it.
/// The audio thread only writes three smoothed band energies; the screen reads them once per frame.
final class MusicEars: @unchecked Sendable {
    static let shared = MusicEars()

    /// [0…2] energy of bass, mids, treble. [3…9] filter memory. [10] 1 = a theme needs it.
    fileprivate let cells: UnsafeMutablePointer<Float>

    private init() {
        cells = .allocate(capacity: 16)
        cells.initialize(repeating: 0, count: 16)
    }

    var enabled: Bool {
        get { cells[10] > 0 }
        set { cells[10] = newValue ? 1 : 0 }
    }

    func attach(to unit: AudioUnit) {
        AudioUnitAddRenderNotify(unit, musicEarsCallback, UnsafeMutableRawPointer(cells))
    }

    /// Loudness of a band, 0 … 1.
    func level(_ band: Int) -> Float {
        let floors: [Float] = [-55, -65, -75]
        let db = 10 * log10(max(cells[band], 1e-10))
        return min(max((db - floors[band]) / 55, 0), 1)
    }
}

/// Runs on the audio thread: no allocations, no locks.
private let musicEarsCallback: AURenderCallback = { refCon, flags, _, _, frames, ioData in
    guard flags.pointee.contains(.unitRenderAction_PostRender), let ioData else { return noErr }
    let c = refCon.assumingMemoryBound(to: Float.self)
    guard c[10] > 0 else { return noErr }
    let buffers = UnsafeMutableAudioBufferListPointer(ioData)
    guard buffers.count > 0, let data = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
    let n = min(Int(frames), Int(buffers[0].mDataByteSize) / MemoryLayout<Float>.size)
    var bass = c[0], mid = c[1], treble = c[2]
    var l1 = c[3], l2 = c[4], m1 = c[5], m2 = c[6], h1 = c[7]
    for i in 0..<n {
        let x = data[i]
        l1 += (x - l1) * 0.018; l2 += (l1 - l2) * 0.018        // below ~130 Hz
        m1 += (x - m1) * 0.35; m2 += (m1 - m2) * 0.07          // ~500 Hz … 3 kHz
        h1 += (x - h1) * 0.5                                   // above ~5 kHz
        let m = m1 - m2, h = x - h1
        bass += (l2 * l2 - bass) * 0.0015
        mid += (m * m - mid) * 0.0008
        treble += (h * h - treble) * 0.0015
    }
    // a broken sample must not stay in the filters forever
    if (bass + mid + treble + l2 + m2 + h1).isFinite {
        c[0] = bass; c[1] = mid; c[2] = treble
        c[3] = l1; c[4] = l2; c[5] = m1; c[6] = m2; c[7] = h1
    } else {
        for i in 0..<8 { c[i] = 0 }
    }
    return noErr
}

/// What the screen shows of the music: eased levels for the northern lights, a hop for Clawd.
@MainActor
final class MusicPulse {
    static let shared = MusicPulse()
    private(set) var bass: Float = 0
    private(set) var mid: Float = 0
    private(set) var treble: Float = 0
    private(set) var hop: Float = 0
    /// Time of the northern lights. It runs faster while the music is loud.
    private(set) var clock = Float.random(in: 0...500)
    /// Lightning of the Neon Rain theme, fades from 1 to 0.
    private(set) var flash: Float = 0
    private var struck = -100.0
    private var usual: Float = 0
    private var last = CACurrentMediaTime()

    /// Soft lightning, never twice within seven seconds and never with reduced motion.
    func strike() {
        let now = CACurrentMediaTime()
        guard !UIAccessibility.isReduceMotionEnabled, now - struck > 7 else { return }
        struck = now
        flash = 1
    }

    /// Call once per frame. More views on screen may call it too, only the first call per frame counts.
    func step() {
        let now = CACurrentMediaTime()
        guard now - last > 0.006 else { return }
        let dt = Float(min(0.1, now - last))
        last = now
        let calm = UIAccessibility.isReduceMotionEnabled
        var b: Float = 0, m: Float = 0, t: Float = 0, kick: Float = 0
        if Player.shared?.isPlaying == true, !calm {
            let low = MusicEars.shared.level(0)
            usual += (low - usual) * min(1, dt * 3)
            // only what sticks out counts, so every kick shows
            kick = min(max((low - usual) * 5, 0), 1)
            b = min(max((low - usual) * 4 + low * 0.3, 0), 1)
            m = MusicEars.shared.level(1)
            t = MusicEars.shared.level(2)
        }
        func ease(_ v: Float, _ to: Float, _ up: Float, _ down: Float) -> Float {
            v + (to - v) * min(1, dt * (to > v ? up : down))
        }
        bass = ease(bass, b, 22, 4)
        mid = ease(mid, m, 6, 2)
        treble = ease(treble, t, 12, 4)
        hop = max(kick, hop * pow(0.86, dt * 60))
        if hop < 0.01 { hop = 0 }
        if bass > 0.8 { strike() }
        flash = max(0, flash - dt * (0.6 + flash * 2.2))
        clock += dt * (calm ? 0.25 : 0.7 + 1.6 * mid)
    }
}
