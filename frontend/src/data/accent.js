import { useSyncExternalStore } from "react";

const DEFAULT_ACCENT = { key: "onyx", name: "Onyx", main: "#1e293b", deep: "#020617" };

// The colours a school can pick (schools.theme_color), the same eight as the
// phone app (mobile/lib/theme.dart). [deep] is where the main card's
// gradient ends. Each passes 4.5:1 for white text on it, and for itself on
// the page and on its own tint. Owners set the school's; anyone can swap it
// for their own, on this device.
export const ACCENTS = [
  { key: "iris", name: "Iris", main: "#4c5af0", deep: "#2a36c2" },
  { key: "violet", name: "Violet", main: "#7c3aed", deep: "#4c1d95" },
  { key: "orchid", name: "Orchid", main: "#a21caf", deep: "#701a75" },
  { key: "berry", name: "Berry", main: "#be185d", deep: "#831843" },
  { key: "sunset", name: "Sunset", main: "#c2410c", deep: "#7c2d12" },
  { key: "emerald", name: "Emerald", main: "#047857", deep: "#064e3b" },
  { key: "ocean", name: "Ocean", main: "#0e7490", deep: "#164e63" },
  DEFAULT_ACCENT,
];

export const accentFor = (key) => ACCENTS.find((a) => a.key === key) ?? DEFAULT_ACCENT;

const MINE = "godview.accent.mine";
let school = DEFAULT_ACCENT.key;
let mine = (() => {
  try {
    return localStorage.getItem(MINE);
  } catch {
    return null;
  }
})();
const listeners = new Set();

const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const mix = (a, b, t) => {
  const [x, y] = [rgb(a), rgb(b)];
  return `#${x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, "0")).join("")}`;
};

// The colour in use: this person's own, or their school's.
export const currentAccent = () => accentFor(mine ?? school);
export const schoolAccent = () => accentFor(school);

// Repaints the page: App.css reads these for buttons, links, focus rings,
// the active tab and Home's main card.
function apply() {
  const a = currentAccent();
  const s = document.documentElement.style;
  s.setProperty("--brand", a.main);
  s.setProperty("--action", a.key === "onyx" ? a.deep : a.main);
  s.setProperty("--card-start", a.key === "onyx" ? "#424347" : a.main);
  s.setProperty("--brand-hover", mix(a.main, a.deep, 0.35));
  s.setProperty("--brand-deep", a.deep);
  s.setProperty("--brand-edge", a.key === "onyx" ? a.deep : "#1d2366");
  s.setProperty("--brand-mid", mix(a.main, a.deep, 0.45));
  s.setProperty("--brand-light", mix(a.main, "#ffffff", 0.3));
  s.setProperty("--brand-soft", mix(a.main, "#ffffff", 0.92));
  s.setProperty("--brand-rgb", rgb(a.main).join(" "));
  s.setProperty("--tag", mix(a.main, "#ffffff", 0.1));
  listeners.forEach((f) => f());
}

// Follow a school's colour (its theme_color).
export function followSchoolAccent(key) {
  const k = accentFor(key).key;
  if (k !== school || !document.documentElement.style.getPropertyValue("--brand")) {
    school = k;
    apply();
  }
}

// This person's own colour, on this device. Null, or the school's, follows the school again.
export function setMyAccent(key) {
  mine = key == null || key === school ? null : accentFor(key).key;
  try {
    if (mine) localStorage.setItem(MINE, mine);
    else localStorage.removeItem(MINE);
  } catch {
    // private browsing: for this visit only
  }
  apply();
}

export function setSchoolAccentNow(key) {
  school = accentFor(key).key;
  setMyAccent(null);
}

// Re-renders when the colour changes.
export const useAccent = () =>
  useSyncExternalStore(
    (f) => {
      listeners.add(f);
      return () => listeners.delete(f);
    },
    () => mine ?? school
  );
