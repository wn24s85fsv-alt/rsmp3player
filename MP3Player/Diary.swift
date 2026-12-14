import SwiftUI
import LocalAuthentication

// MARK: - Data

struct PinnedSong: Codable, Identifiable, Hashable {
    var id: String            // "Playlist/Song.mp3"
    var title: String
    var artist: String?
    var playlist: String
    var feeling = ""
}

struct DiaryEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var title = ""
    var text = ""
    var mood = "🙂"
    var songs: [PinnedSong] = []
    var edited = Date()
}

@MainActor
final class DiaryStore: ObservableObject {
    static let shared = DiaryStore()
    @Published private(set) var entries: [DiaryEntry] = []
    @Published var lockEnabled: Bool {
        didSet { UserDefaults.standard.set(lockEnabled, forKey: "diary.lock") }
    }

    static let moods = ["🥰", "😄", "🙂", "😐", "😢", "😭", "😡", "😴", "🤯", "🥳", "😎", "🫠"]

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("diary.json")
    }()

    init() {
        lockEnabled = UserDefaults.standard.bool(forKey: "diary.lock")
        if let data = try? Data(contentsOf: Self.url),
           let saved = try? JSONDecoder().decode([DiaryEntry].self, from: data) {
            entries = saved.sorted { $0.date > $1.date }
        }
    }

    func save(_ entry: DiaryEntry) {
        var e = entry
        e.edited = Date()
        if let i = entries.firstIndex(where: { $0.id == e.id }) {
            let newPins = e.songs.filter { s in !entries[i].songs.contains { $0.id == s.id } }.count
            entries[i] = e
            if newPins > 0 { Economy.shared.count("pinnedSongs", by: Double(newPins)) }
        } else {
            entries.append(e)
            Economy.shared.count("diaryEntries")
            if !e.songs.isEmpty { Economy.shared.count("pinnedSongs", by: Double(e.songs.count)) }
            let wroteToday = entries.filter { Calendar.current.isDateInToday($0.edited) }.count > 1
            Economy.shared.addXP(wroteToday ? 5 : 25, "Diary")
        }
        entries.sort { $0.date > $1.date }
        persist()
    }

    func delete(_ id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: Self.url, options: [.atomic, .completeFileProtection])
        }
    }
}

// MARK: - Diary screen

