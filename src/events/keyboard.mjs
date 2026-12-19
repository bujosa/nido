const control = id => document.querySelector(`[data-ae-id="${id}"]`);

// Moving the WebView to another window can focus its first button. Remember
// only the last field ID so a hidden draft can resume at the same field.
let lastField;
document.addEventListener("focusin", ({ target }) => {
  if (target.matches("input, textarea")) lastField = target.dataset.aeId;
});

export function restoreFocus({ opened = false } = {}) {
  requestAnimationFrame(() => {
    const search = control("search");
    const target = search || control("cancel-delete") || control("keep")
      || (lastField && control(lastField)) || control("project-name")
      || control("project-search") || control("link-search") || control("name");
    target?.focus({ preventScroll: true });
    if (opened) search?.select();
  });
}

export function bindKeyboard(dismiss) {
  document.addEventListener("keydown", event => {
    if (event.isComposing || event.defaultPrevented || event.altKey || event.ctrlKey) return;
    const { key, metaKey, target } = event;
    const search = control("search");
    let button;
    if ((key === "Escape" && !metaKey && !event.shiftKey) || (metaKey && key === "w")) {
      event.preventDefault();
      if (!event.repeat) dismiss();
      return;
    }
    if ((key === "Backspace" || key === "Delete") && target.matches(".copy")) {
      const remove = target.closest(".item").querySelector(".row-delete");
      if (remove) {
        event.preventDefault();
        if (!event.repeat) remove.click();
        return;
      }
    }
    if (metaKey) {
      const field = search ?? control("link-search") ?? control("project-search");
      if (key === "f" && field) {
        field.focus();
        field.select();
        event.preventDefault();
        return;
      }
      if (key === "l") button = control("expand");
      if (key === "n") button = control("new");
      if (key === "Enter") button = control("save");
      if (["1", "2", "3", "4"].includes(key)) button = document.querySelectorAll(".tabs button")[Number(key) - 1];
    } else if (search && (target === search || target.matches(".copy"))) {
      const rows = [...document.querySelectorAll(".copy")];
      const index = rows.indexOf(target);
      if (key === "ArrowDown" || key === "ArrowUp") {
        event.preventDefault();
        const next = Math.min(rows.length - 1, index + (key === "ArrowDown" ? 1 : -1));
        const row = rows[next];
        (row ?? search).focus();
        if (row && control("copy-selected")) row.click();
        return;
      }
      if (key === "Enter") button = control("copy-selected") ?? (target === search ? rows[0] : target);
      if (key === " " && index >= 0) button = target.closest(".item").querySelector(".preview");
    }
    if (button) {
      event.preventDefault();
      button.click();
    }
  });
}
