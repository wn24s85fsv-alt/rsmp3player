import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Spring with overshoot for the dropdown "plop".
private let plop = Animation.spring(response: 0.38, dampingFraction: 0.58)

struct SettingsView: View {
    @EnvironmentObject private var themes: ThemeStore
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var eq: EqualizerStore
    @EnvironmentObject private var updater: Updater
    @Environment(\.dismiss) private var dismiss
    @State private var themesOpen = false
    @State private var updatesOpen = false
    @State private var mp4Open = false
    @State private var showCrossfade = false
    @EnvironmentObject private var crossfade: CrossfadeSettings

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Updates (dropdown)
                    VStack(spacing: 0) {
                        Button {
                            withAnimation(plop) { updatesOpen.toggle() }
                        } label: {
                            SettingsRow(icon: "arrow.down.circle", title: "Updates", value: updater.summary) {
                                HStack(spacing: 8) {
                                    if updater.updateAvailable {
                                        Circle().fill(Color.red).frame(width: 8, height: 8)
                                    }
                                    Image(systemName: "chevron.down")
                                        .font(.footnote.weight(.semibold))
                                        .rotationEffect(.degrees(updatesOpen ? 180 : 0))
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        if updatesOpen {
                            UpdateDropdown()
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.6, anchor: .top).combined(with: .opacity),
                                    removal: .scale(scale: 0.9, anchor: .top).combined(with: .opacity)))
                        }
                    }
                    .themedSurface(cornerRadius: 20)

                    // Themes (dropdown)
                    VStack(spacing: 0) {
                        Button {
                            withAnimation(plop) { themesOpen.toggle() }
                        } label: {
                            SettingsRow(icon: "paintpalette", title: "Themes", value: themes.theme.name) {
                                Image(systemName: "chevron.down")
                                    .font(.footnote.weight(.semibold))
                                    .rotationEffect(.degrees(themesOpen ? 180 : 0))
                            }
                        }
                        .buttonStyle(.plain)

                        if themesOpen {
                            ThemeDropdown()
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.6, anchor: .top).combined(with: .opacity),
                                    removal: .scale(scale: 0.9, anchor: .top).combined(with: .opacity)))
                        }
                    }
                    .themedSurface(cornerRadius: 20)

                    // Equalizer
                    NavigationLink {
                        EqualizerView()
                    } label: {
                        SettingsRow(icon: "slider.vertical.3", title: "Equalizer", value: eq.summary) {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain)
                    .themedSurface(cornerRadius: 20)

                    // Crossfade (pop-up)
                    Button { showCrossfade = true } label: {
                        SettingsRow(icon: "arrow.left.arrow.right", title: "Crossfade", value: crossfade.summary) {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain)
                    .themedSurface(cornerRadius: 20)

                    SlowedSection()
                    LevelingSection()
                    SleepTimerSection()
                    ResumeSection()
                    PlaybackSection()

                    // MP4 (hidden video player)
                    VStack(spacing: 0) {
                        Button {
                            withAnimation(plop) { mp4Open.toggle() }
                        } label: {
                            SettingsRow(icon: "film", title: "MP4", value: "") {
                                Image(systemName: "chevron.down")
                                    .font(.footnote.weight(.semibold))
                                    .rotationEffect(.degrees(mp4Open ? 180 : 0))
                            }
                        }
                        .buttonStyle(.plain)

                        if mp4Open {
                            VStack(alignment: .leading, spacing: 12) {
                                Divider().opacity(0.4)
                                Button {
                                    Importer.shared.present(types: [.movie, .mpeg4Movie, .quickTimeMovie, .video]) { urls in
                                        guard let url = urls.first else { return }
                                        player.pause()
                                        // let the file picker finish closing first
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                            VideoPresenter.play(url)
                                        }
                                    }
                                } label: {
                                    Label("Choose a video", systemImage: "folder")
                                        .font(.body.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(Color.white.opacity(0.12),
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(16)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.6, anchor: .top).combined(with: .opacity),
                                removal: .scale(scale: 0.9, anchor: .top).combined(with: .opacity)))
                        }
                    }
                    .themedSurface(cornerRadius: 20)

                    Text(player.versionText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
                .padding(16)
            }
            .background(ThemeBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showCrossfade) { CrossfadeSheet() }
    }
}

