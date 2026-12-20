import "./projects"

fn editor_heading(current: Clip, initial_format: String) -> String {
  if current.name != "" { return "Edit item" }
  if current.id != "" { return "Save clip" }
  if initial_format == "Onza" { "New snippet" } else { "New item" }
}

// Draft state belongs to this editor and survives changes of layout and project.
view ItemEditor(
  data: Library, error: String, current: Clip, initial_project: String, initial_format: String,
  back: Action, resize: Action, changed: Action<Library>, saved: Action<Library>
) uses [ui, client.clips] {
  state title: String = current.name
  state content: String = current.body
  state project: String = initial_project
  state lang: String = initial_format
  state discard: Bool = false
  state assigning: Bool = false
  state busy: Bool = false
  state failure: String = ""

  derived attachment = lang == "Image" || lang == "Files"
  derived valid = can_save(title, content) && project.trim().len() <= 60

  on_mount { ui.focus("name") }

  fn cancel() uses [ui] {
    if busy { return }
    if discard {
      discard = false
      ui.focus("name")
    } else if title != current.name || content != current.body || project != initial_project || lang != initial_format {
      discard = true
      ui.focus("keep")
    } else { back() }
  }

  fn assign_project(value: String) uses [ui] {
    project = value
    assigning = false
    ui.focus("project")
  }

  fn save_item() uses [ui, client.clips] {
    if busy { return }
    if !valid {
      failure = "Check the title, project name and content before saving."
      return
    }
    busy = true
    failure = ""
    let result = saveClip(current.id, title.trim(), content, lang, project.trim())
    busy = false
    match result {
      ok(value) => { saved(value) }
      err(reason) => { failure = reason }
    }
  }

  render {
    if assigning {
      Projects(
        data: data, error: error, selected_name: project, assigning: true, start_new: false,
        back: () => assign_project(project), resize: resize, select_project: assign_project, changed: changed
      )
    } else {
      Sheet(
        page: "edit", heading: editor_heading(current, initial_format), data: data,
        error: if failure == "" { error } else { failure }, back: cancel, resize: resize
      ) {
        Column(class: "scroll stretch fill", key: "editor", gap: 16) {
          Column(gap: 14) {
            Column(gap: 6) {
              Row {
                Text("Title")
                if title.trim().len() >= 80 {
                  Text("{title.trim().len()} / 100", class: if title.trim().len() > 100 { "error" } else { "muted" })
                }
              }
              Input(
                value: bind title, label: "Title",
                placeholder: if lang == "Plain text" { "Give this item a title" } else if attachment { "Name this clip" } else { "Name this snippet" },
                control_id: "name"
              )
            }
            Column(gap: 6) {
              Row {
                Text("Project")
                if project.trim().len() >= 45 {
                  Text("{project.trim().len()} / 60", class: if project.trim().len() > 60 { "error" } else { "muted" })
                } else {
                  Button(
                    "Choose", accessibility_label: "Choose project",
                    on_click: () => { assigning = true }
                  )
                }
              }
              Row(gap: 0) {
                Text("", class: "symbol:folder")
                Input(value: bind project, label: "Project (optional)", placeholder: "Optional", control_id: "project")
              }
            }
            if !attachment {
              Column(gap: 6) {
                Text("Format")
                Row(gap: 0) {
                  if lang == "Onza" {
                    Image(src: "./onza.svg", alt: "", class: "tile")
                  } else {
                    Text(
                      "",
                      class: if lang == "Plain text" { "symbol:doc.text" } else if lang == "Shell" { "symbol:terminal" } else { "symbol:chevron.left.forwardslash.chevron.right" }
                    )
                  }
                  Select(value: bind lang, options: languages, label: "Format")
                }
              }
            }
            if data.wide && current.id != "" {
              Row {
                Text("", class: if current.name == "" { "symbol:clock" } else { "symbol:bookmark" })
                Text(if current.name == "" { "Copied {current.stamp}" } else { "Saved {current.stamp}" })
              }
            }
          }
          Column(gap: 0) {
            Row(gap: 8) {
              Text("", class: if attachment { "symbol:folder" } else if lang == "Plain text" { "symbol:doc.text" } else { "symbol:chevron.left.forwardslash.chevron.right" })
              Text(if attachment { lang } else if lang == "Plain text" { "Content" } else { "Code" })
              if !attachment { Text(editor_stats(content, lang), class: "muted") }
            }
            if attachment {
              Column(gap: 10) {
                if lang == "Image" {
                  Image(src: "./image/{current.id}", alt: "Image preview")
                }
                Text(content)
              }
            } else {
              Column(gap: 0) {
                Textarea(
                  value: bind content, label: "Content", control_id: "content", rows: 9,
                  class: if lang == "Plain text" { "" } else if lang == "Onza" { "source onza" } else { "source" },
                  placeholder: if lang == "Plain text" { "Write or paste your text here…" } else { "Write or paste your code here…" },
                  on_submit: save_item
                )
              }
            }
          }
        }
        if discard {
          Row(key: "discard") {
            Text("Discard changes?")
            Button("Keep editing", class: "secondary", control_id: "keep", on_click: cancel)
            Button("Discard", class: "danger", on_click: back)
          }
        } else {
          Row(key: "actions") {
            Button("Cancel", class: "secondary", on_click: cancel)
            Text("⌘ ↵", class: "muted stretch")
            Button(
              if busy { "Saving…" } else if current.name != "" { "Save changes" } else { "Save" },
              class: "primary", control_id: "save", disabled: busy || !valid, on_click: save_item
            )
          }
        }
      }
    }
  }
}
