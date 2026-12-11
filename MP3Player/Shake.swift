import SwiftUI
import UIKit

extension Notification.Name {
    static let deviceDidShake = Notification.Name("deviceDidShake")
}

extension UIWindow {
    /// Forwards the system shake gesture to SwiftUI.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}

extension View {
    func onShake(perform action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in action() }
    }
}

/// "welcome back." intro: blurred app behind, text fades in and out, then the app appears.
struct WelcomeOverlay: View {
    @Binding var isShowing: Bool
    @State private var textOpacity = 0.0
    @State private var textScale = 0.97

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            Text("welcome back.")
                .font(.system(size: 34, weight: .light, design: .serif))
                .italic()
                .tracking(1.5)
                .foregroundStyle(.white)
                .opacity(textOpacity)
                .scaleEffect(textScale)
        }
        .ignoresSafeArea()
        .allowsHitTesting(isShowing)
        .task {
            withAnimation(.easeInOut(duration: 1.1)) {
                textOpacity = 1
                textScale = 1
            }
            try? await Task.sleep(nanoseconds: 1_900_000_000)
            withAnimation(.easeInOut(duration: 1.0)) {
                textOpacity = 0
                textScale = 1.02
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            withAnimation(.easeInOut(duration: 0.8)) { isShowing = false }
        }
    }
}
