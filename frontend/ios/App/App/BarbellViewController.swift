import Capacitor
import UIKit
import WebKit

/**
 * The Capacitor bridge controller, with the two things that make launch reliable.
 *
 * 1. Capacitor's injected bridge asks the native side whether its Cookies and Http plugins are on
 *    through window.prompt(), a blocking call made before the page has drawn anything. On iOS 27
 *    WebKit can hold that dialog back until something is drawn, so launch sat on a black screen
 *    for half a minute or more. Barbell uses neither plugin: the answer is always "false", and a
 *    script that runs ahead of the bridge says so without leaving the page.
 *
 * 2. The launch screen stays up until the app reports its first frame (Shell.ready), so there is
 *    no black gap between the two. A timeout takes it down regardless: nothing may trap the user
 *    behind a logo.
 */
@objc(BarbellViewController)
class BarbellViewController: CAPBridgeViewController {

    private static let coverTimeout: TimeInterval = 12
    private var cover: UIView?

    private static let answerPluginQueries = """
    (function () {
      var ask = window.prompt;
      window.prompt = function (message) {
        try {
          var type = JSON.parse(message).type;
          if (type === 'CapacitorCookies.isEnabled' || type === 'CapacitorHttp') return 'false';
        } catch (e) {}
        return ask.apply(window, arguments);
      };
    })();
    """

    // Capacitor calls this with the content controller already in the configuration and before it
    // adds its own user scripts, so ours is first in line. (Do not reorder them afterwards:
    // `userScripts` is a live view, and re-adding while reading it never ends.)
    override func webView(with frame: CGRect, configuration: WKWebViewConfiguration) -> WKWebView {
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.answerPluginQueries, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        return super.webView(with: frame, configuration: configuration)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let launch = UIStoryboard(name: "LaunchScreen", bundle: nil).instantiateInitialViewController()?.view else { return }
        launch.frame = view.bounds
        launch.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        launch.isUserInteractionEnabled = false
        launch.isAccessibilityElement = false
        view.addSubview(launch)
        cover = launch
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.coverTimeout) { [weak self] in self?.uncover() }
    }

    func uncover() {
        guard let launch = cover else { return }
        cover = nil
        UIView.animate(withDuration: 0.14, animations: { launch.alpha = 0 }, completion: { _ in launch.removeFromSuperview() })
    }
}
