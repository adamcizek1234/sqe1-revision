import AppKit
import CryptoKit
import WebKit

// The app is a thin window around index.html. Updates replace index.html only, are signed, and are
// kept in Application Support; the copy inside the app is the fallback.

let info = Bundle.main.infoDictionary ?? [:]
let feed = ProcessInfo.processInfo.environment["SQE_FEED"].flatMap(URL.init) ?? URL(string: info["SQEFeed"] as! String)!
let repliesURL = ProcessInfo.processInfo.environment["SQE_REPLIES"].flatMap(URL.init) ?? URL(string: info["SQEReplies"] as! String)!
let publicKey = try! Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: info["SQEPublicKey"] as! String)!)
let shell = info["SQEShell"] as! Int
let bundledBuild = Int(info["CFBundleVersion"] as! String)!
let support: URL = {
    let base = ProcessInfo.processInfo.environment["SQE_HOME"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SQE1 Revision")
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base
}()

struct Release: Codable {
    let build: Int, version: String, minShell: Int, sha256: String, signature: String
    /// Everything that matters is inside the signed text, so none of it can be swapped on its own.
    var signed: Data { Data("sqe1-revision\n\(build)\n\(version)\n\(minShell)\n\(sha256)".utf8) }
    func verifies(_ html: Data) -> Bool {
        guard let sig = Data(base64Encoded: signature), publicKey.isValidSignature(sig, for: signed) else { return false }
        return SHA256.hash(data: html).map { String(format: "%02x", $0) }.joined() == sha256
    }
}

/// The page to show: a verified download if it is newer than the copy in the app.
final class Content {
    let folder = support.appendingPathComponent("Update")
    private(set) var html = Data(), build = 0, version = ""
    init() { load() }
    func load() {
        if let meta = try? Data(contentsOf: folder.appendingPathComponent("update.json")),
           let r = try? JSONDecoder().decode(Release.self, from: meta), r.build > bundledBuild, r.minShell <= shell,
           let page = try? Data(contentsOf: folder.appendingPathComponent("index-\(r.build).html")), r.verifies(page) {
            (html, build, version) = (page, r.build, r.version)
        } else {
            html = (try? Data(contentsOf: Bundle.main.url(forResource: "index", withExtension: "html")!)) ?? Data()
            (build, version) = (bundledBuild, info["CFBundleShortVersionString"] as! String)
        }
    }
    func install(_ r: Release, meta: Data, page: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try page.write(to: folder.appendingPathComponent("index-\(r.build).html"), options: .atomic)
        try meta.write(to: folder.appendingPathComponent("update.json"), options: .atomic)
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where f.hasPrefix("index-") && f != "index-\(r.build).html" {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(f))
        }
    }
}

