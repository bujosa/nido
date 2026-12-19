import { updateProjects } from "./events/editor.mjs";
import { bindKeyboard, restoreFocus } from "./events/keyboard.mjs";
import { closeRow } from "./events/rows.mjs";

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
window.addEventListener("clips-open", () => {
  closeRow();
  signal(true);
  restoreFocus({ opened: true });
});
bindKeyboard(() => perform("dismiss", ""));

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

export async function transact(action, id, name, body, language, limit, project = "", otherID = "") {
  const result = await window.webkit.messageHandlers.clips.postMessage({
    action, id, name, body, language, limit, project, otherID
  });
  if (action === "quit") return;
  if (action === "expand" || action === "compact") {
    document.querySelectorAll(".copy[title]").forEach(button => button.removeAttribute("title"));
    restoreFocus();
  }
  updateProjects(result.projects);
  return result;
}
