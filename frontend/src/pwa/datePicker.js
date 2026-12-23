import { localDay } from "../data/dates.js";

// Godview's own calendar for every date and month field on the site, in place
// of the browser's. It opens beside the field (a sheet from the bottom on a
// phone) and writes the day back as if it had been typed, so forms need
// nothing. Typing a date still works.
const MONTHS = Array.from({ length: 12 }, (_, i) => new Date(2024, i, 1).toLocaleDateString("en-IN", { month: "short" }));
const pad = (n) => String(n).padStart(2, "0");
const isDate = (el) => el instanceof HTMLInputElement && (el.type === "date" || el.type === "month") && !el.disabled;
const setValue = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set;
const CARET = '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M10 3 5 8l5 5"/></svg>';

let field = null; // the input it's open for
let box, view, at, focusDay; // view: days, months or years. at: the month on show

function el(tag, attrs = {}, ...kids) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) if (v === true) node.setAttribute(k, ""); else if (v !== false && v != null) node.setAttribute(k, v);
  node.append(...kids);
  return node;
}

function button(label, attrs, onClick) {
  const b = el("button", { type: "button", ...attrs });
  b.innerHTML = label;
  b.addEventListener("click", onClick);
  return b;
}

// Between the field's first and last day. Compared as text, as far as both go.
const allowed = (key) => {
  const { min, max } = field;
  return !(min && key < min.slice(0, key.length)) && !(max && key > max.slice(0, key.length));
};

function pick(value) {
  const input = field;
  close();
  setValue.call(input, value);
  input.dispatchEvent(new Event("input", { bubbles: true }));
  input.dispatchEvent(new Event("change", { bubbles: true }));
}

function close() {
  if (!field) return;
  field.readOnly = field.dataset.dpWas === "1";
  delete field.dataset.dpWas;
  field = null;
  box.remove();
  box = null;
}

function step(n) {
  if (view === "days") at = new Date(at.getFullYear(), at.getMonth() + n, 1);
  else at = new Date(at.getFullYear() + n * (view === "months" ? 1 : 12), at.getMonth(), 1);
  draw();
}

function draw(focus) {
  const y = at.getFullYear();
  const m = at.getMonth();
  const now = localDay();
  const from = y - (y % 12);
  const title = view === "days" ? at.toLocaleDateString("en-IN", { month: "long", year: "numeric" }) : view === "months" ? y : `${from} to ${from + 11}`;
  const last = view === "days" ? localDay(new Date(y, m, 0)) : view === "months" ? String(y - 1) : String(from - 1);
  const next = view === "days" ? localDay(new Date(y, m + 1, 1)) : view === "months" ? String(y + 1) : String(from + 12);
  const head = el("div", { class: "dp-head" });
  head.append(
    button(CARET, { class: "dp-nav", "aria-label": "Back", disabled: !allowed(last) }, () => step(-1)),
    button(`${title}`, { class: "dp-title", "aria-live": "polite", disabled: view === "years" }, () => {
      view = view === "days" ? "months" : "years";
      draw();
    }),
    button(CARET, { class: "dp-nav is-next", "aria-label": "Next", disabled: !allowed(next) }, () => step(1))
  );

  const grid = el("div", { class: `dp-grid is-${view}` });
  if (view === "days") {
    for (const d of ["M", "T", "W", "T", "F", "S", "S"]) grid.append(el("span", { "aria-hidden": "true" }, d));
    const lead = (new Date(y, m, 1).getDay() + 6) % 7; // weeks start on Monday
    const count = new Date(y, m + 1, 0).getDate();
    for (let d = 1; d <= count; d++) {
      const key = `${y}-${pad(m + 1)}-${pad(d)}`;
      const on = key === field.value;
      const b = button(d, {
        class: `dp-day${on ? " is-on" : ""}${key === now ? " is-now" : ""}`,
        "data-key": key,
        disabled: !allowed(key),
        "aria-pressed": String(on),
        "aria-label": new Date(y, m, d).toLocaleDateString("en-IN", { weekday: "long", day: "numeric", month: "long", year: "numeric" }),
      }, () => pick(key));
      if (d === 1) b.style.gridColumnStart = lead + 1;
      grid.append(b);
    }
  } else if (view === "months") {
    MONTHS.forEach((name, i) => {
      const key = `${y}-${pad(i + 1)}`;
      grid.append(button(name, { class: `dp-big${field.value.slice(0, 7) === key ? " is-on" : ""}`, disabled: !allowed(key) }, () => {
        if (field.type === "month") return pick(key);
        at = new Date(y, i, 1);
        view = "days";
        draw();
      }));
    });
  } else {
    for (let n = from; n < from + 12; n++) {
      grid.append(button(n, { class: `dp-big${field.value.slice(0, 4) === String(n) ? " is-on" : ""}`, disabled: !allowed(String(n)) }, () => {
        at = new Date(n, m, 1);
        view = "months";
        draw();
      }));
    }
  }

  const foot = el("div", { class: "dp-foot" });
  const today = field.type === "month" ? now.slice(0, 7) : now;
  if (!field.required && field.value && !field.closest(".att-day, .is-kept")) foot.append(button("Clear", { class: "dp-clear" }, () => pick("")));
  if (allowed(today)) foot.append(button(field.type === "month" ? "This month" : "Today", { class: "dp-today" }, () => pick(today)));

  box.firstChild.replaceChildren(head, grid, ...(foot.childNodes.length ? [foot] : []));
  place();
  if (focus) box.querySelector(`[data-key="${focusDay}"]`)?.focus();
}

