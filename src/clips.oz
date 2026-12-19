import "./links"

model Clip {
  id: String
  name: String
  body: String
  language: String
  stamp: String
  project: String
  links: List<String>
  address: String
}

model Library {
  recent: List<Clip>
  saved: List<Clip>
  projects: List<String>
  limit: Int
  paused: Bool
  blocked: Bool
  notice: String
  wide: Bool
  quick: Bool
}

model Shortcut {
  action: String
  keys: String
}

let shortcuts = [
  Shortcut(action: "Switch menu and library", keys: "⌘ L"),
  Shortcut(action: "Search", keys: "⌘ F"),
  Shortcut(action: "New item", keys: "⌘ N"),
  Shortcut(action: "Switch tabs", keys: "⌘ 1–4"),
  Shortcut(action: "Move through results", keys: "↑ ↓"),
  Shortcut(action: "Preview in menu", keys: "Space"),
  Shortcut(action: "Delete a focused item", keys: "⌫"),
  Shortcut(action: "Copy selection", keys: "↵"),
  Shortcut(action: "Save item", keys: "⌘ ↵"),
  Shortcut(action: "Hide Nido", keys: "Esc  /  ⌘ W")
]

fn editor_stats(body: String, lang: String) -> String {
  if lang == "Plain text" {
    if body.len() == 1 { return "1 character" }
    return "{body.len()} characters"
  }
  let count = body.split("\n").len()
  if count == 1 { return "1 line" }
  "{count} lines"
}

fn latest_id(data: Library) -> String {
  if data.recent.is_empty() { return "" }
  data.recent[0].id
}

let languages = ["Plain text", "Onza", "Shell", "JavaScript", "TypeScript", "Python", "Swift", "Rust", "SQL", "JSON", "HTML", "CSS", "Other code"]

