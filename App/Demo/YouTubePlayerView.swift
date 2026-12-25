import SwiftUI
import UIKit
import WebKit
import WorkoutCore

/// YouTube's player for one video, in a web view. It starts muted and by itself.
/// It loads once, when created: to load again, give it a new `.id`.
struct YouTubePlayerView: UIViewRepresentable {
    let videoID: String
    let onReady: () -> Void
    let onProblem: (VideoProblem) -> Void

    /// How the app identifies itself to YouTube, which asks for the bundle ID written as a web address.
    private static let origin = "https://" + (Bundle.main.bundleIdentifier ?? "").lowercased()

    func makeCoordinator() -> Coordinator {
        Coordinator(ownHost: URL(string: Self.origin)?.host(), onReady: onReady, onProblem: onProblem)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsPictureInPictureMediaPlayback = false
        // Keeps cookies and files in memory only, gone with the player.
        configuration.websiteDataStore = .nonPersistent()
        // A page can only ask for a new window in answer to a tap. The coordinator relies on this.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.userContentController.add(
            WeakMessageHandler(target: context.coordinator),
            name: YouTubePlayerPage.messageHandler
        )

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        // See-through until the page paints, so the spinner behind it shows.
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.loadHTMLString(
            YouTubePlayerPage.html(videoID: videoID, origin: Self.origin),
            baseURL: URL(string: Self.origin)
        )
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: YouTubePlayerPage.messageHandler)
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
        // An empty page ends the video at once, even if the web view itself is freed a little later.
        webView.loadHTMLString("", baseURL: nil)
    }

    /// Passes the player's events on, and sends tapped links out of the app.
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        private let ownHost: String?
        private let onReady: () -> Void
        private let onProblem: (VideoProblem) -> Void

        init(ownHost: String?, onReady: @escaping () -> Void, onProblem: @escaping (VideoProblem) -> Void) {
            self.ownHost = ownHost
            self.onReady = onReady
            self.onProblem = onProblem
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "ready": onReady()
            case "offline": onProblem(.needsInternet)
            case "error": onProblem((body["code"] as? Int).map(VideoProblem.init(youTubeErrorCode:)) ?? .cantPlay)
            default: break
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            // No target frame means a new window: let it through to `createWebViewWith` below, which never makes one.
            // Frames inside the page are YouTube's own player.
            guard let frame = navigationAction.targetFrame, frame.isMainFrame else {
                decisionHandler(.allow)
                return
            }
            if navigationAction.navigationType == .linkActivated {
                openOutside(navigationAction.request.url)
                decisionHandler(.cancel)
            } else {
                let isOwnPage = ownHost != nil && navigationAction.request.url?.host() == ownHost
                decisionHandler(isOwnPage ? .allow : .cancel)
            }
        }

        /// The page wants a new window, for example after a tap on the YouTube logo.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            openOutside(navigationAction.request.url)
            return nil
        }

        /// iOS ended the web page's process, usually to free memory. The web view would stay blank.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            onProblem(.cantPlay)
        }

        /// Opens a web link in the YouTube app or Safari.
        private func openOutside(_ url: URL?) {
            guard let url, ["http", "https"].contains(url.scheme?.lowercased()) else { return }
            UIApplication.shared.open(url)
        }
    }
}

/// A web view holds its message handler strongly. This one points back weakly, so the web view can't keep
/// the coordinator alive.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?

    init(target: any WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
