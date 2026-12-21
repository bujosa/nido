import "./shared"

let project_icons = [["Folder", "Code", "Design", "Notes"], ["Web", "Launch", "Terminal", "Work"]]

fn project_symbol(icon: String) -> String {
  if icon == "Code" { return "symbol:chevron.left.forwardslash.chevron.right purple" }
  if icon == "Design" { return "symbol:paintpalette.fill orange" }
  if icon == "Notes" { return "symbol:book.closed.fill blue" }
  if icon == "Web" { return "symbol:globe blue" }
  if icon == "Launch" { return "symbol:bolt.fill orange" }
  if icon == "Terminal" { return "symbol:terminal.fill" }
  if icon == "Work" { return "symbol:briefcase.fill purple" }
  "symbol:folder.fill"
}

fn matching_cards(cards: List<ProjectCard>, query: String) -> List<ProjectCard> {
  let value = folded(query.trim())
  if value == "" { return cards }
  cards.filter((card) => folded(card.name).contains(value))
}

fn project_rows(cards: List<ProjectCard>, wide: Bool) -> List<List<ProjectCard>> {
  let mut rows: List<List<ProjectCard>> = []
  for i in 0..cards.len() {
    if !wide || i % 2 == 0 {
      if wide && i + 1 < cards.len() {
        rows = rows.concat([[cards[i], cards[i + 1]]])
      } else { rows = rows.concat([[cards[i]]]) }
    }
  }
  rows
}

fn project_icon(cards: List<ProjectCard>, name: String) -> String {
  for card in cards {
    if card.name == name { return card.icon }
  }
  "Folder"
}

fn saved_count(n: Int) -> String {
  if n == 1 { return "1 saved item" }
  "{n} saved items"
}

fn project_caption(card: ProjectCard) -> String {
  if card.count == 0 { return "No saved items yet" }
  if card.latest == "" { return saved_count(card.count) }
  "{card.count} saved  ·  {card.latest}"
}

fn project_in_schedule(backup: BackupInfo, name: String) -> Bool {
  backup.frequency != "Manual" && (backup.all_projects || backup.groups.contains(name))
}

view ProjectRow(card: ProjectCard, expanded: Bool, selected: Bool, editable: Bool, scheduled: Bool, choose: Action, edit: Action) uses [ui] {
  derived caption = if expanded { saved_count(card.count) } else { project_caption(card) }
  render {
    Row(class: if selected { "selected-card" } else { "project-card" }, gap: 5) {
      Text("", class: "tile " + project_symbol(card.icon))
      Button(
        "{card.name}\n{caption}", class: "summary stretch",
        accessibility_label: "{card.name}, {saved_count(card.count)}", on_click: choose
      )
      if expanded && card.latest != "" {
        Column(class: "latest-item", gap: 3) {
          Text("Last saved", class: "eyebrow")
          Text(card.latest, class: "single stretch")
        }
      }
      if scheduled { Text("Included in automatic backups", class: "symbol:lock.shield") }
      if selected { Text("Selected", class: "symbol:checkmark.circle.fill") }
      if editable {
        Button("Edit", class: "symbol:pencil secondary", accessibility_label: "Edit project {card.name}", on_click: edit)
      }
    }
  }
}

view ProjectFormPreview(name: String, icon: String, message: String) uses [ui] {
  render {
    Column(class: "project-preview", gap: 8, align: "center") {
      Text("", class: "project-emblem " + project_symbol(icon))
      Text(if name.trim() == "" { "Untitled project" } else { name.trim() }, class: "project-title")
      Text(message, class: "helper")
    }
  }
}

test "Project summaries use saved titles and handle older projects" {
  let card = ProjectCard(name: "Design", icon: "Design", count: 1, latest: "Palette")
  assert project_icon([card], "Design") == "Design"
  assert project_icon([], "Old") == "Folder"
  assert project_caption(card) == "1 saved  ·  Palette"
  assert saved_count(1) == "1 saved item"
  assert saved_count(0) == "0 saved items"
  assert project_rows([card, card, card], true).len() == 2
  assert project_rows([card, card], false).len() == 2
  assert matching_cards([card], " dési ").len() == 1
  assert !project_in_schedule(no_backup(), "Design")
}
