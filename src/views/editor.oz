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
  derived numbered = lang != "Plain text" && content.len() < 32000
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
    let result = transact("save", current.id, title.trim(), content, lang, 0, project.trim(), "")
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
        Column(class: "editor content", key: "editor", gap: 16) {
          Column(class: if attachment { "fields attachment" } else { "fields" }, gap: 14) {
            Column(class: "field title-field", gap: 6) {
              Row(class: "field-header", compact: "keep") {
                Text("Title", class: "label")
                if title.trim().len() >= 80 {
                  Text("{title.trim().len()} / 100", class: if title.trim().len() > 100 { "limit exceeded" } else { "limit" })
                }
              }
              Input(
                value: bind title, label: "Title",
                placeholder: if lang == "Plain text" { "Give this item a title" } else if attachment { "Name this clip" } else { "Name this snippet" },
                control_id: "name"
              )
            }
            Column(class: "field project-field", gap: 6) {
              Row(class: "field-header", compact: "keep") {
                Text("Project", class: "label")
                if project.trim().len() >= 45 {
                  Text("{project.trim().len()} / 60", class: if project.trim().len() > 60 { "limit exceeded" } else { "limit" })
                } else {
                  Button(
                    "Choose", class: "choose-project", accessibility_label: "Choose project",
                    on_click: () => { assigning = true }
                  )
                }
              }
              Row(class: "input-wrap", compact: "keep", gap: 0) {
                Text("", class: "glyph files")
                Input(value: bind project, label: "Project (optional)", placeholder: "Optional", control_id: "project")
              }
            }
            if !attachment {
              Column(class: "field format-field", gap: 6) {
                Text("Format", class: "label")
                Row(class: "input-wrap language", compact: "keep", gap: 0) {
                  if lang == "Onza" {
                    Image(src: "./onza.svg", alt: "", class: "language-logo")
                  } else {
                    Text(
                      "",
                      class: if lang == "Plain text" { "glyph lines" } else if lang == "Shell" { "glyph terminal" } else { "glyph code" }
                    )
                  }
                  Select(value: bind lang, options: languages, label: "Format")
                }
              }
            }
            if data.wide && current.id != "" {
              Row(class: "origin", compact: "keep") {
                Text("", class: if current.name == "" { "glyph history" } else { "glyph bookmark" })
                Text(if current.name == "" { "Copied {current.stamp}" } else { "Saved {current.stamp}" })
              }
            }
          }
          Column(class: "canvas", gap: 0) {
            Row(class: "canvas-head", compact: "keep", gap: 8) {
              Text("", class: if attachment { "glyph files" } else if lang == "Plain text" { "glyph lines" } else { "glyph code" })
              Text(if attachment { lang } else if lang == "Plain text" { "Content" } else { "Code" }, class: "label")
              if !attachment { Text(editor_stats(content, lang), class: "limit") }
            }
            if attachment {
              Column(class: "attachment-body", gap: 10) {
                if lang == "Image" {
                  Image(src: "./image/{current.id}", alt: "Image preview", class: "picture")
                }
                Text(content, class: "paths")
              }
            } else {
              Column(class: if numbered { "draft numbered" } else { "draft" }, gap: 0) {
                if numbered {
                  Text(line_numbers(content), class: "gutter")
                  if lang == "Onza" {
                    CodeBlock(code: content + "\n ", lang: lang, copyable: false, class: "mirror")
                  }
                }
                Textarea(
                  value: bind content, label: "Content", control_id: "content", rows: 9,
                  class: if lang == "Plain text" { "note" } else { "source" },
                  placeholder: if lang == "Plain text" { "Write or paste your text here…" } else { "Write or paste your code here…" },
                  on_submit: save_item
                )
              }
            }
          }
        }
        if discard {
          Row(class: "bottom discard", compact: "keep", key: "discard") {
            Text("Discard changes?", class: "label")
            Button("Keep editing", class: "secondary", control_id: "keep", on_click: cancel)
            Button("Discard", class: "danger", on_click: back)
          }
        } else {
          Row(class: "bottom form-actions", compact: "keep", key: "actions") {
            Button("Cancel", class: "secondary", on_click: cancel)
            Text("⌘ ↵", class: "shortcut")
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
