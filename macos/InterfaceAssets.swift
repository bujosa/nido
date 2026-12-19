// Only resources shipped in the UI bundle may be served by the clips scheme.
enum InterfaceAssets {
  static let mimeTypes = [
    "/index.html": "text/html", "/styles.css": "text/css",
    "/nido.svg": "image/svg+xml", "/onza.svg": "image/svg+xml",
    "/app.js": "text/javascript", "/extern/bridge.mjs": "text/javascript",
    "/extern/events/rows.mjs": "text/javascript",
    "/extern/events/editor.mjs": "text/javascript",
    "/extern/events/keyboard.mjs": "text/javascript",
  ]
}
