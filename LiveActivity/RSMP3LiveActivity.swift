import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents

@main
struct RSMP3Widgets: WidgetBundle {
    var body: some Widget {
        NowPlayingLiveActivity()
    }
}

struct NowPlayingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in
            // Lock screen, notification banner and StandBy
            LockScreenView(state: context.state, playlist: context.attributes.playlist)
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let accent = Color(hexString: state.accent) ?? .white
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Cover(data: state.artwork, size: 58, radius: 14)
                        .shadow(color: accent.opacity(0.6), radius: 10)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("rsmp3.")
                        .font(.system(size: 13, weight: .light, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.trailing, 6)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.system(size: 16, weight: .bold))
                            .lineLimit(1)
                        Text(state.subtitle)
                            .font(.system(size: 13, weight: .regular, design: .serif))
                            .italic()
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        ProgressRow(state: state, accent: accent)
                        Controls(isPlaying: state.isPlaying, size: 22)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Cover(data: state.artwork, size: 24, radius: 6)
            } compactTrailing: {
                Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
            } minimal: {
                Cover(data: state.artwork, size: 22, radius: 11)
            }
            .keylineTint(accent)
        }
    }
}

// MARK: - Lock screen / StandBy

private struct LockScreenView: View {
    let state: NowPlayingAttributes.ContentState
    let playlist: String

    var body: some View {
        let accent = Color(hexString: state.accent) ?? .white
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Cover(data: state.artwork, size: 64, radius: 14)
                    .shadow(color: accent.opacity(0.5), radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title)
                        .font(.system(size: 17, weight: .bold))
                        .lineLimit(1)
                    Text(state.subtitle)
                        .font(.system(size: 14, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack {
                    Text("rsmp3.")
                        .font(.system(size: 12, weight: .light, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                }
            }
            ProgressRow(state: state, accent: accent)
            Controls(isPlaying: state.isPlaying, size: 24)
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

// MARK: - Pieces

private struct Cover: View {
    let data: Data?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.12)
                    Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct ProgressRow: View {
    let state: NowPlayingAttributes.ContentState
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            if state.isPlaying {
                Text(timerInterval: state.start...state.end, countsDown: false)
                    .monospacedDigit()
                    .frame(width: 44, alignment: .leading)
                ProgressView(timerInterval: state.start...state.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(accent)
                Text(timerInterval: state.start...state.end, countsDown: true)
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            } else {
                Text(format(state.elapsed)).monospacedDigit().frame(width: 44, alignment: .leading)
                ProgressView(value: min(state.elapsed, state.duration), total: max(state.duration, 1))
                    .tint(accent)
                Text(format(max(0, state.duration - state.elapsed))).monospacedDigit().frame(width: 44, alignment: .trailing)
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.7))
    }

    private func format(_ t: Double) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct Controls: View {
    let isPlaying: Bool
    let size: CGFloat

    var body: some View {
        HStack {
            Spacer()
            Button(intent: PreviousTrackIntent()) {
                Image(systemName: "backward.fill").font(.system(size: size * 0.85))
            }
            Spacer()
            Button(intent: TogglePlaybackIntent()) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: size * 1.25))
            }
            Spacer()
            Button(intent: NextTrackIntent()) {
                Image(systemName: "forward.fill").font(.system(size: size * 0.85))
            }
            Spacer()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}

private extension Color {
    init?(hexString: String?) {
        guard let hex = hexString, hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
