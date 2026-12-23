import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// One file in the RSFormat folder.
struct FormatterFile: Identifiable, Equatable {
    let url: URL
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

/// Mp3tag-style editor for MP3 / FLAC files in "On My iPhone › RSMP3 › RSFormat".
struct FormatterView: View {
    let onBack: () -> Void
    @EnvironmentObject private var player: Player

    @State private var files: [FormatterFile] = []
    /// Types of files in RSFormat that can't be edited (e.g. "M4A"), so the screen can say why they're missing.
    @State private var skipped: [String] = []
    /// M4A songs in RSFormat that can be converted to MP3.
    @State private var m4a: [URL] = []
    @State private var confirmConvert = false
    /// "Converting 2 of 11…" while it runs, nil otherwise.
    @State private var convertProgress: String?
    /// Why some songs weren't converted or moved.
    @State private var problem: String?
    @State private var index = 0
    @State private var tags = SongTags()
    @State private var original = SongTags()
    /// Name of the file itself, without ".mp3" / ".flac".
    @State private var fileName = ""
    @State private var loadError: String?
    @State private var status: String?
    @State private var showCoverOptions = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showFileList = false
    /// Songs saved here since they arrived in RSFormat, as paths inside it. "Add to playlist" moves exactly these.
    /// Kept between launches, so you can edit today and add them tomorrow.
    @State private var edited = Set(UserDefaults.standard.stringArray(forKey: "formatter.edited") ?? [])
    @State private var showPlaylists = false
    @State private var confirmAll = false
    @State private var saving = false
    @FocusState private var focused: Field?

    @Environment(\.scenePhase) private var scenePhase

    enum Field { case fileName, title, artist, album }

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RSFormat", isDirectory: true)
    }

    /// M4A files that were kept after converting and whose MP3 is in a playlist now. The formatter ignores them.
    static var originalsFolder: URL { folder.appendingPathComponent("M4A originals", isDirectory: true) }

    private var editedFiles: [FormatterFile] { files.filter { edited.contains(Self.key($0.url)) } }

    /// Path inside RSFormat. The part before it changes with app updates.
    private static func key(_ url: URL) -> String {
        guard let range = url.path.range(of: "/RSFormat/") else { return url.lastPathComponent }
        return String(url.path[range.upperBound...])
    }

    private var current: FormatterFile? { files.indices.contains(index) ? files[index] : nil }