struct SettingsRow<Accessory: View>: View {
    let icon: String
    let title: String
    let value: String
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .frame(width: 24)
            Text(title).font(.body.weight(.semibold))
            Spacer()
            Text(value).foregroundStyle(.secondary)
            accessory().foregroundStyle(.secondary)
        }
        .padding(16)
        .contentShape(Rectangle())
    }
}

// MARK: - Update dropdown

private struct UpdateDropdown: View {
    @EnvironmentObject private var updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().opacity(0.4)

            HStack {
                Text("Installed")
                Spacer()
                Text("\(updater.currentVersion) (Build \(updater.currentBuild))").foregroundStyle(.secondary)
            }
            .font(.subheadline)

            switch updater.state {
            case .available(let build, let version):
                HStack {
                    Text("Available")
                    Spacer()
                    Text("\(version) (Build \(build))").foregroundStyle(.secondary)
                }
                .font(.subheadline)
                Button {
                    updater.install()
                } label: {
                    Label("Install update", systemImage: "arrow.down.to.line")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                Text("iOS asks to install, then the app closes and updates. Your music and settings stay.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .upToDate:
                Label("You have the latest version.", systemImage: "checkmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .notConfigured:
                Text("One-tap updates aren't set up yet. Add the signing secrets to the GitHub repo to turn them on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .failed:
                Text("Couldn't reach the update server. Check your connection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .idle, .checking:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Checking for updates…").font(.subheadline).foregroundStyle(.secondary)
                }
            }

            Button {
                Task { await updater.check() }
            } label: {
                Label("Check now", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .disabled(updater.state == .checking)

            NavigationLink {
                UpdateLogView()
            } label: {
                Label("Update log", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .padding(.leading, 36)
        .animation(plop, value: updater.state)
    }
}

// MARK: - Theme dropdown

private struct ThemeDropdown: View {
    @EnvironmentObject private var themes: ThemeStore

    var body: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.4)
            ForEach(AppTheme.allCases) { theme in
                Button {
                    withAnimation(plop) { themes.theme = theme }
                } label: {
                    HStack {
                        Text(theme.name)
                        Spacer()
                        if themes.theme == theme {
                            Image(systemName: "checkmark")
                                .font(.footnote.weight(.bold))
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.leading, 36)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if themes.theme == .liquidGlass {
                GlassColorPicker()
                    .transition(.scale(scale: 0.7, anchor: .top).combined(with: .opacity))
            }
            if themes.theme == .image {
                BackgroundImagePicker()
                    .transition(.scale(scale: 0.7, anchor: .top).combined(with: .opacity))
            }
        }
    }
}

private struct GlassColorPicker: View {
    @EnvironmentObject private var themes: ThemeStore
    @State private var hexInput = ""
    @State private var hexError = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Divider().opacity(0.4)
            Text("Glass color").font(.subheadline.weight(.semibold))

            LazyVGrid(columns: columns, spacing: 10) {
                // No tint
                swatch(selected: themes.glassTintHex == nil) {
                    ZStack {
                        Circle().stroke(Color.secondary, lineWidth: 1.5)
                        Image(systemName: "slash.circle").foregroundStyle(.secondary)
                    }
                } action: { themes.glassTintHex = nil }

                ForEach(ThemeStore.glassPresets, id: \.hex) { preset in
                    swatch(selected: themes.glassTintHex == preset.hex) {
                        Circle().fill(Color(hex: preset.hex) ?? .white)
                    } action: { themes.glassTintHex = preset.hex }
                }
            }

            ColorPicker("Custom color",
                        selection: Binding(get: { themes.glassTint ?? .white },
                                           set: { if let hex = $0.hexString { themes.glassTintHex = hex } }),
                        supportsOpacity: false)
                .font(.subheadline)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text("#").foregroundStyle(.secondary)
                    TextField("CF6B55", text: $hexInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .submitLabel(.done)
                        .onSubmit(applyHex)
                        .onChange(of: hexInput) { _, _ in hexError = false }
                    Button("Apply", action: applyHex)
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                if hexError {
                    Text("Enter a 6-digit hex code like CF6B55.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(16)
        .onAppear { hexInput = themes.glassTintHex ?? "" }
        .onChange(of: themes.glassTintHex) { _, hex in hexInput = hex ?? "" }
    }

    private func applyHex() {
        if themes.setGlassTint(hex: hexInput) {
            hexInput = themes.glassTintHex ?? ""
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        } else {
            hexError = true
        }
    }

    private func swatch<Content: View>(selected: Bool,
                                       @ViewBuilder content: () -> Content,
                                       action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(plop) { action() }
        } label: {
            content()
                .frame(width: 32, height: 32)
                .padding(3)
                .overlay(Circle().stroke(Color.primary, lineWidth: selected ? 2 : 0))
                .scaleEffect(selected ? 1.08 : 1)
        }
        .buttonStyle(.plain)
    }
}

private struct BackgroundImagePicker: View {
    @EnvironmentObject private var themes: ThemeStore
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().opacity(0.4)
            HStack(spacing: 10) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Button {
                    Importer.shared.present(types: [.image]) { urls in
                        if let url = urls.first { themes.setBackground(url: url) }
                    }
                } label: {
                    Label("Files", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .buttonStyle(.plain)
            .font(.subheadline.weight(.semibold))

            if let image = themes.backgroundImage {
                // Preview: the picture is clipped to its box and can't catch taps meant for the buttons above
                Color.clear
                    .frame(height: 160)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .allowsHitTesting(false)
            }
        }
        .padding(16)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    themes.setBackground(data: data)
                }
            }
        }
    }
}


// MARK: - Reusable dropdown card

private struct DropdownCard<Content: View>: View {
    let icon: String
    let title: String
    let value: String
    @ViewBuilder let content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(plop) { open.toggle() }
            } label: {
                SettingsRow(icon: icon, title: title, value: value) {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
            }
            .buttonStyle(.plain)

            if open {
                VStack(alignment: .leading, spacing: 14) {
                    Divider().opacity(0.4)
                    content()
                }
                .padding(16)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.6, anchor: .top).combined(with: .opacity),
                    removal: .scale(scale: 0.9, anchor: .top).combined(with: .opacity)))
            }
        }
        .themedSurface(cornerRadius: 20)
    }
}

