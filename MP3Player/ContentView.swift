import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var player: Player
    @Environment(\.scenePhase) private var scenePhase
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        TrackListView(title: "Alle Titel", folder: nil)
                    } label: {
                        Label("Alle Titel", systemImage: "music.note.list")
                            .badge(player.allTracks.count)
                    }
                }

                Section("Playlists") {
                    if player.playlists.isEmpty {
                        Text("Noch keine Playlists. Tippe oben auf das Ordner-Symbol oder lege in der Dateien-App unter „Auf meinem iPhone › MP3 Player“ einen Ordner an.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(player.playlists) { playlist in
                        NavigationLink {
                            TrackListView(title: playlist.name, folder: playlist.folder)
                        } label: {
                            Label(playlist.name, systemImage: "folder")
                                .badge(playlist.tracks.count)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { player.playlists[$0] }.forEach(player.deletePlaylist)
                    }
                }

                Section {
                } footer: {
                    Text(player.versionText)
                }
            }
            .navigationTitle("Musik")
            .refreshable { player.reload() }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showNewPlaylist = true } label: { Image(systemName: "folder.badge.plus") }
                    Button {
                        Importer.shared.present { urls in player.importFiles(urls) }
                    } label: { Image(systemName: "plus") }
                }
            }
            .alert("Neue Playlist", isPresented: $showNewPlaylist) {
                TextField("Name", text: $newPlaylistName)
                Button("Anlegen") {
                    player.createPlaylist(named: newPlaylistName)
                    newPlaylistName = ""
                }
                Button("Abbrechen", role: .cancel) { newPlaylistName = "" }
            }
            .safeAreaInset(edge: .bottom) {
                if player.current != nil { PlayerBar() }
            }
        }
        .overlay(alignment: .top) {
            if let status = player.status {
                Text(status)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.top, 8)
                    .padding(.horizontal)
                    .onTapGesture { player.clearStatus() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { player.reload() }
        }
        .onOpenURL { url in
            player.importFiles([url])
        }
    }
}

struct TrackListView: View {
    @EnvironmentObject private var player: Player
    let title: String
    let folder: URL?

    var body: some View {
        let tracks = player.tracks(in: folder)
        List {
            if tracks.isEmpty {
                Text("Noch keine Songs. Tippe oben auf + oder kopiere MP3s in der Dateien-App in diesen Ordner.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(tracks) { track in
                Button { player.play(track, queue: tracks) } label: {
                    HStack {
                        Text(track.title)
                            .lineLimit(1)
                            .foregroundStyle(track == player.current ? Color.accentColor : .primary)
                        Spacer()
                        if track == player.current {
                            Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            .onDelete { offsets in
                offsets.map { tracks[$0] }.forEach(player.delete)
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .refreshable { player.reload() }
        .toolbar {
            Button {
                Importer.shared.present { urls in player.importFiles(urls, into: folder) }
            } label: { Image(systemName: "plus") }
        }
    }
}

struct PlayerBar: View {
    @EnvironmentObject private var player: Player
    @State private var scrubbing = false
    @State private var scrubValue: TimeInterval = 0

    var body: some View {
        VStack(spacing: 8) {
            Text(player.current?.title ?? "")
                .font(.headline)
                .lineLimit(1)

            Slider(
                value: Binding(
                    get: { scrubbing ? scrubValue : player.currentTime },
                    set: { scrubValue = $0 }
                ),
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    if !editing { player.seek(to: scrubValue) }
                    scrubbing = editing
                }
            )

            HStack {
                Text(format(scrubbing ? scrubValue : player.currentTime))
                Spacer()
                Text("-" + format(player.duration - (scrubbing ? scrubValue : player.currentTime)))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            HStack(spacing: 36) {
                Button { player.shuffle.toggle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(player.shuffle ? Color.accentColor : .secondary)
                }
                Button { player.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2)
                }
                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 52))
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title2)
                }
                Button { player.repeatAll.toggle() } label: {
                    Image(systemName: "repeat")
                        .foregroundStyle(player.repeatAll ? Color.accentColor : .secondary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(.bar)
    }

    private func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
