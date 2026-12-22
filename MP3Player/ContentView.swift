import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var updater: Updater
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPlayer = false
    @State private var showSettings = false
    @State private var showWelcome = true
    @State private var showStats = false
    @State private var showWrapped = false
    @State private var path: [Playlist] = []
    @State private var lastHold = Date.distantPast
    @State private var showFun = false
    @State private var funIntro = false
    @State private var knockoutBlur: CGFloat = 0
    @State private var showSearch = false
    @AppStorage("ghostMode") private var ghost = false
    @AppStorage("gravityMode") private var gravity = false
    @State private var flashEmoji: String?

    var body: some View {
        ZStack {
            NavigationStack(path: $path) {
                HomeView(onHold: openStats, onTripleTap: startFun, onWrapped: { showWrapped = true },
                         onSearch: openSearch, ghost: ghost, gravity: gravity, onFiveTaps: toggleGravity) { playlist in
                    // a 3-second hold that started on a cover shouldn't also open it
                    guard Date().timeIntervalSince(lastHold) > 1 else { return }
                    path.append(playlist)
                }
                    .navigationDestination(for: Playlist.self) { playlist in
                        PlaylistView(playlist: playlist) { showPlayer = true }
                    }
            }
            .safeAreaInset(edge: .bottom) {
                if player.current != nil {
                    MiniPlayer { showPlayer = true }
                }
            }
            // Swipe right on the home screen opens Settings (shaking still works too)
            .simultaneousGesture(
                DragGesture(minimumDistance: 25)
                    .onEnded { g in
                        guard path.isEmpty, !showSearch,
                              g.translation.width > 90,
                              abs(g.translation.height) < g.translation.width * 0.6 else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openSettings()
                    }
            )
            .blur(radius: showWelcome ? 24 : knockoutBlur)
            .opacity(showFun ? 0 : 1)
            .allowsHitTesting(!showWelcome && !showFun && !funIntro)

            if let flashEmoji {
                Text(flashEmoji)
                    .font(.system(size: 90))
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            if showSearch {
                HomeSearch(onClose: closeSearch) { playlist in
                    closeSearch()
                    path.append(playlist)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(1)
            }

            if showFun {
                FunView {
                    withAnimation(.easeInOut(duration: 0.5)) { showFun = false }
                }
                .transition(.opacity)
            }

            if funIntro {
                KnockoutIntro(backgroundBlur: $knockoutBlur) {
                    showFun = true
                } onFinish: {
                    funIntro = false
                }
            }

            if showWelcome {
                WelcomeOverlay(isShowing: $showWelcome)
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $showPlayer) { PlayerView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(isPresented: $showStats) { StatsView() }
        .fullScreenCover(isPresented: $showWrapped) { WrappedView { showWrapped = false } }
        .onShake { openSettings() }
        .onReceive(NotificationCenter.default.publisher(for: .ghostToggle)) { _ in toggleGhost() }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { GhostGesture.shared.install() }
        }
        .task { await updater.check() }
        .task { CloudSync.shared.wake() }
        .onChange(of: scenePhase) { _, phase in
            player.stats.setForeground(phase == .active)
            if phase != .active { player.saveResume() }
            if phase == .background { CloudSync.shared.goingToBackground() }
            if phase == .active {
                CloudSync.shared.wake()
                player.reload()
                player.refreshLiveActivity()
                EmpireStore.shared.payHourlyRent()
                Task { await updater.check() }
            }
        }
    }

    /// Ghost mode: three-finger double-tap on the home screen hides every playlist.
    private func toggleGhost() {
        guard path.isEmpty, !showSearch, !showWelcome, !showSettings, !showPlayer, !showStats,
              !showFun, !funIntro, !showWrapped else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeInOut(duration: 0.45)) {
            ghost.toggle()
            flashEmoji = "👻"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeOut(duration: 0.4)) { flashEmoji = nil }
        }
    }

    /// Gravity mode: tap the home screen 5 times quickly.
    private func toggleGravity() {
        guard path.isEmpty, !showSearch, !showWelcome, !showSettings, !showPlayer, !showStats,
              !showFun, !funIntro, !showWrapped, !ghost else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        withAnimation(.easeInOut(duration: 0.45)) {
            gravity.toggle()
            flashEmoji = gravity ? "🌍" : "📐"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeOut(duration: 0.4)) { flashEmoji = nil }
        }
    }

    /// Pull the home screen down to search.
    private func openSearch() {
        guard path.isEmpty, !showSearch, !ghost, !gravity, !showWelcome, !showFun, !funIntro else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { showSearch = true }
    }

    private func closeSearch() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.9)) { showSearch = false }
    }

    /// Hidden fun screen: triple-tap the home screen.
    private func startFun() {
        guard !showWelcome, !funIntro, !showFun, !showSettings, !showPlayer, !showStats else { return }
        funIntro = true
    }

    /// Hidden stats screen: hold anywhere on the home screen for 3 seconds.
    private func openStats() {
        guard !showWelcome, !showSettings, !showPlayer else { return }
        lastHold = Date()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showStats = true
    }

    /// Settings open by shaking the iPhone or swiping right on the home screen.
    private func openSettings() {
        // Settings are switched off inside the games screen (the 8-ball uses the shake)
        guard !showWelcome, !showSettings, !showStats, !showFun, !funIntro, !showWrapped else { return }
        if showPlayer {
            showPlayer = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showSettings = true }
        } else {
            showSettings = true
        }
    }
}

