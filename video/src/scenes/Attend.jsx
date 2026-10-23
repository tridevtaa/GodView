import { spring, useCurrentFrame, useVideoConfig } from "remotion";
import { Bell, Check } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { Tap, cardStyle, ease, pressScale, useLayout } from "../ui.jsx";
import { Burst, Tilt, useLand } from "../fx.jsx";
import { Feature } from "./Feature.jsx";

// Made-up class, same names as the landing page mock.
const REGISTER = [
  ["AS", "Aarav Sharma", "#dbeafe"],
  ["IK", "Ishita Kaur", "#fce7f3"],
  ["KS", "Kabir Singh", "#ede9fe"],
  ["MJ", "Meera Joshi", "#fef3c7"],
  ["RV", "Rohan Verma", "#dcfce7"],
];
const T = { allTap: 28, cascade: 31, kabir: 58, rohan: 66, alert: 74 };
const TONE = { P: C.present, A: C.absent, L: C.leave };

function markOf(i, frame) {
  if (i === 2 && frame >= T.kabir) return ["A", T.kabir];
  if (i === 4 && frame >= T.rohan) return ["L", T.rohan];
  const at = T.cascade + i * 3;
  return frame >= at ? ["P", at] : [null, 0];
}

function Chip({ m, on, since }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = on ? spring({ frame: frame - since, fps, config: { damping: 9, mass: 0.5 } }) : 0;
  return (
    <i
      style={{
        position: "relative",
        display: "grid",
        placeItems: "center",
        width: 46,
        height: 46,
        borderRadius: 14,
        fontStyle: "normal",
        fontWeight: 800,
        fontSize: 19,
        background: on ? TONE[m] : C.surface2,
        color: on ? (m === "L" ? "#3d2a00" : "#fff") : C.text3,
        transform: `scale(${on ? 0.6 + p * 0.4 : 1})`,
        boxShadow: on ? `0 0 ${24 * (1 - Math.min(1, (frame - since) / 20))}px ${TONE[m]}` : "none",
      }}
    >
      {m}
      {m === "A" && <Tap at={T.kabir} size={56} />}
      {m === "L" && <Tap at={T.rohan} size={56} />}
    </i>
  );
}

function Register() {
  const frame = useCurrentFrame();
  const marked = Math.round(ease(frame, T.cascade, T.cascade + 16, 0, 40));
  const present = marked - (frame >= T.kabir ? 1 : 0) - (frame >= T.rohan ? 1 : 0);
  // a sheen sweeps across once the class is marked
  const sheen = ease(frame, T.cascade + 10, T.cascade + 26);
  return (
    <div style={{ ...cardStyle, width: 620, padding: "28px 30px 26px", overflow: "hidden" }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 18 }}>
        <div>
          <div style={{ fontSize: 27, fontWeight: 800 }}>Grade 3 · A</div>
          <div style={{ fontSize: 17, color: C.text3, fontWeight: 500, marginTop: 2 }}>Monday, 19 Oct</div>
        </div>
        <span style={{ padding: "9px 18px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontWeight: 800, fontSize: 19, fontVariantNumeric: "tabular-nums" }}>
          {present} of 40 present
        </span>
      </div>
      {REGISTER.map(([ini, name, tint], i) => {
        const [mark, since] = markOf(i, frame);
        return (
          <div key={name} style={{ display: "flex", alignItems: "center", gap: 16, padding: "11px 0", borderTop: `1px solid ${C.border}` }}>
            <span style={{ display: "grid", placeItems: "center", width: 50, height: 50, borderRadius: 999, background: tint, fontWeight: 800, fontSize: 17, color: C.navy }}>{ini}</span>
            <span style={{ flex: 1, fontSize: 21, fontWeight: 600 }}>{name}</span>
            <span style={{ display: "flex", gap: 8 }}>
              {["P", "A", "L"].map((m) => (
                <Chip key={m} m={m} on={mark === m} since={since} />
              ))}
            </span>
          </div>
        );
      })}
      <div style={{ display: "flex", justifyContent: "space-between", marginTop: 14 }}>
        <span
          style={{
            position: "relative",
            display: "inline-flex",
            alignItems: "center",
            gap: 8,
            padding: "13px 22px",
            borderRadius: 999,
            border: `1.5px solid ${C.border}`,
            fontWeight: 700,
            fontSize: 18,
            transform: `scale(${pressScale(frame, T.allTap)})`,
            background: frame >= T.allTap ? C.brandSoft : "#fff",
            color: frame >= T.allTap ? C.brand : C.text,
          }}
        >
          <Check size={18} weight="bold" /> All present
          <Tap at={T.allTap} />
          <Burst at={T.allTap + 1} radius={180} count={14} />
        </span>
        <span style={{ padding: "13px 24px", borderRadius: 999, background: C.brand, color: "#fff", fontWeight: 700, fontSize: 18 }}>Save attendance</span>
      </div>
      <div
        style={{
          position: "absolute",
          inset: 0,
          background: "linear-gradient(105deg, transparent 40%, rgba(255,255,255,.7) 50%, transparent 60%)",
          transform: `translateX(${-120 + sheen * 240}%)`,
          pointerEvents: "none",
        }}
      />
    </div>
  );
}

// The absent alert jumps out of the card towards the camera.
function Alert() {
  const { tall } = useLayout();
  const p = useLand(T.alert, 11);
  return (
    <div
      style={{
        ...cardStyle,
        position: "absolute",
        left: tall ? "50%" : -170,
        bottom: tall ? -150 : -90,
        display: "flex",
        alignItems: "center",
        gap: 16,
        padding: "20px 28px 20px 20px",
        borderRadius: 24,
        whiteSpace: "nowrap",
        opacity: Math.min(1, p * 2),
        transform: `${tall ? "translateX(-50%) " : ""}translateZ(${120 * p}px) translateY(${(1 - p) * -200}px) scale(${0.4 + p * 0.75}) rotate(${(1 - p) * -12 - 3}deg)`,
        boxShadow: "0 40px 80px -20px rgba(229,83,61,.55), 0 0 0 1px rgba(255,255,255,.6)",
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: 54, height: 54, borderRadius: 999, background: C.absent, color: "#fff" }}>
        <Bell size={28} weight="fill" />
      </span>
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <strong style={{ fontSize: 23, fontWeight: 800 }}>Kabir is absent today</strong>
        <span style={{ fontSize: 18, color: C.text3, fontWeight: 500 }}>Parents told at 11:00</span>
      </div>
    </div>
  );
}

export function Attend() {
  const { tall } = useLayout();
  return (
    <Feature ghost="PRESENT" kicker="ATTENDANCE" lines={["Register done.", "In one tap."]}>
      <Tilt from={[50, -50]} to={tall ? [10, 0] : [8, -16]} scale={tall ? 1.38 : 1.22}>
        <div style={{ position: "relative", transformStyle: "preserve-3d" }}>
          <Register />
          <Alert />
        </div>
      </Tilt>
    </Feature>
  );
}