/// Rounded option button used inside the dropdowns.
private struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            withAnimation(plop) { action() }
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .bold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.white.opacity(selected ? 0.18 : 0.07),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(selected ? 0.8 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Slowed + reverb

private struct SlowedSection: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        SlowedContent(settings: player.settings)
    }
}

private struct SlowedContent: View {
    @ObservedObject var settings: PlaybackSettings

    var body: some View {
        DropdownCard(icon: "tortoise", title: "Slowed + reverb", value: settings.slowedSummary) {
            Toggle("On", isOn: $settings.slowed).font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                Chip(title: "Slowed", selected: settings.slowed && abs(settings.speed - 0.85) < 0.001 && settings.reverb < 0.01) {
                    settings.applyPreset(speed: 0.85, reverb: 0)
                }
                Chip(title: "Slowed + reverb", selected: settings.slowed && abs(settings.speed - 0.85) < 0.001 && abs(settings.reverb - 0.5) < 0.001) {
                    settings.applyPreset(speed: 0.85, reverb: 0.5)
                }
                Chip(title: "Sped up", selected: settings.slowed && abs(settings.speed - 1.2) < 0.001) {
                    settings.applyPreset(speed: 1.2, reverb: 0)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Speed").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(String(format: "%.2f×", settings.speed)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Slider(value: $settings.speed, in: 0.7...1.25, step: 0.01)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Reverb").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int((settings.reverb * 100).rounded())) %").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Slider(value: $settings.reverb, in: 0...1, step: 0.01)
            }
            .disabled(!settings.slowed)
            .opacity(settings.slowed ? 1 : 0.4)