fn detect_language(body: String) -> String {
  let s = body.trim().slice(0, 512)
  if s.starts_with("view ") || s.starts_with("model ") || s.contains(" uses [") || s.starts_with("print(") { return "Onza" }
  if s.starts_with("fn ") {
    if s.contains("&str") || s.contains("println!") { return "Rust" }
    return "Onza"
  }
  if s.starts_with("func ") || s.starts_with("import Swift") { return "Swift" }
  if s.starts_with("def ") || s.starts_with("from ") && s.contains(" import ") { return "Python" }
  if s.starts_with("interface ") || s.starts_with("type ") && s.contains(" = ") { return "TypeScript" }
  if s.starts_with("const ") || s.starts_with("function ") || s.contains(" => ") { return "JavaScript" }
  if s.starts_with("#!") || s.starts_with("git ") || s.starts_with("npm ") || s.starts_with("pnpm ") || s.starts_with("onza ") || s.starts_with("curl ") { return "Shell" }
  if s.to_upper().starts_with("SELECT ") && s.to_upper().contains(" FROM ") { return "SQL" }
  if s.starts_with(r#"{"#) && s.contains("\"") && s.contains(":") { return "JSON" }
  if s.starts_with("<") && s.contains("</") { return "HTML" }
  "Plain text"
}

fn format_of(clip: Clip) -> String {
  if clip.language != "" { return clip.language }
  detect_language(clip.body)
}

fn category(clip: Clip) -> String {
  let lang = format_of(clip)
  if lang == "Image" { return "image" }
  if lang == "Files" { return "files" }
  if lang != "Plain text" { return "code" }
  if clip.address != "" { return "link" }
  "text"
}

fn headline(clip: Clip) -> String {
  if clip.name != "" { return clip.name }
  if clip.address != "" { return web_label(describe_link(clip.address)) }
  clip.body.trim().slice(0, 128).split("\n")[0]
}

fn caption(clip: Clip) -> String {
  if clip.name != "" && category(clip) != "code" { return clip.body.trim().slice(0, 90).split("\n")[0] }
  if category(clip) == "image" { return "Image" }
  let count = clip.body.split("\n").len()
  if count > 1 { return "{format_of(clip)} · {count} lines" }
  format_of(clip)
}

fn folded(value: String) -> String {
  value.to_lower().replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u").replace("ü", "u")
}

fn project_exists(groups: List<String>, name: String, original: String) -> Bool {
  let value = name.trim().to_lower()
  groups.any((p) => p != original && p.to_lower() == value)
}

fn matching_projects(groups: List<String>, query: String) -> List<String> {
  let value = folded(query.trim())
  if value == "" { return groups }
  groups.filter((p) => folded(p).contains(value))
}

fn includes_terms(c: Clip, terms: List<String>) -> Bool {
  let extra = if category(c) == "link" { link_search(describe_link(c.address)) } else { "" }
  let tags = folded("{c.name} {c.project} {format_of(c)} {extra}")
  let mut body = ""
  for term in terms {
    if term != "" && !tags.contains(term) {
      if body == "" { body = folded(c.body) }
      if !body.contains(term) { return false }
    }
  }
  true
}

fn results(data: Library, tab: String, query: String, project: String) -> List<Clip> {
  let items = if project != "" {
    data.saved.filter((c) => c.project == project)
  } else if tab == "History" { data.recent } else if tab == "Saved" { data.saved } else if tab == "All" {
    data.saved.concat(data.recent)
  } else {
    let snippets = data.saved.filter((c) => category(c) == "code")
    snippets.concat(data.recent.filter((c) => category(c) == "code" && !snippets.any((s) => s.body == c.body)))
  }
  if query.trim() == "" { return items }
  let terms = folded(query.trim()).split(" ")
  items.filter((c) => includes_terms(c, terms))
}

model Listing {
  items: List<Clip>
  preview: Clip
}

fn listing(data: Library, tab: String, query: String, project: String, selection: String) -> Listing {
  let items = results(data, tab, query, project)
  Listing(items: items, preview: selected(items, selection))
}

fn selected(items: List<Clip>, id: String) -> Clip {
  for item in items {
    if item.id == id { return item }
  }
  if !items.is_empty() { return items[0] }
  empty_clip()
}

fn empty_clip() -> Clip {
  Clip(id: "", name: "", body: "", language: "", stamp: "", project: "", links: [], address: "")
}

fn connected(data: Library, item: Clip) -> List<Clip> {
  data.saved.filter((c) => item.links.contains(c.id))
}

model RowLabel {
  title: String
  tag: String
  subtitle: String
  icon: String
}

// Build the label once per visible row, including the text for VoiceOver.
fn row_label(c: Clip, wide: Bool) -> RowLabel {
  if c.address != "" {
    let info = describe_link(c.address)
    let heading = if c.name == "" { info.title } else { c.name }
    let tag = if c.name == "" { info.tag } else { "" }
    let context = if c.name == "" { link_caption(info) } else { web_label(info) }
    let stamp = if wide { c.stamp.split(" · ").last().unwrap_or(c.stamp) } else { c.stamp }
    let suffix = if c.project == "" { stamp } else { c.project }
    return RowLabel(title: heading, tag: tag, subtitle: "{context}  ·  {suffix}", icon: "site {info.style}")
  }
  let subtitle = if c.project != "" { "{format_of(c)}  ·  {c.project}" } else { "{caption(c)}  ·  {c.stamp}" }
  let icon = if format_of(c) == "Shell" { "terminal" } else { category(c) }
  RowLabel(title: headline(c), tag: "", subtitle: subtitle, icon: icon)
}

fn can_save(name: String, body: String) -> Bool {
  name.trim() != "" && name.trim().len() <= 100 && body.trim() != ""
}

fn line_numbers(body: String) -> String {
  let count = body.split("\n").len()
  let mut numbers: List<String> = []
  for i in 1..=count { numbers.push(i.to_string()) }
  numbers.join("\n")
}

test "Detect snippets and respect the chosen format" {
  assert detect_language("fn hello() -> String") == "Onza"
  assert detect_language("git status") == "Shell"
  assert detect_language("  SELECT a FROM b") == "SQL"
  assert detect_language("const n = 2") == "JavaScript"
  assert detect_language("Shopping list") == "Plain text"
  assert category(Clip(id: "1", name: "", body: "fn hello()", language: "Plain text", stamp: "", project: "", links: [], address: "")) == "text"
  assert category(Clip(id: "2", name: "", body: "https://example.org", language: "", stamp: "", project: "", links: [], address: "example.org")) == "link"
}

test "Search title, contents and language without duplicating saved code" {
  let first = Clip(id: "1", name: "", body: "git status", language: "", stamp: "", project: "", links: [], address: "")
  let saved = Clip(id: "2", name: "My repo", body: "git status", language: "Shell", stamp: "", project: "", links: [], address: "")
  let other = Clip(id: "3", name: "", body: "Hello", language: "", stamp: "", project: "", links: [], address: "")
  let data = Library(recent: [other, first], saved: [saved], projects: [], limit: 10, paused: false, blocked: false, notice: "", wide: false, quick: false)
  assert latest_id(data) == other.id
  assert results(data, "History", "", "")[0].id == "3"
  assert results(data, "History", "  STATUS ", "")[0].id == "1"
  assert results(data, "Saved", "repo", "")[0].id == "2"
  assert results(data, "Code", "", "").len() == 1
  assert results(data, "Code", "SHELL", "")[0].id == "2"
  assert results(data, "History", "repo", "").is_empty()
}

test "Show the correct count for notes and snippets" {
  assert editor_stats("", "Plain text") == "0 characters"
  assert editor_stats("A", "Plain text") == "1 character"
  assert editor_stats("a\nb", "Plain text") == "3 characters"
  assert editor_stats("print(1)", "Onza") == "1 line"
  assert editor_stats("one\ntwo\n", "Shell") == "3 lines"
  assert line_numbers("one\ntwo\n") == "1\n2\n3"
}

test "Require a title and content" {
  assert !can_save(" ", "a")
  assert !can_save("hello", "\n")
  assert !can_save("x".repeat(101), "hello")
  assert can_save("Greeting", "  hello\n")
}

test "Find empty projects and prevent duplicate names while allowing case changes" {
  let groups = ["Café", "Studio"]
  assert matching_projects(groups, "  cafE ")[0] == "Café"
  assert matching_projects(groups, "abc").is_empty()
  assert project_exists(groups, " STUDIO ", "")
  assert !project_exists(groups, "studio", "Studio")
}

test "Match terms across fields, filter by project and follow links" {
  let a = Clip(id: "a", name: "Résumé", body: "git status", language: "Shell", stamp: "", project: "Café", links: ["b"], address: "")
  let b = Clip(id: "b", name: "Other", body: "test", language: "Plain text", stamp: "", project: "Demo", links: ["a"], address: "")
  let c = Clip(id: "c", name: "", body: "cliché", language: "", stamp: "", project: "", links: [], address: "")
  let data = Library(recent: [c], saved: [a, b], projects: ["Café", "Demo", "Empty"], limit: 10, paused: false, blocked: false, notice: "", wide: true, quick: false)
  assert results(data, "All", "status  CAFE resume shell", "")[0].id == "a"
  assert results(data, "All", "Cliche", "")[0].id == "c"
  assert results(data, "Saved", "status", "Demo").is_empty()
  assert results(data, "Saved", "", "Café").len() == 1
  assert results(data, "Saved", "", "Empty").is_empty()
  assert connected(data, b)[0].id == "a"
  assert selected(data.saved, "b").id == "b"
  assert selected(data.saved, "unknown").id == "a"
  assert selected([], "a").id == ""
  assert listing(data, "All", "cliche", "", "a").preview.id == "c"
  assert listing(data, "Saved", "zzz", "", "b").preview.id == ""
}

test "Search link labels while preserving saved titles and original URLs" {
  let link = Clip(id: "1", name: "Review", body: "https://github.com/fieldnotes/atlas/pull/42?view=files", language: "Plain text", stamp: "", project: "Studio", links: [], address: "github.com/fieldnotes/atlas/pull/42")
  assert headline(link) == "Review"
  assert row_label(link, false).subtitle == "fieldnotes/atlas #42  ·  Studio"
  assert includes_terms(link, ["pr", "#42", "atlas", "request", "review", "studio"])
  assert includes_terms(link, ["view=files"])
}
