import AppKit
import WebKit

private final class NidoWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  var onDismiss: (() -> Void)?

  // Handle Escape before WebKit, even during startup or with a search field focused.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, event.keyCode == 53,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
      (firstResponder as? NSTextInputClient)?.hasMarkedText() != true,
      let onDismiss
    {
      onDismiss()
      return
    }
    super.sendEvent(event)
  }
}

private final class Page: WKWebView {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// Decode one image at a time without holding up window events or keeping a cache.
private actor PictureLoader {
  func load(_ url: URL, thumbnail: Bool) throws -> Data {
    try Task.checkCancellation()
    return try autoreleasepool { try Library.picture(at: url, thumbnail: thumbnail) }
  }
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
  private let pictures = PictureLoader()
  private var loads: [ObjectIdentifier: Task<Void, Never>] = [:]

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
          dismiss()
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
    let next: NidoWindow
    if wide {
      let size = NSSize(
        width: min(1150, available.width - 48), height: min(750, available.height - 56))
      next = NidoWindow(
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
      next = NidoWindow(
        contentRect: NSRect(x: x, y: y, width: 430, height: height),
        styleMask: .borderless, backing: .buffered, defer: false)
      next.title = "Nido"
      next.level = .popUpMenu
      next.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
      next.isOpaque = false
      next.backgroundColor = .clear
      next.hasShadow = true
    }
    next.onDismiss = { [weak self] in self?.dismiss() }
    next.animationBehavior = .none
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
    guard window === notification.object as? NSWindow else { return }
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
    let closing = generation
    page.evaluateJavaScript(
      "Boolean(document.querySelector('.editor, .pending-draft, .page-remove-project'))"
    ) {
      [weak self] editing, _ in
      guard let self, self.window == nil, self.generation == closing, editing as? Bool != true
      else { return }
      self.pipe.send(Message(action: "idle", request: closing))
    }
  }

  @objc private func quit() { pipe.send(Message(action: "quit")) }

  private func dismiss() {
    guard let window else { return }
    window.close()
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
      let files = [
        "/index.html": "text/html", "/app.js": "text/javascript",
        "/extern/bridge.mjs": "text/javascript", "/styles.css": "text/css",
        "/onza.svg": "image/svg+xml", "/nido.svg": "image/svg+xml",
      ]
      if let type = files[url.path] {
        let bytes = try Data(contentsOf: Bundle.main.resourceURL!.appendingPathComponent(url.path))
        respond(to: task, url: url, bytes: bytes, mime: type)
      } else if url.path.hasPrefix("/image/") || url.path.hasPrefix("/thumb/") {
        let file = try library.pictureURL(url.lastPathComponent, folder: folder)
        let key = ObjectIdentifier(task)
        loads[key] = Task { [weak self, pictures] in
          defer { self?.loads[key] = nil }
          do {
            let bytes = try await pictures.load(file, thumbnail: url.path.hasPrefix("/thumb/"))
            guard !Task.isCancelled, let self else { return }
            // The clip may have been deleted while its thumbnail was decoding.
            guard try self.library.pictureURL(url.lastPathComponent, folder: self.folder) == file
            else {
              throw URLError(.resourceUnavailable)
            }
            self.respond(to: task, url: url, bytes: bytes, mime: "image/png")
          } catch {
            if !Task.isCancelled { task.didFailWithError(error) }
          }
        }
      } else {
        throw URLError(.resourceUnavailable)
      }
    } catch { task.didFailWithError(error) }
  }

  private func respond(to task: WKURLSchemeTask, url: URL, bytes: Data, mime: String) {
    task.didReceive(
      URLResponse(
        url: url, mimeType: mime, expectedContentLength: bytes.count,
        textEncodingName: mime == "image/png" ? nil : "utf-8"))
    task.didReceive(bytes)
    task.didFinish()
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
    loads.removeValue(forKey: ObjectIdentifier(task))?.cancel()
  }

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
    pending[sequence] = { [weak self, weak source = window] response in
      guard let self else {
        replyHandler(nil, "The library has closed.")
        return
      }
      if let failure = response.failure {
        replyHandler(nil, failure)
        return
      }
      // Neither action mutates the library. A late reply must never close a new window.
      if action == "copy" || action == "open-link" {
        let current = source != nil && self.window === source
        if current && action == "copy" && !self.wide { self.dismiss() }
        replyHandler(current, nil)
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
