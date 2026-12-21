import "./preview"
import "./project-cards"

fn preview_kind(item: Clip) -> String {
  if item.address != "" { return describe_link(item.address).kind }
  if category(item) == "code" { return format_of(item) }
  if category(item) == "text" && item.name != "" { return "Note" }
  format_of(item)
}

view Inspector(
  data: Library, item: Clip, copied: String, open_group: Action<String>, open_peer: Action<Clip>, open_web: Action<Clip>,
  detail: Action, link: Action, remove: Action, edit: Action, copy: Action
) uses [ui, client.clips] {
  derived label = row_label(item, true)
  derived kind = preview_kind(item)
  derived saved = item.name != ""
  derived peers = connected(data, item)
  render {
    Column(class: "inspector", gap: 0) {
      Row(class: "inspector-tools", gap: 6) {
        Text("", class: clip_symbol(label.icon))
        Text(kind, class: "caption stretch")
        Button("Expand", class: "symbol:arrow.up.left.and.arrow.down.right", accessibility_label: "Open preview (Space)", on_click: detail)
        Button(if saved { "Edit" } else { "Save" }, class: "secondary", on_click: edit)
        Button(if copied == item.id { "Copied ✓" } else { "Copy  ↵" }, class: "primary", control_id: "copy-selected", on_click: copy)
      }
      Column(class: "scroll stretch fill", gap: 16, key: item.id) {
        Column(class: "reading", gap: 16) {
          if saved {
            Text(item.name, class: "reading-title")
          }
          ClipContent(item: item, open_web: open_web)
          if saved {
            Column(class: "related", gap: 5) {
              if peers.is_empty() {
                Row(class: "stretch", gap: 0) {
                  Text("", class: "symbol:link")
                  Button("Link another item", class: "link", on_click: link)
                }
              } else {
                Row {
                  Text("Related items", class: "section")
                  Button("+ Link", class: "link", accessibility_label: "Link related items", on_click: link)
                }
              }
              for peer in peers {
                RelatedRow(key: peer.id, item: peer, open_peer: open_peer, open_web: open_web)
              }
            }
          }
        }
      }
      Column(class: "metadata", gap: 4) {
        if item.project != "" {
          Row(gap: 3) {
            Text("", class: project_symbol(project_icon(data.cards, item.project)))
            Button(item.project, class: "summary stretch", accessibility_label: "View project {item.project}", on_click: () => open_group(item.project))
          }
        }
        Row(class: "stretch", gap: 6) {
          Text(if saved { "Saved  ·  {item.stamp}" } else { "Copied  ·  {item.stamp}" }, class: "caption stretch")
          if item.language != "Image" && item.language != "Files" {
            Text(editor_stats(item.body, format_of(item)), class: "caption")
          }
          Button("Delete", class: "symbol:trash danger", accessibility_label: "Delete", on_click: remove)
        }
      }
    }
  }
}
