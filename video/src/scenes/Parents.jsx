import { interpolate, useCurrentFrame } from "remotion";
import { BookOpenText, ChartBar, CheckCircle, CurrencyInr, Exam, MegaphoneSimple } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { LogoMark, cardStyle, ease, useLayout } from "../ui.jsx";
import { Tilt, useLand } from "../fx.jsx";
import { Feature } from "./Feature.jsx";
import { PARENTS } from "../timeline.mjs";

const TILES = [
  [CurrencyInr, "Fees", "All paid", "#f1f7e0", "#5a7d0c"],
  [ChartBar, "Results", "Term 1 · 86%", "#f0edfb", "#6b4fc4"],
  [BookOpenText, "Homework", "2 for tomorrow", "#fdf6e6", "#a8670a"],
  [Exam, "Datesheet", "Maths, 3 Nov", "#fdecf3", "#c2417a"],
];
const DAYS = Array.from({ length: 16 }, (_, i) => (i === 9 ? "A" : "P"));

// Notifications that fly in and land around the phone: [icon, tone, title, body, at, wide xy, tall xy].
const PINGS = [
  [CheckCircle, C.present, "Ishita reached school", "Present today · 7:52", PARENTS.pings[0], [-330, -330], [-290, -480]],
  [BookOpenText, C.leave, "Homework for tomorrow", "Maths, page 42", PARENTS.pings[1], [380, -160], [290, -310]],
  [ChartBar, C.violet, "Term 1 results are out", "Ishita scored 86%", PARENTS.pings[2], [-330, 330], [-290, 290]],
  [MegaphoneSimple, C.brand, "Annual day on 14 Nov", "New notice from school", PARENTS.pings[3], [390, 200], [290, 480]],
];

function Phone() {
  const frame = useCurrentFrame();
  return (
    <div
      style={{
        ...cardStyle,
        width: 420,
        height: 840,
        borderRadius: 64,
        border: "12px solid #15161c",
        background: C.appBg,
        overflow: "hidden",
        padding: "56px 22px 22px",
        display: "flex",
        flexDirection: "column",
        gap: 16,
        boxShadow: "0 60px 120px -30px rgba(0,0,0,.7), 0 0 0 2px rgba(116,191,242,.35), 0 0 80px rgba(116,191,242,.25)",
      }}
    >
      <div style={{ position: "absolute", top: 12, left: "50%", width: 120, height: 32, marginLeft: -60, borderRadius: 999, background: "#15161c" }} />
      <div style={{ display: "flex", alignItems: "center", gap: 14, marginTop: 6 }}>
        <span style={{ display: "grid", placeItems: "center", width: 56, height: 56, borderRadius: 999, background: "#fce7f3", fontWeight: 800, fontSize: 19, color: C.navy }}>IK</span>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 22, fontWeight: 800 }}>Ishita</div>
          <div style={{ fontSize: 15, color: C.text3, fontWeight: 500 }}>Grade 5 · B</div>
        </div>
        <LogoMark size={34} />
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 }}>
        {TILES.map(([Ic, label, value, bg, ink], i) => {
          const p = ease(frame, 8 + i * 3, 22 + i * 3);
          return (
            <div key={label} style={{ display: "flex", flexDirection: "column", gap: 4, padding: "16px 16px 18px", borderRadius: 22, background: bg, color: ink, opacity: p, transform: `translateY(${(1 - p) * 30}px)` }}>
              <Ic size={26} weight="bold" />
              <span style={{ fontSize: 15, fontWeight: 700, marginTop: 6 }}>{label}</span>
              <strong style={{ fontSize: 18, fontWeight: 800, color: C.text }}>{value}</strong>
            </div>
          );
        })}
      </div>
      <div style={{ padding: "16px 18px", borderRadius: 22, background: "#fff", border: `1px solid ${C.border}` }}>
        <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 12 }}>
          <span style={{ fontSize: 16, fontWeight: 800 }}>Attendance · Oct</span>
          <span style={{ fontSize: 15, fontWeight: 800, color: C.present }}>94%</span>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(8, 1fr)", gap: 7 }}>
          {DAYS.map((d, i) => {
            const p = ease(frame, 18 + i, 26 + i);
            return <span key={i} style={{ height: 22, borderRadius: 7, background: d === "A" ? C.absent : C.present, opacity: 0.15 + p * 0.85 }} />;
          })}
        </div>
      </div>
      <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "flex-end", gap: 10 }}>
        {[
          ["Ishita did well in the science quiz today!", false, PARENTS.chats[0]],
          ["Thank you, ma’am 🙏", true, PARENTS.chats[1]],
        ].map(([text, out, at]) => {
          const p = ease(frame, at, at + 8);
          return (
            <span
              key={text}
              style={{
                alignSelf: out ? "flex-end" : "flex-start",
                maxWidth: "82%",
                padding: "12px 16px",
                borderRadius: 20,
                background: out ? C.brand : "#fff",
                color: out ? "#fff" : C.text,
                border: out ? "none" : `1px solid ${C.border}`,
                fontSize: 17,
                fontWeight: 500,
                opacity: p,
                transform: `scale(${0.7 + p * 0.3})`,
                transformOrigin: out ? "right bottom" : "left bottom",
              }}
            >
              {text}
            </span>
          );
        })}
      </div>
    </div>
  );
}

function Ping({ icon: Ic, tone, title, body, at, xy, i }) {
  const frame = useCurrentFrame();
  const p = useLand(at, 12);
  const [x, y] = xy;
  // Fly in from far off-screen on the same side, then bob gently.
  const fromX = x < 0 ? -1400 : 1400;
  const bob = Math.sin((frame + i * 20) / 14) * 8;
  return (
    <div
      style={{
        ...cardStyle,
        position: "absolute",
        left: "50%",
        top: "50%",
        display: "flex",
        alignItems: "center",
        gap: 14,
        padding: "16px 24px 16px 16px",
        borderRadius: 24,
        whiteSpace: "nowrap",
        transform: `translate(-50%,-50%) translate(${interpolate(p, [0, 1], [fromX, x])}px, ${y + bob + (1 - p) * -200}px) translateZ(${80 + i * 20}px) rotate(${(1 - p) * (x < 0 ? -30 : 30) + (i % 2 ? 3 : -3)}deg)`,
        opacity: Math.min(1, p * 3),
        boxShadow: `0 30px 60px -20px rgba(0,0,0,.6), 0 0 40px ${tone}55`,
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: 48, height: 48, borderRadius: 14, background: tone, color: "#fff" }}>
        <Ic size={26} weight="fill" />
      </span>
      <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
        <strong style={{ fontSize: 20, fontWeight: 800 }}>{title}</strong>
        <span style={{ fontSize: 16, color: C.text3, fontWeight: 500 }}>{body}</span>
      </div>
    </div>
  );
}

export function Parents() {
  const { tall } = useLayout();
  return (
    <Feature ghost="PARENTS" kicker="PARENT APP" lines={["Parents,", "in the loop."]} glow={C.violet}>
      <div style={{ position: "relative", transformStyle: "preserve-3d" }}>
        <Tilt from={[20, 70]} to={tall ? [4, -6] : [4, -14]} scale={tall ? 0.95 : 1.0}>
          <div style={{ position: "relative", transformStyle: "preserve-3d" }}>
            <Phone />
            {PINGS.map(([icon, tone, title, body, at, w, t], i) => (
              <Ping key={title} icon={icon} tone={tone} title={title} body={body} at={at} xy={tall ? t : w} i={i} />
            ))}
          </div>
        </Tilt>
      </div>
    </Feature>
  );
}
