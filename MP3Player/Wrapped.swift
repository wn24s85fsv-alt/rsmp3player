import SwiftUI
import UIKit

// MARK: - Data for one month

struct WrappedSong: Identifiable {
    let id: String
    let title: String
    let artist: String?
    let playlist: String
    let plays: Int
    let seconds: Double
    let cover: UIImage?
}

struct WrappedData {
    let monthKey: String
    let monthName: String
    let year: String
    let minutes: Int
    let daysListened: Int
    let busiestDay: Date?
    let busiestMinutes: Int
    let topSongs: [WrappedSong]
    let topAlbum: (name: String, plays: Int, cover: UIImage?)?
    let topArtist: (name: String, plays: Int)?
    let hourly: [Double]
    let peakHour: Int?
    let mostSkipped: (title: String, skips: Int)?
    let uniqueSongs: Int
    let personality: (title: String, emoji: String, line: String)

    var isEmpty: Bool { minutes < 1 && topSongs.isEmpty }

    @MainActor
    static func availableMonths(_ stats: StatsStore) -> [String] {
        var keys = Set((stats.data.monthly ?? [:]).keys)
        for day in stats.data.daily.keys { keys.insert(String(day.prefix(7))) }
        keys.insert(StatsStore.monthKey(Date()))
        return keys.sorted(by: >)
    }

    @MainActor
    static func make(month: String, stats: StatsStore, player: Player) -> WrappedData {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM"
        let monthDate = parser.date(from: month) ?? Date()
        let nameFormatter = DateFormatter()
        nameFormatter.dateFormat = "MMMM"
        let yearFormatter = DateFormatter()
        yearFormatter.dateFormat = "yyyy"

        func cover(_ playlist: String) -> UIImage? {
            player.playlists.first { $0.name == playlist }?.cover
        }

        // Minutes and days
        let days = stats.data.daily.filter { $0.key.hasPrefix(month) && $0.value >= 1 }
        let totalSeconds = days.values.reduce(0, +)
        let dayParser = DateFormatter()
        dayParser.dateFormat = "yyyy-MM-dd"
        let busiest = days.max { $0.value < $1.value }

        // Songs this month
        let monthSongs = (stats.data.monthly ?? [:])[month] ?? [:]
        var songs: [WrappedSong] = []
        for (key, m) in monthSongs where m.plays > 0 {
            let info = stats.data.songs[key]
            let playlist = info?.playlist ?? String(key.split(separator: "/").first ?? "")
            songs.append(WrappedSong(id: key,
                                     title: info?.title ?? key,
                                     artist: info?.artist,
                                     playlist: playlist,
                                     plays: m.plays,
                                     seconds: m.seconds,
                                     cover: cover(playlist)))
        }
        songs.sort { $0.plays == $1.plays ? $0.seconds > $1.seconds : $0.plays > $1.plays }

        // Album (tag, or playlist when untagged) and artist
        var albums: [String: Int] = [:]
        var albumPlaylist: [String: String] = [:]
        var artists: [String: Int] = [:]
        for song in songs {
            let album = stats.data.songs[song.id]?.album ?? song.playlist
            albums[album, default: 0] += song.plays
            albumPlaylist[album] = song.playlist
            if let artist = song.artist { artists[artist, default: 0] += song.plays }
        }
        let album = albums.max { $0.value < $1.value }
        let artist = artists.max { $0.value < $1.value }

        // Listening clock
        let hourly = (stats.data.monthlyHourly ?? [:])[month] ?? Array(repeating: 0, count: 24)
        let peakValue = hourly.max() ?? 0
        let peak = peakValue > 0 ? hourly.firstIndex(of: peakValue) : nil

        // Skips
        var skipped: (String, Int)?
        for (key, m) in monthSongs where m.skips > (skipped?.1 ?? 0) {
            skipped = (stats.data.songs[key]?.title ?? key, m.skips)
        }

        // Personality
        let totalPlays = songs.reduce(0) { $0 + $1.plays }
        let personality: (String, String, String)
        if let top = songs.first, totalPlays >= 10, Double(top.plays) / Double(totalPlays) > 0.3 {
            personality = ("The Loyalist", "🔁", "You found your song and you stayed. \(top.plays) times.")
        } else if songs.count >= 40 {
            personality = ("The Explorer", "🧭", "\(songs.count) different songs. You don't stay in one place.")
        } else if let peak, peak < 5 || peak >= 22 {
            personality = ("The Night Owl", "🦉", "Your music sounds best when everyone else is asleep.")
        } else if let peak, peak < 10 {
            personality = ("The Early Riser", "🌅", "You start your days with a soundtrack.")
        } else if let peak, peak >= 17 {
            personality = ("Golden Hour", "🌇", "Evenings are when your music comes alive.")
        } else {
            personality = ("The Daydreamer", "☁️", "Your days run on music.")
        }

        return WrappedData(
            monthKey: month,
            monthName: nameFormatter.string(from: monthDate),
            year: yearFormatter.string(from: monthDate),
            minutes: Int(totalSeconds / 60),
            daysListened: days.count,
            busiestDay: busiest.flatMap { dayParser.date(from: $0.key) },
            busiestMinutes: Int((busiest?.value ?? 0) / 60),
            topSongs: Array(songs.prefix(5)),
            topAlbum: album.map { (name: $0.key, plays: $0.value, cover: cover(albumPlaylist[$0.key] ?? $0.key)) },
            topArtist: artist.map { (name: $0.key, plays: $0.value) },
            hourly: hourly,
            peakHour: peak,
            mostSkipped: skipped.map { (title: $0.0, skips: $0.1) },
            uniqueSongs: songs.count,
            personality: (title: personality.0, emoji: personality.1, line: personality.2))
    }
}

