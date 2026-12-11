import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var player: Player
    @Environment(\.scenePhase) private var scenePhase
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            Group {
                if player.tracks.isEmpty {
                    ContentUnavailableView(
                        "Keine Musik",
                        systemImage: "music.note",
                        description: Text("Tippe auf +, oder lege MP3s in der Dateien-App unter „Auf meinem iPhone › MP3 Player“ ab.")
                    )
                } else {
                    List {
                        ForEach(player.tracks) { track in
                            Button { player.play(track) } label: {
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
                        .onDelete(perform: player.delete)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Musik")
            .toolbar {
                Button { showImporter = true } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $showImporter) {
                DocumentPicker { urls in
                    showImporter = false
                    if urls.isEmpty {
                        player.alertMessage = "Keine Datei erhalten."
                    } else {
                        player.importFiles(urls)
                    }
                } onCancel: {
                    showImporter = false
                }
                .ignoresSafeArea()
            }
            .alert("Import",
                   isPresented: Binding(get: { player.alertMessage != nil },
                                        set: { if !$0 { player.alertMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(player.alertMessage ?? "")
            }
            .safeAreaInset(edge: .bottom) {
                if player.current != nil { PlayerBar() }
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

/// Classic UIKit document picker in import mode (asCopy): iOS hands over a local copy,
/// which works reliably in sideloaded apps.
struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick, onCancel: onCancel) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .mp3, .item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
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
