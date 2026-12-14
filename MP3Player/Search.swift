import SwiftUI
import AVFoundation

/// Title + artist from each song's tags, read once in the background so search
/// also finds songs whose tags differ from the file name.
@MainActor
final class SearchIndex: ObservableObject {
    static let shared = SearchIndex()

    struct SongInfo { var title: String?; var artist: String? }

    @Published private(set) var info: [URL: SongInfo] = [:]
    private var task: Task<Void, Never>?

    func load(_ tracks: [Track]) {
        let missing = tracks.map(\.url).filter { info[$0] == nil }
        guard !missing.isEmpty, task == nil else { return }
        task = Task {
            var batch: [URL: SongInfo] = [:]
            for url in missing {
                if Task.isCancelled { break }
                batch[url] = await Self.read(url)
                if batch.count >= 25 { info.merge(batch) { $1 }; batch = [:] }
            }
            info.merge(batch) { $1 }
            task = nil
        }
    }

    private static func read(_ url: URL) async -> SongInfo {
        let items = (try? await AVURLAsset(url: url).load(.commonMetadata)) ?? []
        var song = SongInfo()
        for item in items {
            switch item.commonKey {
            case .commonKeyTitle?: song.title = try? await item.load(.stringValue)
            case .commonKeyArtist?: song.artist = try? await item.load(.stringValue)
            default: break
            }
        }
        return song
    }
}

/// Pull the home screen down to search all songs, artists and playlists.
struct HomeSearch: View {
    @EnvironmentObject private var player: Player
    @ObservedObject private var index = SearchIndex.shared
    let onClose: () -> Void
    let onOpenPlaylist: (Playlist) -> Void

    @State private var query = ""
    @FocusState private var focused: Bool

    private struct Hit: Identifiable {
        let track: Track
        let playlist: Playlist
        let title: String
        let subtitle: String
        var id: String { playlist.folder.path + "|" + track.url.path }
    }

    private var words: [String] {
        Self.fold(query).split(separator: " ").map(String.init)
    }

    private var playlistHits: [Playlist] {
        let w = words
        guard !w.isEmpty else { return [] }
        return player.playlists.filter { pl in
            let hay = Self.fold(pl.name)
            return w.allSatisfy { hay.contains($0) }
        }
    }

    private var songHits: [Hit] {
        let w = words
        guard !w.isEmpty else { return [] }
        var hits: [Hit] = []
        for pl in player.playlists {
            for track in pl.tracks {
                let tags = index.info[track.url]
                let title = (tags?.title?.isEmpty == false ? tags?.title : nil) ?? track.title
                let artist = tags?.artist ?? ""
                let hay = Self.fold([title, artist, track.title, pl.name].joined(separator: " "))
                guard w.allSatisfy({ hay.contains($0) }) else { continue }
                hits.append(Hit(track: track, playlist: pl, title: title,
                                subtitle: artist.isEmpty ? pl.name : "\(artist) · \(pl.name)"))
                if hits.count >= 200 { return hits }
            }
        }
        return hits
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Songs, artists, playlists", text: $query)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .themedSurface(cornerRadius: 23)

                Button("Cancel", action: close)
                    .font(.body.weight(.medium))
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        hint("Search songs, artists and playlists")
                    } else {
                        let lists = playlistHits
                        let songs = songHits
                        if lists.isEmpty && songs.isEmpty {
                            hint("Nothing found")
                        }
                        ForEach(lists) { pl in
                            row(image: pl.cover, title: pl.name, subtitle: "Playlist · \(pl.tracks.count) songs",
                                playing: false) {
                                focused = false
                                onOpenPlaylist(pl)
                            }
                        }
                        ForEach(songs) { hit in
                            row(image: hit.playlist.cover, title: hit.title, subtitle: hit.subtitle,
                                playing: player.current == hit.track) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                player.play(hit.track, in: hit.playlist)
                                close()
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            ThemeBackground()
                .overlay(Color.black.opacity(0.35))
                .ignoresSafeArea()
        }
        .onAppear {
            index.load(player.playlists.flatMap(\.tracks))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focused = true }
        }
    }

    private func close() {
        focused = false
        onClose()
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
    }

    private func row(image: UIImage?, title: String, subtitle: String, playing: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ArtworkView(image: image, cornerRadius: 8)
                    .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).lineLimit(1)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if playing {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

/// How far the home screen is pulled down past the top.
struct PullOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