// MARK: - Story screen

struct WrappedView: View {
    let onClose: () -> Void
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var player: Player

    enum Slide: Hashable {
        case intro, minutes, topSong, topFive, album, artist, busiestDay, clock, personality, skipped, summary, empty
    }

    @State private var month = StatsStore.monthKey(Date())
    @State private var data: WrappedData?
    @State private var index = 0
    @State private var progress: Double = 0

    private let slideDuration = 6.5

    private var slides: [Slide] {
        guard let data else { return [.intro] }
        if data.isEmpty { return [.intro, .empty] }
        var list: [Slide] = [.intro, .minutes]
        if !data.topSongs.isEmpty { list.append(.topSong) }
        if data.topSongs.count >= 3 { list.append(.topFive) }
        if data.topAlbum != nil { list.append(.album) }
        if data.topArtist != nil { list.append(.artist) }
        if data.busiestDay != nil { list.append(.busiestDay) }
        if data.peakHour != nil { list.append(.clock) }
        list.append(.personality)
        if data.mostSkipped != nil { list.append(.skipped) }
        list.append(.summary)
        return list
    }

    var body: some View {
        let current = slides[min(index, slides.count - 1)]
        ZStack(alignment: .top) {
            SlideBackground(palette: palette(for: current))
                .id("bg-\(index)-\(month)")
                .transition(.opacity)

            Group {
                if let data {
                    slideView(current, data)
                }
            }
            .id("slide-\(index)-\(month)")
            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)),
                                    removal: .opacity))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { event in
                if event.location.x < UIScreen.main.bounds.width * 0.3 { back() } else { forward() }
            })

            // Progress bars + back arrow
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 4) {
                    ForEach(0..<slides.count, id: \.self) { i in
                        GeometryReader { g in
                            Capsule().fill(Color.white.opacity(0.3))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(Color.white)
                                        .frame(width: g.size.width * barFill(i))
                                }
                        }
                        .frame(height: 3)
                    }
                }
                Button(action: onClose) {
                    Image(systemName: "arrow.left")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.25), in: Circle())
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        }
        .preferredColorScheme(.dark)
        .onAppear { load() }
        .task(id: "\(index)-\(month)") { await runTimer() }
    }

    private func barFill(_ i: Int) -> CGFloat {
        if i < index { return 1 }
        if i == index { return CGFloat(progress) }
        return 0
    }

    private func load() {
        data = WrappedData.make(month: month, stats: stats, player: player)
    }

    private func runTimer() async {
        progress = 0
        guard slides[min(index, slides.count - 1)] != .summary else { progress = 1; return }
        let steps = Int(slideDuration / 0.05)
        for _ in 0..<steps {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { return }
            progress += 1 / Double(steps)
        }
        forward()
    }

    private func forward() {
        guard index < slides.count - 1 else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.easeInOut(duration: 0.45)) { index += 1 }
    }

    private func back() {
        guard index > 0 else { progress = 0; return }
        withAnimation(.easeInOut(duration: 0.45)) { index -= 1 }
    }

    private func selectMonth(_ key: String) {
        month = key
        load()
        withAnimation(.easeInOut(duration: 0.4)) { index = 0 }
    }

    private func palette(for slide: Slide) -> [Color] {
        switch slide {
        case .intro: return [Color(red: 0.95, green: 0.2, blue: 0.45), Color(red: 1, green: 0.55, blue: 0.1), Color(red: 0.5, green: 0.1, blue: 0.9)]
        case .minutes: return [Color(red: 0.12, green: 0.85, blue: 0.4), Color(red: 0.75, green: 1, blue: 0.2), Color(red: 0.0, green: 0.45, blue: 0.35)]
        case .topSong: return [Color(red: 0.98, green: 0.3, blue: 0.2), Color(red: 1, green: 0.75, blue: 0.3), Color(red: 0.7, green: 0.05, blue: 0.3)]
        case .topFive: return [Color(red: 0.3, green: 0.3, blue: 1), Color(red: 0.9, green: 0.3, blue: 0.9), Color(red: 0.1, green: 0.1, blue: 0.4)]
        case .album: return [Color(red: 1, green: 0.85, blue: 0.1), Color(red: 1, green: 0.45, blue: 0.0), Color(red: 0.6, green: 0.3, blue: 0)]
        case .artist: return [Color(red: 0.0, green: 0.7, blue: 0.9), Color(red: 0.4, green: 0.2, blue: 1), Color(red: 0.0, green: 0.3, blue: 0.5)]
        case .busiestDay: return [Color(red: 1, green: 0.4, blue: 0.6), Color(red: 1, green: 0.75, blue: 0.8), Color(red: 0.6, green: 0.1, blue: 0.4)]
        case .clock: return [Color(red: 0.1, green: 0.1, blue: 0.35), Color(red: 0.4, green: 0.2, blue: 0.8), Color(red: 0.95, green: 0.6, blue: 0.2)]
        case .personality: return [Color(red: 0.7, green: 1, blue: 0.3), Color(red: 0.1, green: 0.8, blue: 0.6), Color(red: 0.1, green: 0.3, blue: 0.2)]
        case .skipped: return [Color(red: 0.9, green: 0.1, blue: 0.1), Color(red: 0.3, green: 0.0, blue: 0.0), Color(red: 1, green: 0.4, blue: 0.2)]
        case .summary, .empty: return [Color(red: 0.95, green: 0.25, blue: 0.5), Color(red: 0.45, green: 0.2, blue: 0.95), Color(red: 1, green: 0.6, blue: 0.2)]
        }
    }

    @ViewBuilder
    private func slideView(_ slide: Slide, _ d: WrappedData) -> some View {
        switch slide {
        case .intro: IntroSlide(data: d, months: WrappedData.availableMonths(stats), selected: month, onSelect: selectMonth)
        case .minutes: MinutesSlide(data: d)
        case .topSong: TopSongSlide(song: d.topSongs[0])
        case .topFive: TopFiveSlide(songs: d.topSongs)
        case .album: AlbumSlide(data: d)
        case .artist: ArtistSlide(data: d)
        case .busiestDay: BusiestDaySlide(data: d)
        case .clock: ClockSlide(data: d)
        case .personality: PersonalitySlide(data: d)
        case .skipped: SkippedSlide(data: d)
        case .summary: SummarySlide(data: d)
        case .empty: EmptySlide(data: d)
        }
    }
}

