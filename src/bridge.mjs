// One outstanding waiter. Coalesce pasteboard updates while Onza renders a snapshot.
let pending = null;
let wake;
function signal(opened) {
  if (wake) {
    wake(opened);
    wake = undefined;
  } else {
    pending = opened || pending === true;
  }
}
window.addEventListener("clips-changed", () => signal(false));

// Copy and open-link only need to acknowledge the requesting window.
export function perform(action, id) {
  return window.webkit.messageHandlers.clips.postMessage({ action, id });
}

export function next_change() {
  if (pending !== null) {
    const opened = pending;
    pending = null;
    return opened;
  }
  return new Promise(resolve => { wake = resolve; });
}

// Add native macOS suggestions without changing the text field's edit/undo behavior.
const suggestions = document.createElement("datalist");
suggestions.id = "project-names";
document.body.append(suggestions);
export async function transact(action, id, name, body, language, limit, project = "", otherID = "") {
  const result = await window.webkit.messageHandlers.clips.postMessage({
    action, id, name, body, language, limit, project, otherID
  });
  if (action === "dismiss" || action === "quit") return;
  if (action === "expand" || action === "compact") {
    document.querySelectorAll(".copy[title]").forEach(button => button.removeAttribute("title"));
  }
  suggestions.replaceChildren(...result.projects.map(name => new Option(name, name)));
  return result;
}

const control = id => document.querySelector(`[data-ae-id="${id}"]`);

// A row has just two resting positions. Neither a swipe nor a mouse release
// invokes a button. Only the explicit Delete action opens confirmation.
const revealedRow = () => document.querySelector(".item[data-revealed]");
let wheelRow;
let wheelTimer;
function closeRow(row = revealedRow()) {
  if (!row) return;
  if (row === wheelRow) {
    clearTimeout(wheelTimer);
    wheelRow = null;
    row.removeAttribute("data-dragging");
  }
  row.scrollTo({ left: 0, behavior: "instant" });
  row.removeAttribute("data-revealed");
}

function settleRow(row, cancelled = false) {
  const end = row.scrollWidth - row.clientWidth;
  const reveal = !cancelled && row.scrollLeft >= end / 2;
  row.removeAttribute("data-dragging");
  row.scrollTo({ left: reveal ? end : 0 });
}

let drag;
let suppressClick = false;
// Defer snapping until the gesture ends. Small trackpad deltas otherwise
// snap back to zero independently on some versions of WebKit.
document.addEventListener("wheel", event => {
  if (drag || event.ctrlKey || Math.abs(event.deltaX) <= 1.3 * Math.abs(event.deltaY)) return;
  const row = event.target.closest(".item");
  if (!row?.querySelector(".row-delete")) return;
  event.preventDefault();
  if (wheelRow && wheelRow !== row) closeRow(wheelRow);
  wheelRow = row;
  row.setAttribute("data-dragging", "");
  const unit = event.deltaMode === 0 ? 1 : event.deltaMode === 1 ? 16 : row.clientWidth;
  row.scrollLeft += event.deltaX * unit;
  clearTimeout(wheelTimer);
  wheelTimer = setTimeout(() => {
    wheelRow = null;
    settleRow(row);
  }, 110);
}, { passive: false });

document.addEventListener("pointerdown", event => {
  suppressClick = false;
  const row = event.target.closest(".item");
  const open = revealedRow();
  if (open !== row) closeRow(open);
  if (event.pointerType !== "mouse" || event.button !== 0 || !row?.querySelector(".row-delete")) return;
  drag = { row, id: event.pointerId, x: event.clientX, y: event.clientY, start: row.scrollLeft };
});
document.addEventListener("pointermove", event => {
  if (!drag || event.pointerId !== drag.id) return;
  const { row, x, y, start } = drag;
  const dx = x - event.clientX;
  if (!row.hasAttribute("data-dragging")) {
    if (Math.abs(dx) < 6) return;
    if (Math.abs(dx) < Math.abs(y - event.clientY) || !row.isConnected) {
      drag = null;
      return;
    }
    row.setPointerCapture(event.pointerId);
    row.setAttribute("data-dragging", "");
    suppressClick = true;
  }
  row.scrollLeft = start + dx;
});
function endDrag(event) {
  if (!drag || event.pointerId !== drag.id) return;
  const { row } = drag;
  drag = null;
  if (!row.hasAttribute("data-dragging")) return;
  settleRow(row, event.type !== "pointerup");
}
document.addEventListener("pointerup", endDrag);
document.addEventListener("pointercancel", endDrag);
document.addEventListener("lostpointercapture", endDrag);
document.addEventListener("click", event => {
  const open = revealedRow();
  if ((suppressClick && event.detail > 0) || (open?.contains(event.target) && event.target.matches(".copy"))) {
    event.preventDefault();
    event.stopImmediatePropagation();
    if (!suppressClick) closeRow(open);
  }
  suppressClick = false;
}, true);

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
  if (target.matches?.(".item")) {
    const revealed = target.scrollLeft > 1;
    if (revealed && !target.hasAttribute("data-revealed")) closeRow();
    target.toggleAttribute("data-revealed", revealed);
  }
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

window.addEventListener("clips-open", () => {
  closeRow();
  signal(true);
  const search = control("search");
  search?.focus();
  search?.select();
});

// Disable text substitutions before typing source code, including after switching views.
document.addEventListener("focusin", ({ target }) => {
  if (!target.matches("input, textarea")) return;
  if (target === control("project")) target.setAttribute("list", suggestions.id);
  target.spellcheck = false;
  target.setAttribute("autocorrect", "off");
  target.setAttribute("autocapitalize", "off");
  target.setAttribute("autocomplete", "off");
  const field = document.querySelector(".numbered textarea");
  if (field) alignEditor(field);
});

document.addEventListener("mouseover", ({ target }) => {
  if (target.matches(".row-delete")) {
    target.title = "Delete · Swipe left to reveal";
    return;
  }
  if (target.matches(".icon, .copy, .resize")) target.title = target.classList.contains("copy") && !target.closest(".wide")
    ? "Copy and close" : target.getAttribute("aria-label") ?? target.textContent;
});

document.addEventListener("keydown", event => {
  if (event.isComposing || event.defaultPrevented || event.altKey || event.ctrlKey) return;
  const { key, metaKey, target } = event;
  const search = control("search");
  let button;
  if ((key === "Escape" && !metaKey && !event.shiftKey) || (metaKey && key === "w")) {
    event.preventDefault();
    if (!event.repeat) transact("dismiss", "", "", "", "", 0);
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