struct DiaryView: View {
    let onBack: () -> Void
    @ObservedObject private var diary = DiaryStore.shared
    @State private var unlocked = false
    @State private var editing: DiaryEntry?
    @State private var isNew = false
    @State private var query = ""

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            if diary.lockEnabled && !unlocked {
                lockScreen
            } else {
                content
            }
        }
        .sheet(item: $editing) { entry in
            DiaryEditor(entry: entry, isNew: isNew)
        }
        .onAppear { if diary.lockEnabled { authenticate() } }
    }

    private var lockScreen: some View {
        VStack(spacing: 18) {
            HStack { BackArrow(action: onBack); Spacer() }
            Spacer()
            Image(systemName: "lock.fill").font(.system(size: 54))
            Text("Diary locked").font(.title2.weight(.bold))
            Button("Unlock", action: authenticate)
                .font(.headline)
                .padding(.horizontal, 30)
                .frame(height: 50)
                .themedSurface(cornerRadius: 25)
                .buttonStyle(PlopButtonStyle())
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var filtered: [DiaryEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return diary.entries }
        return diary.entries.filter { e in
            e.title.lowercased().contains(q) || e.text.lowercased().contains(q)
                || e.songs.contains { $0.title.lowercased().contains(q) || $0.feeling.lowercased().contains(q) }
        }
    }

    private var content: some View {
        VStack(spacing: 12) {
            HStack {
                BackArrow(action: onBack)
                Spacer()
                Text("Diary").font(.system(size: 22, weight: .light, design: .serif)).italic()
                Spacer()
                Menu {
                    Toggle(isOn: $diary.lockEnabled) { Label("Lock with Face ID", systemImage: "faceid") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .themedSurface(cornerRadius: 22)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search your diary", text: $query)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .themedSurface(cornerRadius: 22)

            ScrollView {
                LazyVStack(spacing: 12) {
                    if diary.entries.isEmpty {
                        VStack(spacing: 10) {
                            Text("📔").font(.system(size: 60))
                            Text("Your diary is empty.").font(.headline)
                            Text("Write about your day, or pin a song and say how it makes you feel.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 60)
                    }
                    ForEach(filtered) { entry in
                        Button {
                            isNew = false
                            editing = entry
                        } label: {
                            EntryCard(entry: entry)
                        }
                        .buttonStyle(PlopButtonStyle())
                    }
                }
                SecretKey(spot: .diary)
                    .padding(.bottom, 100)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .overlay(alignment: .bottom) {
            Button {
                isNew = true
                editing = DiaryEntry()
            } label: {
                Label("New entry", systemImage: "square.and.pencil")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 26)
                    .frame(height: 54)
                    .background { LiquidGlassBackground(cornerRadius: 27, tint: .purple, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .padding(.bottom, 24)
        }
    }

    private func authenticate() {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { unlocked = true; return }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open your diary") { ok, _ in
            DispatchQueue.main.async { if ok { withAnimation { unlocked = true } } }
        }
    }
}

private struct EntryCard: View {
    let entry: DiaryEntry
    @EnvironmentObject private var player: Player

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(entry.mood).font(.system(size: 30))
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title.isEmpty ? "Untitled" : entry.title)
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .lineLimit(1)
                    Text(entry.date.formatted(date: .complete, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if !entry.text.isEmpty {
                Text(entry.text)
                    .font(.subheadline)
                    .foregroundStyle(.primary.opacity(0.85))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            if !entry.songs.isEmpty {
                HStack(spacing: -10) {
                    ForEach(entry.songs.prefix(5)) { song in
                        ArtworkView(image: player.playlists.first { $0.name == song.playlist }?.cover, cornerRadius: 8)
                            .frame(width: 34, height: 34)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.4), lineWidth: 1))
                    }
                    Text("  \(entry.songs.count) pinned song\(entry.songs.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Editor

struct DiaryEditor: View {
    @State var entry: DiaryEntry
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Title", text: $entry.title)
                        .font(.system(size: 26, weight: .semibold, design: .serif))
                    DatePicker("", selection: $entry.date)
                        .labelsHidden()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DiaryStore.moods, id: \.self) { m in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { entry.mood = m }
                                } label: {
                                    Text(m)
                                        .font(.system(size: 28))
                                        .frame(width: 46, height: 46)
                                        .background(Color.white.opacity(entry.mood == m ? 0.2 : 0.05), in: Circle())
                                        .scaleEffect(entry.mood == m ? 1.12 : 1)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        if entry.text.isEmpty {
                            Text("Dear diary…")
                                .font(.system(size: 17, design: .serif))
                                .foregroundStyle(.secondary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                        }
                        TextEditor(text: $entry.text)
                            .font(.system(size: 17, design: .serif))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 220)
                    }
                    .padding(10)
                    .themedSurface(cornerRadius: 18)

                    HStack {
                        Text("Pinned songs").font(.headline)
                        Spacer()
                        Button { picking = true } label: {
                            Label("Pin a song", systemImage: "pin.fill").font(.subheadline.weight(.semibold))
                        }
                    }
                    ForEach($entry.songs) { $song in
                        PinnedSongCard(song: $song) {
                            withAnimation { entry.songs.removeAll { $0.id == song.id } }
                        }
                    }
                    if isNew == false {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete entry", systemImage: "trash").frame(maxWidth: .infinity)
                        }
                        .padding(.top, 20)
                    }
                }
                .padding(16)
            }
            .background(ThemeBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        DiaryStore.shared.save(entry)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .sheet(isPresented: $picking) {
                SongPicker { song in
                    if !entry.songs.contains(where: { $0.id == song.id }) {
                        withAnimation { entry.songs.append(song) }
                    }
                }
            }
            .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    DiaryStore.shared.delete(entry.id)
                    dismiss()
                }
            }
        }
    }
}

/// A pinned song: cover, title, artist, play button and how it makes you feel.
struct PinnedSongCard: View {
    @Binding var song: PinnedSong
    let onRemove: () -> Void
    @EnvironmentObject private var player: Player
    @State private var cover: UIImage?

    private var location: (Track, Playlist)? {
        let path = player.root.appendingPathComponent(song.id).resolvingSymlinksInPath()
        guard let pl = player.playlists.first(where: { $0.tracks.contains { $0.url == path } }),
              let track = pl.tracks.first(where: { $0.url == path }) else { return nil }
        return (track, pl)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ArtworkView(image: cover, cornerRadius: 12)
                    .frame(width: 70, height: 70)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).font(.headline).lineLimit(2)
                    Text(song.artist ?? song.playlist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                VStack(spacing: 10) {
                    Button {
                        if let loc = location { player.play(loc.0, in: loc.1) }
                    } label: {
                        Image(systemName: "play.circle.fill").font(.system(size: 30))
                    }
                    .disabled(location == nil)
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle").font(.system(size: 18)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
            TextField("How does this song make you feel?", text: $song.feeling, axis: .vertical)
                .font(.system(size: 16, design: .serif))
                .lineLimit(2...10)
                .padding(12)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
        .task(id: song.id) {
            let fallback = player.playlists.first { $0.name == song.playlist }?.cover
            cover = fallback
            let url = player.root.appendingPathComponent(song.id).resolvingSymlinksInPath()
            if let art = await TrackMetadata.load(url: url).artwork { cover = art }
        }
    }
}

/// Choose any song from your playlists.
struct SongPicker: View {
    let onPick: (PinnedSong) -> Void
    @EnvironmentObject private var player: Player
    @ObservedObject private var index = SearchIndex.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private struct Row: Identifiable {
        let track: Track
        let playlist: Playlist
        let title: String
        let artist: String?
        var id: String { playlist.folder.path + "|" + track.url.path }
    }

    private var rows: [Row] {
        let q = HomeSearch.fold(query)
        var out: [Row] = []
        for pl in player.playlists {
            for t in pl.tracks {
                let info = index.info[t.url]
                let title = (info?.title?.isEmpty == false ? info?.title : nil) ?? t.title
                if q.isEmpty || HomeSearch.fold("\(title) \(info?.artist ?? "") \(pl.name)").contains(q) {
                    out.append(Row(track: t, playlist: pl, title: title, artist: info?.artist))
                }
            }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List(rows) { row in
                Button {
                    onPick(PinnedSong(id: player.statsKey(row.track), title: row.title,
                                      artist: row.artist, playlist: row.playlist.name))
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        ArtworkView(image: row.playlist.cover, cornerRadius: 6).frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title).lineLimit(1)
                            Text(row.artist ?? row.playlist.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                .foregroundStyle(.primary)
            }
            .searchable(text: $query, prompt: "Search songs")
            .navigationTitle("Pin a song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { index.load(player.playlists.flatMap(\.tracks)) }
        }
    }
}