// MARK: - Building blocks

/// Big soft colour blobs drifting around, Wrapped-style.
private struct SlideBackground: View {
    let palette: [Color]

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack {
                    palette[2]
                    Circle().fill(palette[0])
                        .frame(width: w * 1.1)
                        .offset(x: CGFloat(cos(t * 0.35)) * w * 0.3 - w * 0.2,
                                y: CGFloat(sin(t * 0.3)) * h * 0.15 - h * 0.25)
                    Circle().fill(palette[1])
                        .frame(width: w * 0.9)
                        .offset(x: CGFloat(sin(t * 0.4 + 1)) * w * 0.3 + w * 0.25,
                                y: CGFloat(cos(t * 0.33 + 2)) * h * 0.15 + h * 0.25)
                }
                .blur(radius: 60)
                .frame(width: w, height: h)
            }
        }
        .ignoresSafeArea()
    }
}

/// Number that counts up when it appears.
private struct CountingNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View {
        Text(Int(value).formatted())
            .monospacedDigit()
    }
}

/// Fades and slides content in with a delay, so slides build up step by step.
private struct Reveal: ViewModifier {
    let delay: Double
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(delay)) { shown = true }
            }
    }
}

private extension View {
    func reveal(_ delay: Double) -> some View { modifier(Reveal(delay: delay)) }
}

