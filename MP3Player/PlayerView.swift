import SwiftUI

struct PlayerView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var themes: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = false
    @State private var scrubbing = false
    @State private var scrubValue: TimeInterval = 0
    @State private var heartPop = false
    @State private var showShuffleMenu = false
    @State private var showRepeatMenu = false

    private var shownTime: TimeInterval { scrubbing ? scrubValue : player.currentTime }

    var body: some View {
        VStack(spacing: 22) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            // Cover art or lyrics
            ZStack {
                if showLyrics, let lyrics = player.lyrics {
                    LyricsView(lyrics: lyrics)
                        .transition(.opacity)
                } else {
                    Group {
                        if player.settings.vinyl {
                            VinylView(image: player.artwork, playing: player.isPlaying)
                        } else if let video = player.animatedCover {
                            AnimatedCover(url: video, playing: player.isPlaying, cornerRadius: 24)
                        } else {
                            ArtworkView(image: player.artwork, cornerRadius: 24)
                        }
                    }
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
                        .background(alignment: player.settings.vinyl ? .top : .topTrailing) {
                            // Clawd peeks over the cover
                            if themes.theme == .clawd {
                                ClawdFigure(playing: player.isPlaying)
                                    .frame(width: 90, height: 70)
                                    // only his upper half, so his legs don't show through a see-through cover
                                    .padding(.top, 12)
                                    .frame(height: 52, alignment: .top)
                                    .clipped()
                                    .padding(.trailing, player.settings.vinyl ? 0 : 34)
                                    .offset(y: -52)
                                    .allowsHitTesting(false)
                            }
                        }
                        .scaleEffect(player.isPlaying ? 1 : 0.9)
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: player.isPlaying)
                        .overlay {
                            // big heart that pops when you double-tap
                            Image(systemName: isFavourite ? "heart.fill" : "heart.slash.fill")
                                .font(.system(size: 90))
                                .foregroundStyle(isFavourite ? Color.red : Color.white)
                                .shadow(color: .black.opacity(0.4), radius: 10)
                                .scaleEffect(heartPop ? 1 : 0.3)
                                .opacity(heartPop ? 1 : 0)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2, perform: toggleFavourite)
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity)

            // Title
            VStack(alignment: .leading, spacing: 4) {
                Text(player.title)
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                Text(player.artist ?? player.currentPlaylist?.name ?? " ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Progress
            VStack(spacing: 6) {
                Slider(
                    value: Binding(get: { shownTime }, set: { scrubValue = $0 }),
                    in: 0...max(player.duration, 1),
                    onEditingChanged: { editing in
                        if editing { scrubValue = player.currentTime } else { player.seek(to: scrubValue) }
                        scrubbing = editing
                    }
                )
                HStack {
                    // real time: a slowed song takes longer to play
                    Text(format(shownTime / player.playbackRate))
                    Spacer()
                    Text("-" + format((player.duration - shownTime) / player.playbackRate))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            // Main controls
            HStack {
                Button { showShuffleMenu = true } label: {
                    Image(systemName: "shuffle")
                        .font(.title3)
                        .foregroundStyle(player.shuffle ? Color.primary : Color.secondary.opacity(0.6))
                        .overlay(alignment: .topTrailing) {
                            if player.shuffle && player.settings.smartShuffle {
                                Image(systemName: "sparkle")
                                    .font(.system(size: 9, weight: .bold))
                                    .offset(x: 7, y: -6)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .popover(isPresented: $showShuffleMenu, arrowEdge: .bottom) {
                    ModeMenu(title: "Shuffle", options: [
                        .init(id: "off", icon: "arrow.right", title: "Off", detail: "Play in order"),
                        .init(id: "shuffle", icon: "shuffle", title: "Shuffle", detail: "Completely random"),
                        .init(id: "smart", icon: "sparkles", title: "Smart shuffle", detail: "More of what you love, less of what you skip")
                    ], selected: shuffleSelection) { choice in
                        player.shuffle = choice != "off"
                        if choice != "off" { player.settings.smartShuffle = choice == "smart" }
                        showShuffleMenu = false
                    }
                }
                Spacer()
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 30))
                }
                Spacer()
                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(themes.theme == .clawd ? Color.clawdInk : Color.primary)
                        .frame(width: 78, height: 78)
                        .themedSurface(cornerRadius: 39, accent: true)
                }
                Spacer()
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 30))
                }
                Spacer()
                Button { showRepeatMenu = true } label: {
                    Image(systemName: player.repeatMode.icon)
                        .font(.title3)
                        .foregroundStyle(player.repeatMode == .off ? Color.secondary.opacity(0.6) : Color.primary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .popover(isPresented: $showRepeatMenu, arrowEdge: .bottom) {
                    ModeMenu(title: "Repeat", options: [
                        .init(id: RepeatMode.off.rawValue, icon: "arrow.right", title: "Off", detail: "Stop at the end of the playlist"),
                        .init(id: RepeatMode.all.rawValue, icon: "repeat", title: "Repeat all", detail: "Start the playlist again"),
                        .init(id: RepeatMode.one.rawValue, icon: "repeat.1", title: "Repeat one", detail: "Play this song on loop")
                    ], selected: player.repeatMode.rawValue) { choice in
                        player.repeatMode = RepeatMode(rawValue: choice) ?? .all
                        showRepeatMenu = false
                    }
                }
            }

            // Secondary controls
            HStack {
                Button { player.stop() } label: {
                    Image(systemName: "stop.fill")
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .themedSurface(cornerRadius: 24)
                }
                Spacer()
                Button(action: toggleFavourite) {
                    Image(systemName: isFavourite ? "heart.fill" : "heart")
                        .font(.title3)
                        .foregroundStyle(isFavourite ? Color.red : Color.primary)
                        .frame(width: 48, height: 48)
                        .themedSurface(cornerRadius: 24)
                        .scaleEffect(heartPop ? 1.15 : 1)
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { showLyrics.toggle() }
                } label: {
                    Image(systemName: "quote.bubble")
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .themedSurface(cornerRadius: 24)
                        .opacity(player.lyrics == nil ? 0.35 : 1)
                        .overlay {
                            if showLyrics {
                                Circle().stroke(Color.primary.opacity(0.6), lineWidth: 1.5)
                            }
                        }
                }
                .disabled(player.lyrics == nil)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 26)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .background(ThemeBackground(artwork: player.artwork))
        .presentationDragIndicator(.visible)
        .onChange(of: player.lyrics == nil) { _, noLyrics in
            if noLyrics { showLyrics = false }
        }
        .onChange(of: player.current) { _, track in
            if track == nil { dismiss() }
        }
    }

    private var shuffleSelection: String {
        guard player.shuffle else { return "off" }
        return player.settings.smartShuffle ? "smart" : "shuffle"
    }

    private var isFavourite: Bool {
        guard let current = player.current else { return false }
        return player.isFavourite(current)
    }

    private func toggleFavourite() {
        guard let current = player.current else { return }
        player.toggleFavourite(current)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { heartPop = true }
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            withAnimation(.easeOut(duration: 0.3)) { heartPop = false }
        }
    }

    private func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct LyricsView: View {
    @EnvironmentObject private var player: Player
    let lyrics: Lyrics

    var body: some View {
        switch lyrics {
        case .plain(let text):
            ScrollView(showsIndicators: false) {
                Text(text)
                    .font(.title3.weight(.semibold))
                    .lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
            }
        case .synced(let lines):
            let active = lines.lastIndex { $0.time <= player.currentTime + 0.15 }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(lines) { line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(line.id == active ? Color.primary : Color.secondary.opacity(0.45))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                                .onTapGesture { player.seek(to: line.time) }
                        }
                    }
                    .padding(.vertical, 140)
                }
                .onAppear {
                    if let active { proxy.scrollTo(active, anchor: .center) }
                }
                .onChange(of: active) { _, newValue in
                    if let newValue {
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(newValue, anchor: .center) }
                    }
                }
            }
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0),
                                       .init(color: .black, location: 0.15),
                                       .init(color: .black, location: 0.85),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            )
        }
    }
}


