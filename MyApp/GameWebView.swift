import SwiftUI
import WebKit
import UniformTypeIdentifiers

/// Serves the bundled web game under `ringcraft://game/…`.
/// A custom scheme (instead of file://) gives the page a stable origin, so `localStorage` persists,
/// `fetch` works for the voice pack, and the game's `http(s)`/`ringcraft` protocol check passes.
final class GameSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "ringcraft"
    static let startURL = URL(string: "\(scheme)://game/index.html")!

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let fileURL = Self.bundleURL(for: url.path) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let mime = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let headers = [
                "Content-Type": mime,
                "Content-Length": String(data.count),
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-cache"
            ]
            guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
                urlSchemeTask.didFailWithError(URLError(.badServerResponse))
                return
            }
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } catch {
            urlSchemeTask.didFailWithError(error)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    /// Resolves a request path to a bundled file. Xcode may flatten resource folders, so fall back to a lookup by file name.
    private static func bundleURL(for requestPath: String) -> URL? {
        let relative = requestPath == "/" || requestPath.isEmpty ? "index.html" : String(requestPath.dropFirst())
        guard !relative.contains("..") else { return nil }
        if let root = Bundle.main.resourceURL {
            let direct = root.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: direct.path) { return direct }
            let inGame = root.appendingPathComponent("Game").appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: inGame.path) { return inGame }
        }
        let name = (relative as NSString).lastPathComponent as NSString
        return Bundle.main.url(forResource: name.deletingPathExtension, withExtension: name.pathExtension)
    }
}

/// Keeps navigation inside the game and sends anything external to the system browser.
final class GameNavigationDelegate: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        print("[web]", message.body)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if url.scheme == GameSchemeHandler.scheme || url.scheme == "about" { return .allow }
        if navigationAction.navigationType == .linkActivated {
            #if canImport(UIKit)
            await UIApplication.shared.open(url)
            #else
            NSWorkspace.shared.open(url)
            #endif
        }
        return .cancel
    }

    /// If the web content process is killed (memory pressure), reload the game instead of showing a blank view.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.load(URLRequest(url: GameSchemeHandler.startURL))
    }
}

private let gameBackground = (red: 0x14 / 255.0, green: 0x20 / 255.0, blue: 0x5E / 255.0)

@MainActor
private func makeGameWebView(navigationDelegate: GameNavigationDelegate) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(GameSchemeHandler(), forURLScheme: GameSchemeHandler.scheme)
    #if canImport(UIKit)
    config.allowsInlineMediaPlayback = true
    #endif
    config.mediaTypesRequiringUserActionForPlayback = []
    // Native audio output for the game's mix (WebAudio in the web view is silenced by the silent switch).
    config.userContentController.add(NativeAudioBridge(), name: NativeAudioBridge.handlerName)

    #if DEBUG
    // Forward the page's console output and errors to Xcode's console.
    config.userContentController.add(navigationDelegate, name: "log")
    config.userContentController.addUserScript(WKUserScript(source: """
    ['log','warn','error'].forEach(k=>{const o=console[k];console[k]=(...a)=>{try{webkit.messageHandlers.log.postMessage(k+': '+a.join(' '))}catch(e){}o.apply(console,a)}});
    addEventListener('error',e=>webkit.messageHandlers.log.postMessage('uncaught: '+e.message+' @'+e.lineno));
    addEventListener('unhandledrejection',e=>webkit.messageHandlers.log.postMessage('rejection: '+e.reason));
    """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    #endif

    let webView = WKWebView(frame: .zero, configuration: config)
    webView.navigationDelegate = navigationDelegate
    #if DEBUG
    webView.isInspectable = true
    #endif
    #if canImport(UIKit)
    let color = UIColor(red: gameBackground.red, green: gameBackground.green, blue: gameBackground.blue, alpha: 1)
    webView.isOpaque = true
    webView.backgroundColor = color
    webView.scrollView.backgroundColor = color
    webView.scrollView.contentInsetAdjustmentBehavior = .never
    webView.scrollView.bounces = false
    webView.scrollView.isScrollEnabled = false
    #endif
    webView.load(URLRequest(url: GameSchemeHandler.startURL))
    return webView
}

#if canImport(UIKit)
struct GameWebView: UIViewRepresentable {
    func makeCoordinator() -> GameNavigationDelegate { GameNavigationDelegate() }
    func makeUIView(context: Context) -> WKWebView { makeGameWebView(navigationDelegate: context.coordinator) }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#else
struct GameWebView: NSViewRepresentable {
    func makeCoordinator() -> GameNavigationDelegate { GameNavigationDelegate() }
    func makeNSView(context: Context) -> WKWebView { makeGameWebView(navigationDelegate: context.coordinator) }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#endif
