import { loadFont } from "@remotion/google-fonts/Montserrat";

// Same tokens as frontend/src/App.css and landing.css.
export const { fontFamily } = loadFont("normal", {
  weights: ["500", "600", "700", "800"],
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
};

export const GRADIENT = `linear-gradient(100deg, ${C.deep} 0%, ${C.brand} 55%, ${C.sky} 100%)`;

export const rupees = (n) => "₹" + Math.round(n).toLocaleString("en-IN");