/// Small pop-up for choosing shuffle / repeat, so you always see what's on.
private struct ModeMenu: View {
    struct Option: Identifiable {
        let id: String
        let icon: String
        let title: String
        let detail: String
    }

    let title: String
    let options: [Option]
    let selected: String
    let onSelect: (String) -> Void
    @State private var appeared = false
    @EnvironmentObject private var themes: ThemeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 4)
            ForEach(options) { option in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { onSelect(option.id) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: option.icon)
                            .font(.body.weight(.semibold))
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.title).font(.subheadline.weight(.semibold))
                            Text(option.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        if option.id == selected {
                            Image(systemName: "checkmark")
                                .font(.footnote.weight(.bold))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background {
                        if option.id == selected {
                            GlassShape(cornerRadius: 14, tint: themes.glassTint, strong: true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 280)
        .background { GlassShape(cornerRadius: 24, tint: themes.glassTint, strong: false) }
        .padding(6)
        .scaleEffect(appeared ? 1 : 0.85)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { appeared = true }
        }
        .presentationCompactAdaptation(.popover)
        .presentationBackground(.clear)
    }
}

/// Real Liquid Glass on iOS 26 (frosted glass on older iOS), always, whatever the theme.
private struct GlassShape: View {
    let cornerRadius: CGFloat
    let tint: Color?
    let strong: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            shape.fill(Color.white.opacity(0.001))
                .glassEffect(glass, in: shape)
        } else {
            fallback(shape)
        }
        #else
        fallback(shape)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint.opacity(strong ? 0.55 : 0.3)) }
        else if strong { g = g.tint(Color.white.opacity(0.18)) }
        return g.interactive()
    }
    #endif

    private func fallback(_ shape: RoundedRectangle) -> some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill((tint ?? .white).opacity(strong ? 0.25 : 0.08)))
            .overlay(shape.stroke(Color.white.opacity(0.2), lineWidth: 0.5))
    }
}


