import "./clips"

extern fn transact(
  action: String, id: String, name: String, body: String,
  language: String, limit: Int, project: String, other: String
) -> Result<Library, String> from "./bridge.mjs" uses [client.clips]
extern fn perform(action: String, id: String) -> Result<Bool, String> from "./bridge.mjs" uses [client.clips]
extern fn next_change() -> Bool from "./bridge.mjs" uses [client.clips]
