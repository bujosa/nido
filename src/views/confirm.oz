import "./shared"

view Confirmation(
  data: Library, error: String, screen: String, current: Clip, target_limit: Int, filtered: Bool,
  busy: Bool, back: Action, resize: Action, confirm: Action
) uses [ui] {
  render {
    Sheet(page: screen, heading: "Confirm", data: data, error: error, back: back, resize: resize) {
      Column(class: "content empty confirm", gap: 12, align: "center", key: screen) {
        if screen == "remove" && category(current) == "image" {
          Image(src: "./thumb/{current.id}", alt: "Selected image", class: "delete-preview")
        } else {
          Text("", class: "art trash")
        }
        if screen == "remove" {
          Subheading(if current.name == "" { "Delete this clip?" } else { "Delete this saved item?" })
          if current.name == "" {
            Text(headline(current), class: "delete-title")
            Text("This removes the clip from History. Saved items and your Mac’s clipboard stay intact.")
          } else {
            Text("“{current.name}” will be removed from Saved. This can’t be undone.")
            if !current.links.is_empty() { Text("Linked items will stay in your library.", class: "caption") }
          }
        } else if screen == "reduce" {
          Subheading("Keep the last {target_limit} clips?")
          Text("Older clips will be removed. Your saved items will stay in the library.")
        } else {
          Subheading(
            if data.recent.len() == 1 { "Clear 1 clip from History?" } else { "Clear all {data.recent.len()} clips from History?" }
          )
          if filtered { Text("This also removes clips outside your search.") }
          Text("Saved items and your Mac’s clipboard stay intact. This can’t be undone.")
        }
        Row(compact: "keep") {
          Button("Cancel", class: "link", control_id: "cancel-delete", on_click: back)
          Button(
            if screen == "reduce" { "Change limit" } else if screen == "clear" { "Clear history" } else { "Delete" },
            class: "danger", disabled: busy, on_click: confirm
          )
        }
      }
    }
  }
}
