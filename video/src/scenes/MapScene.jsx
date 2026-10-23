import { useCurrentFrame } from "remotion";
import { GraduationCap, MapTrifold } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { Split, cardStyle, ease, useLayout, usePop } from "../ui.jsx";

// Same made-up villages as the landing page mock: [name, students, x%, y%].
const VILLAGES = [
  ["Rampur", 64, 50, 30],
  ["Saha", 27, 36, 22],
  ["Kalpi", 18, 68, 30],
  ["Alipur", 12, 64, 66],
  ["Bihta", 7, 28, 57],
  ["Khera", 6, 80, 52],
  ["Dheen", 3, 18, 44],
  ["Sohana", 2, 88, 18],
  ["Tandwal", 4, 10, 66],
];
const TIER = [
  [50, "#1d2366", "#fff"],
  [20, "#3a46a0", "#fff"],
  [10, "#5b68c4", "#fff"],
  [5, "#f0b429", "#3d2a00"],
  [0, "#e5533d", "#fff"],
];
const tier = (n) => TIER.find(([min]) => n >= min);
const RINGS = [
  [5, 120, 91],
  [10, 220, 143],
  [15, 320, 161],
];
const SCHOOL = [52, 48];
const T = { roads: 0, rings: 8, bubbles: 16, card: 40 };

function Bubble({ name, n, x, y, i }) {
  const p = usePop(T.bubbles + i * 2, { damping: 10, mass: 0.5 });
  const [, bg, ink] = tier(n);
  const s = 36 + Math.min(30, Math.sqrt(n) * 3.4);
  return (
    <span
      title={name}
      style={{
        position: "absolute",
        left: `${x}%`,
        top: `${y}%`,
        width: s,
        height: s,
        marginLeft: -s / 2,
        marginTop: -s / 2,
        display: "grid",
        placeItems: "center",
        borderRadius: 999,
        background: bg,
        color: ink,
        border: "3px solid #fff",
        boxShadow: "0 6px 14px -4px rgba(29,35,102,.4)",
        fontWeight: 700,
        fontSize: s * 0.36,
        transform: `scale(${p})`,
        zIndex: 2,
      }}
    >
      {n}
    </span>
  );
}

function MapCard() {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  const draw = ease(frame, T.roads, T.roads + 26);
  const card = usePop(T.card, { damping: 13, mass: 0.7 });
  const road = (d, w, color = "#fff") => (
    <path d={d} fill="none" stroke={color} strokeWidth={w} strokeLinecap="round" vectorEffect="non-scaling-stroke" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
  );
  return (
    <div style={{ position: "relative" }}>
      <div style={{ ...cardStyle, width: 720, height: 600, overflow: "hidden", background: "#eef2e6" }}>
        <svg viewBox="0 0 100 100" preserveAspectRatio="none" style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }}>
          {road("M-5 70 C 20 60, 35 52, 52 48 S 85 30, 105 22", 10)}
          {road("M30 -5 C 38 20, 46 36, 52 48 S 60 80, 58 105", 10)}
          {road("M-5 30 C 20 34, 40 40, 52 48", 5)}
          {road("M52 48 C 66 56, 80 60, 105 64", 5)}
          {road("M10 105 C 20 80, 24 70, 28 66", 5)}
          {road("M74 -5 C 74 14, 72 24, 76 36 S 92 44, 105 40", 8, "#bfe0f7")}
        </svg>
        {RINGS.map(([km, r, count], i) => {
          const p = usePop(T.rings + i * 4, { damping: 16 });
          return (
            <div key={km}>
              <span
                style={{
                  position: "absolute",
                  left: `${SCHOOL[0]}%`,
                  top: `${SCHOOL[1]}%`,
                  width: r * 2,
                  height: r * 2,
                  marginLeft: -r,
                  marginTop: -r,
                  borderRadius: 999,
                  border: `2.5px dashed ${C.brand}`,
                  background: "rgba(91,104,196,.06)",
                  transform: `scale(${p})`,
                  opacity: p,
                }}
              />
              <span
                style={{
                  position: "absolute",
                  left: `calc(${SCHOOL[0]}% - ${r * 0.71}px)`,
                  top: `calc(${SCHOOL[1]}% + ${r * 0.71}px)`,
                  transform: `translate(-50%, -50%) scale(${p})`,
                  padding: "5px 11px",
                  borderRadius: 999,
                  background: "#fff",
                  boxShadow: "0 4px 10px -4px rgba(0,0,0,.2)",
                  fontSize: 15,
                  fontWeight: 600,
                  color: C.text2,
                  whiteSpace: "nowrap",
                  zIndex: 1,
                }}
              >
                <strong style={{ color: C.navy }}>{km} km</strong> {count}
              </span>
            </div>
          );
        })}
        {VILLAGES.map(([name, n, x, y], i) => (
          <Bubble key={name} name={name} n={n} x={x} y={y} i={i} />
        ))}
        <span
          style={{
            position: "absolute",
            left: `${SCHOOL[0]}%`,
            top: `${SCHOOL[1]}%`,
            width: 58,
            height: 58,
            marginLeft: -29,
            marginTop: -29,
            display: "grid",
            placeItems: "center",
            borderRadius: 18,
            background: C.gold,
            color: C.navy,
            border: "3px solid #fff",
            boxShadow: "0 8px 18px -6px rgba(0,0,0,.35)",
            transform: `scale(${usePop(4, { damping: 10 })})`,
            zIndex: 3,
          }}
        >
          <GraduationCap size={30} weight="bold" />
        </span>
      </div>
      <div
        style={{
          ...cardStyle,
          position: "absolute",
          right: tall ? -10 : -60,
          bottom: tall ? -70 : -50,
          padding: "18px 22px",
          borderRadius: 22,
          opacity: Math.min(1, card * 1.5),
          transform: `translateY(${(1 - card) * 30}px) scale(${0.85 + card * 0.15})`,
        }}
      >
        <div style={{ fontSize: 22, fontWeight: 700 }}>Saha</div>
        <div style={{ fontSize: 16, color: C.text3, fontWeight: 500, marginBottom: 10 }}>27 students · 19 by bus</div>
        <div style={{ display: "flex", gap: 6 }}>
          {["Grade 2 · 6", "Grade 5 · 4", "KG 1 · 3"].map((c) => (
            <span key={c} style={{ padding: "5px 10px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontSize: 14, fontWeight: 600, whiteSpace: "nowrap" }}>
              {c}
            </span>
          ))}
        </div>
      </div>
    </div>
  );
}

export function MapScene() {
  return (
    <Split kicker="Student map" icon={MapTrifold} title="See where your students come from." accent={["come", "from."]} wideScale={1.05} tallScale={1.2}>
      <MapCard />
    </Split>
  );
}
