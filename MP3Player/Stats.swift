import SwiftUI
import Combine

// MARK: - Data

@MainActor
final class StatsStore: ObservableObject {
    struct Song: Codable, Identifiable {
        var id: String            // "Playlist/Song.mp3"
        var title: String
        var artist: String?
        var album: String?
        var playlist: String
        var plays = 0
        var skips = 0
        var seconds: Double = 0
        var lastPlayed: Date?
    }

    struct MonthSong: Codable {
        var plays = 0
        var seconds: Double = 0
        var skips = 0
    }

    struct Stored: Codable {
        // per month ("2026-12") → per song; optional so older saved stats still load
        var monthly: [String: [String: MonthSong]]?
        var monthlyHourly: [String: [Double]]?
        var songs: [String: Song] = [:]
        var listening: Double = 0      // seconds of music played
        var foreground: Double = 0     // seconds the app was open on screen
        var background: Double = 0     // seconds of music played with the app in the background
        var daily: [String: Double] = [:]
        var hourly: [Double] = Array(repeating: 0, count: 24)
        var since = Date()
    }

    @Published private(set) var data: Stored

    private var sessionKey: String?
    private var sessionListened: Double = 0
    private var sessionCounted = false
    private var sessionThreshold: Double = 30
    private var isForeground = true
    private var lastSave = Date()
    private var bag = Set<AnyCancellable>()

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("stats.json")
    }()

    init() {
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(Stored.self, from: raw) {
            data = decoded
        } else {
            data = Stored()
        }

        // On-screen time, like Screen Time
        Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, self.isForeground else { return }
                self.data.foreground += 1
            }
            .store(in: &bag)
    }

    static func monthKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    private func bumpMonth(_ key: String, plays: Int = 0, seconds: Double = 0, skips: Int = 0, now: Date = Date()) {
        let month = Self.monthKey(now)
        var months = data.monthly ?? [:]
        var songs = months[month] ?? [:]
        var song = songs[key] ?? MonthSong()
        song.plays += plays
        song.seconds += seconds
        song.skips += skips
        songs[key] = song
        months[month] = songs
        data.monthly = months
        if seconds > 0 {
            var hourly = data.monthlyHourly ?? [:]
            var hours = hourly[month] ?? Array(repeating: 0, count: 24)
            hours[Calendar.current.component(.hour, from: now)] += seconds
            hourly[month] = hours
            data.monthlyHourly = hourly
        }
    }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func setForeground(_ value: Bool) {
        isForeground = value
        if !value { save() }
    }

    /// A new song started (by tap, next, auto-advance or crossfade).
    func begin(key: String, title: String, playlist: String, duration: Double) {
        if data.songs[key] == nil {
            data.songs[key] = Song(id: key, title: title, playlist: playlist)
        }
        data.songs[key]?.playlist = playlist
        sessionKey = key
        sessionListened = 0
        sessionCounted = false
        sessionThreshold = min(30, max(duration / 2, 1))   // 30 s, or half of a short song
    }

    func updateInfo(key: String, title: String?, artist: String?, album: String?) {
        guard data.songs[key] != nil else { return }
        if let title, !title.isEmpty { data.songs[key]?.title = title }
        if let artist, !artist.isEmpty { data.songs[key]?.artist = artist }
        if let album, !album.isEmpty { data.songs[key]?.album = album }
    }

    /// Called when the user skips away from a song before it counted as a play.
    func markSkipIfNeeded() {
        guard let key = sessionKey, !sessionCounted, sessionListened >= 1 else { return }
        data.songs[key]?.skips += 1
        bumpMonth(key, skips: 1)
        sessionCounted = true
    }

    /// Called while music is playing, with the seconds since the last call.
    func listened(_ dt: Double) {
        guard let key = sessionKey, dt > 0 else { return }
        let now = Date()
        sessionListened += dt
        data.listening += dt
        if !isForeground { data.background += dt }
        data.songs[key]?.seconds += dt
        data.daily[Self.dayKey(now), default: 0] += dt
        data.hourly[Calendar.current.component(.hour, from: now)] += dt
        var newPlay = 0
        if !sessionCounted && sessionListened >= sessionThreshold {
            data.songs[key]?.plays += 1
            data.songs[key]?.lastPlayed = now
            sessionCounted = true
            newPlay = 1
        }
        bumpMonth(key, plays: newPlay, seconds: dt, now: now)
        if now.timeIntervalSince(lastSave) > 15 { save() }
    }

    func save() {
        lastSave = Date()
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Derived

    var totalPlays: Int { data.songs.values.reduce(0) { $0 + $1.plays } }
    var uniqueSongs: Int { data.songs.values.filter { $0.plays > 0 }.count }

    var streak: Int {
        var days = 0
        var date = Date()
        if (data.daily[Self.dayKey(date)] ?? 0) < 1 {
            date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        }
        while (data.daily[Self.dayKey(date)] ?? 0) >= 1 {
            days += 1
            date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        }
        return days
    }

    var lastSevenDays: [(label: String, seconds: Double)] {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return (0..<7).reversed().map { offset in
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            return (formatter.string(from: date), data.daily[Self.dayKey(date)] ?? 0)
        }
    }

    var peakHour: Int? {
        guard let max = data.hourly.max(), max > 0 else { return nil }
        return data.hourly.firstIndex(of: max)
    }

    struct StatGroup: Identifiable {
        let name: String
        let plays: Int
        let seconds: Double
        let topSong: String?
        var id: String { name }
    }

    private func grouped(by key: (Song) -> String?) -> [StatGroup] {
        var buckets: [String: [Song]] = [:]
        for song in data.songs.values where song.plays > 0 {
            guard let name = key(song), !name.isEmpty else { continue }
            buckets[name, default: []].append(song)
        }
        return buckets.map { name, songs in
            StatGroup(name: name,
                  plays: songs.reduce(0) { $0 + $1.plays },
                  seconds: songs.reduce(0) { $0 + $1.seconds },
                  topSong: songs.max { $0.plays < $1.plays }?.title)
        }
        .sorted { $0.plays == $1.plays ? $0.seconds > $1.seconds : $0.plays > $1.plays }
    }

    /// Album from the song's tags; songs without an album tag count toward their playlist.
    var topAlbums: [StatGroup] { grouped { $0.album ?? $0.playlist } }
    var topArtists: [StatGroup] { grouped { $0.artist } }
    var topPlaylists: [StatGroup] { grouped { $0.playlist } }

    var topSongs: [Song] {
        data.songs.values.filter { $0.plays > 0 }
            .sorted { $0.plays == $1.plays ? $0.seconds > $1.seconds : $0.plays > $1.plays }
    }

    /// Played at least 3 times, but not in the last 14 days.
    var forgottenFavourites: [Song] {
        let cutoff = Date().addingTimeInterval(-14 * 24 * 3600)
        return data.songs.values
            .filter { $0.plays >= 3 && ($0.lastPlayed ?? .distantPast) < cutoff }
            .sorted { $0.plays > $1.plays }
    }

    var mostSkipped: [Song] {
        data.songs.values.filter { $0.skips > 0 }.sorted { $0.skips > $1.skips }
    }
}

