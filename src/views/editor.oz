import "./projects"

fn editor_heading(current: Clip, code: Bool) -> String {
  if current.name != "" { return "Edit item" }
  if current.id != "" { return "Save clip" }
  if code { "New snippet" } else { "New item" }
}

fn editor_guidance(title: String, project: String, content: String, stamp: String) -> String {
  if title.trim().len() > 100 { return "Title exceeds 100 characters" }
  if project.trim().len() > 60 { return "Project exceeds 60 characters" }
  if title.trim() == "" {
    return if content.trim() == "" { "Title and content required" } else { "Title required" }
  }
  if content.trim() == "" { return "Content required" }
  stamp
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

  derived code = !attachment && lang != "Plain text"
  derived guidance = editor_guidance(title, project, content, current.stamp)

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
        page: "edit", heading: editor_heading(current, code), data: data,
        error: if failure == "" { error } else { failure }, back: cancel, resize: resize
      ) {
        Column(class: "writing-area", gap: if data.wide { 17 } else { 13 }) {
          Row(class: "title-field", gap: 8) {
            Input(
              value: bind title, label: "Title", class: "title-input", control_id: "name",
              placeholder: if attachment { "Name this clip" } else if code { "Name this snippet" } else { "Give this item a title" }
            )
            if title.trim().len() >= 80 {
              Text("{title.trim().len()} / 100", class: if title.trim().len() > 100 { "error" } else { "muted" })
            }
          }
          Row(class: "field-pair", gap: if data.wide { 18 } else { 10 }) {
            Column(class: "stretch", gap: 7) {
              Row(gap: 4) {
                Text("Project", class: "field-label")
                if project.trim().len() >= 45 {
                  Text("{project.trim().len()} / 60", class: if project.trim().len() > 60 { "error" } else { "muted" })
                }
              }
              Row(class: "field-shell", gap: 8) {
                Text("", class: project_symbol(project_icon(data.cards, project)))
                Input(value: bind project, class: "embedded", label: "Project (optional)", placeholder: "No project", control_id: "project")
                Button("Choose", class: "symbol:chevron.down", accessibility_label: "Choose project", on_click: () => { assigning = true })
              }
            }
            if !attachment {
              Column(class: "stretch", gap: 7) {
                Text("Format", class: "field-label")
                Row(class: "field-shell", gap: 8) {
                  Text("", class: if !code { "symbol:doc.text blue" } else if lang == "Shell" { "symbol:terminal" } else { "symbol:chevron.left.forwardslash.chevron.right purple" })
                  Select(value: bind lang, options: languages, label: "Format", class: "embedded", control_id: "format")
                }
              }
            }
          }
          Column(class: "stretch fill", gap: 9) {
            Row(gap: 7) {
              Text("", class: if attachment { "symbol:folder" } else if code { "symbol:chevron.left.forwardslash.chevron.right purple" } else { "symbol:doc.text blue" })
              Text(if attachment { lang } else if code { "Code" } else { "Content" }, class: "headline stretch")
              if !attachment { Text(editor_stats(content, lang), class: "counter") }
            }
            if attachment {
              Column(class: "scroll stretch fill card", gap: 10) {
                if lang == "Image" {
                  Image(src: "./image/{current.id}", alt: "Image preview")
                }
                Text(content)
              }
            } else {
              Textarea(
                value: bind content, label: "Content", control_id: "content", rows: 9,
                class: if lang == "Plain text" { "" } else if lang == "Onza" { "source onza" } else { "source" },
                placeholder: if code { "Write or paste your code here…" } else { "Write or paste your text here…" },
                on_submit: save_item
              )
            }
          }
        }
        if discard {
          Row(class: "sheet-actions", key: "discard") {
            Text("Discard changes?", class: "headline stretch")
            Button("Keep editing", class: "secondary", control_id: "keep", on_click: cancel)
            Button("Discard", class: "danger", on_click: back)
          }
        } else {
          Row(class: "sheet-actions", key: "actions", gap: 10) {
            Text(if guidance == "" { " " } else { guidance }, class: if title.trim().len() > 100 || project.trim().len() > 60 { "error stretch" } else { "helper stretch" })
            Button("Cancel", class: "cancel", on_click: cancel)
            Button(
              if busy { "Saving…" } else if current.name != "" { "Save changes   ⌘ ↵" } else { "Save   ⌘ ↵" },
              accessibility_label: if current.name != "" { "Save changes (⌘Return)" } else { "Save (⌘Return)" },
              class: "commit", control_id: "save", disabled: busy || !valid, on_click: save_item
            )
          }
        }
      }
    }
  }
}
