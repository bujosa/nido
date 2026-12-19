// Add native macOS suggestions without changing the text field's edit/undo behavior.
const suggestions = document.createElement("datalist");
suggestions.id = "project-names";
document.body.append(suggestions);

export function updateProjects(projects) {
  suggestions.replaceChildren(...projects.map(name => new Option(name, name)));
}

// The native textarea owns selection, undo and IME. The other layers only paint.
function alignEditor(field) {
  const draft = field.closest(".numbered");
  if (!draft) return;
  const gutter = draft.querySelector(".gutter");
  const mirror = draft.querySelector(".mirror pre");
  gutter.setAttribute("aria-hidden", "true");
  gutter.scrollTop = field.scrollTop;
  if (mirror) {
    mirror.closest(".mirror").setAttribute("aria-hidden", "true");
    mirror.scrollTop = field.scrollTop;
    mirror.scrollLeft = field.scrollLeft;
  }
}

document.addEventListener("scroll", ({ target }) => {
  if (target instanceof HTMLTextAreaElement) alignEditor(target);
}, true);
document.addEventListener("compositionstart", ({ target }) => {
  if (target.matches("textarea")) target.classList.add("composing");
});
document.addEventListener("compositionend", ({ target }) => {
  target.classList.remove("composing");
});
document.addEventListener("input", ({ target }) => {
  if (target.matches("textarea, select")) {
    requestAnimationFrame(() => {
      const field = document.querySelector(".numbered textarea");
      if (field) alignEditor(field);
    });
  }
});

// Disable text substitutions before typing source code, including after switching views.
document.addEventListener("focusin", ({ target }) => {
  if (!target.matches("input, textarea")) return;
  if (target.dataset.aeId === "project") target.setAttribute("list", suggestions.id);
  target.spellcheck = false;
  target.setAttribute("autocorrect", "off");
  target.setAttribute("autocapitalize", "off");
  target.setAttribute("autocomplete", "off");
  const field = document.querySelector(".numbered textarea");
  if (field) alignEditor(field);
});