function place() {
  if (matchMedia("(max-width: 760px)").matches) return;
  const card = box.firstChild;
  const r = field.getBoundingClientRect();
  const { offsetWidth: w, offsetHeight: h } = card;
  const below = innerHeight - r.bottom - 8;
  card.style.top = `${Math.max(8, below >= h || below >= r.top ? Math.min(r.bottom + 8, innerHeight - h - 8) : r.top - h - 8)}px`;
  card.style.left = `${Math.max(8, Math.min(r.left + (r.width < w ? (r.width - w) / 2 : 0), innerWidth - w - 8))}px`;
}

function open(input, focus) {
  close();
  field = input;
  input.dataset.dpWas ??= input.readOnly ? "1" : "0";
  view = input.type === "month" ? "months" : "days";
  const start = input.value || (input.max && input.max < localDay() ? input.max : input.min && input.min > localDay() ? input.min : localDay());
  at = new Date(Number(start.slice(0, 4)), Number(start.slice(5, 7)) - 1, 1);
  focusDay = start;
  box = el("div", { class: "dp" }, el("div", { class: "dp-card", role: "dialog", "aria-label": "Choose a date" }));
  // Not a click outside, to a menu or dialog this field may sit in
  for (const type of ["mousedown", "pointerdown", "click"]) box.addEventListener(type, (e) => e.stopPropagation());
  box.addEventListener("click", (e) => e.target === box && close());
  // A modal dialog covers everything outside it, so the calendar goes inside
  (input.closest("dialog[open]") ?? document.body).append(box);
  draw(focus);
}

function moveFocus(days) {
  const d = new Date(`${focusDay}T12:00:00`);
  d.setDate(d.getDate() + days);
  const key = localDay(d);
  if (!allowed(key)) return;
  focusDay = key;
  at = new Date(d.getFullYear(), d.getMonth(), 1);
  draw(true);
}

export function installDatePicker() {
  // On touch, a field that's read-only for the moment doesn't open the phone's own calendar.
  addEventListener("pointerdown", (e) => {
    if (e.pointerType !== "touch" || !isDate(e.target) || e.target.readOnly) return;
    const input = e.target;
    input.dataset.dpWas = "0";
    input.readOnly = true;
    setTimeout(() => {
      if (field === input || input.dataset.dpWas !== "0") return;
      input.readOnly = false;
      delete input.dataset.dpWas;
    }, 900);
  }, true);
  addEventListener("mousedown", (e) => field && !box.contains(e.target) && e.target !== field && close(), true);
  addEventListener("click", (e) => {
    const input = e.target instanceof Element && (isDate(e.target) ? e.target : e.target.closest("label")?.querySelector(".att-day-pick input"));
    if (!isDate(input) || (input.readOnly && input.dataset.dpWas !== "0")) return;
    e.preventDefault();
    if (field !== input) open(input);
  }, true);
  addEventListener("keydown", (e) => {
    if (!field) {
      if (isDate(e.target) && !e.target.readOnly && (e.key === " " || e.key === "Enter" && e.target.closest(".att-day-pick") || (e.key === "ArrowDown" && e.altKey))) {
        e.preventDefault();
        open(e.target, true);
      }
      return;
    }
    const inGrid = e.target.classList?.contains("dp-day");
    const days = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 }[e.key];
    if (e.key === "Escape") {
      const input = field;
      e.preventDefault();
      e.stopPropagation();
      close();
      input.focus();
    } else if (inGrid && days) {
      e.preventDefault();
      moveFocus(days);
    } else if (e.key === "Tab" && !box.contains(e.target)) close();
  }, true);
  addEventListener("resize", () => field && place());
  addEventListener("scroll", (e) => field && !box.contains(e.target) && !matchMedia("(max-width: 760px)").matches && (field.isConnected ? place() : close()), true);
}
