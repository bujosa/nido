// The native URL parser supplies only host, optional port and path.
// Everything shown on the card is derived locally, without contacting the site.
model LinkInfo {
  host: String
  title: String
  kind: String
  tag: String
  style: String
}

fn web_label(link: LinkInfo) -> String {
  if link.tag == "" { return link.title }
  "{link.title} {link.tag}"
}

fn page_title(slug: String) -> String {
  let name = slug.replace("%20", " ").replace("-", " ").replace("_", " ").trim()
  if name == "" || name.len() > 64 || name.contains("%") || name.contains("=") { return "" }
  if !name.contains(" ") && name.len() > 24 { return "" }
  name.slice(0, 1).to_upper() + name.slice(1, name.len())
}

fn describe_link(address: String) -> LinkInfo {
  let parts = address.split("/")
  let host = parts[0]
  let last = parts.filter((s) => s != "").last().unwrap_or("")
  let path = if last == host { "" } else { page_title(last) }
  let title = if path == "" { host } else { path }

  if host == "github.com" || host == "www.github.com" {
    let pages = ["settings", "orgs", "topics", "collections", "marketplace", "features", "users", "sponsors", "search", "login"]
    if parts.len() > 1 && pages.contains(parts[1]) {
      return LinkInfo(host: host, title: title, kind: "GitHub", tag: "", style: "github")
    }
    if parts.len() >= 3 && parts[1] != "" && parts[2] != "" {
      let repo = "{parts[1]}/{parts[2]}"
      let section = if parts.len() > 3 { parts[3] } else { "" }
      let ref = if parts.len() > 4 { parts[4] } else { "" }
      let number = ref.parse_int().unwrap_or(0)
      if number > 0 && number.to_string() == ref {
        if section == "pull" { return LinkInfo(host: host, title: repo, kind: "Pull request", tag: "#{ref}", style: "pull") }
        if section == "issues" { return LinkInfo(host: host, title: repo, kind: "Issue", tag: "#{ref}", style: "issue") }
        if section == "discussions" { return LinkInfo(host: host, title: repo, kind: "Discussion", tag: "#{ref}", style: "github") }
      }
      if section == "commit" && ref.len() >= 7 {
        return LinkInfo(host: host, title: repo, kind: "Commit", tag: ref.slice(0, 7), style: "github")
      }
      if section == "blob" && parts.len() > 5 {
        return LinkInfo(host: host, title: last, kind: repo, tag: "", style: "github")
      }
      let kind = if section == "releases" { "Release" } else if section == "actions" { "Actions" } else if section == "tree" { "Source" } else if section == "" { "Repository" } else { "GitHub" }
      return LinkInfo(host: host, title: repo, kind: kind, tag: "", style: "github")
    }
    return LinkInfo(host: host, title: if last == host { "GitHub" } else { last }, kind: "GitHub", tag: "", style: "github")
  }

  if host == "docs.google.com" && parts.len() > 1 {
    if parts[1] == "document" { return LinkInfo(host: host, title: "Google Docs", kind: "Document", tag: "", style: "document") }
    if parts[1] == "spreadsheets" { return LinkInfo(host: host, title: "Google Sheets", kind: "Spreadsheet", tag: "", style: "sheet") }
    if parts[1] == "presentation" { return LinkInfo(host: host, title: "Google Slides", kind: "Presentation", tag: "", style: "slides") }
  }
  if host == "youtu.be" || host == "www.youtube.com" || host == "youtube.com" {
    let video = host == "youtu.be" || last == "watch" || parts.contains("shorts")
    return LinkInfo(host: host, title: if video { "YouTube video" } else { "YouTube" }, kind: if video { "Video" } else { "Web link" }, tag: "", style: "video")
  }
  if (host == "www.figma.com" || host == "figma.com") && parts.len() >= 3 {
    return LinkInfo(host: host, title: if parts.len() > 3 && path != "" { path } else { "Figma" }, kind: "Figma", tag: "", style: "design")
  }
  LinkInfo(host: host, title: title, kind: "Web link", tag: "", style: "web")
}

fn link_caption(link: LinkInfo) -> String {
  if link.style == "pull" || link.style == "issue" || link.style == "github" { return link.kind }
  if link.title == link.host { return link.kind }
  link.host
}

fn link_search(link: LinkInfo) -> String {
  let alias = if link.style == "pull" { "PR" } else { "" }
  "link {web_label(link)} {link.kind} {link.host} {alias}"
}

test "Recognize GitHub URLs by exact host and path" {
  let pull = describe_link("github.com/fieldnotes/atlas/pull/42/files")
  assert pull.kind == "Pull request"
  assert web_label(pull) == "fieldnotes/atlas #42"
  assert describe_link("github.com/fieldnotes/atlas/issues/7").kind == "Issue"
  assert describe_link("github.com/fieldnotes/atlas").kind == "Repository"
  assert describe_link("github.com/settings/profile").kind == "GitHub"
  assert describe_link("github.com/fieldnotes/atlas/commit/abc1234567").tag == "abc1234"
  assert describe_link("github.com/fieldnotes/atlas/blob/main/src/lib.oz").title == "lib.oz"
  assert describe_link("github.com.example.org/a/b/pull/2").style == "web"
  assert describe_link("github.com/a/b/pull/2draft").tag == ""
}

test "Produce readable labels from domains, slugs and document types" {
  assert describe_link("example.org/docs/getting-started/").title == "Getting started"
  assert describe_link("example.org").title == "example.org"
  assert describe_link("localhost:3000/").title == "localhost:3000"
  assert describe_link("docs.google.com/spreadsheets/d/anything/edit").title == "Google Sheets"
  assert describe_link("youtu.be/anything").style == "video"
  assert describe_link("www.figma.com/design/anything/Color-Palette").title == "Color Palette"
}
