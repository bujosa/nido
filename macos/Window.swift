import AppKit
import SwiftUI

private final class NidoWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  var onDismiss: (() -> Void)?
  var onNavigation: ((String) -> Void)?

  // Handle Escape before the focused control, even during startup or with a search field focused.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, event.keyCode == 53,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
      (firstResponder as? NSTextInputClient)?.hasMarkedText() != true,
      let onDismiss
    {
      onDismiss()
      return
    }
    if event.type == .keyDown,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
      (firstResponder as? NSTextInputClient)?.hasMarkedText() != true,
      OzUI.hasControl("search")
    {
      let enteringText = firstResponder is NSTextView
      let actions: [UInt16: String] = [
        125: "down", 126: "up", 36: "copy", 76: "copy", 49: "preview", 51: "delete", 117: "delete",
      ]
      if let action = actions[event.keyCode],
        !(enteringText && ["preview", "delete"].contains(action))
      {
        if !event.isARepeat || action == "down" || action == "up" { onNavigation?(action) }
        return
      }
    }
    if event.type == .keyDown,
      event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([
        .capsLock, .numericPad, .function,
      ]) == .command
    {
      let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
      switch key {
      case "w": onDismiss?()
      case "f":
        for id in ["search", "project-search", "link-search"] { OzUI.focus(id) }
      case "l": OzUI.activate("expand")
      case "o":
        if !event.isARepeat { onNavigation?("open-link") }
      case "p": OzUI.activate("projects")
      case "n": OzUI.activate("new")
      case "1": OzUI.activate("tab-History")
      case "2": OzUI.activate("tab-Saved")
      case "3": OzUI.activate("tab-Code")
      case "4": OzUI.activate("tab-All")
      case "\r": OzUI.activate("save")
      case "a", "c", "x", "v", "z":
        let actions = ["a": "selectAll:", "c": "copy:", "x": "cut:", "v": "paste:", "z": "undo:"]
        if let action = actions[key], NSApp.sendAction(Selector(action), to: nil, from: self) {
          return
        }
        super.sendEvent(event)
      default: super.sendEvent(event)
      }
      return
    }
    super.sendEvent(event)
  }
}

// Decode one image at a time without holding up window events or keeping a cache.
private actor PictureLoader {
  func load(_ url: URL, thumbnail: Bool) throws -> Data {
    try Task.checkCancellation()
    return try autoreleasepool { try Library.picture(at: url, thumbnail: thumbnail) }
  }
}

struct NativePanel: View {
  var body: some View {
    GeometryReader { geometry in
      let library = geometry.size.width > 500
      OzRoot()
        .environment(\.libraryWidth, library ? geometry.size.width : 0)
        .environment(\.panelHeight, geometry.size.height)
        .environment(
          \.ozFormStyle,
          OzFormStyle(
            compact: !library || geometry.size.height < 620, detail: NidoStyle.detail,
            findHint: !library || geometry.size.width > 940 ? "⌘ F" : nil)
        )
        .padding(library ? 0 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(NidoStyle.canvas)
        .tint(NidoStyle.mint)
        .preferredColorScheme(.dark)
    }
  }
}

@MainActor
final class NativeSession: NSObject, NSWindowDelegate {
  let clipboard: Clipboard
  var statusChanged: () -> Void = {}
  private(set) var wide = false
  private(set) var window: NSWindow?
  private var anchor = NSPoint.zero
  private var previousApp: NSRunningApplication?
  private var lastResign = Date.distantPast
  private lazy var page: NSHostingView<NativePanel> = {
    let view = NSHostingView(rootView: NativePanel())
    view.sizingOptions = []
    return view
  }()
  private let pictures = PictureLoader()
  private let defaults: UserDefaults
  private let openInBrowser: (URL) -> Bool
  let backups: BackupCoordinator
  private var presentingDialog = false

  func dialog<T>(_ show: () -> T) -> T {
    presentingDialog = true
    let level = window?.level
    window?.level = .normal
    defer {
      presentingDialog = false
      if let level { window?.level = level }
      window?.makeKeyAndOrderFront(nil)
    }
    return show()
  }

  var quick: Bool {
    get { defaults.bool(forKey: "quickMenuPrimary") }
    set { defaults.set(newValue, forKey: "quickMenuPrimary") }
  }

