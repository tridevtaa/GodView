import { loadFont } from "@remotion/google-fonts/Montserrat";

// Same tokens as frontend/src/App.css and landing.css.
export const { fontFamily } = loadFont("normal", {
  weights: ["500", "600", "700", "800", "900"],
  subsets: ["latin", "latin-ext"],
});

export const C = {
  page: "#ffffff",
  appBg: "#faf9f6",
  text: "#111111",
  text2: "#444444",
  text3: "#6b6b6b",
  border: "#e4e4e8",
  surface2: "#f3f4fa",
  brand: "#5b68c4",
  brandSoft: "#eceefa",
  navy: "#1d2366",
  deep: "#070f99",
  sky: "#74bff2",
  gold: "#f5b83d",
  present: "#16a34a",
  absent: "#e5533d",
  leave: "#f0b429",
  success: "#5a7d0c",
  successSoft: "#f1f7e0",
  night: "#070a2b",
  night2: "#141a5c",
  violet: "#6b4fc4",
};

export const GRADIENT = `linear-gradient(100deg, ${C.deep} 0%, ${C.brand} 55%, ${C.sky} 100%)`;

export const rupees = (n) => "₹" + Math.round(n).toLocaleString("en-IN");

export const SKY_GRADIENT = `linear-gradient(100deg, ${C.sky} 0%, #ffffff 60%, ${C.gold} 100%)`;
export const BEAT = 15; // 120 BPM at 30fps

// Solid colour at t (0 to 1) along sky, white, gold. Used per letter, where a CSS gradient would restart.
const STOPS = [[116, 191, 242], [255, 255, 255], [245, 184, 61]];
export const ramp = (t) => {
  const x = Math.max(0, Math.min(1, t)) * (STOPS.length - 1);
  const i = Math.min(STOPS.length - 2, Math.floor(x));
  const k = x - i;
  const c = STOPS[i].map((v, j) => Math.round(v + (STOPS[i + 1][j] - v) * k));
  return `rgb(${c.join(",")})`;
};
