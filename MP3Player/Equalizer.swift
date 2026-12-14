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
    /// Playlist name → preset name. Those playlists use their own EQ.
    @Published private(set) var playlistPresets: [String: String] {
        didSet { defaults.set(playlistPresets, forKey: "eq.playlists"); apply() }
    }
    /// The playlist that's playing right now
    @Published private(set) var activePlaylist: String?

    private let node: AVAudioUnitEQ
    private let defaults = UserDefaults.standard

    init(node: AVAudioUnitEQ) {
        self.node = node
        enabled = defaults.object(forKey: "eq.enabled") as? Bool ?? true
        let stored = (defaults.array(forKey: "eq.gains") as? [NSNumber])?.map { $0.floatValue }
        gains = (stored?.count == 10 ? stored : nil) ?? Self.presets[0].gains
        presetName = defaults.string(forKey: "eq.preset") ?? "Flat"
        playlistPresets = defaults.dictionary(forKey: "eq.playlists") as? [String: String] ?? [:]

        for (i, band) in node.bands.enumerated() {
            band.frequency = Self.frequencies[i]
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.bandwidth = 1.0
            band.bypass = false
        }
        apply()
    }

    var summary: String {
        guard enabled else { return "Off" }
        return playlistOverride?.name ?? presetName
    }

    /// Preset forced by the playing playlist, if any.
    var playlistOverride: EQPreset? {
        guard let playlist = activePlaylist, let name = playlistPresets[playlist] else { return nil }
        return Self.presets.first { $0.name == name }
    }

    func setActivePlaylist(_ name: String?) {
        guard name != activePlaylist else { return }
        activePlaylist = name
        apply()
    }

    func setPreset(_ presetName: String?, forPlaylist playlist: String) {
        var map = playlistPresets
        map[playlist] = presetName
        playlistPresets = map
    }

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
        let active = playlistOverride?.gains ?? gains
        for (i, band) in node.bands.enumerated() {
            band.gain = enabled ? active[i] : 0
            band.bypass = !enabled
        }
        // Headroom so boosts don't clip
        let peak = enabled ? max(active.max() ?? 0, 0) : 0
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
    @EnvironmentObject private var player: Player

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Toggle("Equalizer", isOn: $eq.enabled)
                    .font(.body.weight(.semibold))
                    .padding(16)
                    .themedSurface(cornerRadius: 20)

                // EQ per playlist: own screen so every playlist can be reached
                NavigationLink {
                    PlaylistEQView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.stack")
                            .frame(width: 24)
                        Text("Per playlist").font(.body.weight(.semibold))
                        Spacer()
                        Text(eq.playlistPresets.isEmpty ? "Off" : "\(eq.playlistPresets.count) set")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .themedSurface(cornerRadius: 20)
                .opacity(eq.enabled ? 1 : 0.4)
                .disabled(!eq.enabled)

                if let override = eq.playlistOverride, let playlist = eq.activePlaylist, eq.enabled {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.stack")
                        Text("Now using **\(override.name)** for \(playlist). The sliders below are your default EQ.")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .themedSurface(cornerRadius: 16)
                }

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

/// Every playlist with its own EQ preset. A plain List, so it always scrolls,
/// no matter how many playlists there are.
struct PlaylistEQView: View {
    @EnvironmentObject private var eq: EqualizerStore
    @EnvironmentObject private var player: Player

    var body: some View {
        List {
            Section {
                ForEach(player.playlists) { playlist in
                    HStack(spacing: 12) {
                        ArtworkView(image: playlist.cover, cornerRadius: 8)
                            .frame(width: 42, height: 42)
                        Text(playlist.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Menu {
                            Button("Default") { eq.setPreset(nil, forPlaylist: playlist.name) }
                            ForEach(EqualizerStore.presets) { preset in
                                Button(preset.name) { eq.setPreset(preset.name, forPlaylist: playlist.name) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(eq.playlistPresets[playlist.name] ?? "Default")
                                Image(systemName: "chevron.up.chevron.down").font(.caption2)
                            }
                            .font(.subheadline)
                            .foregroundStyle(eq.playlistPresets[playlist.name] == nil ? Color.secondary : Color.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
            } footer: {
                Text("Pick a preset for a playlist and it switches on by itself whenever that playlist plays.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ThemeBackground())
        .navigationTitle("Per playlist")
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