  init(
    clipboard: Clipboard, defaults: UserDefaults = .standard,
    openInBrowser: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) }
  ) {
    self.openInBrowser = openInBrowser
    self.clipboard = clipboard
    self.defaults = defaults
    backups = BackupCoordinator(defaults: defaults)
    super.init()
    backups.changed = { [weak self] in self?.notify() }
    OzUI.accent = NidoStyle.mint
    OzUI.image = { [weak self] source in
      guard let self else { return nil }
      if source == "./nido.svg" || source == "./onza.svg" {
        return NSImage(named: String(source.dropFirst(2)))
      }
      let parts = source.split(separator: "/")
      guard parts.count == 3, parts[0] == ".", parts[1] == "image" || parts[1] == "thumb",
        let url = try? clipboard.library.pictureURL(String(parts[2]), folder: clipboard.folder),
        let bytes = try? await pictures.load(url, thumbnail: parts[1] == "thumb")
      else { return nil }
      return NSImage(data: bytes)
    }
  }

  // Coalesce snapshot requests while the panel is hidden. Only a mounted
  // view can consume keys. No clipboard data crosses this event boundary.
  private var waiter: (UUID, CheckedContinuation<String, Never>)?
  private var pending: String?

  func notify(opened: Bool = false) {
    let event = opened ? "open" : "changed"
    if let (_, reply) = waiter, window?.isVisible == true {
      waiter = nil
      reply.resume(returning: event)
    } else if pending != "open" {
      pending = event
    }
  }

  private func navigate(_ key: String) {
    guard let (_, reply) = waiter else { return }
    waiter = nil
    reply.resume(returning: key)
  }

  func nextEvent() async -> String {
    if let pending, window?.isVisible == true {
      self.pending = nil
      return pending
    }
    let id = UUID()
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        waiter?.1.resume(returning: "cancelled")
        waiter = (id, continuation)
      }
    } onCancel: {
      Task { @MainActor [weak self] in
        if self?.waiter?.0 == id { self?.navigate("cancelled") }
      }
    }
  }

  func toggle(at point: NSPoint) {
    anchor = point
    if let window, window.isVisible {
      if wide {
        window.deminiaturize(nil)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
      } else {
        dismiss()
      }
      return
    }
    if Date().timeIntervalSince(lastResign) < 0.20 { return }
    if let app = NSWorkspace.shared.frontmostApplication, app != .current { previousApp = app }
    present(expanded: false)
    notify(opened: true)
    OzUI.focus("search")
  }

  func present(expanded: Bool) {
    window?.delegate = nil
    window?.contentView = nil
    window?.close()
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
      next.titlebarAppearsTransparent = true
      next.titlebarSeparatorStyle = .none
      next.backgroundColor = NSColor(srgbRed: 0.079, green: 0.109, blue: 0.151, alpha: 1)
      next.collectionBehavior = [.fullScreenPrimary]
      next.contentMinSize = NSSize(width: 790, height: 485)
      next.center()
      next.setFrameAutosaveName("NidoNativeLibrary")
    } else {
      let height = min(625, available.height - 18)
      let x = max(available.minX + 7, min(anchor.x - 234, available.maxX - 475))
      let y = available.maxY - height - 7
      next = NidoWindow(
        contentRect: NSRect(x: x, y: y, width: 468, height: height),
        styleMask: .borderless, backing: .buffered, defer: false)
      next.title = "Nido"
      next.level = .popUpMenu
      next.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
      next.isOpaque = false
      next.backgroundColor = .clear
      next.hasShadow = true
    }
    next.onNavigation = { [weak self] key in self?.navigate(key) }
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
  }

  func windowDidResignKey(_ notification: Notification) {
    if !presentingDialog, !wide, let window, window === notification.object as? NSWindow {
      lastResign = Date()
      window.orderOut(nil)
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    dismiss()
    return false
  }

  func openLink(_ id: String) throws {
    guard let link = clipboard.library.find(id)?.webLink else {
      throw ClipError("This link is no longer available.")
    }
    guard openInBrowser(link.url) else {
      throw ClipError("Couldn’t open this link in your browser.")
    }
    // Dismissal normally restores the prior app. Keep the browser in front here.
    if !wide { window?.orderOut(nil) }
  }

  func dismiss() {
    window?.orderOut(nil)
    if let previousApp, !previousApp.isTerminated {
      NSApp.yieldActivation(to: previousApp)
      previousApp.activate(options: [])
    }
  }
}