private struct BigTitle: View {
    let text: String
    var size: CGFloat = 44
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .black))
            .tracking(-1.2)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Caption: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.white.opacity(0.9))
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CoverImage: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        ArtworkView(image: image, cornerRadius: size * 0.08)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.45), radius: 25, y: 14)
    }
}

// MARK: - Slides

private struct IntroSlide: View {
    let data: WrappedData
    let months: [String]
    let selected: String
    let onSelect: (String) -> Void
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text("❤️")
                .font(.system(size: 64))
                .scaleEffect(pulse ? 1.12 : 0.95)
                .shadow(color: .red, radius: pulse ? 30 : 10)
                .reveal(0.1)
            BigTitle(text: "RSMP3\nWrapped", size: 62).reveal(0.25)
            Caption(text: "\(data.monthName) \(data.year)").reveal(0.45)
            Caption(text: "Your month in music. Tap to continue.").reveal(0.6)
            Spacer()
            if months.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(months, id: \.self) { key in
                            Button { onSelect(key) } label: {
                                Text(label(key))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(key == selected ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(key == selected ? Color.white : Color.white.opacity(0.2), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .reveal(0.8)
            }
        }
        .padding(28)
        .padding(.top, 60)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func label(_ key: String) -> String {
        let p = DateFormatter(); p.dateFormat = "yyyy-MM"
        let f = DateFormatter(); f.dateFormat = "MMM yyyy"
        return p.date(from: key).map { f.string(from: $0) } ?? key
    }
}

private struct MinutesSlide: View {
    let data: WrappedData
    @State private var value: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Caption(text: "This \(data.monthName), you listened for").reveal(0.1)
            CountingNumber(value: value)
                .font(.system(size: 96, weight: .black))
                .tracking(-3)
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .reveal(0.2)
            BigTitle(text: "minutes.", size: 40).reveal(0.35)
            Spacer().frame(height: 20)
            Caption(text: hoursLine).reveal(1.9)
            Caption(text: "You pressed play on \(data.daysListened) \(data.daysListened == 1 ? "day" : "different days").").reveal(2.4)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            withAnimation(.easeOut(duration: 1.8).delay(0.3)) { value = Double(data.minutes) }
        }
    }

    private var hoursLine: String {
        let hours = Double(data.minutes) / 60
        if hours >= 1 { return String(format: "That's %.1f hours of pure you.", hours) }
        let songs = max(1, data.minutes / 3)
        return "That's about \(songs) \(songs == 1 ? "song" : "songs") back to back."
    }
}

private struct TopSongSlide: View {
    let song: WrappedSong
    @EnvironmentObject private var player: Player
    @State private var artwork: UIImage?
    @State private var spin = false

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Caption(text: "Your #1 song this month").reveal(0.1)
            CoverImage(image: artwork ?? song.cover, size: 250)
                .rotationEffect(.degrees(spin ? 0 : -8))
                .scaleEffect(spin ? 1 : 0.6)
                .opacity(spin ? 1 : 0)
            VStack(spacing: 6) {
                BigTitle(text: song.title, size: 34)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                if let artist = song.artist { Caption(text: artist) }
            }
            .reveal(0.9)
            Text("\(song.plays) plays")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.white, in: Capsule())
                .reveal(1.3)
            Spacer()
        }
        .padding(28)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.6).delay(0.3)) { spin = true }
        }
        .task {
            // use the cover embedded in the song file if it has one
            let meta = await TrackMetadata.load(url: player.root.appendingPathComponent(song.id))
            if let art = meta.artwork { artwork = art }
        }
    }
}

