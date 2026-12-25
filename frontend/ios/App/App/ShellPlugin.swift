import Foundation
import Capacitor
import UIKit

/**
 * The few things the web app needs from iOS itself. JS side: src/lib/ios-shell.js.
 *
 * - setAppearance: the app has its own theme setting, but the status bar, the keyboard and system
 *   sheets follow the phone's. A dark app on a light phone had a black clock on a black screen.
 * - haptic: WebKit has no navigator.vibrate.
 * - ready: the page has drawn its first frame; the launch screen can go (BarbellViewController).
 */
@objc(ShellPlugin)
public class ShellPlugin: CAPPlugin {

    @objc func setAppearance(_ call: CAPPluginCall) {
        let theme = call.getString("theme") ?? "dark"
        DispatchQueue.main.async { [weak self] in
            guard let controller = self?.bridge?.viewController else { return call.resolve() }
            switch theme {
            case "light": controller.overrideUserInterfaceStyle = .light
            case "system": controller.overrideUserInterfaceStyle = .unspecified
            default: controller.overrideUserInterfaceStyle = .dark
            }
            // What shows behind the page while it rubber-bands or resizes: --bg of each theme.
            let background = UIColor { traits in
                traits.userInterfaceStyle == .light
                    ? UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
                    : .black
            }
            controller.view.backgroundColor = background
            self?.bridge?.webView?.backgroundColor = background
            self?.bridge?.webView?.scrollView.backgroundColor = background
            controller.setNeedsStatusBarAppearanceUpdate()
            call.resolve()
        }
    }

    @objc func ready(_ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            (self?.bridge?.viewController as? BarbellViewController)?.uncover()
            call.resolve()
        }
    }

    @objc func haptic(_ call: CAPPluginCall) {
        let kind = call.getString("kind") ?? "light"
        DispatchQueue.main.async {
            if kind == "success" {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            call.resolve()
        }
    }
}
