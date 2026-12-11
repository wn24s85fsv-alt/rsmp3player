import SwiftUI
import AVFoundation

struct EQPreset: Identifiable, Hashable {
    let name: String
    let gains: [Float]   // dB for 32, 64, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz
    var id: String { name }
}

@MainActor
final class EqualizerStore: ObservableObject {
    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let labels = ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    static let range: ClosedRange<Float> = -12...12

    static let presets: [EQPreset] = [
        EQPreset(name: "Flat",         gains: [ 0,  0,  0,  0,  0,  0,  0,  0,  0,  0]),
        EQPreset(name: "Bass Boost",   gains: [ 6,  5,  4,  2,  0,  0,  0,  0,  0,  0]),
        EQPreset(name: "Bass Reducer", gains: [-6, -5, -4, -2,  0,  0,  0,  0,  0,  0]),
        EQPreset(name: "Treble Boost", gains: [ 0,  0,  0,  0,  0,  1,  2,  4,  5,  6]),
        EQPreset(name: "Clean Voice",  gains: [-4, -3, -1,  0,  2,  3,  4,  3,  1,  0]),
        EQPreset(name: "Hip-Hop",      gains: [ 5,  4,  2,  2, -1, -1,  1,  0,  1,  2]),
        EQPreset(name: "Pop",          gains: [-1,  0,  2,  3,  3,  2,  1,  0, -1, -1]),
        EQPreset(name: "Rock",         gains: [ 4,  3,  2,  0, -1, -1,  1,  3,  4,  4]),
        EQPreset(name: "Electronic",   gains: [ 5,  4,  1,  0, -2,  1,  1,  2,  4,  5]),
        EQPreset(name: "Acoustic",     gains: [ 2,  2,  2,  1,  1,  1,  2,  3,  2,  1]),
        EQPreset(name: "Late Night",   gains: [ 3,  3,  1,  0, -1,  0,  1,  1,  2,  2]),
        // Lana Del Rey: warm, dreamy, cinematic. Gentle low end for strings and soft 808s,
        // a bit of low-mid body for her intimate vocals, a small dip at 4k to soften
        // sibilance, and extra air on top for the breathy vocals and reverb tails.
        EQPreset(name: "Lana",         gains: [ 2,  3,  3,  2,  0, -1,  1, -1,  2,  4]),
        // Juice WRLD: heavy 808s and melodic vocals over guitar loops. Big sub punch,
        // cut the 250–500 mud so the 808 doesn't swallow the vocal, lift 2–4k so his
        // melodies cut through, and a little sparkle for hi-hats.
        EQPreset(name: "Juice",        gains: [ 6,  5,  3,  0, -2, -1,  1,  3,  2,  1])
    ]

    @Published var enabled: Bool { didSet { apply(); save() } }
    @Published private(set) var gains: [Float] { didSet { apply(); save() } }
    @Published private(set) var presetName: String { didSet { save() } }

    private let node: AVAudioUnitEQ
    private let defaults = UserDefaults.standard

    init(node: AVAudioUnitEQ) {
        self.node = node
        enabled = defaults.object(forKey: "eq.enabled") as? Bool ?? true
        let stored = (defaults.array(forKey: "eq.gains") as? [NSNumber])?.map { $0.floatValue }
        gains = (stored?.count == 10 ? stored : nil) ?? Self.presets[0].gains
        presetName = defaults.string(forKey: "eq.preset") ?? "Flat"

        for (i, band) in node.bands.enumerated() {
            band.frequency = Self.frequencies[i]
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.bandwidth = 1.0
            band.bypass = false
        }
        apply()
    }

    var summary: String { enabled ? presetName : "Off" }

    func select(_ preset: EQPreset) {
        gains = preset.gains
        presetName = preset.name
    }

    func setGain(_ value: Float, at index: Int) {
        var g = gains
        g[index] = min(max(value, Self.range.lowerBound), Self.range.upperBound)
        gains = g
        presetName = Self.presets.first { $0.gains == g }?.name ?? "Custom"
    }

    private func apply() {
        for (i, band) in node.bands.enumerated() {
            band.gain = enabled ? gains[i] : 0
            band.bypass = !enabled
        }
        // Headroom so boosts don't clip
        let peak = enabled ? max(gains.max() ?? 0, 0) : 0
        node.globalGain = -peak * 0.6
    }

    private func save() {
        defaults.set(enabled, forKey: "eq.enabled")
        defaults.set(gains.map { NSNumber(value: $0) }, forKey: "eq.gains")
        defaults.set(presetName, forKey: "eq.preset")
    }
}

// MARK: - UI

struct EqualizerView: View {
    @EnvironmentObject private var eq: EqualizerStore

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Toggle("Equalizer", isOn: $eq.enabled)
                    .font(.body.weight(.semibold))
                    .padding(16)
                    .themedSurface(cornerRadius: 20)

                // Presets
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EqualizerStore.presets) { preset in
                            let selected = eq.presetName == preset.name
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { eq.select(preset) }
                            } label: {
                                Text(preset.name)
                                    .font(.subheadline.weight(selected ? .bold : .regular))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .themedSurface(cornerRadius: 18)
                                    .overlay {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .stroke(Color.primary.opacity(0.8), lineWidth: 1.5)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }

                // Bands
                VStack(spacing: 10) {
                    HStack {
                        Text(eq.presetName).font(.headline)
                        Spacer()
                        Button("Reset") {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                eq.select(EqualizerStore.presets[0])
                            }
                        }
                        .font(.subheadline)
                    }
                    HStack(spacing: 0) {
                        ForEach(0..<10, id: \.self) { i in
                            VStack(spacing: 8) {
                                Text(String(format: "%+.0f", eq.gains[i]))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                VerticalSlider(value: Binding(get: { eq.gains[i] },
                                                              set: { eq.setGain($0, at: i) }),
                                               range: EqualizerStore.range)
                                    .frame(height: 220)
                                Text(EqualizerStore.labels[i])
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    Text("Drag a band to adjust it, double-tap to reset it.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .themedSurface(cornerRadius: 20)
                .opacity(eq.enabled ? 1 : 0.4)
                .disabled(!eq.enabled)
            }
            .padding(16)
        }
        .background(ThemeBackground())
        .navigationTitle("Equalizer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct VerticalSlider: View {
    @Binding var value: Float
    let range: ClosedRange<Float>

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let span = range.upperBound - range.lowerBound
            let fraction = CGFloat((value - range.lowerBound) / span)
            let y = h * (1 - fraction)
            let mid = h / 2

            ZStack(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 4, height: h)
                Rectangle()
                    .fill(Color.white.opacity(0.3))
                    .frame(width: 12, height: 1)
                    .offset(y: mid)
                Capsule()
                    .fill(Color.white)
                    .frame(width: 4, height: abs(y - mid))
                    .offset(y: min(y, mid))
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    .offset(y: y - 9)
            }
            .frame(width: geo.size.width, height: h)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let f = 1 - min(max(g.location.y / h, 0), 1)
                        let v = range.lowerBound + Float(f) * span
                        value = (v * 2).rounded() / 2
                    }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = 0 })
        }
    }
}
