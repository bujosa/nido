import "./shared"

view LinkCard(item: Clip) uses [ui, client.clips] {
  state revealed: Bool = false
  state error: String = ""

  fn open_link() uses [client.clips] {
    match openUrl(item.id) {
      ok(_) => { error = "" }
      err(reason) => { error = reason }
    }
  }

  render {
    for info in [describe_link(item.address)] {
      Column(gap: 0) {
        Column(class: "card stretch", gap: 12) {
          Row(gap: 9) {
            Text("", class: "tile " + clip_symbol("site {info.style}"))
            Text(if info.title == info.host { item.body.trim().split("://")[0].to_upper() } else { info.host })
          }
          Text(info.title, class: "headline")
          Text(if info.tag == "" { info.kind } else { "{info.kind} {info.tag}" }, class: "accent")
        }
        Row(gap: 6) {
          Button(
            if revealed { "Hide URL" } else { "Show URL" }, active: revealed,
            on_click: () => { revealed = !revealed }
          )
          Button("Open in browser", on_click: open_link)
        }
        if revealed { Text(item.body) }
        if error != "" { Text(error, class: "error") }
      }
    }
  }
}

view ClipContent(item: Clip) uses [ui, client.clips] {
  render {
    if item.language == "Image" {
      Image(src: "./image/{item.id}", alt: "Copied image")
    } else if item.address != "" {
      LinkCard(item: item, key: item.id)
    } else if category(item) == "code" && item.body.len() < 32000 {
      CodeBlock(code: item.body, lang: format_of(item), copyable: false)
    } else {
      Text(item.body)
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
      Column(class: "scroll stretch fill", gap: 14, key: current.id) {
        Row {
          Text(
            if current.address != "" { "Link  ·  {current.stamp}" } else { "{format_of(current)}  ·  {current.stamp}" },
            class: "caption"
          )
          Button(if current.name == "" { "Save as…" } else { "Edit" }, class: "link", on_click: edit)
        }
        if current.project != "" {
          Button(current.project, class: "stretch", on_click: () => open_group(current.project))
        }
        ClipContent(item: current)
        if current.name != "" {
          Row {
            Text("Related items")
            Button("Link", class: "link", on_click: link)
          }
          for peer in connected(data, current) {
            Button(peer.name, class: "link", on_click: () => open_peer(peer))
          }
        }
      }
      Row {
        Button("Delete", class: "danger", on_click: remove)
        Button(
          if copied == current.id { "Copied ✓" } else { "Copy" },
          class: "primary", on_click: copy
        )
      }
    }
  }
}

view RelatedItems(data: Library, error: String, current: Clip, busy: Bool, back: Action, resize: Action, toggle: Action<String>) uses [ui] {
  state query: String = ""
  derived peers = results(data, "Saved", query, "").filter((c) => c.id != current.id)

  render {
    Sheet(page: "links", heading: "Link items", data: data, error: error, back: back, resize: resize) {
      Row {
        Input(value: bind query, control_id: "link-search", label: "Search saved items", placeholder: "Search saved items…")
      }
      Column(class: "scroll stretch fill", gap: 6, key: "links") {
        Row(gap: 8) {
          Text("", class: "symbol:bookmark")
          Text("Link to {current.name}")
        }
        if data.saved.len() < 2 {
          Text("Save another item to link it here.")
        } else if peers.is_empty() {
          Text("No matches. Try another title or project.")
        }
        for peer in peers {
          Row(key: peer.id) {
            for label in [row_label(peer, false)] {
              Text("", class: "tile {clip_symbol(label.icon)}")
              Column(class: "stretch", gap: 2) {
                Text(peer.name, class: "headline")
                Text(label.subtitle, class: "caption stretch")
              }
            }
            Button(
              if current.links.contains(peer.id) { "Unlink" } else { "Link" },
              active: current.links.contains(peer.id), disabled: busy,
              on_click: () => toggle(peer.id)
            )
          }
        }
      }
      Row {
        Text(if current.links.len() == 1 { "1 link" } else { "{current.links.len()} links" }, class: "caption stretch")
        Button("Done", class: "primary", on_click: back)
      }
    }
  }
}
