import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import {
  Bell,
  BookOpenText,
  Brain,
  Bus,
  CalendarBlank,
  CalendarCheck,
  ChartBar,
  ChatCircleText,
  CurrencyInr,
  DeviceMobile,
  Exam,
  FileXls,
  Lock,
  MapTrifold,
  MegaphoneSimple,
  Notebook,
  Receipt,
  ShieldCheck,
  Users,
  WhatsappLogo,
} from "@phosphor-icons/react";
import { C, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { NightBg } from "../fx.jsx";
import { WALL } from "../timeline.mjs";

// Everything Godview does today (from the landing page list).
const TILES = [
  [CalendarCheck, "Attendance", C.present],
  [DeviceMobile, "Parent app", C.sky],
  [BookOpenText, "Homework", C.leave],
  [Exam, "Datesheet", "#c2417a"],
  [CalendarBlank, "Calendar", C.brand],
  [MegaphoneSimple, "Noticeboard", C.gold],
  [Bell, "Notifications", C.absent],
  [CurrencyInr, "Fee structure", C.present],
  [Receipt, "Receipts", C.sky],
  [MapTrifold, "Student map", C.brand],
  [Bus, "Bus routes", C.gold],
  [ChartBar, "Results", C.violet],
  [Notebook, "Marks", C.leave],
  [FileXls, "Excel import", C.present],
  [WhatsappLogo, "WhatsApp", "#25d366"],
  [ChatCircleText, "Chat", C.sky],
  [Users, "Staff & roles", C.brand],
  [Brain, "AI insights", C.violet],
  [Lock, "Access rules", C.gold],
  [ShieldCheck, "Data in India", C.present],
];
export const COLLAPSE = WALL.collapse;

export function Wall() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const cols = tall ? 4 : 5;
  const rows = Math.ceil(TILES.length / cols);
  const tw = tall ? 228 : 300;
  const th = tall ? 270 : 196;
  const gap = tall ? 20 : 24;
  const gw = cols * tw + (cols - 1) * gap;
  const gh = rows * th + (rows - 1) * gap;

  const pull = ease(frame, 0, 44);
  const cam = interpolate(pull, [0, 1], [2.8, 0.94]);
  const rx = interpolate(pull, [0, 1], [30, 12]);
  const rz = interpolate(pull, [0, 1], [-10, -4]);

  const text = spring({ frame: frame - WALL.text, fps, config: { damping: 16, mass: 0.7 } });
  const gone = ease(frame, COLLAPSE + 4, COLLAPSE + 14);

  return (
    <AbsoluteFill style={{ fontFamily, overflow: "hidden" }}>
      <NightBg />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", perspective: 1600 }}>
        <div
          style={{
            position: "relative",
            width: gw,
            height: gh,
            flex: "none",
            transformStyle: "preserve-3d",
            transform: `scale(${cam}) rotateX(${rx}deg) rotateZ(${rz}deg)`,
          }}
        >
          {TILES.map(([Ic, label, tone], i) => {
            const c = i % cols;
            const r = Math.floor(i / cols);
            const x = c * (tw + gap);
            const y = r * (th + gap);
            const dx = x + tw / 2 - gw / 2;
            const dy = y + th / 2 - gh / 2;
            const dist = Math.hypot(dx / tw, dy / th);
            const p = spring({ frame: frame - dist * 3, fps, config: { damping: 14, mass: 0.6 } });
            const k = ease(frame, COLLAPSE + (3 - Math.min(3, dist)) * 2, COLLAPSE + 10 + (3 - Math.min(3, dist)) * 2);
            const solid = [0, 7, 9, 13, 16].includes(i);
            return (
              <div
                key={label}
                style={{
                  position: "absolute",
                  left: x,
                  top: y,
                  width: tw,
                  height: th,
                  display: "flex",
                  flexDirection: "column",
                  justifyContent: "space-between",
                  padding: tall ? 24 : 26,
                  borderRadius: 30,
                  background: solid ? "#fff" : "rgba(255,255,255,.07)",
                  border: `1px solid ${solid ? "#fff" : "rgba(255,255,255,.14)"}`,
                  boxShadow: solid ? `0 0 50px ${tone}66` : "none",
                  color: solid ? C.text : "#fff",
                  opacity: Math.min(1, p * 2) * (1 - k),
                  transform: `translate(${-dx * k}px, ${-dy * k}px) translateZ(${(1 - p) * -900}px) scale(${1 - k * 0.8}) rotate(${k * 90}deg)`,
                }}
              >
                <span style={{ display: "grid", placeItems: "center", width: 64, height: 64, borderRadius: 20, background: tone, color: "#fff" }}>
                  <Ic size={34} weight="fill" />
                </span>
                <span style={{ fontSize: tall ? 30 : 28, fontWeight: 800, letterSpacing: "-0.02em", lineHeight: 1.1 }}>{label}</span>
              </div>
            );
          })}
        </div>
      </AbsoluteFill>

      {/* dark scrim so the line reads over the wall */}
      <AbsoluteFill style={{ background: `radial-gradient(60% 40% at 50% 50%, rgba(7,10,43,${0.85 * text}) 0%, transparent 100%)`, opacity: 1 - gone }} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div
          style={{
            textAlign: "center",
            fontSize: tall ? 140 : 160,
            fontWeight: 900,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            color: "#fff",
            opacity: Math.min(1, text * 1.5) * (1 - gone),
            transform: `scale(${(0.6 + text * 0.4) * (1 - gone * 0.7)})`,
            textShadow: "0 10px 60px rgba(7,10,43,.9)",
          }}
        >
          All in
          {tall ? <br /> : " "}
          <span style={{ color: C.gold }}>one place.</span>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}
