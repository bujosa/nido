import "./clips"

// The macOS adapter owns the pasteboard and durable storage. No messages or
// JSON dictionaries cross this boundary. Each operation has a checked type.
extern fn readLibrary() -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn nextEvent() -> String from "./Platform.swift" uses [client.clips]
extern fn copyClip(id: String) -> Result<Bool, String> from "./Platform.swift" uses [client.clips]
extern fn openUrl(id: String) -> Result<Bool, String> from "./Platform.swift" uses [client.clips]
extern fn saveClip(id: String, name: String, body: String, language: String, project: String) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn editProject(original: String, name: String) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn removeClip(id: String) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn setLink(id: String, peer: String, linked: Bool) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn setLimitValue(limit: Int) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn setPaused(paused: Bool) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn clearHistory() -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn importClip() -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn setQuick(enabled: Bool) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn setWide(enabled: Bool) -> Result<Library, String> from "./Platform.swift" uses [client.clips]
extern fn quitApp() -> Result<Library, String> from "./Platform.swift" uses [client.clips]
