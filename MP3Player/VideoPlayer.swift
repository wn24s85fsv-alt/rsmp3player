import SwiftUI
import AVKit
import UIKit

/// iPhone: portrait-only, except while a video is open.
/// iPad: any orientation, except while a video is open (then landscape).
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .portrait
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if Self.isPad && Self.orientationLock == .portrait { return .all }
        return Self.orientationLock
    }
}

@MainActor
enum Orientation {
    static func set(_ mask: UIInterfaceOrientationMask, rotateTo target: UIInterfaceOrientationMask) {
        AppDelegate.orientationLock = mask
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                var vc = window.rootViewController
                while let current = vc {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    vc = current.presentedViewController
                }
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { _ in }
        }
    }

    static var topViewController: UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// Apple's full video player (scrubbing, AirPlay, Picture in Picture), always in landscape.
final class LandscapePlayerController: AVPlayerViewController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        player?.play()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed {
            player?.pause()
            Orientation.set(.portrait, rotateTo: AppDelegate.isPad ? .all : .portrait)
        }
    }
}

@MainActor
enum VideoPresenter {
    static func play(_ url: URL) {
        guard let top = Orientation.topViewController else { return }
        try? AVAudioSession.sharedInstance().setActive(true)

        let controller = LandscapePlayerController()
        controller.player = AVPlayer(url: url)
        controller.modalPresentationStyle = .fullScreen
        controller.allowsPictureInPicturePlayback = true

        Orientation.set(.landscape, rotateTo: .landscapeRight)
        top.present(controller, animated: true)
    }
}