// MARK: - Home: just the playlist covers

struct HomeView: View {
    @EnvironmentObject private var player: Player
    let onHold: () -> Void
    let onTripleTap: () -> Void
    let onWrapped: () -> Void
    let onSearch: () -> Void
    var ghost = false
    var gravity = false
    var onFiveTaps: () -> Void = {}
    let onOpen: (Playlist) -> Void
    @State private var pullArmed = true
    @State private var taps = 0
    @State private var tapTask: Task<Void, Never>?

    // 2 columns on iPhone, more on the wider iPad screen
    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 280), spacing: 16)]

    var body: some View {
        GeometryReader { geo in
            if gravity && !ghost {
                GravityHome(onOpen: onOpen)
                    .transition(.opacity)
            } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(ghost ? [] : player.playlists) { playlist in
                        Button { onOpen(playlist) } label: {
                            CoverTile(playlist: playlist)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                .background(alignment: .top) {
                    GeometryReader { g in
                        Color.clear.preference(key: PullOffsetKey.self,
                                               value: g.frame(in: .named("homeScroll")).minY)
                    }
                }
            }
            .coordinateSpace(name: "homeScroll")
            .scrollBounceBehavior(.always)
            .modifier(PullDownDetector(onPull: handlePull))
            .onPreferenceChange(PullOffsetKey.self) { y in
                // iOS 17 only; iOS 18+ uses the scroll view's own offset above
                if #unavailable(iOS 18.0) { handlePull(y) }
            }
            }
        }
        // Backup: a clear downward swipe anywhere on the home screen
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { g in
                    guard g.translation.height > 110,
                          abs(g.translation.width) < g.translation.height * 0.6 else { return }
                    onSearch()
                }
        )
        .contentShape(Rectangle())
        .overlay(alignment: .topTrailing) {
            // RSMP3 Wrapped
            WrappedHeart(action: onWrapped)
                .padding(.trailing, 10)
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 3).onEnded { _ in onHold() })
        // 3 quick taps → games, 5 quick taps → gravity mode
        .simultaneousGesture(TapGesture().onEnded { registerTap() })
        .background(ThemeBackground())
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension HomeView {
    func registerTap() {
        taps += 1
        tapTask?.cancel()
        if taps >= 5 {
            taps = 0
            onFiveTaps()
            return
        }
        tapTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            if taps == 3 { onTripleTap() }
            taps = 0
        }
    }

    /// Pull down past ~70 pt → search; re-arm once it springs back.
    func handlePull(_ y: CGFloat) {
        if y > 70, pullArmed {
            pullArmed = false
            onSearch()
        } else if y < 8 {
            pullArmed = true
        }
    }
}

/// iOS 18+: read the overscroll straight from the scroll view (the most reliable way).
private struct PullDownDetector: ViewModifier {
    let onPull: (CGFloat) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geo in
                -(geo.contentOffset.y + geo.contentInsets.top)
            } action: { _, pulled in
                onPull(pulled)
            }
        } else {
            content
        }
    }
}

