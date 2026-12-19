import AppKit
import WebKit

private final class MenuWindow: NSWindow {
  override var canBecomeKey: Bool { true }
}

private final class Page: WKWebView {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@main
@MainActor
final class NidoUI: NSObject, NSApplicationDelegate, NSWindowDelegate, WKURLSchemeHandler,
  WKScriptMessageHandlerWithReply, WKNavigationDelegate
{
  private let home = URL(string: "clips://local/index.html")!
  private lazy var pipe = Channel(input: .standardInput, output: .standardOutput)
  private var window: NSWindow?
  private var page: WKWebView!
  private var wide = false
  private var anchor = NSPoint.zero
  private var previousApp: NSRunningApplication?
  private var releaseTimer: Timer?
  private var lastResign = Date.distantPast
  private var folder: URL!
  private var library = Library()
  private var generation: Int?
  private var sequence = 0
  private var pending: [Int: (Message) -> Void] = [:]

  func applicationDidFinishLaunching(_ notification: Notification) {
    pipe.disconnected = { NSApp.terminate(nil) }
    pipe.receive = { [weak self] message in self?.receive(message) }
  }

  private func receive(_ message: Message) {
    switch message.action {
    case "open":
      generation = message.request
      guard let path = message.folder, let x = message.x, let y = message.y else { return }
      anchor = NSPoint(x: x, y: y)
      folder = URL(fileURLWithPath: path, isDirectory: true)
      if let window {
        if wide {
          window.deminiaturize(nil)
          NSApp.activate()
          window.makeKeyAndOrderFront(nil)
        } else {
          window.close()
        }
        return
      }
      if Date().timeIntervalSince(lastResign) < 0.20 {
        scheduleRelease()
        return
      }
      if let pid = message.owner, pid != getpid() {
        previousApp = NSRunningApplication(processIdentifier: pid)
      }
      present(expanded: false)
    case "changed":
      if window != nil {
        page.evaluateJavaScript("window.dispatchEvent(new Event('clips-changed'))")
      }
    case "reply":
      if let number = message.request { pending.removeValue(forKey: number)?(message) }
    default: break
    }
  }

  private func createPage() {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.setURLSchemeHandler(self, forURLScheme: "clips")
    config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "clips")
    page = Page(frame: .zero, configuration: config)
    page.navigationDelegate = self
    page.underPageBackgroundColor = NSColor(red: 0.065, green: 0.085, blue: 0.124, alpha: 1)
    page.load(URLRequest(url: home))
  }