private struct TopFiveSlide: View {
    let songs: [WrappedSong]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            BigTitle(text: "Your top songs", size: 40).reveal(0.1)
            ForEach(Array(songs.enumerated()), id: \.element.id) { i, song in
                HStack(spacing: 14) {
                    Text("\(i + 1)")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 34)
                    CoverImage(image: song.cover, size: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(song.plays) plays")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .reveal(0.5 + Double(songs.count - 1 - i) * 0.35)   // counts down from #5 to #1
            }
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AlbumSlide: View {
    let data: WrappedData
    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Caption(text: "You couldn't stop playing").reveal(0.1)
            CoverImage(image: data.topAlbum?.cover, size: 230).reveal(0.4)
            BigTitle(text: data.topAlbum?.name ?? "", size: 36)
                .multilineTextAlignment(.center)
                .reveal(0.8)
            Caption(text: "\(data.topAlbum?.plays ?? 0) plays from this one album.").reveal(1.2)
            Spacer()
        }
        .padding(28)
    }
}

private struct ArtistSlide: View {
    let data: WrappedData
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Caption(text: "Your top artist").reveal(0.1)
            BigTitle(text: data.topArtist?.name ?? "", size: 58).reveal(0.4)
            Caption(text: "\(data.topArtist?.plays ?? 0) plays. They should know about you.").reveal(1.0)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BusiestDaySlide: View {
    let data: WrappedData
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Caption(text: "Your biggest day").reveal(0.1)
            BigTitle(text: dayText, size: 50).reveal(0.4)
            Caption(text: "\(data.busiestMinutes) minutes of music in one day.").reveal(1.0)
            Caption(text: data.busiestMinutes >= 120 ? "What happened that day?" : "A good day, probably.").reveal(1.5)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dayText: String {
        guard let day = data.busiestDay else { return "" }
        let f = DateFormatter()
        f.dateFormat = "EEEE,\nMMMM d"
        return f.string(from: day)
    }
}

private struct ClockSlide: View {
    let data: WrappedData
    @State private var grow = false

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            Caption(text: "When you listen").reveal(0.1)
            ZStack {
                Circle().stroke(Color.white.opacity(0.25), lineWidth: 1)
                ForEach(0..<24, id: \.self) { h in
                    Capsule()
                        .fill(Color.white.opacity(h == data.peakHour ? 1 : 0.55))
                        .frame(width: 8, height: 12 + barLength(h) * (grow ? 1 : 0))
                        .offset(y: -70 - (12 + barLength(h) * (grow ? 1 : 0)) / 2)
                        .rotationEffect(.degrees(Double(h) / 24 * 360))
                }
                VStack(spacing: 0) {
                    Text(String(format: "%02d:00", data.peakHour ?? 0))
                        .font(.system(size: 34, weight: .black))
                    Text("peak").font(.system(size: 14, weight: .bold)).opacity(0.8)
                }
                .foregroundStyle(.white)
            }
            .frame(width: 300, height: 300)
            Caption(text: "Your music hit hardest around \(String(format: "%02d:00", data.peakHour ?? 0)).")
                .multilineTextAlignment(.center)
                .reveal(1.4)
            Spacer()
        }
        .padding(28)
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.7).delay(0.4)) { grow = true }
        }
    }

    private func barLength(_ h: Int) -> CGFloat {
        let maxValue = max(data.hourly.max() ?? 1, 1)
        return CGFloat(data.hourly[h] / maxValue) * 70
    }
}

