// One insertion, omission, substitution or adjacent transposition.
// Work stays bounded even if the clipboard contains very large snippets.
fn one_edit(term: String, word: String) -> Bool {
  let n = term.len()
  let m = word.len()
  if n < 5 || n > 32 || m + 1 < n || n + 1 < m { return false }
  for i in 0..n {
    if term.slice(i, i + 1) != word.slice(i, i + 1) {
      if n > m { return term.slice(i + 1, n) == word.slice(i, m) }
      if m > n { return word.slice(i + 1, m) == term.slice(i, n) }
      if term.slice(i + 1, n) == word.slice(i + 1, m) { return true }
      return i + 1 < n && term.slice(i, i + 1) == word.slice(i + 1, i + 2) && term.slice(i + 1, i + 2) == word.slice(i, i + 1) && term.slice(i + 2, n) == word.slice(i + 2, m)
    }
  }
  true
}

fn can_suggest(term: String) -> Bool {
  if term.len() < 5 || term.len() > 32 { return false }
  !term.split("").any((letter) => letter.to_lower() == letter.to_upper())
}

fn near_word(text: String, term: String) -> Bool {
  let words = text.replace("/", " ").replace("-", " ").replace(".", " ").replace("_", " ").replace("\n", " ").split(" ")
  words.any((word) => one_edit(term, word))
}

fn in_date_range(age: Int, period: String) -> Bool {
  if period == "Any time" { return true }
  if age < 0 { return false }
  if period == "Today" { return age == 0 }
  if period == "7 days" { return age < 7 }
  age < 30
}

test "Allow a single typo in words and keep numeric identifiers literal" {
  assert one_edit("proejct", "project")
  assert one_edit("cambois", "cambios")
  assert one_edit("backup", "backups")
  assert one_edit("backups", "backup")
  assert one_edit("bakcup", "backup")
  assert one_edit("bockup", "backup")
  assert !one_edit("bocket", "backup")
  assert !can_suggest("pr-42")
  assert !can_suggest("123456")
  assert !can_suggest("test")
  assert can_suggest("snippet")
  assert near_word("org/my-project", "porject")
}

test "Filter by inclusive calendar days" {
  assert in_date_range(0, "Today")
  assert !in_date_range(1, "Today")
  assert in_date_range(6, "7 days")
  assert !in_date_range(7, "7 days")
  assert in_date_range(29, "30 days")
  assert !in_date_range(30, "30 days")
  assert in_date_range(-1, "Any time")
  assert !in_date_range(-1, "30 days")
}
