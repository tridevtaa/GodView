import { spring, useCurrentFrame, useVideoConfig } from "remotion";
import { ArrowRight, Bus, ChartBar, Check, CurrencyInr, Sparkle } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { Tap, cardStyle, ease, pressScale, useLayout } from "../ui.jsx";
import { Burst, Tilt } from "../fx.jsx";
import { Feature } from "./Feature.jsx";
import { AI } from "../timeline.mjs";

// The app's AI card ("What AI thinks can help"): it reads the fee, route and result
// figures, then lists what needs attention with one action each. Made-up figures.
const VIOLET = "#8b5cf6";
const SOURCES = ["Fees", "Routes", "Results"];
const ROWS = [
  [C.absent, CurrencyInr, "₹3.4L", "overdue", "62 parents are 2 months behind", "Send reminders"],
  ["#c27c0e", Bus, "92%", "seats taken", "Route 2 is full. Bus 4 has room.", "Move Saha to Bus 4"],
  [C.brand, ChartBar, "58%", "average", "Grade 7 Maths needs help", "See 9 students"],
];
const ROW_H = 132;

function Row({ row, at, first, t, pointer }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const [tone, Ic, stat, label, title, action] = row;
  const p = spring({ frame: frame - at, fps, config: { damping: 14, mass: 0.6 } });
  const sent = first && frame >= t.sent;
  const flash = ease(frame, at, at + 16);
  const shimmer = ((frame * 3) % 200) - 50;
  return (
    <div style={{ position: "relative", height: ROW_H, marginTop: 12 }}>
      {/* skeleton while the AI reads */}
      <div
        style={{
          position: "absolute",
          inset: 0,
          borderRadius: 20,
          background: `linear-gradient(100deg, #f1edfb ${shimmer - 30}%, #fbf9ff ${shimmer}%, #f1edfb ${shimmer + 30}%)`,
          opacity: 1 - Math.min(1, p * 2),
        }}
      />
      <div
        style={{
          position: "absolute",
          inset: 0,
          display: "flex",
          gap: 16,
          padding: "18px 20px",
          borderRadius: 20,
          background: "#fff",
          border: `1px solid ${C.border}`,
          boxShadow: `0 0 ${30 * (1 - flash)}px ${tone}88`,
          opacity: Math.min(1, p * 2),
          transform: `translateY(${(1 - p) * 24}px) scale(${0.94 + p * 0.06})`,
        }}
      >
        <span style={{ flex: "none", display: "grid", placeItems: "center", width: 46, height: 46, borderRadius: 14, background: `${tone}1f`, color: tone }}>
          <Ic size={24} weight="bold" />
        </span>
        <div style={{ flex: 1, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ fontSize: 19, fontWeight: 500, color: C.text3 }}>
            <strong style={{ fontSize: 26, fontWeight: 700, color: tone, letterSpacing: "-0.02em", marginRight: 6 }}>{stat}</strong>
            {label}
          </div>
          <div style={{ fontSize: 22, fontWeight: 600, color: C.text, letterSpacing: "-0.01em" }}>{title}</div>
          <span
            style={{
              position: "relative",
              alignSelf: "flex-start",
              display: "inline-flex",
              alignItems: "center",
              gap: 6,
              marginTop: 4,
              fontSize: 18,
              fontWeight: 600,
              color: sent ? C.present : tone,
              transform: first ? `scale(${pressScale(frame, t.tap)})` : undefined,
            }}
          >
            {sent ? <Check size={18} weight="bold" /> : null}
            {sent ? "Sent to 62 parents" : action}
            {!sent && <ArrowRight size={17} weight="bold" />}
            {first && (pointer ? pointer(t.tap) : <Tap at={t.tap} size={56} />)}
            {first && <Burst at={t.sent} radius={170} count={14} />}
          </span>
        </div>
      </div>
    </div>
  );
}

// t: the cues (the light cut has its own); pointer(at): optional cursor to tap with.
export function AiCard({ t = AI, pointer }) {
  const frame = useCurrentFrame();
  const done = frame >= t.rows[0];
  // a violet line scans down the card while it reads
  const scan = ease(frame, t.scan, t.rows[0], 0, 1);
  const pulse = 0.35 + 0.65 * Math.abs(Math.sin(frame / 6));
  return (
    <div
      style={{
        ...cardStyle,
        width: 640,
        padding: "24px 24px 26px",
        overflow: "hidden",
        border: `1px solid ${VIOLET}38`,
        background: `radial-gradient(90% 120% at 100% 0%, rgba(139,92,246,.14), transparent 55%), linear-gradient(135deg, #faf7ff, #fff)`,
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
        <span style={{ display: "grid", placeItems: "center", width: 52, height: 52, borderRadius: 16, background: `linear-gradient(135deg, ${VIOLET}, #6366f1)`, color: "#fff" }}>
          <Sparkle size={28} weight="fill" />
        </span>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 25, fontWeight: 600 }}>What AI thinks can help</div>
          <div style={{ display: "flex", alignItems: "center", gap: 8, fontSize: 17, fontWeight: 500, color: done ? C.text3 : "#6d3fd8", marginTop: 2 }}>
            {!done && <span style={{ width: 9, height: 9, borderRadius: 999, background: VIOLET, opacity: pulse }} />}
            {done ? "Just now" : "Analysing"}
          </div>
        </div>
      </div>
      <div style={{ display: "flex", gap: 8, marginTop: 18 }}>
        {SOURCES.map((s, i) => {
          const read = frame >= t.scan + 8 + i * 9;
          return (
            <span
              key={s}
              data-mark={`chip-${s.toLowerCase()}`}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 6,
                padding: "7px 14px",
                borderRadius: 999,
                fontSize: 16,
                fontWeight: 600,
                background: read ? "#efe9fd" : C.surface2,
                color: read ? "#6d3fd8" : C.text3,
              }}
            >
              {read && <Check size={15} weight="bold" />}
              {s}
            </span>
          );
        })}
      </div>
      {ROWS.map((row, i) => (
        <Row key={row[2]} row={row} at={t.rows[i]} first={i === 0} t={t} pointer={pointer} />
      ))}
      {!done && frame >= t.scan && (
        <div
          style={{
            position: "absolute",
            left: 0,
            right: 0,
            top: `${scan * 100}%`,
            height: 90,
            marginTop: -90,
            background: `linear-gradient(180deg, transparent, rgba(139,92,246,.18))`,
            borderBottom: `2px solid ${VIOLET}`,
            pointerEvents: "none",
          }}
        />
      )}
    </div>
  );
}

export function Insights() {
  const { tall } = useLayout();
  return (
    <Feature ghost="INSIGHTS" kicker="AI INSIGHTS" lines={["AI spots it.", "You fix it."]} glow={C.violet} glow2={C.sky}>
      <Tilt from={[40, 45]} to={tall ? [6, 0] : [6, -14]} scale={tall ? 1.3 : 1.1}>
        <AiCard />
      </Tilt>
    </Feature>
  );
}
