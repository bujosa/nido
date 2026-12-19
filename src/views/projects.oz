import "./shared"

fn projects_heading(screen: String, original_project: String, assigning: Bool) -> String {
  if screen == "remove-project" { return "Confirm" }
  if screen == "project-form" {
    return if original_project == "" { "New project" } else { "Edit project" }
  }
  if assigning { "Choose project" } else { "Projects" }
}

// One picker serves the Library and the item editor. A project is created
// immediately, but assigning it to a draft doesn't save the draft.
view Projects(
  data: Library, error: String, selected_name: String, assigning: Bool, start_new: Bool,
  back: Action, resize: Action, select_project: Action<String>, changed: Action<Library>
) uses [ui, client.clips] {
  state screen: String = if start_new { "project-form" } else if assigning { "assign" } else { "projects" }
  state query: String = ""
  state project_name: String = ""
  state original_project: String = ""
  state failure: String = ""
  state busy: Bool = false

  derived groups = data.projects
  derived matches = matching_projects(groups, query)
  derived duplicate_project = project_exists(groups, project_name, original_project)
  derived valid_project = project_name.trim() != "" && project_name.trim().len() <= 60 && project_name.trim() != original_project && !duplicate_project

  on_mount {
    ui.focus(if start_new { "project-name" } else { "project-search" })
  }

  fn cancel() uses [ui] {
    if busy { return }
    failure = ""
    if screen == "remove-project" {
      screen = "project-form"
      ui.focus("project-name")
    } else if screen == "project-form" && !start_new {
      screen = if assigning { "assign" } else { "projects" }
      ui.focus("project-search")
    } else { back() }
  }

  fn start_project(name: String) uses [ui] {
    original_project = name
    project_name = if name == "" { query.trim() } else { name }
    screen = "project-form"
    ui.focus("project-name")
  }

  fn confirm_removal() uses [ui] {
    screen = "remove-project"
    ui.focus("cancel-delete")
  }

  fn submit_project() uses [ui, client.clips] {
    let removing = screen == "remove-project"
    if busy || (!removing && !valid_project) { return }
    busy = true
    failure = ""
    let action = if removing { "remove-project" } else if original_project == "" { "create-project" } else { "rename-project" }
    let name = project_name.trim()
    let result = transact(action, "", name, "", "", 0, original_project, "")
    busy = false
    match result {
      ok(value) => {
        changed(value)
        select_project(if removing { "" } else { name })
      }
      err(reason) => { failure = reason }
    }
  }

  render {
    Sheet(
      page: screen, heading: projects_heading(screen, original_project, assigning), data: data,
      error: if failure == "" { error } else { failure }, back: cancel, resize: resize
    ) {
      if screen == "remove-project" {
        Column(class: "content empty confirm", gap: 12, align: "center") {
          Text("", class: "art trash")
          Subheading("Remove this project?")
          Text("“{original_project}” will be removed. Its items and links will stay in Saved.")
          Row(compact: "keep") {
            Button("Cancel", class: "link", control_id: "cancel-delete", on_click: cancel)
            Button("Remove project", class: "danger", disabled: busy, on_click: submit_project)
          }
        }
      } else if screen == "project-form" {
        Column(class: "content editor project-form", key: screen) {
          Column(class: "project-sheet", gap: 20) {
            Text("", class: "art files")
            Column(class: "field", gap: 8) {
              Row(class: "field-header", compact: "keep") {
                Text("Project name", class: "label")
                Text(
                  "{project_name.trim().len()} / 60",
                  class: if project_name.trim().len() > 60 { "limit exceeded" } else { "limit" }
                )
              }
              Input(
                value: bind project_name, label: "Project name", placeholder: "e.g. Website redesign",
                control_id: "project-name", disabled: busy, on_submit: submit_project
              )
              if duplicate_project {
                Text("A project with this name already exists.", class: "project-warning")
              } else if original_project != "" {
                Text("Renaming this project updates all items in it.", class: "helper")
              } else if assigning {
                Text("Your draft will use this project when you save it.", class: "helper")
              } else {
                Text("Keep clips, notes and code snippets together. You can add items later.", class: "helper")
              }
            }
            Row(class: "project-actions", compact: "keep") {
              Button("Cancel", class: "secondary", disabled: busy, on_click: cancel)
              Button(
                if original_project == "" { "Create project" } else { "Save changes" }, class: "primary",
                disabled: busy || !valid_project, on_click: submit_project
              )
            }
            if original_project != "" {
              Button("Remove project…", class: "danger", disabled: busy, on_click: confirm_removal)
            }
          }
        }
      } else {
        Row(class: "find", compact: "keep") {
          Input(value: bind query, control_id: "project-search", label: "Search projects", placeholder: "Search projects…")
        }
        Column(
          class: if assigning { "content choices project-choices pending-draft" } else { "content choices project-choices" },
          gap: 5
        ) {
          if query == "" {
            Button(
              if assigning { "No project" } else { "All projects" }, class: "project all",
              active: selected_name == "", on_click: () => select_project("")
            )
          }
          if groups.is_empty() {
            Text("Create a project to organize your saved items.", class: "hint")
          } else if matches.is_empty() {
            Text("No matching projects.", class: "hint")
          }
          for p in matches {
            Row(class: "project-choice", key: p, compact: "keep") {
              Button(p, class: "project files", active: p == selected_name, on_click: () => select_project(p))
              if !assigning {
                Button("Edit", class: "icon pencil", accessibility_label: "Edit project {p}", on_click: () => start_project(p))
              }
            }
          }
        }
        Row(class: "bottom", compact: "keep", justify: "between") {
          Button("Cancel", class: "secondary", on_click: cancel)
          Button("+ New project", class: "primary", on_click: () => start_project(""))
        }
      }
    }
  }
}

view HistoryPicker(data: Library, error: String, group: String, back: Action, resize: Action, add: Action<Clip>) uses [ui] {
  state query: String = ""
  derived matches = results(data, "History", query, "")

  render {
    Sheet(page: "from-history", heading: "Add from History", data: data, error: error, back: back, resize: resize) {
      Row(class: "find", compact: "keep") {
        Input(value: bind query, control_id: "project-search", label: "Search history", placeholder: "Search history…")
      }
      Column(class: "content choices project-choices", gap: 5) {
        Row(class: "context", compact: "keep", gap: 8) {
          Text("", class: "glyph files")
          Text("Save to {group}", class: "label")
        }
        if matches.is_empty() { Text("No matching clips.", class: "hint") }
        for clip in matches {
          Button(headline(clip), class: "project clipboard", key: clip.id, on_click: () => add(clip))
        }
      }
    }
  }
}
