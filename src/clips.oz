import "./links"
import "./search"

model Clip {
  id: String
  name: String
  body: String
  language: String
  stamp: String
  age: Int
  project: String
  links: List<String>
  address: String
}

model BackupInfo {
  folder: String
  frequency: String
  all_projects: Bool
  groups: List<String>
  unfiled: Bool
  history: Bool
  last: String
  message: String
  warning: String
  running: Bool
}

fn no_backup() -> BackupInfo {
  BackupInfo(folder: "", frequency: "Manual", all_projects: true, groups: [], unfiled: false, history: false, last: "", message: "", warning: "", running: false)
}

model ProjectCard {
  name: String
  icon: String
  count: Int
  latest: String
}

model Library {
  recent: List<Clip>
  saved: List<Clip>
  projects: List<String>
  cards: List<ProjectCard>
  limit: Int
  paused: Bool
  blocked: Bool
  notice: String
  wide: Bool
  quick: Bool
  backup: BackupInfo
}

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
  match_terms(c, terms, false)
}

fn match_terms(c: Clip, terms: List<String>, suggest: Bool) -> Bool {
  let extra = if category(c) == "link" { link_search(describe_link(c.address)) } else { "" }
  let tags = folded("{c.name} {c.project} {format_of(c)} {extra}")
  let mut body = ""
  let mut corrected = false
  for term in terms {
    if term != "" && !tags.contains(term) {
      if body == "" { body = folded(c.body) }
      if !body.contains(term) {
        if !suggest || corrected || !can_suggest(term) { return false }
        if !near_word(tags + " " + body.slice(0, 160), term) { return false }
        corrected = true
      }
    }
  }
  true
}

fn dated(items: List<Clip>, period: String) -> List<Clip> {
  if period == "Any time" { return items }
  items.filter((c) => in_date_range(c.age, period))
}

fn scoped(data: Library, tab: String, project: String, period: String) -> List<Clip> {
  if project != "" {
    dated(data.saved.filter((c) => c.project == project), period)
  } else if tab == "History" { dated(data.recent, period) } else if tab == "Saved" { dated(data.saved, period) } else if tab == "All" {
    dated(data.saved.concat(data.recent), period)
  } else {
    // Filter before deduplication so today's copy survives an older saved version.
    let snippets = dated(data.saved, period).filter((c) => category(c) == "code")
    snippets.concat(dated(data.recent, period).filter((c) => category(c) == "code" && !snippets.any((s) => s.body == c.body)))
  }
}

fn results(data: Library, tab: String, query: String, project: String) -> List<Clip> {
  let items = scoped(data, tab, project, "Any time")
  if query.trim() == "" { return items }
  let terms = folded(query.trim()).split(" ")
  items.filter((c) => includes_terms(c, terms))
}

model Listing {
  items: List<Clip>
  preview: Clip
  similar: Bool
}

// Keep literal text matches, but put the numbered GitHub card first.
fn prioritize_links(items: List<Clip>, terms: List<String>) -> List<Clip> {
  if items.len() < 2 || (!terms.contains("pr") && !terms.contains("issue")) { return items }
  let style = if terms.contains("pr") { "pull" } else { "issue" }
  for term in terms {
    let digits = if term.starts_with("#") { term.slice(1, term.len()) } else { term }
    if digits.parse_int().unwrap_or(0) > 0 {
      let best = items.filter((c) => c.address != "" && describe_link(c.address).style == style && describe_link(c.address).tag == "#{digits}")
      if !best.is_empty() { return best.concat(items.filter((c) => !best.any((link) => link.id == c.id))) }
    }
  }
  items
}

fn listing(data: Library, tab: String, query: String, project: String, selection: String, period: String) -> Listing {
  let items = scoped(data, tab, project, period)
  let terms = folded(query.trim()).split(" ")
  let exact = if query.trim() == "" { items } else { items.filter((c) => includes_terms(c, terms)) }
  if exact.is_empty() && terms.any((t) => can_suggest(t)) {
    let close = items.filter((c) => match_terms(c, terms, true))
    return Listing(items: close, preview: selected(close, selection), similar: !close.is_empty())
  }
  let ranked = prioritize_links(exact, terms)
  Listing(items: ranked, preview: selected(ranked, selection), similar: false)
}

fn adjacent(items: List<Clip>, id: String, forward: Bool) -> String {
  if items.is_empty() { return "" }
  for index in 0..items.len() {
    if items[index].id == id {
      if forward {
        if index + 1 < items.len() { return items[index + 1].id }
        return id
      }
      if index == 0 { return "" }
      return items[index - 1].id
    }
  }
  if forward { items[0].id } else { "" }
}

fn selected(items: List<Clip>, id: String) -> Clip {
  for item in items {
    if item.id == id { return item }
  }
  if !items.is_empty() { return items[0] }
  empty_clip()
}