            Text("Slower speeds also make voices deeper, like the classic slowed edits.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Volume leveling

private struct LevelingSection: View {
    @EnvironmentObject private var player: Player
    var body: some View { LevelingContent(settings: player.settings) }
}

private struct LevelingContent: View {
    @ObservedObject var settings: PlaybackSettings

    var body: some View {
        DropdownCard(icon: "speaker.wave.2", title: "Volume leveling",
                     value: settings.leveling ? settings.levelMode.name : "Off") {
            Toggle("On", isOn: $settings.leveling).font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                ForEach(PlaybackSettings.LevelMode.allCases) { mode in
                    Chip(title: mode.name, selected: settings.leveling && settings.levelMode == mode) {
                        settings.levelMode = mode
                        settings.leveling = true
                    }
                }
            }
            Text("Each song is measured once, then quiet and loud songs play at the same volume.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Sleep timer

private struct SleepTimerSection: View {
    @EnvironmentObject private var player: Player
    private let options = [5, 15, 30, 45, 60]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            DropdownCard(icon: "moon", title: "Sleep timer", value: summary) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(options, id: \.self) { minutes in
                        Chip(title: "\(minutes) min", selected: false) { player.setSleepTimer(minutes: minutes) }
                    }
                    Chip(title: "End of song", selected: player.sleepAtEndOfSong) { player.setSleepAtEndOfSong() }
                }
                Chip(title: "Off", selected: player.sleepEnd == nil && !player.sleepAtEndOfSong) {
                    player.setSleepTimer(minutes: nil)
                }
                Text("The music fades out over the last 10 seconds, then pauses.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var summary: String {
        if player.sleepAtEndOfSong { return "End of song" }
        guard let end = player.sleepEnd else { return "Off" }
        let s = max(0, Int(end.timeIntervalSinceNow))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Resume

private struct ResumeSection: View {
    @EnvironmentObject private var player: Player
    var body: some View { ResumeContent(settings: player.settings) }
}

private struct ResumeContent: View {
    @ObservedObject var settings: PlaybackSettings

    var body: some View {
        DropdownCard(icon: "play.circle", title: "Resume", value: settings.resume ? "On" : "Off") {
            Toggle("Resume last song", isOn: $settings.resume).font(.subheadline.weight(.semibold))
            Toggle("Auto-play on launch", isOn: $settings.autoPlay).font(.subheadline.weight(.semibold))
                .disabled(!settings.resume)
                .opacity(settings.resume ? 1 : 0.4)
            Text("When you open the app, your last song is ready exactly where you stopped.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}


// MARK: - Playback

private struct PlaybackSection: View {
    @EnvironmentObject private var player: Player
    var body: some View { PlaybackContent(settings: player.settings) }
}

private struct PlaybackContent: View {
    @ObservedObject var settings: PlaybackSettings

    private var summary: String {
        let on = [settings.gapless, settings.smoothPause, settings.smartShuffle, settings.headphoneAutoPlay].filter { $0 }.count
        return on == 0 ? "Off" : "\(on) on"
    }

    var body: some View {
        DropdownCard(icon: "slider.horizontal.3", title: "Playback", value: summary) {
            option("Gapless playback", "Songs flow into each other with no gap. Used when crossfade is off.", $settings.gapless)
            option("Smooth pause", "Pause and play fade out and in instead of cutting hard.", $settings.smoothPause)
            option("Smart shuffle", "Shuffle plays songs you love more often and songs you skip less.", $settings.smartShuffle)
            option("Auto-play with headphones", "Connect AirPods or headphones and your music continues.", $settings.headphoneAutoPlay)

            VStack(alignment: .leading, spacing: 4) {
                Label("Heart from the lock screen", systemImage: "heart.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                Text("iOS no longer shows a heart on the lock screen player. Instead, say \"Hey Siri, heart this song in RSMP3\", or set your Action Button (Settings › Action Button › Shortcut) or Back Tap to \"Heart song\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func option(_ title: String, _ detail: String, _ value: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: value).font(.subheadline.weight(.semibold))
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}
