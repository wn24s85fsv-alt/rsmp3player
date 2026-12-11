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