fn empty_clip() -> Clip {
  Clip(id: "", name: "", body: "", language: "", stamp: "", age: 0, project: "", links: [], address: "")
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

test "Detect snippets and respect the chosen format" {
  assert detect_language("fn hello() -> String") == "Onza"
  assert detect_language("git status") == "Shell"
  assert detect_language("  SELECT a FROM b") == "SQL"
  assert detect_language("const n = 2") == "JavaScript"
  assert detect_language("Shopping list") == "Plain text"
  assert category(Clip(id: "1", name: "", body: "fn hello()", language: "Plain text", stamp: "", age: 0, project: "", links: [], address: "")) == "text"
  assert category(Clip(id: "2", name: "", body: "https://example.org", language: "", stamp: "", age: 0, project: "", links: [], address: "example.org")) == "link"
}

test "Search title, contents and language without duplicating saved code" {
  let first = Clip(id: "1", name: "", body: "git status", language: "", stamp: "", age: 0, project: "", links: [], address: "")
  let saved = Clip(id: "2", name: "My repo", body: "git status", language: "Shell", stamp: "", age: 9, project: "", links: [], address: "")
  let other = Clip(id: "3", name: "", body: "Hello", language: "", stamp: "", age: 0, project: "", links: [], address: "")
  let data = Library(recent: [other, first], saved: [saved], projects: [], cards: [], limit: 10, paused: false, blocked: false, notice: "", wide: false, quick: false, backup: no_backup())
  assert latest_id(data) == other.id
  assert adjacent(data.recent, "", true) == other.id
  assert adjacent(data.recent, other.id, true) == first.id
  assert adjacent(data.recent, first.id, true) == first.id
  assert adjacent(data.recent, first.id, false) == other.id
  assert adjacent(data.recent, other.id, false) == ""
  assert adjacent([], "", true) == ""
  assert results(data, "History", "", "")[0].id == "3"
  assert results(data, "History", "  STATUS ", "")[0].id == "1"
  assert results(data, "Saved", "repo", "")[0].id == "2"
  assert results(data, "Code", "", "").len() == 1
  assert results(data, "Code", "SHELL", "")[0].id == "2"
  assert results(data, "History", "repo", "").is_empty()
  assert listing(data, "Code", "status", "", "", "Today").preview.id == first.id
  assert listing(data, "Code", "status", "", "", "30 days").preview.id == saved.id
}

test "Show the correct count for notes and snippets" {
  assert editor_stats("", "Plain text") == "0 characters"
  assert editor_stats("A", "Plain text") == "1 character"
  assert editor_stats("a\nb", "Plain text") == "3 characters"
  assert editor_stats("print(1)", "Onza") == "1 line"
  assert editor_stats("one\ntwo\n", "Shell") == "3 lines"
  assert editor_stats("one\ntwo\n", "Onza") == "3 lines"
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
  let a = Clip(id: "a", name: "Résumé", body: "git status", language: "Shell", stamp: "", age: 0, project: "Café", links: ["b"], address: "")
  let b = Clip(id: "b", name: "Other", body: "test", language: "Plain text", stamp: "", age: 0, project: "Demo", links: ["a"], address: "")
  let c = Clip(id: "c", name: "", body: "cliché", language: "", stamp: "", age: 0, project: "", links: [], address: "")
  let data = Library(recent: [c], saved: [a, b], projects: ["Café", "Demo", "Empty"], cards: [], limit: 10, paused: false, blocked: false, notice: "", wide: true, quick: false, backup: no_backup())
  assert results(data, "All", "status  CAFE resume shell", "")[0].id == "a"
  assert results(data, "All", "Cliche", "")[0].id == "c"
  assert results(data, "Saved", "status", "Demo").is_empty()
  assert results(data, "Saved", "", "Café").len() == 1
  assert results(data, "Saved", "", "Empty").is_empty()
  assert listing(data, "All", "resuem shell", "", "", "Today").similar
  assert listing(data, "All", "resuem shell", "", "", "Today").preview.id == "a"
  assert !listing(data, "All", "resume", "", "", "Today").similar
  assert listing(data, "All", "resuem", "Demo", "", "Any time").items.is_empty()
  assert connected(data, b)[0].id == "a"
  assert selected(data.saved, "b").id == "b"
  assert selected(data.saved, "unknown").id == "a"
  assert selected([], "a").id == ""
  assert listing(data, "All", "cliche", "", "a", "Any time").preview.id == "c"
  assert listing(data, "Saved", "zzz", "", "b", "Any time").preview.id == ""
}

test "Search link labels while preserving saved titles and original URLs" {
  let link = Clip(id: "1", name: "Review", body: "https://github.com/fieldnotes/atlas/pull/42?view=files", language: "Plain text", stamp: "", age: 0, project: "Studio", links: [], address: "github.com/fieldnotes/atlas/pull/42")
  assert headline(link) == "Review"
  assert row_label(link, false).subtitle == "fieldnotes/atlas #42  ·  Studio"
  assert includes_terms(link, ["pr", "#42", "atlas", "request", "review", "studio"])
  assert includes_terms(link, ["view=files"])
}