    var body: some View {
        ZStack(alignment: .top) {
            ThemeBackground()

            if files.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 18) {
                        Spacer().frame(height: 50)
                        cover
                        fileSwitcher
                        convertCard
                        if let skippedText {
                            Text(skippedText)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        VStack(spacing: 10) {
                            field("File name", text: $fileName, field: .fileName)
                            field("Title", text: $tags.title, field: .title)
                            field("Artist", text: $tags.artist, field: .artist)
                            field("Album", text: $tags.album, field: .album)
                        }
                        if let loadError {
                            Text(loadError).font(.caption).foregroundStyle(.red)
                        }
                        Spacer().frame(height: 196)
                    }
                    .padding(.horizontal, 22)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            // Top bar
            HStack {
                BackArrow(action: onBack)
                Spacer()
                Text("RSFormat")
                    .font(.system(size: 20, weight: .light, design: .serif))
                    .italic()
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            // Saved toast
            if let status {
                Text(status)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background { LiquidGlassBackground(cornerRadius: 18, tint: nil) }
                    .padding(.top, 62)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !files.isEmpty { saveBar }
        }
        .onAppear(perform: loadFiles)
        .onChange(of: current?.id) { _, _ in loadTags() }
        // Songs are usually added in the Files app while this screen is still open
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { loadFiles() }
        }
        .confirmationDialog("Cover art", isPresented: $showCoverOptions, titleVisibility: .visible) {
            Button("Choose from Photos") { showPhotos = true }
            Button("Choose from Files") {
                Importer.shared.present(types: [.image]) { urls in
                    guard let url = urls.first else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                        setCover(image)
                    }
                }
            }
            if tags.cover != nil {
                Button("Remove cover", role: .destructive) { withAnimation { tags.cover = nil } }
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    setCover(image)
                }
                photoItem = nil
            }
        }
        .confirmationDialog("Save to all \(files.count) songs?", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("Save artist and album to all") { saveAll() }
        } message: {
            Text("Every file in RSFormat gets this artist and album. Titles and covers stay as they are, so you can do those one by one.")
        }
        .confirmationDialog(m4a.count == 1 ? "Convert 1 song to MP3?" : "Convert \(m4a.count) songs to MP3?",
                            isPresented: $confirmConvert, titleVisibility: .visible) {
            Button("Convert and delete the M4A files", role: .destructive) { convertAll(deleteOriginals: true) }
            Button("Convert and keep the M4A files") { convertAll(deleteOriginals: false) }
        } message: {
            Text("Title, artist, album and cover come along. An M4A is only deleted once its MP3 is finished.")
        }
        .sheet(isPresented: $showFileList) { fileList }
        .sheet(isPresented: $showPlaylists) { playlistPicker }
    }

    // MARK: Pieces

    private var skippedText: String? {
        guard !skipped.isEmpty else { return nil }
        let kinds = Set(skipped).sorted().joined(separator: ", ")
        let count = skipped.count == 1 ? "1 file" : "\(skipped.count) files"
        return "\(count) skipped (\(kinds)). Only MP3 and FLAC can be edited."
    }

    @ViewBuilder
    private var convertCard: some View {
        if !m4a.isEmpty || convertProgress != nil {
            Button { focused = nil; confirmConvert = true } label: {
                HStack(spacing: 10) {
                    if let convertProgress {
                        ProgressView().tint(.white)
                        Text(convertProgress)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text(m4a.count == 1 ? "Convert 1 M4A song to MP3" : "Convert \(m4a.count) M4A songs to MP3")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background { LiquidGlassBackground(cornerRadius: 18, tint: .orange, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(convertProgress != nil)
        }
        if let problem {
            Text(problem)
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(.red)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 44, weight: .light))
            Text(m4a.isEmpty ? "No files to format" : "Convert your songs first")
                .font(.system(size: 24, weight: .light, design: .serif)).italic()
            Text("Put MP3, FLAC or M4A files (or a folder of them) into\nFiles › On My iPhone › RSMP3 › RSFormat")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if let skippedText {
                Text(skippedText)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.orange)
            }
            convertCard
            Button("Refresh", action: loadFiles)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background { LiquidGlassBackground(cornerRadius: 18, tint: nil) }
                .buttonStyle(.plain)
                .padding(.top, 6)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cover: some View {
        Button { focused = nil; showCoverOptions = true } label: {
            ZStack {
                if let data = tags.cover, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    // Generic placeholder
                    ZStack {
                        LinearGradient(colors: [Color(white: 0.22), Color(white: 0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        VStack(spacing: 10) {
                            Image(systemName: "music.note")
                                .font(.system(size: 54, weight: .light))
                            Text("Add cover art").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .frame(width: 250, height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "photo.badge.plus")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background { LiquidGlassBackground(cornerRadius: 20, tint: nil) }
                    .padding(10)
            }
            .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PlopButtonStyle())
    }

    private var fileSwitcher: some View {
        HStack(spacing: 10) {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 36)
            }
            .disabled(index == 0)
            .opacity(index == 0 ? 0.3 : 1)

            Button { showFileList = true } label: {
                VStack(spacing: 2) {
                    Text(current?.name ?? "")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(index + 1) of \(files.count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }

            Button { move(1) } label: {
                Image(systemName: "chevron.right").frame(width: 36, height: 36)
            }
            .disabled(index >= files.count - 1)
            .opacity(index >= files.count - 1 ? 0.3 : 1)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background { LiquidGlassBackground(cornerRadius: 18, tint: nil) }
    }

    private func field(_ label: String, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            TextField(label, text: text)
                .font(.body.weight(.medium))
                .focused($focused, equals: field)
                .submitLabel(field == .album ? .done : .next)
                .onSubmit {
                    switch field {
                    case .fileName: focused = .title
                    case .title: focused = .artist
                    case .artist: focused = .album
                    case .album: focused = nil
                    }
                }
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background { LiquidGlassBackground(cornerRadius: 18, tint: nil) }
    }

    private var saveBar: some View {
        VStack(spacing: 10) {
            Button(action: saveAndNext) {
                Label(index < files.count - 1 ? "Save & next song" : "Save", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background { LiquidGlassBackground(cornerRadius: 22, tint: .green, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(saving)

            if files.count > 1 {
                Button { focused = nil; confirmAll = true } label: {
                    Label("Artist & album to all songs", systemImage: "square.stack.3d.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background { LiquidGlassBackground(cornerRadius: 18, tint: .purple, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(saving)
            }

            let count = editedFiles.count
            Button(action: choosePlaylist) {
                Label(count == 0 ? "Add to playlist" : "Add to playlist (\(count))", systemImage: "text.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background { LiquidGlassBackground(cornerRadius: 18, tint: .pink, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(saving || convertProgress != nil)
            .opacity(count == 0 ? 0.5 : 1)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }

    private var playlistPicker: some View {
        let count = editedFiles.count
        return NavigationStack {
            List {
                Section {
                    ForEach(player.playlists) { playlist in
                        Button {
                            showPlaylists = false
                            addEdited(to: playlist)
                        } label: {
                            HStack(spacing: 12) {
                                Group {
                                    if let cover = playlist.cover {
                                        Image(uiImage: cover).resizable().scaledToFill()
                                    } else {
                                        Image(systemName: "music.note.list")
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(Color.white.opacity(0.1))
                                    }
                                }
                                .frame(width: 46, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name).lineLimit(1)
                                    Text(playlist.tracks.count == 1 ? "1 song" : "\(playlist.tracks.count) songs")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text(count == 1 ? "Where should your saved song go?" : "Where should your \(count) saved songs go?")
                } footer: {
                    Text(player.playlists.isEmpty
                         ? "No playlists yet. Make a folder in Files › On My iPhone › RSMP3 first."
                         : "They move out of RSFormat into that playlist. Songs you haven't saved stay here.")
                }
            }
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showPlaylists = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var fileList: some View {
        NavigationStack {
            List(Array(files.enumerated()), id: \.element.id) { i, file in
                Button {
                    index = i
                    showFileList = false
                } label: {
                    HStack {
                        Image(systemName: TagEditor.identify(file.url).kind == .flac ? "waveform" : "music.note")
                            .foregroundStyle(.secondary)
                        Text(file.name).lineLimit(1)
                        Spacer()
                        if i == index { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
                    }
                }
                .foregroundStyle(.primary)
            }
            .navigationTitle("RSFormat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showFileList = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Actions

    private func loadFiles() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        // Also looks inside folders, so a whole album folder can be dropped in
        let walker = FileManager.default.enumerator(at: Self.folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])
        let urls = (walker?.allObjects as? [URL] ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
        }
        let open = current?.url
        var found: [FormatterFile] = []
        var others: [String] = []
        var convertible: [URL] = []
        let originals = Self.key(Self.originalsFolder) + "/"
        for url in urls where !Self.key(url).hasPrefix(originals) && !Player.isImage(url) && !Lyrics.fileExtensions.contains(url.pathExtension.lowercased()) {
            let type = TagEditor.identify(url)
            if type.kind != nil {
                found.append(FormatterFile(url: url))
            } else if type.label == "M4A" {
                // An M4A that was converted and kept has its MP3 next to it, so it's done
                let mp3 = url.deletingLastPathComponent().appendingPathComponent(TagEditor.baseName(url) + ".mp3")
                if mp3.path == url.path || !FileManager.default.fileExists(atPath: mp3.path) { convertible.append(url) }
            } else {
                others.append(type.label)
            }
        }
        files = found.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
        skipped = others
        m4a = convertible.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        // Stay on the same song when the list changes, so typed text isn't lost (tags load when the song changes)
        index = files.firstIndex { $0.url == open } ?? min(index, max(0, files.count - 1))
    }

    private func loadTags() {
        guard let current else { return }
        fileName = TagEditor.baseName(current.url)
        do {
            var read = try TagEditor.read(current.url)
            if read.title.isEmpty { read.title = TagEditor.baseName(current.url) }
            tags = read
            original = read
            loadError = nil
        } catch {
            tags = SongTags(title: TagEditor.baseName(current.url))
            original = tags
            loadError = error.localizedDescription
        }
    }

    private func move(_ step: Int) {
        focused = nil
        let next = index + step
        guard files.indices.contains(next) else { return }
        withAnimation(.easeInOut(duration: 0.25)) { index = next }
    }

    private func setCover(_ image: UIImage) {
        guard let data = TagEditor.prepareCover(image) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { tags.cover = data }
    }

    private func clean(_ t: SongTags) -> SongTags {
        var c = t
        c.title = c.title.trimmingCharacters(in: .whitespacesAndNewlines)
        c.artist = c.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        c.album = c.album.trimmingCharacters(in: .whitespacesAndNewlines)
        return c
    }

    private func saveAndNext() {
        guard saveCurrent() else { return }
        show("Saved ✓")
        if index < files.count - 1 { move(1) } else { loadTags() }
    }

    /// Saves the song on screen and says so if that fails.
    private func saveCurrent() -> Bool {
        guard let current else { return false }
        focused = nil
        saving = true
        defer { saving = false }
        do {
            // Renamed first: if the name is taken, nothing gets saved and the typed text stays
            let typed = clean(tags)
            let renamed = try TagEditor.rename(current.url, to: fileName)
            files[index] = FormatterFile(url: renamed)
            let saved = try TagEditor.write(typed, to: renamed)
            files[index] = FormatterFile(url: saved)
            markEdited(saved, before: current.url)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return true
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            show(error.localizedDescription)
            return false
        }
    }

    private func markEdited(_ url: URL, before old: URL) {
        edited.remove(Self.key(old))
        edited.insert(Self.key(url))
        storeEdited()
    }

    private func storeEdited() {
        UserDefaults.standard.set(Array(edited), forKey: "formatter.edited")
    }

    private func choosePlaylist() {
        focused = nil
        guard let current, !editedFiles.isEmpty else {
            show("Save a song first")
            return
        }
        // The song on screen was saved before and changed again since: save that too, or it would move without it
        let changed = clean(tags) != clean(original) || fileName != TagEditor.baseName(current.url)
        if changed, edited.contains(Self.key(current.url)) {
            guard saveCurrent() else { return }
            loadTags()
        }
        player.reload()
        showPlaylists = true
    }

    /// Moves every saved song into this playlist. Songs that weren't saved stay in RSFormat.
    private func addEdited(to playlist: Playlist) {
        var problems: [String] = []
        var moved = 0
        for file in editedFiles {
            do {
                try TagEditor.move(file.url, toPlaylist: playlist.folder, originals: Self.originalsFolder)
                edited.remove(Self.key(file.url))
                moved += 1
            } catch {
                problems.append("\(file.name): \(error.localizedDescription)")
            }
        }
        storeEdited()
        loadFiles()
        player.reload()
        UINotificationFeedbackGenerator().notificationOccurred(problems.isEmpty ? .success : .warning)
        if moved > 0 { show(moved == 1 ? "1 song added to \(playlist.name) ✓" : "\(moved) songs added to \(playlist.name) ✓") }
        problem = problems.isEmpty ? nil : "Not added (still in RSFormat):\n" + problems.joined(separator: "\n")
    }

    /// Copies only artist and album to every song in RSFormat.
    /// Titles and covers of the other songs stay untouched; the song on screen
    /// also keeps whatever file name/title/cover you typed for it.
    private func saveAll() {
        focused = nil
        saving = true
        let shared = clean(tags)
        var failed = 0
        for (i, file) in files.enumerated() {
            var fileTags: SongTags
            if i == index {
                fileTags = shared
            } else {
                guard let read = try? TagEditor.read(file.url) else { failed += 1; continue }
                fileTags = read
                fileTags.artist = shared.artist
                fileTags.album = shared.album
            }
            do {
                let url = i == index ? try TagEditor.rename(file.url, to: fileName) : file.url
                files[i] = FormatterFile(url: url)
                let saved = try TagEditor.write(fileTags, to: url)
                files[i] = FormatterFile(url: saved)
                markEdited(saved, before: file.url)
            } catch { failed += 1 }
        }
        UINotificationFeedbackGenerator().notificationOccurred(failed == 0 ? .success : .warning)
        show(failed == 0 ? "Artist & album saved to all \(files.count) songs ✓" : "Saved, but \(failed) couldn't be changed")
        loadTags()
        saving = false
    }

    private func convertAll(deleteOriginals: Bool) {
        let songs = m4a
        guard !songs.isEmpty, convertProgress == nil else { return }
        problem = nil
        convertProgress = "Converting 1 of \(songs.count)…"
        Task {
            var problems: [String] = []
            for (i, song) in songs.enumerated() {
                convertProgress = "Converting \(i + 1) of \(songs.count)…"
                do {
                    try await MP3Converter.convert(song, deleteOriginal: deleteOriginals)
                } catch {
                    problems.append("\(song.lastPathComponent): \(error.localizedDescription)")
                }
            }
            convertProgress = nil
            loadFiles()
            let done = songs.count - problems.count
            UINotificationFeedbackGenerator().notificationOccurred(problems.isEmpty ? .success : .warning)
            if done > 0 { show(done == 1 ? "1 song is MP3 now ✓" : "\(done) songs are MP3 now ✓") }
            if !problems.isEmpty {
                problem = "Not converted (the M4A is still there):\n" + problems.joined(separator: "\n")
            }
        }
    }

    private func show(_ message: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { status = message }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            withAnimation(.easeOut(duration: 0.3)) { status = nil }
        }
    }
}
