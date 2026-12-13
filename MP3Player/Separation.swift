import Foundation
import AVFoundation
import Accelerate
#if canImport(OnnxRuntimeBindings)
import OnnxRuntimeBindings
#elseif canImport(onnxruntime_objc)
import onnxruntime_objc
#elseif canImport(onnxruntime)
import onnxruntime
#endif

/// "Vocals only / Instrumental" with an on-device AI model (Spleeter 2-stems, ONNX export by sherpa-onnx).
/// The model is downloaded once on first use; each song is separated once and saved.
@MainActor
final class StemSeparator: ObservableObject {
    enum ModelState: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed(String)
    }

    @Published private(set) var modelState: ModelState = .missing
    @Published private(set) var jobKey: String?
    @Published private(set) var jobProgress: Double = 0
    @Published private(set) var jobError: String?
    @Published private(set) var storageBytes: Int64 = 0
    @Published private(set) var savedCount = 0

    static let models: [(name: String, url: String)] = [
        ("vocals", "https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems/resolve/main/vocals.onnx"),
        ("accompaniment", "https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems/resolve/main/accompaniment.onnx")
    ]

    private let root: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Separation", isDirectory: true)
    }()
    private var modelsDir: URL { root.appendingPathComponent("models", isDirectory: true) }
    private var stemsDir: URL { root.appendingPathComponent("stems", isDirectory: true) }
    private var observations: [NSKeyValueObservation] = []

    init() {
        try? FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: stemsDir, withIntermediateDirectories: true)
        modelState = modelsPresent ? .ready : .missing
        refreshStorage()
    }

    private func modelURL(_ name: String) -> URL { modelsDir.appendingPathComponent("\(name).onnx") }

    private var modelsPresent: Bool {
        Self.models.allSatisfy { model in
            let size = (try? FileManager.default.attributesOfItem(atPath: modelURL(model.name).path)[.size] as? Int64) ?? 0
            return size > 1_000_000
        }
    }

    // MARK: Model download

    func downloadModel() {
        if case .downloading = modelState { return }
        modelState = .downloading(0)
        Task {
            do {
                for (index, model) in Self.models.enumerated() {
                    guard let url = URL(string: model.url) else { continue }
                    try await download(url, to: modelURL(model.name)) { [weak self] fraction in
                        let total = (Double(index) + fraction) / Double(Self.models.count)
                        Task { @MainActor in self?.modelState = .downloading(total) }
                    }
                }
                observations.removeAll()
                modelState = modelsPresent ? .ready : .failed("The download was incomplete.")
            } catch {
                observations.removeAll()
                modelState = .failed("Download failed. Check your connection and try again.")
            }
        }
    }

    private func download(_ url: URL, to destination: URL, progress: @escaping (Double) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { temp, response, error in
                if let error { continuation.resume(throwing: error); return }
                guard let temp, let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    continuation.resume(throwing: URLError(.badServerResponse)); return
                }
                do {
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temp, to: destination)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            observations.append(task.progress.observe(\.fractionCompleted) { p, _ in progress(p.fractionCompleted) })
            task.resume()
        }
    }

    func deleteModel() {
        for model in Self.models { try? FileManager.default.removeItem(at: modelURL(model.name)) }
        modelState = .missing
    }

    // MARK: Saved songs

    private func folder(for key: String) -> URL {
        let safe = key.replacingOccurrences(of: "/", with: "__")
        return stemsDir.appendingPathComponent(safe, isDirectory: true)
    }

    /// Separated files for a song, if it has been processed (and hasn't changed since).
    func stems(for key: String, source: URL) -> (vocals: URL, instrumental: URL)? {
        let dir = folder(for: key)
        let vocals = dir.appendingPathComponent("vocals.m4a")
        let instrumental = dir.appendingPathComponent("instrumental.m4a")
        let stamp = dir.appendingPathComponent("source.txt")
        guard FileManager.default.fileExists(atPath: vocals.path),
              FileManager.default.fileExists(atPath: instrumental.path),
              let saved = try? String(contentsOf: stamp, encoding: .utf8),
              saved == Self.fingerprint(source) else { return nil }
        return (vocals, instrumental)
    }

    private static func fingerprint(_ url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return "\(values?.fileSize ?? 0)-\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
    }

    func deleteAllStems() {
        try? FileManager.default.removeItem(at: stemsDir)
        try? FileManager.default.createDirectory(at: stemsDir, withIntermediateDirectories: true)
        refreshStorage()
    }

    func refreshStorage() {
        var bytes: Int64 = 0
        var count = 0
        let folders = (try? FileManager.default.contentsOfDirectory(at: stemsDir, includingPropertiesForKeys: nil)) ?? []
        for dir in folders {
            count += 1
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            for file in files {
                bytes += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        storageBytes = bytes
        savedCount = count
    }

    // MARK: Separation

    func separate(key: String, source: URL, onDone: @escaping () -> Void) {
        guard jobKey == nil, modelState == .ready else { return }
        jobKey = key
        jobProgress = 0
        jobError = nil
        let dir = folder(for: key)
        let vocalsModel = modelURL("vocals")
        let accompanimentModel = modelURL("accompaniment")
        let fingerprint = Self.fingerprint(source)

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try SpleeterEngine.separate(
                    input: source,
                    vocalsModel: vocalsModel,
                    accompanimentModel: accompanimentModel,
                    vocalsOut: dir.appendingPathComponent("vocals.m4a"),
                    instrumentalOut: dir.appendingPathComponent("instrumental.m4a")) { fraction in
                        Task { @MainActor in self?.jobProgress = fraction }
                    }
                try fingerprint.write(to: dir.appendingPathComponent("source.txt"), atomically: true, encoding: .utf8)
                await MainActor.run {
                    self?.jobKey = nil
                    self?.jobProgress = 1
                    self?.refreshStorage()
                    onDone()
                }
            } catch {
                try? FileManager.default.removeItem(at: dir)
                await MainActor.run {
                    self?.jobKey = nil
                    self?.jobError = "Couldn't separate this song (\(error.localizedDescription))."
                }
            }
        }
    }
}

