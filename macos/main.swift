import AppKit

@MainActor
final class ClipsApp: NSObject, NSApplicationDelegate {
  private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private var session: NativeSession!
  private var clipboard: Clipboard!
  private var blocked = false
  private var confirmation: Timer?

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Multiple builds must not watch the same pasteboard and overwrite one library.
    if let identifier = Bundle.main.bundleIdentifier,
      let existing = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        .first(where: { $0 != .current && !$0.isTerminated && $0.isFinishedLaunching })
    {
      if let url = existing.bundleURL {
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
      }
      NSApp.terminate(nil)
      return
    }
    do {
      let support = try FileManager.default.url(
        for: .applicationSupportDirectory,
        in: .userDomainMask, appropriateFor: nil, create: true)
      clipboard = try Clipboard(
        board: .general,
        folder: support.appendingPathComponent("Onza Clips", isDirectory: true))
    } catch {
      let alert = NSAlert()
      alert.messageText = "Nido couldn’t open your library."
      alert.informativeText = "Check the available storage on this Mac. Your data is still on disk."
      alert.runModal()
      NSApp.terminate(nil)
      return
    }
    session = NativeSession(clipboard: clipboard)
    session.statusChanged = { [weak self] in self?.updateStatus() }
    OzBindings.session = session
    status.button?.target = self
    status.button?.action = #selector(clicked)
    status.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    updateStatus()
    let timer = Timer(
      timeInterval: 0.18, target: self, selector: #selector(poll),
      userInfo: nil, repeats: true)
    timer.tolerance = 0.03
    RunLoop.main.add(timer, forMode: .common)
    if clipboard.library.paused && clipboard.library.recent.isEmpty
      && clipboard.library.saved.isEmpty
    {
      DispatchQueue.main.async { self.show() }
    }
  }

  private func updateStatus(recorded: Bool = false) {
    confirmation?.invalidate()
    blocked = clipboard.blocked
    let state: (String, String)
    if clipboard.library.paused {
      state = ("pause.circle", "Capture paused")
    } else if blocked {
      state = ("exclamationmark.triangle", "Clipboard access blocked")
    } else if recorded {
      state = ("checkmark.circle.fill", "Clip added")
      let timer = Timer(
        timeInterval: 0.85, target: self, selector: #selector(restoreIcon),
        userInfo: nil, repeats: false)
      confirmation = timer
      RunLoop.main.add(timer, forMode: .common)
    } else {
      state = ("doc.on.clipboard", "Capture active")
    }
    let label = "Nido · " + state.1
    status.button?.image = NSImage(systemSymbolName: state.0, accessibilityDescription: label)
    status.button?.toolTip =
      label + (quickPrimary ? " · Right-click to search" : " · Right-click for Quick Menu")
  }

  @objc private func restoreIcon() {
    updateStatus()
  }

  @objc private func poll() {
    guard clipboard.needsPoll else { return }
    Task {
      let previous = clipboard.library.recent.first?.id
      if await clipboard.poll() {
        updateStatus(recorded: previous != clipboard.library.recent.first?.id)
        notify()
      }
    }
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    if let clipboard, blocked != clipboard.blocked {
      updateStatus()
      notify()
    }
  }

  private func notify() {
    session.notify()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if quickPrimary { showQuickMenu() } else { show() }
    return true
  }

  private var quickPrimary: Bool {
    get { session.quick }
    set { session.quick = newValue }
  }

  @objc private func clicked() {
    let event = NSApp.currentEvent
    let secondary =
      event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
    if secondary != quickPrimary { showQuickMenu() } else { show() }
  }

  // The native menu reads only brief labels. It never constructs the panel
  // or decodes images, and selection passes the ID captured when the menu opened.
  private func showQuickMenu() {
    guard let button = status.button else { return }
    poll()
    let menu = NSMenu()
    func command(_ title: String, _ action: Selector, symbol: String? = nil) -> NSMenuItem {
      let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
      item.target = self
      if let symbol {
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      }
      return item
    }
    func addCopies(_ items: [Clip], to list: NSMenu) {
      for clip in items.prefix(10) {
        let symbol =
          clip.image != nil
          ? "photo" : clip.paths != nil ? "folder" : clip.name.isEmpty ? "doc.on.doc" : "bookmark"
        let item = command(clip.quickTitle, #selector(copyFromMenu(_:)), symbol: symbol)
        item.representedObject = clip.id.uuidString
        list.addItem(item)
      }
    }
    menu.addItem(.sectionHeader(title: "Nido · Recent clips"))
    if clipboard.library.recent.isEmpty {
      menu.addItem(withTitle: "No recent clips", action: nil, keyEquivalent: "")
    }
    addCopies(clipboard.library.recent, to: menu)
    if !clipboard.library.saved.isEmpty {
      let bookmarks = NSMenu()
      addCopies(clipboard.library.saved, to: bookmarks)
      let item = NSMenuItem(title: "Recently saved", action: nil, keyEquivalent: "")
      item.submenu = bookmarks
      menu.addItem(item)
    }
    menu.addItem(.separator())
    menu.addItem(command("Search Nido…", #selector(show), symbol: "magnifyingglass"))
    menu.addItem(
      command(
        clipboard.library.paused ? "Resume capture" : "Pause capture",
        #selector(toggleCapture), symbol: clipboard.library.paused ? "play" : "pause"))
    let preference = command("Use Quick Menu by default", #selector(toggleQuickMenu))
    preference.state = quickPrimary ? .on : .off
    menu.addItem(preference)
    menu.addItem(.separator())
    menu.addItem(command("Quit Nido", #selector(quit)))
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 4), in: button)
  }

  @objc private func toggleQuickMenu() {
    quickPrimary.toggle()
    updateStatus()
    notify()
  }

  @objc private func toggleCapture() {
    do {
      try clipboard.update(clipboard.library.paused ? "resume" : "pause")
      updateStatus()
      notify()
    } catch { NSAlert(error: error).runModal() }
  }

  @objc private func copyFromMenu(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    do { try clipboard.copy(id) } catch { NSAlert(error: error).runModal() }
  }

  @objc private func quit() { NSApp.terminate(nil) }

  @objc private func show() {
    guard let button = status.button, let window = button.window else { return }
    let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
    session.toggle(at: NSPoint(x: frame.midX, y: frame.minY))
    poll()
    if blocked != clipboard.blocked { updateStatus() }
  }
}

umask(0o077)
let app = NSApplication.shared
let delegate = ClipsApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
