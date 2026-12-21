import "./project-cards"

fn backup_count(items: List<Clip>, all_projects: Bool, groups: List<String>, unfiled: Bool) -> Int {
  items.filter((c) => if c.project == "" { unfiled } else { all_projects || groups.contains(c.project) }).len()
}

fn drive_folder(folder: String) -> Bool {
  folder.contains("/Library/CloudStorage/GoogleDrive-") && folder.contains("/My Drive/")
}

fn backup_label(info: BackupInfo) -> String {
  if info.running { return "In progress…" }
  if info.warning != "" { return "Needs attention" }
  if info.last == "" { return "Not set up" }
  "{info.frequency} · {info.last}"
}

view BackupToggle(title: String, selected: Bool, flip: Action) uses [ui] {
  render {
    Row(gap: 8) {
      Text(title, class: "stretch")
      Button(
        if selected { "On" } else { "Off" }, class: "toggle", active: selected,
        accessibility_label: title, on_click: flip
      )
    }
  }
}

view BackupLayout(wide: Bool) uses [ui] {
  render {
    if wide {
      Row(class: "field-pair", gap: 16) { Slot() }
    } else {
      Column(class: "stretch", gap: 12) { Slot() }
    }
  }
}

view BackupSettings(
  data: Library, error: String, back: Action, resize: Action, changed: Action<Library>
) uses [ui, client.clips] {
  state folder: String = data.backup.folder
  state frequency: String = data.backup.frequency
  state all_projects: Bool = data.backup.all_projects
  state groups: List<String> = data.backup.groups
  state unfiled: Bool = data.backup.unfiled
  state history: Bool = data.backup.history
  state task: String = ""
  state failure: String = ""
  derived working = task != "" || data.backup.running
  derived drive = drive_folder(folder)
  derived count = backup_count(data.saved, all_projects, groups, unfiled)
  derived project_count = if all_projects { data.projects.len() } else { groups.len() }
  derived totals = if project_count == 1 { "1 project · {count} saved" } else { "{project_count} projects · {count} saved" }
  derived nothing = count == 0 && project_count == 0 && (!history || data.recent.is_empty())
  derived active = data.backup.frequency != "Manual"
  derived pending = folder != data.backup.folder || frequency != data.backup.frequency || history != data.backup.history || unfiled != data.backup.unfiled || all_projects != data.backup.all_projects || (!all_projects && groups != data.backup.groups)

  fn toggle_group(name: String) {
    if groups.contains(name) {
      groups = groups.filter((g) => g != name)
    } else { groups = groups.concat([name]) }
  }

  fn use_drive() uses [client.clips] {
    if working { return }
    failure = ""
    task = "drive"
    let result = googleDriveFolder()
    task = ""
    match result {
      ok(path) => {
        if folder == "" && frequency == "Manual" { frequency = "Daily" }
        folder = path
      }
      err(reason) => { failure = reason }
    }
  }

  fn pick() uses [client.clips] {
    if working { return }
    failure = ""
    task = "folder"
    folder = chooseBackupFolder(folder)
    task = ""
  }

  fn perform(operation: String) uses [client.clips] {
    if working { return }
    failure = ""
    task = operation
    let result = if operation == "restore" {
      restoreBackup()
    } else if operation == "stop" {
      stopBackups()
    } else {
      writeBackup(folder, frequency, all_projects, groups, unfiled, history)
    }
    task = ""
    match result {
      ok(value) => {
        changed(value)
        if operation == "stop" { frequency = "Manual" }
      }
      err(reason) => { failure = reason }
    }
  }

  render {
    Sheet(
      page: "backups", heading: "Backup & Restore", data: data,
      error: if failure != "" { failure } else { error },
      back: () => { if !working { back() } }, resize: resize
    ) {
      Column(class: "scroll stretch fill", gap: 14, key: "backup-options") {
        Column(class: "section-card", gap: 11) {
          Row(gap: 10) {
            Text("", class: "tile symbol:lock.shield")
            Column(class: "stretch", gap: 3) {
              Subheading(if data.backup.last == "" { "Encrypted backups" } else { "Last backup" })
              Text(if data.backup.last == "" { "Set a password when you back up." } else { "{data.backup.frequency} · {data.backup.last}" }, class: "helper")
            }
            if active { Button("Turn off", disabled: working, on_click: () => perform("stop")) }
          }
          if data.backup.warning != "" { Text(data.backup.warning, class: "error") }
          if data.backup.message != "" && failure == "" {
            Text(data.backup.message, class: "accent helper")
          }
        }
        Column(class: "section-card", gap: 9) {
          Row(gap: 8) {
            Text("", class: if drive { "tile symbol:cloud.fill blue" } else { "tile symbol:folder" })
            Column(class: "stretch", gap: 2) {
              Text(if drive { "Google Drive" } else { "Backup folder" }, class: "headline")
              Text(if folder == "" { "Choose a private folder" } else { folder.split("/").last().unwrap_or(folder) }, class: "caption")
            }
            Button(if folder == "" { "Choose…" } else { "Change…" }, class: "secondary", disabled: working, on_click: pick)
          }
          if !drive {
            Button("Use Google Drive", class: "link stretch", disabled: working, on_click: use_drive)
            if folder != "" { Text(folder, class: "helper") }
          } else {
            Text("Drive for desktop syncs this folder. Check Drive for upload status.", class: "helper")
          }
        }
        BackupLayout(wide: data.wide) {
          Column(class: "section-card", gap: 11) {
            Row {
              Text("", class: "tile symbol:square.stack.3d.up")
              Text("Include", class: "headline stretch")
              Text(totals, class: "muted")
            }
            Row(class: "segments", gap: 3) {
              Button("All projects", class: "tab", active: all_projects, disabled: working, on_click: () => { all_projects = true })
              Button("Selected", class: "tab", active: !all_projects, disabled: working, on_click: () => { all_projects = false })
            }
            if !all_projects {
              if data.projects.is_empty() { Text("No projects yet.", class: "helper") }
              for card in data.cards {
                ProjectRow(card: card, expanded: false, selected: groups.contains(card.name), editable: false, scheduled: false,
                  choose: () => { if !working { toggle_group(card.name) } }, edit: () => {})
              }
              for missing in groups.filter((g) => !data.projects.contains(g)) {
                Button("Remove missing project · {missing}", class: "danger", disabled: working, on_click: () => toggle_group(missing))
              }
              Text("Only links between included items are saved.", class: "helper")
            }
            BackupToggle(title: "Saved without a project", selected: unfiled, flip: () => { if !working { unfiled = !unfiled } })
            BackupToggle(title: "Clipboard history", selected: history, flip: () => { if !working { history = !history } })
            if history { Text("History can contain sensitive text. Clearing it later won’t change existing backups.", class: "helper") }
          }
          Column(class: "section-card", gap: 11) {
            Row(gap: 8) {
              Text("", class: "tile symbol:calendar blue")
              Subheading("Frequency")
            }
            Row(class: "segments", gap: 3) {
              for option in ["Manual", "Daily", "Weekly"] {
                Button(option, class: "tab", active: frequency == option, disabled: working, on_click: () => { frequency = option })
              }
            }
            if frequency != "Manual" {
              Text("Runs while Nido is open. The backup key stays in Keychain on this Mac.", class: "helper")
            }
            if active && pending {
              Text("Your current schedule stays active until you back up or turn it off.", class: "helper")
            }
            Text("Back Up Now saves these settings. Copies stay separate. Finder files are stored as paths only.", class: "helper")
          }
        }
      }
      Row(class: "sheet-actions", gap: 10) {
        Button("Restore…", class: "cancel", disabled: working, on_click: () => perform("restore"))
        Text(if working { "Working…" } else if nothing { "No items selected" } else if pending { "Unsaved settings" } else { " " }, class: "stretch muted")
        Button(
          "Back Up Now", class: "commit", disabled: working || nothing || folder == "",
          on_click: () => perform("write")
        )
      }
    }
  }
}

test "Google Drive folders use the provider label only for My Drive" {
  assert drive_folder("/Library/CloudStorage/GoogleDrive-Example/My Drive/Nido Backups")
  assert !drive_folder("/tmp/GoogleDrive-Example/My Drive/Nido Backups")
  assert !drive_folder("")
}