// MARK: - The actual signal processing

enum SeparationError: LocalizedError {
    case runtime(String)
    var errorDescription: String? {
        switch self { case .runtime(let message): return message }
    }
}

/// Spleeter-style separation: STFT (4096 / 1024, periodic Hann), U-Net magnitude estimates on the
/// first 1024 bins in 512-frame blocks, soft ratio mask on the complex STFT, inverse STFT.
enum SpleeterEngine {
    static let nFFT = 4096
    static let hop = 1024
    static let bins = 2049
    static let modelBins = 1024
    static let block = 512
    static let pad = nFFT - hop

    static func separate(input: URL, vocalsModel: URL, accompanimentModel: URL,
                         vocalsOut: URL, instrumentalOut: URL,
                         progress: @escaping (Double) -> Void) throws {
        let (left, right) = try loadStereo44k(input)
        let count = left.count
        guard count > nFFT else { throw SeparationError.runtime("song too short") }

        // Sessions
        let env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(4)
        let vocalsSession = try ORTSession(env: env, modelPath: vocalsModel.path, sessionOptions: options)
        let accSession = try ORTSession(env: env, modelPath: accompanimentModel.path, sessionOptions: options)

        // Framing
        let frames = (pad + count + nFFT - nFFT) / hop + 1
        let splits = (frames + block - 1) / block
        let total = splits * block * hop + nFFT
        var padded = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        padded[0].replaceSubrange(pad..<(pad + count), with: left)
        padded[1].replaceSubrange(pad..<(pad + count), with: right)
        var vocalsSum = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        var windowSum = [Float](repeating: 0, count: total)

        // Periodic Hann window
        let window: [Float] = (0..<nFFT).map { 0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(nFFT)) }
        let windowSquared = window.map { $0 * $0 }

