import AppKit
import WebKit

// Drive the bundled Onza UI in an offscreen WebView with an isolated, real Clipboard.
@main @MainActor
final class HistoryUITests: NSObject, WKURLSchemeHandler, WKScriptMessageHandlerWithReply {
  let board = NSPasteboard.withUniqueName()
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let assets = URL(
    fileURLWithPath: "target/clips/Nido.app/Contents/Helpers/NidoUI.app/Contents/Resources")
  var clips: Clipboard!
  var web: WKWebView!
  var wide = false

  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    Task {
      let suite = HistoryUITests()
      var result: Int32 = 0
      do { try await suite.run() } catch {
        print("FAIL \(error)")
        result = 1
      }
      suite.board.releaseGlobally()
      try? FileManager.default.removeItem(at: suite.folder)
      exit(result)
    }
    app.run()
  }

  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    do {
      let url = task.request.url!
      let data: Data
      let type: String
      if url.path.hasPrefix("/thumb/") || url.path.hasPrefix("/image/") {
        data = try clips.picture(url.lastPathComponent, thumbnail: url.path.hasPrefix("/thumb/"))
        type = "image/png"
      } else {
        let types = [
          "/index.html": "text/html", "/app.js": "text/javascript",
          "/extern/bridge.mjs": "text/javascript", "/styles.css": "text/css",
          "/nido.svg": "image/svg+xml",
        ]
        guard let mime = types[url.path] else { throw URLError(.badURL) }
        data = try Data(contentsOf: assets.appendingPathComponent(url.path))
        type = mime
      }
      task.didReceive(
        URLResponse(
          url: url, mimeType: type, expectedContentLength: data.count, textEncodingName: nil))
      task.didReceive(data)
      task.didFinish()
    } catch { task.didFailWithError(error) }
  }
  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage,
    replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
  ) {
    let args = message.body as! [String: Any]
    let action = args["action"] as! String
    do {
      switch action {
      case "read": break
      case "expand":
        wide = true
        web.setFrameSize(NSSize(width: 960, height: 640))
      case "remove", "clear": try clips.update(action, id: args["id"] as! String)
      default: throw ClipError("Unexpected action \(action)")
      }
      replyHandler(
        clips.library.snapshot(blocked: false, notice: clips.notice, wide: wide, quick: false), nil)
    } catch { replyHandler(nil, error.localizedDescription) }
  }

  func waitFor(_ expression: String) async throws {
    for _ in 0..<100 {
      if try await web.evaluateJavaScript("Boolean(\(expression))") as? Bool == true { return }
      try await Task.sleep(for: .milliseconds(50))
    }
    throw ClipError("Timed out waiting for \(expression)")
  }

  func act(_ js: String) async throws {
    _ = try await web.evaluateJavaScript(js + "; true")
  }

  func run() async throws {
    clips = try Clipboard(board: board, folder: folder)
    try clips.update("resume")
    for text in ["A sample note", "https://example.com/a-long-address-for-testing"] {
      board.clearContents()
      board.setString(text, forType: .string)
      let recorded = await clips.poll()
      precondition(recorded)
    }
    let frame = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 12, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    for y in 0..<frame.pixelsHigh {
      for x in 0..<frame.pixelsWide {
        let i = y * frame.bytesPerRow + x * 4
        frame.bitmapData![i] = UInt8(15 + y * 7)
        frame.bitmapData![i + 1] = UInt8(140 + x * 10)
        frame.bitmapData![i + 2] = 175
        frame.bitmapData![i + 3] = 255
      }
    }
    board.clearContents()
    board.setData(frame.representation(using: .png, properties: [:])!, forType: .png)
    let capturedImage = await clips.poll()
    precondition(capturedImage)
    let image = clips.library.recent[0]
    try clips.update(
      "save", id: image.id.uuidString, name: "Palette", body: image.body, language: "Image",
      project: "Studio")
    let change = board.changeCount

    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.setURLSchemeHandler(self, forURLScheme: "clips")
    config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "clips")
    web = WKWebView(frame: NSRect(x: 0, y: 0, width: 430, height: 588), configuration: config)
    web.load(URLRequest(url: URL(string: "clips://local/index.html")!))
    try await waitFor("document.querySelectorAll('.item .row-delete').length === 3")
    try await act("window.$ = s => document.querySelector(s)")
    try await act(
      """
        const trash = $('.row-delete'), r = trash.getBoundingClientRect();
        const hit = document.elementFromPoint(r.left + 16, r.top + r.height / 2);
        if (hit !== trash) throw Error("Trash button is obscured");
        hit.click()
      """)
    try await waitFor("$('.page-remove .delete-preview')?.naturalWidth > 0")
    try await waitFor("document.activeElement === $('.confirm .link')")
    try await act("$('.confirm .link').click()")
    try await waitFor("$('.item .copy')")
    precondition(clips.library.recent.count == 3)
    try await act(
      "$('.item').dispatchEvent(new WheelEvent('wheel',{deltaX:70,bubbles:true,cancelable:true}))")
    try await waitFor("$('.item[data-revealed]')")
    precondition(clips.library.recent.count == 3)
    try await act("$('.item[data-revealed] .row-delete').click()")
    try await waitFor("$('.page-remove .danger')")
    try await act("$('.confirm .danger').click()")
    try await waitFor("document.querySelectorAll('.item').length === 2")
    precondition(clips.library.find(image.id.uuidString) == nil && clips.library.saved.count == 1)
    print("PASS compact trash hit target, image preview, cancel, swipe and delete")

    try await act(
      "$('.copy').focus(); $('.copy').dispatchEvent(new KeyboardEvent('keydown',{key:'Backspace',bubbles:true}))"
    )
    try await waitFor("$('.page-remove .danger')")
    try await act("$('.confirm .link').click()")
    try await waitFor("$('.find input')")
    try await act(
      "$('.find input').value = 'sample'; $('.find input').dispatchEvent(new Event('input',{bubbles:true}))"
    )
    try await waitFor("document.querySelectorAll('.item').length === 1")
    try await act("$('.capture .link').click()")
    try await waitFor("$('.page-clear .confirm')?.textContent.includes('all 2 clips')")
    try await act("$('.confirm .danger').click()")
    try await waitFor("$('.page-list') && !$('.item')")
    precondition(clips.library.recent.isEmpty && clips.library.saved.count == 1)
    print("PASS keyboard confirmation and Clear across filtered History")

    try await act("$('.resize').click()")
    try await waitFor("$('.wide .tabs .bookmark')")
    try await act("$('.tabs .bookmark').click()")
    try await waitFor("$('.wide .item .row-delete') && $('.wide .item .thumb')?.naturalWidth > 0")
    try await act("$('.row-delete').click()")
    try await waitFor("$('.page-remove .danger')")
    try await act("$('.confirm .danger').click()")
    try await waitFor("$('.wide') && !$('.item')")
    let loaded = try Clipboard(board: board, folder: folder)
    precondition(loaded.library.saved.isEmpty && loaded.library.recent.isEmpty)
    precondition(loaded.library.projectNames == ["Studio"] && board.changeCount == change)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(files == ["clips.json"])
    print("PASS wide Saved deletion, projects, disk cleanup and untouched pasteboard")
  }
}
