import AVFoundation
import AudioToolbox

/// Small custom audio effect for 8D audio, stereo width and volume boost.
/// Parameters are written from the main thread and smoothed per audio block.
final class StereoFXUnit: AUAudioUnit {
    static let componentDescription = AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: 0x7273_6678,        // "rsfx"
        componentManufacturer: 0x5253_4D50,   // "RSMP"
        componentFlags: 0,
        componentFlagsMask: 0)

    private static var registered = false
    static func register() {
        guard !registered else { return }
        AUAudioUnit.registerSubclass(StereoFXUnit.self, as: componentDescription,
                                     name: "RSMP3: Stereo FX", version: 1)
        registered = true
    }

    /// Targets: [0] width (0 mono … 1 normal … 2 wide), [1] gain (linear), [2] 8D pan (-1 … 1), [3] 8D amount (0 … 1)
    /// [4…7] the values used in the previous block (for smooth changes)
    let params: UnsafeMutablePointer<Float>
    private let scratch: UnsafeMutablePointer<Float>
    private let maxFrames: Int = 4096
    private var inputBusArray: AUAudioUnitBusArray!
    private var outputBusArray: AUAudioUnitBusArray!

    override init(componentDescription: AudioComponentDescription,
                  options: AudioComponentInstantiationOptions = []) throws {
        params = .allocate(capacity: 8)
        params.initialize(repeating: 0, count: 8)
        params[0] = 1; params[1] = 1
        params[4] = 1; params[5] = 1
        scratch = .allocate(capacity: 4096 * 2)
        scratch.initialize(repeating: 0, count: 4096 * 2)
        try super.init(componentDescription: componentDescription, options: options)

        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let input = try AUAudioUnitBus(format: format)
        let output = try AUAudioUnitBus(format: format)
        input.maximumChannelCount = 2
        output.maximumChannelCount = 2
        inputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [input])
        outputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [output])
        maximumFramesToRender = 4096
    }

    deinit {
        params.deallocate()
        scratch.deallocate()
    }

    override var inputBusses: AUAudioUnitBusArray { inputBusArray }
    override var outputBusses: AUAudioUnitBusArray { outputBusArray }
    override var canProcessInPlace: Bool { true }

    override var internalRenderBlock: AUInternalRenderBlock {
        let p = params
        let scratch = scratch
        let maxFrames = maxFrames
        return { _, timestamp, frameCount, _, outputData, _, pullInputBlock in
            guard let pull = pullInputBlock else { return kAudioUnitErr_NoConnection }
            let n = Int(frameCount)
            let buffers = UnsafeMutableAudioBufferListPointer(outputData)
            // If the host gave no buffers, render into our own
            if n <= maxFrames {
                for i in 0..<min(buffers.count, 2) where buffers[i].mData == nil {
                    buffers[i].mData = UnsafeMutableRawPointer(scratch + i * maxFrames)
                    buffers[i].mDataByteSize = UInt32(n * MemoryLayout<Float>.size)
                }
            }
            var flags = AudioUnitRenderActionFlags()
            let status = pull(&flags, timestamp, frameCount, 0, outputData)
            if status != noErr { return status }
            guard n > 0, buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }

            let w0 = p[4], g0 = p[5], pan0 = p[6], a0 = p[7]
            let w1 = p[0], g1 = p[1], pan1 = p[2], a1 = p[3]
            let step = 1 / Float(n)
            for i in 0..<n {
                let t = Float(i) * step
                let width = w0 + (w1 - w0) * t
                let gain = g0 + (g1 - g0) * t
                let pan = pan0 + (pan1 - pan0) * t
                let amount = a0 + (a1 - a0) * t

                let mid = (l[i] + r[i]) * 0.5
                let side = (l[i] - r[i]) * 0.5
                var outL = mid + side * width
                var outR = mid - side * width
                if amount > 0.0001 {
                    // 8D: the song, folded to the middle, travels around your head (equal-power pan)
                    let angle = (pan + 1) * (Float.pi / 4)
                    let spatialL = mid * cosf(angle) * 1.4142
                    let spatialR = mid * sinf(angle) * 1.4142
                    outL = outL * (1 - amount) + spatialL * amount
                    outR = outR * (1 - amount) + spatialR * amount
                }
                l[i] = outL * gain
                r[i] = outR * gain
            }
            p[4] = w1; p[5] = g1; p[6] = pan1; p[7] = a1
            return noErr
        }
    }
}