        guard let forward = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(nFFT), .FORWARD),
              let inverse = vDSP_DFT_zrop_CreateSetup(forward, vDSP_Length(nFFT), .INVERSE) else {
            throw SeparationError.runtime("FFT setup failed")
        }
        defer {
            vDSP_DFT_DestroySetup(forward)
            vDSP_DFT_DestroySetup(inverse)
        }
        let half = nFFT / 2
        let inverseScale = try calibrateInverseScale(forward: forward, inverse: inverse)

        // Per-block buffers
        var specRe = [[Float]](repeating: [Float](repeating: 0, count: block * bins), count: 2)
        var specIm = [[Float]](repeating: [Float](repeating: 0, count: block * bins), count: 2)
        var magnitudes = [Float](repeating: 0, count: 2 * block * modelBins)
        var frame = [Float](repeating: 0, count: nFFT)
        var evenIn = [Float](repeating: 0, count: half), oddIn = [Float](repeating: 0, count: half)
        var evenOut = [Float](repeating: 0, count: half), oddOut = [Float](repeating: 0, count: half)

        for split in 0..<splits {
            // 1. STFT of this block
            for f in 0..<block {
                let start = (split * block + f) * hop
                for ch in 0..<2 {
                    padded[ch].withUnsafeBufferPointer { src in
                        vDSP_vmul(src.baseAddress! + start, 1, window, 1, &frame, 1, vDSP_Length(nFFT))
                    }
                    for j in 0..<half {
                        evenIn[j] = frame[2 * j]
                        oddIn[j] = frame[2 * j + 1]
                    }
                    vDSP_DFT_Execute(forward, evenIn, oddIn, &evenOut, &oddOut)
                    // vDSP's real FFT is scaled by 2 and packs DC / Nyquist into element 0
                    let base = f * bins
                    specRe[ch][base] = evenOut[0] * 0.5
                    specIm[ch][base] = 0
                    specRe[ch][base + half] = oddOut[0] * 0.5
                    specIm[ch][base + half] = 0
                    for k in 1..<half {
                        specRe[ch][base + k] = evenOut[k] * 0.5
                        specIm[ch][base + k] = oddOut[k] * 0.5
                    }
                    let magBase = ch * block * modelBins + f * modelBins
                    for k in 0..<modelBins {
                        let re = specRe[ch][base + k], im = specIm[ch][base + k]
                        magnitudes[magBase + k] = (re * re + im * im).squareRoot()
                    }
                }
            }

            // 2. AI estimates for vocals and accompaniment
            let vocalsEstimate = try run(vocalsSession, magnitudes)
            let accEstimate = try run(accSession, magnitudes)

            // 3. Soft mask on the complex spectrum, then inverse STFT
            for f in 0..<block {
                let start = (split * block + f) * hop
                for ch in 0..<2 {
                    let magBase = ch * block * modelBins + f * modelBins
                    var mask = [Float](repeating: 0, count: bins)
                    var sum: Float = 0
                    for k in 0..<modelBins {
                        let v = vocalsEstimate[magBase + k], a = accEstimate[magBase + k]
                        let m = (v * v + 0.5e-10) / (v * v + a * a + 1e-10)
                        mask[k] = m
                        sum += m
                    }
                    let average = sum / Float(modelBins)       // extend the mask above 11 kHz with its average
                    for k in modelBins..<bins { mask[k] = average }

                    let base = f * bins
                    evenIn[0] = specRe[ch][base] * mask[0] * 2
                    oddIn[0] = specRe[ch][base + half] * mask[half] * 2
                    for k in 1..<half {
                        evenIn[k] = specRe[ch][base + k] * mask[k] * 2
                        oddIn[k] = specIm[ch][base + k] * mask[k] * 2
                    }
                    vDSP_DFT_Execute(inverse, evenIn, oddIn, &evenOut, &oddOut)
                    for j in 0..<half {
                        frame[2 * j] = evenOut[j] * inverseScale
                        frame[2 * j + 1] = oddOut[j] * inverseScale
                    }
                    for n in 0..<nFFT {
                        vocalsSum[ch][start + n] += frame[n] * window[n]
                    }
                }
                for n in 0..<nFFT { windowSum[start + n] += windowSquared[n] }
            }
            progress(Double(split + 1) / Double(splits) * 0.9)
        }

        // 4. Normalise, trim, and instrumental = song − vocals
        var vocalsL = [Float](repeating: 0, count: count), vocalsR = [Float](repeating: 0, count: count)
        var instL = [Float](repeating: 0, count: count), instR = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let w = windowSum[pad + i]
            let scale: Float = w > 1e-8 ? 1 / w : 0
            vocalsL[i] = vocalsSum[0][pad + i] * scale
            vocalsR[i] = vocalsSum[1][pad + i] * scale
            instL[i] = left[i] - vocalsL[i]
            instR[i] = right[i] - vocalsR[i]
        }
        try write(vocalsL, vocalsR, to: vocalsOut)
        progress(0.95)
        try write(instL, instR, to: instrumentalOut)
        progress(1)
    }

    /// Runs one model on a [2, 1, 512, 1024] magnitude block.
    private static func run(_ session: ORTSession, _ input: [Float]) throws -> [Float] {
        guard let inputName = try session.inputNames().first,
              let outputName = try session.outputNames().first else {
            throw SeparationError.runtime("model has no inputs")
        }
        let data = input.withUnsafeBufferPointer { NSMutableData(bytes: $0.baseAddress, length: $0.count * 4) }
        let shape: [NSNumber] = [2, 1, NSNumber(value: block), NSNumber(value: modelBins)]
        let tensor = try ORTValue(tensorData: data, elementType: .float, shape: shape)
        let outputs = try session.run(withInputs: [inputName: tensor], outputNames: [outputName], runOptions: nil)
        guard let value = outputs[outputName] else { throw SeparationError.runtime("model returned nothing") }
        let raw = try value.tensorData() as Data
        return raw.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// Finds the factor that makes vDSP's forward + inverse real FFT return the original signal.
    private static func calibrateInverseScale(forward: OpaquePointer, inverse: OpaquePointer) throws -> Float {
        let half = nFFT / 2
        var x = [Float](repeating: 0, count: nFFT)
        for i in 0..<nFFT { x[i] = sin(Float(i) * 0.37) + 0.5 * cos(Float(i) * 0.11) }
        var ei = [Float](repeating: 0, count: half), oi = [Float](repeating: 0, count: half)
        var eo = [Float](repeating: 0, count: half), oo = [Float](repeating: 0, count: half)
        for j in 0..<half { ei[j] = x[2 * j]; oi[j] = x[2 * j + 1] }
        vDSP_DFT_Execute(forward, ei, oi, &eo, &oo)
        vDSP_DFT_Execute(inverse, eo, oo, &ei, &oi)
        let back = ei[5]
        guard abs(back) > 1e-6 else { throw SeparationError.runtime("FFT check failed") }
        return x[10] / back
    }

    /// Reads any audio file as 44.1 kHz stereo float.
    static func loadStereo44k(_ url: URL) throws -> ([Float], [Float]) {
        let file = try AVAudioFile(forReading: url)
        let source = file.processingFormat
        guard let sourceBuffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw SeparationError.runtime("out of memory")
        }
        try file.read(into: sourceBuffer)

        let target = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        var buffer = sourceBuffer
        if source.sampleRate != 44_100 || source.channelCount != 2 {
            guard let converter = AVAudioConverter(from: source, to: target) else {
                throw SeparationError.runtime("unsupported audio format")
            }
            if source.channelCount == 1 { converter.channelMap = [0, 0] }
            let capacity = AVAudioFrameCount(Double(sourceBuffer.frameLength) * 44_100 / source.sampleRate) + 4096
            guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
                throw SeparationError.runtime("out of memory")
            }
            var fed = false
            var conversionError: NSError?
            converter.convert(to: converted, error: &conversionError) { _, status in
                if fed { status.pointee = .endOfStream; return nil }
                fed = true
                status.pointee = .haveData
                return sourceBuffer
            }
            if let conversionError { throw conversionError }
            buffer = converted
        }
        guard let channels = buffer.floatChannelData else { throw SeparationError.runtime("no audio data") }
        let n = Int(buffer.frameLength)
        let left = Array(UnsafeBufferPointer(start: channels[0], count: n))
        let right = buffer.format.channelCount > 1 ? Array(UnsafeBufferPointer(start: channels[1], count: n)) : left
        return (left, right)
    }

    /// Saves stereo float audio as a 256 kbps AAC file.
    static func write(_ left: [Float], _ right: [Float], to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 256_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        let chunk = 65_536
        var position = 0
        while position < left.count {
            let n = min(chunk, left.count - position)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(n)),
                  let channels = buffer.floatChannelData else { throw SeparationError.runtime("out of memory") }
            buffer.frameLength = AVAudioFrameCount(n)
            left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress! + position, count: n) }
            right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress! + position, count: n) }
            try file.write(from: buffer)
            position += n
        }
    }
}
