import "./project-cards"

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
  state icon: String = "Folder"
  state failure: String = ""
  state busy: Bool = false

  derived groups = data.projects
  derived matches = matching_cards(data.cards, query)
  derived two_columns = data.wide && matches.len() > 5
  derived scheduled = project_in_schedule(data.backup, project_name.trim())
  derived subtitle = if scheduled { "{data.backup.frequency} backup scheduled" } else if assigning { "Assign this project when you save." } else { "Collect notes, links and snippets here." }
  derived duplicate_project = project_exists(groups, project_name, original_project)
  derived valid_project = project_name.trim() != "" && project_name.trim().len() <= 60 && (project_name.trim() != original_project || icon != project_icon(data.cards, original_project)) && !duplicate_project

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
    icon = project_icon(data.cards, name)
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
    let name = project_name.trim()
    let result = editProject(original_project, if removing { "" } else { name }, icon)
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
        Column(class: "fill stretch", gap: 12, align: "center") {
          Text("", class: "tile symbol:trash danger")
          Subheading("Remove this project?")
          Text("“{original_project}” will be removed. Its items and links will stay in Saved.")
          Row {
            Button("Cancel", class: "link", control_id: "cancel-delete", on_click: cancel)
            Button("Remove project", class: "danger", disabled: busy, on_click: submit_project)
          }
        }
      } else if screen == "project-form" {
        Column(class: "scroll stretch fill", key: screen) {
          Column(class: "stretch", gap: 16) {
            ProjectFormPreview(name: project_name, icon: icon, message: subtitle)
            Column(gap: 8) {
              Row {
                Text("Name", class: "headline stretch")
                Text(
                  "{project_name.trim().len()} / 60",
                  class: if project_name.trim().len() > 60 { "error" } else { "muted" }
                )
              }
              Input(
                value: bind project_name, class: "field", label: "Project name", placeholder: "e.g. Website redesign",
                control_id: "project-name", disabled: busy, on_submit: submit_project
              )
              if duplicate_project {
                Text("A project with this name already exists.", class: "error")
              } else if original_project != "" && project_name.trim() != original_project {
                if project_in_schedule(data.backup, original_project) && !data.backup.all_projects {
                  Text("After renaming, update Selected projects in Backup & Restore.", class: "error")
                } else {
                  Text("Renaming updates all items in this project.", class: "helper")
                }
              }
            }
            Column(class: "stretch", gap: 8) {
              Row {
                Text("Icon", class: "headline stretch")
                Text(icon, class: "muted")
              }
              for icons in project_icons {
                Row(class: "stretch", gap: 10) {
                  for option in icons {
                    Button(option, class: "icon-option " + project_symbol(option), active: option == icon,
                      disabled: busy, accessibility_label: "{option} icon", on_click: () => { icon = option })
                  }
                }
              }
            }
          }
        }
        Row(class: "sheet-actions", gap: 10) {
          if original_project != "" {
            Button("Remove project…", class: "danger", disabled: busy, on_click: confirm_removal)
          }
          Text(" ", class: "stretch")
          Button("Cancel", class: "cancel", disabled: busy, on_click: cancel)
          Button(
            if original_project == "" { "Create project" } else { "Save changes" }, class: "commit",
            disabled: busy || !valid_project, on_click: submit_project
          )
        }
      } else {
        Row(gap: 8) {
          Input(value: bind query, kind: "search", control_id: "project-search", label: "Search projects", placeholder: "Search projects…")
          if query != "" { Button("Clear search", class: "symbol:xmark.circle.fill", on_click: () => { query = "" }) }
          Button("+ New project", class: "commit", on_click: () => start_project(""))
        }
        Column(class: "scroll stretch fill", gap: 10, key: "project-list") {
          if query.trim() == "" {
            Row(class: if selected_name == "" { "selected-card" } else { "project-card" }, gap: 5) {
              Text("", class: if assigning { "tile symbol:tray" } else { "tile symbol:square.grid.2x2.fill" })
              Button(
                if assigning { "No project\nKeep this item in Saved" } else { "All projects\n{saved_count(data.saved.len())} across your library" },
                class: "summary stretch", on_click: () => select_project("")
              )
              if selected_name == "" { Text("Selected", class: "symbol:checkmark.circle.fill") }
            }
          }
          Row(class: "stretch") {
            Text(if query.trim() == "" { "Your projects" } else { "Search results" }, class: "headline stretch")
            Text("{matches.len()}", class: "muted")
          }
          if groups.is_empty() {
            ProjectFormPreview(name: "Create your first project", icon: "Folder", message: "Group saved links, notes and code in one place.")
          } else if matches.is_empty() {
            Text("No matching projects. Create one with this name or clear the search.", class: "helper")
          }
          for row in project_rows(matches, two_columns) {
            Row(class: "stretch", gap: 12) {
              for card in row {
                ProjectRow(card: card, expanded: data.wide && !two_columns, selected: card.name == selected_name, editable: !assigning,
                  scheduled: project_in_schedule(data.backup, card.name),
                  choose: () => select_project(card.name), edit: () => start_project(card.name))
              }
              if two_columns && row.len() == 1 { Text(" ", class: "stretch") }
            }
          }
        }
        if data.backup.frequency != "Manual" {
          Row(class: "sheet-actions", gap: 6) {
            Text("", class: "symbol:lock.shield")
            Text(if data.backup.all_projects { "{data.backup.frequency} backups · All projects" } else { "{data.backup.frequency} backups · Selected projects" }, class: "helper stretch")
            if data.backup.warning != "" { Text("Check backups", class: "error") }
          }
        }
      }
    }
  }
}

view HistoryPicker(data: Library, error: String, group: String, back: Action, resize: Action, open_web: Action<Clip>, add: Action<Clip>) uses [ui] {
  state query: String = ""
  derived matches = results(data, "History", query, "")

  render {
    Sheet(page: "from-history", heading: "Add from History", data: data, error: error, back: back, resize: resize) {
      Row {
        Input(value: bind query, kind: "search", control_id: "project-search", label: "Search history", placeholder: "Search history…")
      }
      Column(class: "scroll stretch fill", gap: 5) {
        Row(gap: 8) {
          Text("", class: "tile " + project_symbol(project_icon(data.cards, group)))
          Text("Save to {group}")
        }
        if matches.is_empty() { Text("No matching clips.") }
        for clip in matches {
          Row(key: clip.id, class: "project-card", gap: 6) {
            Text("", class: "tile " + clip_symbol(row_label(clip, data.wide).icon))
            Button(headline(clip), class: "summary stretch", on_click: () => add(clip))
            if clip.address != "" { OpenLinkButton(item: clip, open_web: open_web) }
          }
        }
      }
    }
  }
}