struct CoverTile: View {
    @EnvironmentObject private var themes: ThemeStore
    let playlist: Playlist

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let cover = playlist.cover {
                    Image(uiImage: cover).resizable().scaledToFill().allowsHitTesting(false)
                } else {
                    // No cover image in the folder: show the folder name so it's still recognisable
                    VStack(spacing: 8) {
                        Image(systemName: "music.note").font(.system(size: 30, weight: .light))
                        Text(playlist.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .themedSurface(cornerRadius: 22)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Playlist

struct PlaylistView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var themes: ThemeStore
    let playlist: Playlist
    let onPlay: () -> Void
    @State private var diaryDraft: DiaryEntry?

    private var live: Playlist { player.playlists.first { $0 == playlist } ?? playlist }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                CoverTile(playlist: live)
                    .frame(width: 240)
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
                    .padding(.top, 8)

                Text(live.name)
                    .font(.title3.weight(.semibold))

                HStack(spacing: 12) {
                    Button {
                        player.playPlaylist(live)
                        onPlay()
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .themedSurface(cornerRadius: 14)

                    Button {
                        player.playPlaylist(live, shuffled: true)
                        onPlay()
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .themedSurface(cornerRadius: 14)

                    // Favourites of this playlist only
                    Button {
                        player.playFavourites(live)
                        onPlay()
                    } label: {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.red)
                            .frame(width: 50)
                            .padding(.vertical, 12)
                    }
                    .themedSurface(cornerRadius: 14)
                    .disabled(player.favouriteTracks(in: live).isEmpty)
                    .opacity(player.favouriteTracks(in: live).isEmpty ? 0.4 : 1)
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.plain)
                .disabled(live.tracks.isEmpty)

                LazyVStack(spacing: 0) {
                    if live.tracks.isEmpty {
                        Text("No songs in this folder yet.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 20)
                    }
                    ForEach(Array(live.tracks.enumerated()), id: \.element) { index, track in
                        TrackRow(number: index + 1,
                                 track: track,
                                 isFavourite: player.isFavourite(track),
                                 isCurrent: track == player.current,
                                 isPlaying: track == player.current && player.isPlaying,
                                 onPlay: {
                                     player.play(track, in: live)
                                     onPlay()
                                 },
                                 onFavourite: { player.setFavourite(track, $0) },
                                 onDiary: { writeAbout(track) })
                            .equatable()
                        Divider().opacity(0.4)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .refreshable { player.reload() }
        .onAppear { player.prescan(live) }
        .sheet(item: $diaryDraft) { entry in
            DiaryEditor(entry: entry, isNew: true)
        }
        .background(ThemeBackground())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func writeAbout(_ track: Track) {
        let info = SearchIndex.shared.info[track.url]
        let title = (info?.title?.isEmpty == false ? info?.title : nil) ?? track.title
        var entry = DiaryEntry()
        entry.title = "About " + title
        entry.songs = [PinnedSong(id: player.statsKey(track), title: title,
                                  artist: info?.artist, playlist: live.name)]
        diaryDraft = entry
    }
}

/// One song in a playlist. It must not observe the player: the player publishes the playback time
/// 4 times a second, and redrawing the row rebuilds its open hold menu, which flickers and loses taps.
/// `.equatable()` keeps the row (and its menu) untouched until something it shows really changes.
private struct TrackRow: View, Equatable {
    let number: Int
    let track: Track
    let isFavourite: Bool
    let isCurrent: Bool
    let isPlaying: Bool
    let onPlay: () -> Void
    let onFavourite: (Bool) -> Void
    let onDiary: () -> Void

    nonisolated static func == (a: TrackRow, b: TrackRow) -> Bool {
        a.number == b.number && a.track == b.track && a.isFavourite == b.isFavourite
            && a.isCurrent == b.isCurrent && a.isPlaying == b.isPlaying
    }

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 14) {
                Text("\(number)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 26, alignment: .trailing)
                Text(track.title)
                    .lineLimit(1)
                    .fontWeight(isCurrent ? .semibold : .regular)
                Spacer()
                if isFavourite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if isCurrent {
                    Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                        .font(.footnote)
                }
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { onFavourite(!isFavourite) } label: {
                Label(isFavourite ? "Remove from favourites" : "Add to favourites",
                      systemImage: isFavourite ? "heart.slash" : "heart")
            }
            Button(action: onDiary) {
                Label("Write about this song", systemImage: "book.closed")
            }
        }
    }
}

// MARK: - Mini player

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var themes: ThemeStore
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(image: player.artwork, cornerRadius: 8)
                .frame(width: 44, height: 44)
            Text(player.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button { player.previous() } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 18))
                    .frame(width: 38, height: 40)
            }
            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22))
                    .frame(width: 38, height: 40)
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 18))
                    .frame(width: 38, height: 40)
            }
        }
        .buttonStyle(.plain)
        .padding(8)
        .padding(.trailing, 4)
        .themedSurface(cornerRadius: 18)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

struct ArtworkView: View {
    let image: UIImage?
    var cornerRadius: CGFloat = 20

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false)
                } else {
                    ZStack {
                        Color.white.opacity(0.08)
                        Image(systemName: "music.note")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
