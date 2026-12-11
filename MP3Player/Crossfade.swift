import SwiftUI

@MainActor
final class CrossfadeSettings: ObservableObject {
    /// 0 = off, up to 15 seconds.
    @Published var seconds: Double { didSet { UserDefaults.standard.set(seconds, forKey: "xf.seconds") } }
    /// Volume the next song starts at (0…1) before rising to full volume.
    @Published var startVolume: Double { didSet { UserDefaults.standard.set(startVolume, forKey: "xf.start") } }
    /// Smooth (equal-power) curve instead of a straight line.
    @Published var smooth: Bool { didSet { UserDefaults.standard.set(smooth, forKey: "xf.smooth") } }

    init() {
        let d = UserDefaults.standard
        seconds = d.object(forKey: "xf.seconds") as? Double ?? 0
        startVolume = d.object(forKey: "xf.start") as? Double ?? 0
        smooth = d.object(forKey: "xf.smooth") as? Bool ?? true
    }

    var summary: String { seconds < 1 ? "Off" : "\(Int(seconds)) s" }
}

/// Pop-up window for the crossfade settings.
struct CrossfadeSheet: View {
    @EnvironmentObject private var crossfade: CrossfadeSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Crossfade").font(.title3.weight(.bold))
                Spacer()
                Button("Done") { dismiss() }.font(.body.weight(.semibold))
            }

            // Duration
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Duration").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(crossfade.seconds < 1 ? "Off" : "\(Int(crossfade.seconds)) s")
                        .font(.title2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(.snappy, value: crossfade.seconds)
                }
                Slider(value: $crossfade.seconds, in: 0...15, step: 1)
                HStack {
                    Text("0 s"); Spacer(); Text("15 s")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Group {
                // Start volume
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Next song starts at").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(Int((crossfade.startVolume * 100).rounded())) %")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $crossfade.startVolume, in: 0...0.9, step: 0.05)
                    Text("Then it rises to full volume by the end of the crossfade.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle(isOn: $crossfade.smooth) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Smooth volume curve").font(.subheadline.weight(.semibold))
                        Text("Keeps the overall loudness even during the fade.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                CurvePreview(start: crossfade.startVolume, smooth: crossfade.smooth)
                    .frame(height: 90)
            }
            .disabled(crossfade.seconds < 1)
            .opacity(crossfade.seconds < 1 ? 0.35 : 1)

            Spacer(minLength: 0)
        }
        .padding(24)
        .background(ThemeBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Little graph of the outgoing (dim) and incoming (bright) volume over the crossfade.
private struct CurvePreview: View {
    let start: Double
    let smooth: Bool

    var body: some View {
        Canvas { ctx, size in
            func curve(_ value: (Double) -> Double) -> Path {
                var path = Path()
                for step in 0...60 {
                    let p = Double(step) / 60
                    let point = CGPoint(x: size.width * p, y: size.height * (1 - value(p)))
                    step == 0 ? path.move(to: point) : path.addLine(to: point)
                }
                return path
            }
            let fadeOut = curve { smooth ? cos($0 * .pi / 2) : 1 - $0 }
            let fadeIn = curve { p in start + (1 - start) * (smooth ? sin(p * .pi / 2) : p) }
            ctx.stroke(fadeOut, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            ctx.stroke(fadeIn, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .padding(12)
        .themedSurface(cornerRadius: 16)
        .animation(.easeInOut, value: start)
    }
}
