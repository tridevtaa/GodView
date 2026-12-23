// Godview's own list for every dropdown on the site, in place of the
// browser's, as datePicker.js does for dates. The <select> stays: it holds the
// value, its label and its rules, and hears the choice as if the browser had
// made it, so forms need nothing. An option's title shows under its name.
const FIND_FROM = 12; // this many options get a box to search them
const isPick = (el) => el instanceof HTMLSelectElement && !el.multiple && !el.disabled;
const phone = () => matchMedia("(max-width: 760px)").matches;
const setValue = Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, "selectedIndex").set;

let field = null; // the select it's open for
let box, typed = "", typedAt = 0;

const card = () => box.firstChild;
const shown = () => [...box.querySelectorAll('[role="option"]:not([hidden], :disabled)')];

function close(back = true) {
  if (!field) return;
  const was = field;
  field = null;
  box.remove();
  box = null;
  was.removeAttribute("data-open");
  if (back && was.isConnected) was.focus({ preventScroll: true });
}

function pick(index) {
  const select = field;
  close();
  if (index === select.selectedIndex) return;
  setValue.call(select, index);
  select.dispatchEvent(new Event("input", { bubbles: true }));
  select.dispatchEvent(new Event("change", { bubbles: true }));
}

function place() {
  if (phone()) return;
  const c = card();
  const r = field.getBoundingClientRect();
  const below = innerHeight - r.bottom - 14;
  const above = r.top - 14;
  c.style.minWidth = `${Math.max(180, r.width)}px`;
  const up = below < Math.min(c.scrollHeight, 300) && above > below;
  c.style.maxHeight = `${Math.min(360, up ? above : below)}px`;
  c.style.top = up ? "auto" : `${r.bottom + 6}px`;
  c.style.bottom = up ? `${innerHeight - r.top + 6}px` : "auto";
  c.style.left = `${Math.max(8, Math.min(r.left, innerWidth - c.offsetWidth - 8))}px`;
}

function make(tag, attrs, text) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) node.setAttribute(k, v);
  if (text) node.textContent = text;
  return node;
}

function nameOf(select) {
  if (select.getAttribute("aria-label")) return select.getAttribute("aria-label");
  const label = select.labels?.[0];
  return (label?.querySelector("span") ?? label)?.textContent.replace(/\*/g, "").trim().slice(0, 60) || "Choose";
}

function open(select) {
  close(false);
  field = select;
  select.setAttribute("data-open", "");
  const name = nameOf(select);
  box = make("div", { class: "sm-pop" });
  const c = make("div", { class: "sm-card" });
  const list = make("div", { class: "sm-list", role: "listbox", "aria-label": name });
  [...select.options].forEach((o, i) => {
    if (o.hidden || (o.disabled && !o.value)) return; // "Choose…" that can't be chosen
    const b = make("button", { type: "button", role: "option", class: "sm-option", tabindex: "-1", "aria-selected": String(i === select.selectedIndex) });
    const words = make("span", {});
    words.append(make("span", {}, o.textContent));
    if (o.title && o.title !== o.textContent) words.append(make("small", {}, o.title));
    b.append(words);
    b.disabled = o.disabled;
    b.addEventListener("click", () => pick(i));
    list.append(b);
  });
  c.append(make("div", { class: "sm-title", "aria-hidden": "true" }, name));
  if (list.childElementCount >= FIND_FROM) {
    const find = make("input", { class: "sm-find", type: "search", placeholder: "Search", "aria-label": `Search ${name}`, autocomplete: "off" });
    const none = make("p", { class: "sm-none", hidden: "" }, "No match");
    find.addEventListener("input", () => {
      const q = find.value.trim().toLowerCase();
      for (const o of list.children) o.hidden = !o.textContent.toLowerCase().includes(q);
      none.hidden = shown().length > 0;
    });
    c.append(find);
    list.append(none);
  }
  c.append(list);
  box.append(c);
  // Not a click outside, to a menu or dialog this field may sit in
  for (const type of ["mousedown", "pointerdown", "touchstart", "click", "input", "change"]) box.addEventListener(type, (e) => e.stopPropagation());
  box.addEventListener("click", (e) => e.target === box && close());
  // A modal dialog covers everything outside it, so the list goes inside
  (select.closest("dialog[open]") ?? document.body).append(box);
  place();
  const on = list.querySelector('[aria-selected="true"]') ?? shown()[0];
  on?.scrollIntoView({ block: "center" });
  const find = c.querySelector(".sm-find");
  (find && !matchMedia("(pointer: coarse)").matches ? find : (on ?? list)).focus({ preventScroll: true });
}

function onKey(e) {
  const items = shown();
  const at = items.indexOf(document.activeElement);
  const inFind = e.target.classList?.contains("sm-find");
  const go = (i) => {
    e.preventDefault();
    items[Math.max(0, Math.min(items.length - 1, i))]?.focus();
  };
  // From the search box, down goes on from the one chosen
  const from = inFind && !e.target.value ? items.findIndex((o) => o.ariaSelected === "true") : at;
  if (e.key === "Escape") {
    e.preventDefault();
    e.stopPropagation();
    close();
  } else if (e.key === "Tab") {
    e.preventDefault();
    close();
  } else if (e.key === "ArrowDown") go(from + 1);
  else if (e.key === "ArrowUp") at === 0 && box.querySelector(".sm-find") ? (e.preventDefault(), box.querySelector(".sm-find").focus()) : go(at - 1);
  else if (e.key === "Enter" && inFind) {
    e.preventDefault(); // not the form's Enter
    items[0]?.click();
  } else if (inFind) return;
  else if ((e.key === "Enter" || e.key === " ") && at >= 0) {
    e.preventDefault();
    items[at].click();
  } else if (e.key === "Home") go(0);
  else if (e.key === "End") go(items.length - 1);
  else if (e.key.length === 1 && e.key !== " " && !e.metaKey && !e.ctrlKey) {
    // Typing a name goes to it
    typed = Date.now() - typedAt < 700 ? typed + e.key : e.key;
    typedAt = Date.now();
    const q = typed.toLowerCase();
    items.find((o) => o.textContent.toLowerCase().startsWith(q))?.focus();
  }
}

export function installSelectMenu() {
  // The browser opens its own list on press (a mouse) or on lifting a finger.
  let touch = null;
  const hit = (e) => (e.target instanceof Element ? e.target.closest("select") : null);
  addEventListener("mousedown", (e) => {
    if (field && !box.contains(e.target) && e.target !== field) close(false);
    const select = hit(e);
    if (!isPick(select) || e.button) return;
    e.preventDefault();
    if (field === select) close();
    else open(select);
  }, true);
  addEventListener("touchstart", (e) => {
    const t = e.touches[0];
    touch = isPick(hit(e)) && e.touches.length === 1 ? { x: t.clientX, y: t.clientY } : null;
  }, { capture: true, passive: true });
  addEventListener("touchend", (e) => {
    const t = e.changedTouches[0];
    const select = hit(e);
    if (!touch || !isPick(select) || Math.hypot(t.clientX - touch.x, t.clientY - touch.y) > 10) return;
    e.preventDefault(); // a tap, not a scroll
    open(select);
  }, { capture: true, passive: false });
  addEventListener("keydown", (e) => {
    if (field) return onKey(e);
    if (!isPick(e.target) || !["Enter", " ", "ArrowDown", "ArrowUp"].includes(e.key)) return;
    e.preventDefault();
    open(e.target);
  }, true);
  addEventListener("resize", () => field && place());
  addEventListener("scroll", (e) => field && !box.contains(e.target) && !phone() && (field.isConnected ? place() : close(false)), true);
}
