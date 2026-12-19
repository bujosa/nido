import "./shared"

view LinkCard(item: Clip) uses [ui, client.clips] {
  state revealed: Bool = false
  state error: String = ""

  fn open_link() uses [client.clips] {
    match perform("open-link", item.id) {
      ok(value) => { error = "" }
      err(reason) => { error = reason }
    }
  }

  render {
    for info in [describe_link(item.address)] {
      Column(class: "web-card {info.style}", gap: 0) {
        Column(class: "web-cover", gap: 12) {
          Row(class: "web-origin", compact: "keep", gap: 9) {
            Text("", class: "tile site {info.style}")
            Text(if info.title == info.host { item.body.trim().split("://")[0].to_upper() } else { info.host }, class: "web-host")
          }
          Text(info.title, class: "web-title")
          Text(if info.tag == "" { info.kind } else { "{info.kind} {info.tag}" }, class: "web-kind")
        }
        Row(class: "web-actions", compact: "keep", justify: "between", gap: 6) {
          Button(
            if revealed { "Hide URL" } else { "Show URL" }, class: "web-toggle", active: revealed,
            on_click: () => { revealed = !revealed }
          )
          Button("Open in browser", class: "web-open", on_click: open_link)
        }
        if revealed { Text(item.body, class: "paths web-address") }
        if error != "" { Text(error, class: "error") }
      }
    }
  }
}

view ClipContent(item: Clip) uses [ui, client.clips] {
  render {
    if item.language == "Image" {
      Image(src: "./image/{item.id}", alt: "Copied image", class: "picture")
    } else if item.address != "" {
      LinkCard(item: item, key: item.id)
    } else if category(item) == "code" && item.body.len() < 32000 {
      CodeBlock(code: item.body, lang: format_of(item), copyable: false)
    } else {
      Text(item.body, class: "paths")
    }
  }
}

view Detail(
  data: Library, error: String, current: Clip, copied: String, back: Action, resize: Action,
  open_group: Action<String>, open_peer: Action<Clip>, edit: Action, link: Action, remove: Action, copy: Action
) uses [ui, client.clips] {
  render {
    Sheet(
      page: "detail", heading: if current.name == "" { "Preview" } else { current.name }, data: data,
      error: error, back: back, resize: resize
    ) {
      Column(class: "content preview-body", gap: 14, key: current.id) {
        Row(compact: "keep", justify: "between") {
          Text(
            if current.address != "" { "Link  ·  {current.stamp}" } else { "{format_of(current)}  ·  {current.stamp}" },
            class: "label"
          )
          Button(if current.name == "" { "Save as…" } else { "Edit" }, class: "link", on_click: edit)
        }
        if current.project != "" {
          Button(current.project, class: "project files", on_click: () => open_group(current.project))
        }
        ClipContent(item: current)
        if current.name != "" {
          Row(class: "relations", compact: "keep", justify: "between") {
            Text("Related items", class: "label")
            Button("Link", class: "link", on_click: link)
          }
          for peer in connected(data, current) {
            Button(peer.name, class: "project link", on_click: () => open_peer(peer))
          }
        }
      }
      Row(class: "bottom", compact: "keep", justify: "between") {
        Button("Delete", class: "danger", on_click: remove)
        Button(
          if copied == current.id { "Copied ✓" } else { "Copy" },
          class: if copied == current.id { "primary success" } else { "primary" }, on_click: copy
        )
      }
    }
  }
}

fn relation_icon(peer: Clip) -> String {
  if category(peer) == "image" { return "tile preview" }
  if peer.address != "" { return "tile site {describe_link(peer.address).style}" }
  "tile {category(peer)}"
}

view RelatedItems(data: Library, error: String, current: Clip, busy: Bool, back: Action, resize: Action, toggle: Action<String>) uses [ui] {
  state query: String = ""
  derived peers = results(data, "Saved", query, "").filter((c) => c.id != current.id)

  render {
    Sheet(page: "links", heading: "Link items", data: data, error: error, back: back, resize: resize) {
      Row(class: "find", compact: "keep") {
        Input(value: bind query, control_id: "link-search", label: "Search saved items", placeholder: "Search saved items…")
      }
      Column(class: "content choices", gap: 6, key: "links") {
        Row(class: "context", compact: "keep", gap: 8) {
          Text("", class: "glyph bookmark")
          Text("Link to {current.name}", class: "label")
        }
        if data.saved.len() < 2 {
          Text("Save another item to link it here.")
        } else if peers.is_empty() {
          Text("No matches. Try another title or project.")
        }
        for peer in peers {
          Row(class: "relation", key: peer.id, compact: "keep") {
            Text("", class: relation_icon(peer))
            Column(class: "summary", gap: 2) {
              Text(peer.name, class: "headline")
              Text(row_label(peer, false).subtitle, class: "caption")
            }
            Button(
              if current.links.contains(peer.id) { "Unlink" } else { "Link" },
              active: current.links.contains(peer.id), class: "link-toggle", disabled: busy,
              on_click: () => toggle(peer.id)
            )
          }
        }
      }
      Row(class: "bottom", compact: "keep", justify: "between") {
        Text(if current.links.len() == 1 { "1 link" } else { "{current.links.len()} links" }, class: "caption")
        Button("Done", class: "primary", on_click: back)
      }
    }
  }
}
