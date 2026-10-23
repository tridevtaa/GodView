import { useCurrentFrame, useVideoConfig, spring } from "remotion";
import { Bell, CalendarCheck, Check } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { Split, Tap, Toast, cardStyle, ease, pressScale } from "../ui.jsx";

// Made-up class, same names as the landing page mock.
const REGISTER = [
  ["AS", "Aarav Sharma", "#dbeafe"],
  ["IK", "Ishita Kaur", "#fce7f3"],
  ["KS", "Kabir Singh", "#ede9fe"],
  ["MJ", "Meera Joshi", "#fef3c7"],
  ["RV", "Rohan Verma", "#dcfce7"],
];
const T = { allTap: 22, cascade: 25, kabir: 52, rohan: 60, toast: 68 };
const TONE = { P: C.present, A: C.absent, L: C.leave };

// Which mark a row shows at this frame, and when it was set.
function markOf(i, frame) {
  if (i === 2 && frame >= T.kabir) return ["A", T.kabir];
  if (i === 4 && frame >= T.rohan) return ["L", T.rohan];
  const at = T.cascade + i * 3;
  return frame >= at ? ["P", at] : [null, 0];
}

function Chip({ m, on, since }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = on ? spring({ frame: frame - since, fps, config: { damping: 10, mass: 0.5 } }) : 0;
  return (
    <i
      style={{
        position: "relative",
        display: "grid",
        placeItems: "center",
        width: 44,
        height: 44,
        borderRadius: 13,
        fontStyle: "normal",
        fontWeight: 700,
        fontSize: 18,
        background: on ? TONE[m] : C.surface2,
        color: on ? (m === "L" ? "#3d2a00" : "#fff") : C.text3,
        transform: `scale(${on ? 0.7 + p * 0.3 : 1})`,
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
  return (
    <div style={{ position: "relative" }}>
      <div style={{ ...cardStyle, width: 600, padding: "28px 30px 26px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 18 }}>
          <div>
            <div style={{ fontSize: 26, fontWeight: 700 }}>Grade 3 · A</div>
            <div style={{ fontSize: 17, color: C.text3, fontWeight: 500, marginTop: 2 }}>Monday, 19 Oct</div>
          </div>
          <span style={{ padding: "8px 16px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontWeight: 700, fontSize: 18, fontVariantNumeric: "tabular-nums" }}>
            {present} of 40 present
          </span>
        </div>
        {REGISTER.map(([ini, name, tint], i) => {
          const [mark, since] = markOf(i, frame);
          return (
            <div key={name} style={{ display: "flex", alignItems: "center", gap: 16, padding: "11px 0", borderTop: `1px solid ${C.border}` }}>
              <span style={{ display: "grid", placeItems: "center", width: 50, height: 50, borderRadius: 999, background: tint, fontWeight: 700, fontSize: 17, color: C.navy }}>{ini}</span>
              <span style={{ flex: 1, fontSize: 21, fontWeight: 600 }}>{name}</span>
              <span style={{ display: "flex", gap: 8 }}>
                {["P", "A", "L"].map((m) => (
                  <Chip key={m} m={m} on={mark === m} since={since} />
                ))}
              </span>
            </div>
          );
        })}
        <div style={{ display: "flex", justifyContent: "space-between", marginTop: 14, gap: 12 }}>
          <span
            style={{
              position: "relative",
              display: "inline-flex",
              alignItems: "center",
              gap: 8,
              padding: "13px 22px",
              borderRadius: 999,
              border: `1.5px solid ${C.border}`,
              fontWeight: 600,
              fontSize: 18,
              transform: `scale(${pressScale(frame, T.allTap)})`,
              background: frame >= T.allTap ? C.brandSoft : "#fff",
              color: frame >= T.allTap ? C.brand : C.text,
            }}
          >
            <Check size={18} weight="bold" /> All present
            <Tap at={T.allTap} />
          </span>
          <span style={{ padding: "13px 24px", borderRadius: 999, background: C.brand, color: "#fff", fontWeight: 600, fontSize: 18 }}>Save attendance</span>
        </div>
      </div>
      <Toast at={T.toast} icon={Bell} tone={C.absent} title="Kabir is absent today" body="Sent to the parents at 11:00" style={{ right: -70, bottom: -96 }} />
    </div>
  );
}

export function Attendance() {
  return (
    <Split kicker="Attendance" icon={CalendarCheck} title="The register, done in a minute." accent={["in", "a", "minute."]} wideScale={1.22} tallScale={1.38}>
      <Register />
    </Split>
  );
}