private struct PersonalitySlide: View {
    let data: WrappedData
    @State private var pop = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Caption(text: "Your listening personality").reveal(0.1)
            Text(data.personality.emoji)
                .font(.system(size: 110))
                .scaleEffect(pop ? 1 : 0.1)
                .rotationEffect(.degrees(pop ? 0 : -30))
            BigTitle(text: data.personality.title, size: 48)
                .multilineTextAlignment(.center)
                .reveal(0.9)
            Caption(text: data.personality.line)
                .multilineTextAlignment(.center)
                .reveal(1.3)
            Spacer()
        }
        .padding(28)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.45).delay(0.4)) { pop = true }
        }
    }
}

private struct SkippedSlide: View {
    let data: WrappedData
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Caption(text: "And then there's this one.").reveal(0.1)
            BigTitle(text: data.mostSkipped?.title ?? "", size: 42).reveal(0.5)
            Caption(text: "You skipped it \(data.mostSkipped?.skips ?? 0) \((data.mostSkipped?.skips ?? 0) == 1 ? "time" : "times").").reveal(1.0)
            Caption(text: "Maybe it's time to let it go.").reveal(1.6)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EmptySlide: View {
    let data: WrappedData
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            BigTitle(text: "Your \(data.monthName) is just getting started.", size: 40).reveal(0.1)
            Caption(text: "Keep listening. Your Wrapped fills up as you play.").reveal(0.6)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The card you can share.
private struct SummaryCard: View {
    let data: WrappedData

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("RSMP3 Wrapped").font(.system(size: 22, weight: .black))
                Spacer()
                Text("❤️").font(.system(size: 22))
            }
            Text("\(data.monthName) \(data.year)").font(.system(size: 15, weight: .bold)).opacity(0.8)

            CoverImage(image: data.topSongs.first?.cover ?? data.topAlbum?.cover, size: 150)
                .frame(maxWidth: .infinity)

            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TOP SONGS").font(.system(size: 11, weight: .heavy)).opacity(0.7)
                    ForEach(Array(data.topSongs.prefix(5).enumerated()), id: \.element.id) { i, song in
                        Text("\(i + 1) \(song.title)")
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    Text("MINUTES").font(.system(size: 11, weight: .heavy)).opacity(0.7)
                    Text(data.minutes.formatted()).font(.system(size: 28, weight: .black))
                    Text("TYPE").font(.system(size: 11, weight: .heavy)).opacity(0.7).padding(.top, 4)
                    Text("\(data.personality.emoji) \(data.personality.title)")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(2)
                }
                .frame(width: 120, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .background(
            LinearGradient(colors: [Color(red: 0.95, green: 0.25, blue: 0.5), Color(red: 0.45, green: 0.2, blue: 0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
    }
}

private struct SummarySlide: View {
    let data: WrappedData
    @State private var shareImage: UIImage?

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            BigTitle(text: "That was your \(data.monthName).", size: 34)
                .multilineTextAlignment(.center)
                .reveal(0.1)
            SummaryCard(data: data)
                .frame(width: 330)
                .shadow(color: .black.opacity(0.4), radius: 30, y: 15)
                .reveal(0.5)
            if let shareImage {
                ShareLink(item: Image(uiImage: shareImage),
                          preview: SharePreview("RSMP3 Wrapped", image: Image(uiImage: shareImage))) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(Color.white, in: Capsule())
                }
                .reveal(1.0)
            }
            Spacer()
        }
        .padding(24)
        .onAppear {
            let renderer = ImageRenderer(content: SummaryCard(data: data).frame(width: 330).padding(20)
                .background(Color.black))
            renderer.scale = 3
            shareImage = renderer.uiImage
        }
    }
}

// MARK: - Glowing heart on the home screen

struct WrappedHeart: View {
    let action: () -> Void
    @State private var glow = false

    var body: some View {
        Button(action: action) {
            Text("❤️")
                .font(.system(size: 30))
                .shadow(color: .red.opacity(0.9), radius: glow ? 16 : 4)
                .shadow(color: .red.opacity(0.6), radius: glow ? 28 : 8)
                .scaleEffect(glow ? 1.08 : 0.96)
                .frame(width: 54, height: 54)
                .contentShape(Rectangle())
        }
        .buttonStyle(PlopButtonStyle())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}