/// Vinyl mode: the cover becomes the label of a record that spins at 33⅓ rpm while playing.
struct VinylView: View {
    let image: UIImage?
    let playing: Bool
    @State private var spunBefore: Double = 0
    @State private var spinStart: Date?

    private let degreesPerSecond = 200.0   // 33⅓ rpm

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !playing)) { timeline in
            let angle = spunBefore + (spinStart.map { timeline.date.timeIntervalSince($0) * degreesPerSecond } ?? 0)
            record
                .rotationEffect(.degrees(angle))
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { if playing { spinStart = Date() } }
        .onChange(of: playing) { _, isPlaying in
            if isPlaying {
                spinStart = Date()
            } else if let start = spinStart {
                spunBefore += Date().timeIntervalSince(start) * degreesPerSecond
                spinStart = nil
            }
        }
    }

    private var record: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                // Disc
                Circle().fill(Color(white: 0.06))
                // Grooves
                ForEach(0..<22, id: \.self) { i in
                    Circle()
                        .stroke(Color.white.opacity(i % 3 == 0 ? 0.07 : 0.035), lineWidth: 0.8)
                        .padding(size * (0.04 + Double(i) * 0.0135))
                }
                // Light reflection
                Circle()
                    .fill(AngularGradient(colors: [.clear, .white.opacity(0.10), .clear, .clear, .white.opacity(0.07), .clear],
                                          center: .center))
                // Label = cover
                ArtworkView(image: image, cornerRadius: size)
                    .frame(width: size * 0.42, height: size * 0.42)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 2))
                // Spindle hole
                Circle().fill(Color(white: 0.85)).frame(width: size * 0.03, height: size * 0.03)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