  private func present(expanded: Bool) {
    let switching = window != nil
    window?.delegate = nil
    window?.contentView = nil
    window?.close()
    releaseTimer?.invalidate()
    if page == nil { createPage() }
    let screen = NSScreen.screens.first { NSMouseInRect(anchor, $0.frame, false) } ?? NSScreen.main
    let available = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
    wide = expanded
    let next: NSWindow
    if wide {
      let size = NSSize(
        width: min(1150, available.width - 48), height: min(750, available.height - 56))
      next = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
        defer: false)
      next.title = "Nido · Library"
      next.collectionBehavior = [.fullScreenPrimary]
      next.contentMinSize = NSSize(width: 790, height: 485)
      next.center()
      next.setFrameAutosaveName("NidoLibrary")
    } else {
      let height = min(588, available.height - 18)
      let x = max(available.minX + 7, min(anchor.x - 215, available.maxX - 437))
      let y = available.maxY - height - 7
      next = MenuWindow(
        contentRect: NSRect(x: x, y: y, width: 430, height: height),
        styleMask: .borderless, backing: .buffered, defer: false)
      next.title = "Nido"
      next.level = .popUpMenu
      next.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
      next.isOpaque = false
      next.backgroundColor = .clear
      next.hasShadow = true
    }
    next.isReleasedWhenClosed = false
    next.appearance = NSAppearance(named: .darkAqua)
    next.contentView = page
    page.wantsLayer = true
    page.layer?.cornerRadius = wide ? 0 : 16
    page.layer?.masksToBounds = true
    window = next
    next.delegate = self
    NSApp.activate()
    next.makeKeyAndOrderFront(nil)
    next.makeFirstResponder(page)
    if !switching { page.evaluateJavaScript("window.dispatchEvent(new Event('clips-open'))") }
  }

  func windowDidResignKey(_ notification: Notification) {
    if !wide, let window, window === notification.object as? NSWindow {
      lastResign = Date()
      window.close()
    }
  }

  func windowWillClose(_ notification: Notification) {
    window?.delegate = nil
    window?.contentView = nil
    window = nil
    scheduleRelease()
  }

  private func scheduleRelease() {
    releaseTimer?.invalidate()
    releaseTimer = Timer.scheduledTimer(
      timeInterval: 1.5, target: self,
      selector: #selector(releaseInterface), userInfo: nil, repeats: false)
  }

  @objc private func releaseInterface() {
    guard window == nil else { return }
    if !pending.isEmpty {
      scheduleRelease()
      return
    }
    // A private in-memory draft survives accidental dismissal. A new open
    // invalidates the idle message, even if it is already in transit.
    page.evaluateJavaScript("Boolean(document.querySelector('.editor, .pending-draft'))") {
      [weak self] editing, _ in
      guard let self, self.window == nil, editing as? Bool != true else { return }
      self.pipe.send(Message(action: "idle", request: self.generation))
    }
  }

  @objc private func quit() { pipe.send(Message(action: "quit")) }

  private func dismiss() {
    window?.close()
    if let previousApp, !previousApp.isTerminated {
      NSApp.yieldActivation(to: previousApp)
      previousApp.activate(options: [])
    }
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    webView.load(URLRequest(url: home))
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(action.request.url == home ? .allow : .cancel)
  }

  // The local origin serves only the application bundle and indexed images.
  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    do {
      guard let url = task.request.url, url.host == "local" else { throw URLError(.badURL) }
      let bytes: Data
      let mime: String
      let files = [
        "/index.html": "text/html", "/app.js": "text/javascript",
        "/extern/bridge.mjs": "text/javascript", "/styles.css": "text/css",
        "/onza.svg": "image/svg+xml", "/nido.svg": "image/svg+xml",
      ]
      if let type = files[url.path] {
        bytes = try Data(contentsOf: Bundle.main.resourceURL!.appendingPathComponent(url.path))
        mime = type
      } else if url.path.hasPrefix("/image/") || url.path.hasPrefix("/thumb/") {
        bytes = try library.picture(
          url.lastPathComponent, folder: folder, thumbnail: url.path.hasPrefix("/thumb/"))
        mime = "image/png"
      } else {
        throw URLError(.resourceUnavailable)
      }
      task.didReceive(
        URLResponse(
          url: url, mimeType: mime, expectedContentLength: bytes.count,
          textEncodingName: mime == "image/png" ? nil : "utf-8"))
      task.didReceive(bytes)
      task.didFinish()
    } catch { task.didFailWithError(error) }
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage,
    replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
  ) {
    guard message.frameInfo.isMainFrame, message.frameInfo.request.url == home,
      let args = message.body as? [String: Any], let action = args["action"] as? String,
      let id = args["id"] as? String
    else {
      replyHandler(nil, "Invalid request.")
      return
    }
    if action == "quit" {
      quit()
      replyHandler(nil, nil)
      return
    }
    if action == "dismiss" {
      dismiss()
      replyHandler(nil, nil)
      return
    }
    if action == "expand" || action == "compact" { present(expanded: action == "expand") }
    sequence += 1
    let request = Message(
      action: ["expand", "compact"].contains(action) ? "read" : action,
      request: sequence, id: id, name: args["name"] as? String, body: args["body"] as? String,
      language: args["language"] as? String, limit: args["limit"] as? Int,
      project: args["project"] as? String, otherID: args["otherID"] as? String)
    pending[sequence] = { [weak self] response in
      guard let self else {
        replyHandler(nil, "The library has closed.")
        return
      }
      if let failure = response.failure {
        replyHandler(nil, failure)
        return
      }
      do {
        let index = self.folder.appendingPathComponent("clips.json")
        self.library =
          FileManager.default.fileExists(atPath: index.path)
          ? try JSONDecoder().decode(
            Library.self, from: Data(contentsOf: index, options: .mappedIfSafe))
          : Library()
        replyHandler(
          self.library.snapshot(
            blocked: response.blocked ?? false,
            notice: response.notice ?? "", wide: self.wide, quick: response.quick ?? false), nil)
        if action == "copy" && !self.wide { self.dismiss() }
      } catch {
        replyHandler(nil, "Nido couldn’t read the library on this Mac.")
      }
    }
    pipe.send(request)
  }

  static func main() {
    // This helper has no standalone mode. In particular, Finder must not
    // create a second UI without the menu app's input and output pipes.
    guard getppid() != 1 else { return }
    umask(0o077)
    let defaults = UserDefaults.standard
    var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    arguments["NSAutomaticQuoteSubstitutionEnabled"] = false
    arguments["NSAutomaticDashSubstitutionEnabled"] = false
    arguments["NSAutomaticTextReplacementEnabled"] = false
    defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    let app = NSApplication.shared
    let delegate = NidoUI()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    let menu = NSMenu()
    let edit = NSMenu(title: "Edit")
    for (title, action, key) in [
      ("Undo", "undo:", "z"), ("Cut", "cut:", "x"),
      ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
      ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
    }
    let application = NSMenu()
    application.addItem(
      withTitle: "Quit Nido", action: #selector(quit),
      keyEquivalent: "q")
    application.items.first?.target = delegate
    for submenu in [application, edit] {
      let item = NSMenuItem()
      menu.addItem(item)
      item.submenu = submenu
    }
    app.mainMenu = menu
    withExtendedLifetime(delegate) { app.run() }
  }
}
