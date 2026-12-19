// A row has just two resting positions. Neither a swipe nor a mouse release
// invokes a button. Only the explicit Delete action opens confirmation.
const revealedRow = () => document.querySelector(".item[data-revealed]");
let wheelRow;
let wheelTimer;
export function closeRow(row = revealedRow()) {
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

document.addEventListener("scroll", ({ target }) => {
  if (target.matches?.(".item")) {
    const revealed = target.scrollLeft > 1;
    if (revealed && !target.hasAttribute("data-revealed")) closeRow();
    target.toggleAttribute("data-revealed", revealed);
  }
}, true);

document.addEventListener("mouseover", ({ target }) => {
  if (target.matches(".row-delete")) {
    target.title = "Delete · Swipe left to reveal";
    return;
  }
  if (target.matches(".icon, .copy, .resize")) target.title = target.classList.contains("copy") && !target.closest(".wide")
    ? "Copy and close" : target.getAttribute("aria-label") ?? target.textContent;
});