// MARK: - UI

struct StatsView: View {
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header with back arrow
                HStack(spacing: 14) {
                    Button { dismiss() } label: {
                        Image(systemName: "arrow.left")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .themedSurface(cornerRadius: 22)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your stats").font(.title2.weight(.bold))
                        Text("Since \(stats.data.since.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Summary tiles
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    Tile(title: "Listening time", value: Self.duration(stats.data.listening), icon: "headphones")
                    Tile(title: "Plays", value: "\(stats.totalPlays)", icon: "play.circle")
                    Tile(title: "Songs played", value: "\(stats.uniqueSongs)", icon: "music.note")
                    Tile(title: "Day streak", value: "\(stats.streak)", icon: "flame")
                }

                // App time
                Card(title: "App time", icon: "hourglass") {
                    Row(label: "On screen", value: Self.duration(stats.data.foreground))
                    Row(label: "Playing in background", value: Self.duration(stats.data.background))
                    Divider().opacity(0.4)
                    Row(label: "Total", value: Self.duration(stats.data.foreground + stats.data.background), bold: true)
                }

                // Last 7 days
                Card(title: "Last 7 days", icon: "chart.bar") {
                    let days = stats.lastSevenDays
                    let maxValue = max(days.map(\.seconds).max() ?? 0, 1)
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                            VStack(spacing: 6) {
                                Text(day.seconds >= 60 ? "\(Int(day.seconds / 60))m" : "")
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(index == days.count - 1 ? Color.primary : Color.primary.opacity(0.45))
                                    .frame(height: max(4, 110 * day.seconds / maxValue))
                                Text(day.label).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 150, alignment: .bottom)
                }

                // Time of day
                Card(title: "When you listen", icon: "clock") {
                    if let hour = stats.peakHour {
                        Text("Mostly around \(String(format: "%02d:00", hour))")
                            .font(.subheadline.weight(.semibold))
                    }
                    let maxHour = max(stats.data.hourly.max() ?? 0, 1)
                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(0..<24, id: \.self) { h in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.primary.opacity(h == stats.peakHour ? 1 : 0.4))
                                .frame(height: max(2, 60 * stats.data.hourly[h] / maxHour))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 60, alignment: .bottom)
                    HStack {
                        Text("0"); Spacer(); Text("6"); Spacer(); Text("12"); Spacer(); Text("18"); Spacer(); Text("23")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                // Most listened
                Card(title: "Most listened", icon: "arrow.up.circle") {
                    let top = Array(stats.topSongs.prefix(10))
                    if top.isEmpty { Empty() }
                    ForEach(Array(top.enumerated()), id: \.element.id) { index, song in
                        SongRow(rank: index + 1, title: song.title,
                                subtitle: song.artist ?? song.playlist,
                                cover: cover(for: song.playlist),
                                value: "\(song.plays)×")
                    }
                }

                // Least listened (whole library, including never played)
                Card(title: "Least listened", icon: "arrow.down.circle") {
                    let least = leastListened
                    if least.isEmpty { Empty() }
                    ForEach(Array(least.enumerated()), id: \.element.key) { index, item in
                        SongRow(rank: index + 1, title: item.title, subtitle: item.playlist,
                                cover: cover(for: item.playlist),
                                value: item.plays == 0 ? "never" : "\(item.plays)×")
                    }
                }

                // Albums
                Card(title: "Most listened album", icon: "square.stack") {
                    let albums = Array(stats.topAlbums.prefix(5))
                    if albums.isEmpty { Empty() }
                    if let first = albums.first {
                        HStack(spacing: 14) {
                            ArtworkView(image: cover(for: first.name), cornerRadius: 12)
                                .frame(width: 64, height: 64)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(first.name).font(.headline).lineLimit(1)
                                Text("\(first.plays) plays · \(Self.duration(first.seconds))")
                                    .font(.caption).foregroundStyle(.secondary)
                                if let song = first.topSong {
                                    Text("Favourite: \(song)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .padding(.bottom, 4)
                    }
                    ForEach(Array(albums.dropFirst().enumerated()), id: \.element.id) { index, album in
                        Row(label: "\(index + 2). \(album.name)", value: "\(album.plays)×")
                    }
                }

                // Artists
                Card(title: "Top artists", icon: "person.2") {
                    let artists = Array(stats.topArtists.prefix(5))
                    if artists.isEmpty { Empty(text: "Shows up once your songs have artist tags.") }
                    ForEach(Array(artists.enumerated()), id: \.element.id) { index, artist in
                        Row(label: "\(index + 1). \(artist.name)", value: "\(artist.plays)× · \(Self.duration(artist.seconds))")
                    }
                }

                // Playlists
                Card(title: "Top playlists", icon: "rectangle.stack") {
                    let lists = Array(stats.topPlaylists.prefix(5))
                    if lists.isEmpty { Empty() }
                    ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                        Row(label: "\(index + 1). \(list.name)", value: "\(list.plays)× · \(Self.duration(list.seconds))")
                    }
                }

                // Skips
                Card(title: "Most skipped", icon: "forward.end") {
                    let skipped = Array(stats.mostSkipped.prefix(5))
                    if skipped.isEmpty { Empty(text: "No skips yet.") }
                    ForEach(Array(skipped.enumerated()), id: \.element.id) { index, song in
                        Row(label: "\(index + 1). \(song.title)", value: "\(song.skips) skips")
                    }
                }

                // Forgotten favourites
                Card(title: "Forgotten favourites", icon: "sparkles") {
                    let forgotten = Array(stats.forgottenFavourites.prefix(5))
                    if forgotten.isEmpty {
                        Empty(text: "Songs you played a lot but haven't heard in 2 weeks show up here. Tap one to play it.")
                    }
                    ForEach(forgotten) { song in
                        Button { replay(song) } label: {
                            HStack(spacing: 12) {
                                ArtworkView(image: cover(for: song.playlist), cornerRadius: 6)
                                    .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(song.title).font(.subheadline).lineLimit(1)
                                    Text(lastHeard(song)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "play.fill").font(.footnote)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(ThemeBackground())
    }

    // MARK: Helpers

    private struct LibraryItem { let key: String; let title: String; let playlist: String; let plays: Int; let seconds: Double }

    private var leastListened: [LibraryItem] {
        let rootPath = player.root.path + "/"
        var items: [LibraryItem] = []
        for playlist in player.playlists {
            for track in playlist.tracks {
                let key = track.url.path.replacingOccurrences(of: rootPath, with: "")
                let song = stats.data.songs[key]
                items.append(LibraryItem(key: key, title: song?.title ?? track.title, playlist: playlist.name,
                                         plays: song?.plays ?? 0, seconds: song?.seconds ?? 0))
            }
        }
        return Array(items.sorted { $0.plays == $1.plays ? $0.seconds < $1.seconds : $0.plays < $1.plays }.prefix(10))
    }

    private func replay(_ song: StatsStore.Song) {
        let path = player.root.appendingPathComponent(song.id).resolvingSymlinksInPath()
        guard let playlist = player.playlists.first(where: { $0.tracks.contains { $0.url == path } }),
              let track = playlist.tracks.first(where: { $0.url == path }) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        player.play(track, in: playlist)
        dismiss()
    }

    private func lastHeard(_ song: StatsStore.Song) -> String {
        guard let date = song.lastPlayed else { return "\(song.plays) plays" }
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        return "\(song.plays) plays · last heard \(days) days ago"
    }

    private func cover(for playlist: String) -> UIImage? {
        player.playlists.first { $0.name == playlist }?.cover
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds)
        let h = s / 3600, m = (s % 3600) / 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m" }
        return "\(s)s"
    }
}

private struct Tile: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.footnote).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .themedSurface(cornerRadius: 18)
    }
}

private struct Card<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .themedSurface(cornerRadius: 20)
    }
}

private struct Row: View {
    let label: String
    let value: String
    var bold = false

    var body: some View {
        HStack {
            Text(label).lineLimit(1)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
        .font(bold ? .subheadline.weight(.semibold) : .subheadline)
    }
}

private struct SongRow: View {
    let rank: Int
    let title: String
    let subtitle: String
    let cover: UIImage?
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
            ArtworkView(image: cover, cornerRadius: 6)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

private struct Empty: View {
    var text = "Nothing yet. Keep listening."
    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }
}