/// Serves the page from a fixed address so saved progress always belongs to the same place.
final class PageServer: NSObject, WKURLSchemeHandler {
    let content: Content
    init(_ c: Content) { content = c }
    func webView(_ w: WKWebView, start task: WKURLSchemeTask) {
        let url = task.request.url!, found = url.path == "/" || url.path == "/index.html"
        let body = found ? content.html : Data()
        task.didReceive(HTTPURLResponse(url: url, statusCode: found ? 200 : 404, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/html; charset=utf-8", "Content-Length": "\(body.count)", "Cache-Control": "no-store"])!)
        task.didReceive(body); task.didFinish()
    }
    func webView(_ w: WKWebView, stop task: WKURLSchemeTask) {}
}

/// Progress lives in progress.json as well as the web view's own storage, so clearing web data can't lose it.
final class Progress: NSObject, WKScriptMessageHandler {
    let file = support.appendingPathComponent("progress.json")
    private var values: [String: String]
    override init() {
        values = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:]
        if values.isEmpty, FileManager.default.fileExists(atPath: file.path) {   // unreadable: keep it for recovery
            try? FileManager.default.copyItem(at: file, to: support.appendingPathComponent("progress-damaged-\(Int(Date().timeIntervalSince1970)).json"))
        }
    }
    func script(version: String) -> WKUserScript {
        let json = String(data: try! JSONEncoder().encode(values), encoding: .utf8)!.replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return WKUserScript(source: """
        (() => {
          window.sqeApp = true; window.sqeShell = \(shell); window.sqeVersion = "\(version)";
          const saved = \(json), set = Storage.prototype.setItem;
          for (const k in saved) if (localStorage.getItem(k) === null) set.call(localStorage, k, saved[k]);
          Storage.prototype.setItem = function (k, v) { set.call(this, k, v); if (this === localStorage) webkit.messageHandlers.save.postMessage([String(k), String(v)]); };
        })();
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, m.frameInfo.securityOrigin.protocol == "sqe", let p = m.body as? [String], p.count == 2, p[0].hasPrefix("sqe1:") else { return }
        values[p[0]] = p[1]
        try? JSONEncoder().encode(values).write(to: file, options: .atomic)
    }
}

final class App: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    let content = Content(), progress = Progress()
    var window: NSWindow!, web: WKWebView!, waiting: Release?, busy = false, launched = false
    let button = NSButton(title: "Update ready: reload", target: nil, action: #selector(applyUpdate))

    func applicationDidFinishLaunching(_ n: Notification) {
        makeMenu()
        let conf = WKWebViewConfiguration()
        conf.setURLSchemeHandler(PageServer(content), forURLScheme: "sqe")
        conf.userContentController.add(progress, name: "save")
        web = WKWebView(frame: .zero, configuration: conf)
        web.navigationDelegate = self; web.uiDelegate = self
        web.setValue(false, forKey: "drawsBackground")

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "SQE1 Revision"; window.minSize = NSSize(width: 400, height: 520); window.contentView = web
        window.isReleasedWhenClosed = false; window.center(); window.setFrameAutosaveName("main")
        button.target = self; button.bezelStyle = .rounded; button.controlSize = .small; button.sizeToFit()
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: button.frame.width + 12, height: 28))
        button.setFrameOrigin(NSPoint(x: 0, y: (28 - button.frame.height) / 2)); holder.addSubview(button)
        let bar = NSTitlebarAccessoryViewController(); bar.view = holder; bar.layoutAttribute = .trailing
        window.addTitlebarAccessoryViewController(bar); button.isHidden = true

        load(); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check(asked: false) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func load() {
        web.configuration.userContentController.removeAllUserScripts()
        web.configuration.userContentController.addUserScript(progress.script(version: content.version))
        web.load(URLRequest(url: URL(string: "sqe://app/")!))
    }

    // MARK: Updates
    @objc func checkNow() { check(asked: true) }
    func check(asked: Bool) {
        if busy { return }; busy = true
        Task { @MainActor in
            defer { busy = false }
            await syncFlags()
            do {
                let meta = try await fetch(feed, limit: 20_000), r = try JSONDecoder().decode(Release.self, from: meta)
                guard publicKey.isValidSignature(Data(base64Encoded: r.signature) ?? Data(), for: r.signed) else { throw Problem.badSignature }
                guard r.build > max(content.build, waiting?.build ?? 0) else {
                    if asked { waiting == nil ? tell("You're up to date", "Version \(content.version) is the latest.") : tell("Update ready", "Version \(waiting!.version) is downloaded. Press “Update ready: reload” at the top of the window.") }
                    return
                }
                guard r.minShell <= shell else {
                    let key = "offeredShell"
                    if asked || UserDefaults.standard.integer(forKey: key) < r.build { UserDefaults.standard.set(r.build, forKey: key); offerDownload(r.version) }
                    return
                }
                let page = try await fetch(feed.deletingLastPathComponent().appendingPathComponent("index.html"), limit: 20_000_000)
                guard r.verifies(page) else { throw Problem.badSignature }
                try content.install(r, meta: meta, page: page)
                waiting = r; button.isHidden = false
                if asked { tell("Update ready", "Version \(r.version) is downloaded. Press “Update ready: reload” at the top of the window. Your progress is kept.") }
            } catch {
                NSLog("Update check failed: \(error)")
                if asked { tell("Couldn't check for updates", error is Problem ? "The download didn't pass its security check, so it wasn't installed." : "Check your internet connection and try again.") }
            }
        }
    }
    enum Problem: Error { case badSignature, badResponse }
    func fetch(_ url: URL, limit: Int) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60))
        if !url.isFileURL, (response as? HTTPURLResponse)?.statusCode != 200 { throw Problem.badResponse }
        if data.count > limit { throw Problem.badResponse }
        return data
    }
    @objc func applyUpdate() { content.load(); waiting = nil; button.isHidden = true; load() }
    func offerDownload(_ version: String) {
        let a = NSAlert(); a.messageText = "Version \(version) needs a new copy of the app"
        a.informativeText = "Download it, then drag it into Applications to replace this one. Your progress is kept."
        a.addButton(withTitle: "Download"); a.addButton(withTitle: "Later")
        if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(URL(string: info["SQEPage"] as! String)!) }
    }
    func tell(_ title: String, _ text: String) { let a = NSAlert(); a.messageText = title; a.informativeText = text; a.runModal() }

    // MARK: Flagged questions: send new ones to the developer's private form, then fetch the replies
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { if !launched { launched = true; check(asked: false) } }
    struct Flag: Decodable { let ref: String, url: String, fields: [String: String] }
    func syncFlags() async {
        guard let raw = try? await page("return JSON.stringify(window.sqeFlags ? sqeFlags.pending() : [])") as? String,
              let flags = try? JSONDecoder().decode([Flag].self, from: Data(raw.utf8)) else { return }
        for f in flags {
            do { try await send(f); _ = try await page("sqeFlags.sent(ref)", ["ref": f.ref]) }
            catch { NSLog("Flag not sent, will retry: \(error)"); break }
        }
        if let data = try? await fetch(repliesURL, limit: 2_000_000), let text = String(data: data, encoding: .utf8) {
            _ = try? await page("if (window.sqeFlags) sqeFlags.replies(JSON.parse(text))", ["text": text])
        }
    }
    func page(_ js: String, _ args: [String: Any] = [:]) async throws -> Any? { try await web.callAsyncJavaScript(js, arguments: args, in: nil, contentWorld: .page) }
    func send(_ f: Flag) async throws {
        guard let u = URL(string: f.url), u.scheme == "https", u.host == "docs.google.com", u.path.hasPrefix("/forms/"), u.path.hasSuffix("/formResponse") else { throw Problem.badResponse }
        let ok = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var q = URLRequest(url: u, timeoutInterval: 30); q.httpMethod = "POST"
        q.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        q.httpBody = Data(f.fields.map { "\($0.key.addingPercentEncoding(withAllowedCharacters: ok)!)=\($0.value.addingPercentEncoding(withAllowedCharacters: ok)!)" }.joined(separator: "&").utf8)
        let (_, r) = try await URLSession.shared.data(for: q)
        guard (r as? HTTPURLResponse)?.statusCode == 200, r.url?.host == "docs.google.com", r.url?.path.hasSuffix("/formResponse") == true else { throw Problem.badResponse }
    }

    // MARK: Links open in the browser; the window only ever shows the app
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url else { return decisionHandler(.cancel) }
        if u.scheme == "sqe" { return decisionHandler(.allow) }
        if a.navigationType == .linkActivated, u.scheme == "https" { NSWorkspace.shared.open(u) }
        decisionHandler(.cancel)
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, u.scheme == "https" { NSWorkspace.shared.open(u) }; return nil
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }

    // MARK: Menus
    @objc func about() {
        NSApp.orderFrontStandardAboutPanel(options: [.applicationVersion: content.version, .version: "\(content.build)",
            .credits: NSAttributedString(string: "Independent study aid. Not affiliated with the SRA and not legal advice.", attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])])
    }
    @objc func bigger() { web.pageZoom = min(2, web.pageZoom + 0.1) }
    @objc func smaller() { web.pageZoom = max(0.6, web.pageZoom - 0.1) }
    @objc func actual() { web.pageZoom = 1 }
    func makeMenu() {
        let main = NSMenu()
        func menu(_ t: String, _ items: [NSMenuItem]) { let i = NSMenuItem(), m = NSMenu(title: t); items.forEach(m.addItem); i.submenu = m; main.addItem(i) }
        func item(_ t: String, _ s: Selector, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, mine: Bool = false) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: s, keyEquivalent: k); i.keyEquivalentModifierMask = mods; if mine { i.target = self }; return i
        }
        menu("SQE1 Revision", [item("About SQE1 Revision", #selector(about), mine: true), item("Check for Updates…", #selector(checkNow), mine: true), .separator(),
            item("Hide SQE1 Revision", #selector(NSApplication.hide(_:)), "h"), item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), .separator(),
            item("Quit SQE1 Revision", #selector(NSApplication.terminate(_:)), "q")])
        menu("Edit", [item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"), item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a")])
        menu("View", [item("Actual Size", #selector(actual), "0", mine: true), item("Zoom In", #selector(bigger), "+", mine: true), item("Zoom Out", #selector(smaller), "-", mine: true), .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])])
        menu("Window", [item("Minimise", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Close", #selector(NSWindow.performClose(_:)), "w")])
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared, delegate = App()
app.setActivationPolicy(.regular); app.delegate = delegate; app.run()
