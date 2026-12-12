import SwiftUI

struct PlayerView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var themes: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = false
    @State private var scrubbing = false
    @State private var scrubValue: TimeInterval = 0
    @State private var heartPop = false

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
                    ArtworkView(image: player.artwork, cornerRadius: 24)
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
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
                Button { player.shuffle.toggle() } label: {
                    Image(systemName: "shuffle")
                        .font(.title3)
                        .foregroundStyle(player.shuffle ? Color.primary : Color.secondary.opacity(0.6))
                }
                Spacer()
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 30))
                }
                Spacer()
                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 34))
                        .frame(width: 78, height: 78)
                        .themedSurface(cornerRadius: 39)
                }
                Spacer()
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 30))
                }
                Spacer()
                Button { player.repeatMode = player.repeatMode.next } label: {
                    Image(systemName: player.repeatMode.icon)
                        .font(.title3)
                        .foregroundStyle(player.repeatMode == .off ? Color.secondary.opacity(0.6) : Color.primary)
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
        .background(ThemeBackground(artwork: player.artwork))
        .presentationDragIndicator(.visible)
        .onChange(of: player.lyrics == nil) { _, noLyrics in
            if noLyrics { showLyrics = false }
        }
        .onChange(of: player.current) { _, track in
            if track == nil { dismiss() }
        }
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
