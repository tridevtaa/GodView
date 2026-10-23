import { useCurrentFrame } from "remotion";
import { BookOpenText, ChartBar, CurrencyInr, DeviceMobile, Exam } from "@phosphor-icons/react";
import { C } from "../theme.js";
import { LogoMark, Split, cardStyle, ease, usePop } from "../ui.jsx";

const TILES = [
  [CurrencyInr, "Fees", "All paid", "#f1f7e0", "#5a7d0c"],
  [ChartBar, "Results", "Term 1 · 86%", "#f0edfb", "#6b4fc4"],
  [BookOpenText, "Homework", "2 for tomorrow", "#fdf6e6", "#a8670a"],
  [Exam, "Datesheet", "Maths, 3 Nov", "#fdecf3", "#c2417a"],
];
const T = { tiles: 12, present: 24, notice: 30, chatIn: 46, chatOut: 60 };

function Bubble({ at, out, children }) {
  const p = usePop(at, { damping: 13, mass: 0.6 });
  return (
    <span
      style={{
        alignSelf: out ? "flex-end" : "flex-start",
        maxWidth: "82%",
        padding: "12px 16px",
        borderRadius: 20,
        borderBottomLeftRadius: out ? 20 : 6,
        borderBottomRightRadius: out ? 6 : 20,
        background: out ? C.brand : "#fff",
        color: out ? "#fff" : C.text,
        border: out ? "none" : `1px solid ${C.border}`,
        fontSize: 17,
        fontWeight: 500,
        lineHeight: 1.35,
        opacity: p,
        transform: `translateY(${(1 - p) * 16}px) scale(${0.8 + p * 0.2})`,
        transformOrigin: out ? "right bottom" : "left bottom",
      }}
    >
      {children}
    </span>
  );
}

// October so far: one absence, the rest present.
const DAYS = Array.from({ length: 16 }, (_, i) => (i === 9 ? "A" : "P"));

function Month() {
  const frame = useCurrentFrame();
  return (
    <div style={{ padding: "16px 18px", borderRadius: 22, background: "#fff", border: `1px solid ${C.border}` }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", marginBottom: 12 }}>
        <span style={{ fontSize: 16, fontWeight: 700 }}>Attendance · Oct</span>
        <span style={{ fontSize: 15, fontWeight: 700, color: C.present }}>94%</span>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(8, 1fr)", gap: 7 }}>
        {DAYS.map((d, i) => {
          const p = ease(frame, 26 + i, 34 + i);
          return <span key={i} style={{ height: 22, borderRadius: 7, background: d === "A" ? C.absent : C.present, opacity: 0.15 + p * 0.85, transform: `scale(${0.6 + p * 0.4})` }} />;
        })}
      </div>
    </div>
  );
}

function Phone() {
  const frame = useCurrentFrame();
  const present = usePop(T.present, { damping: 11, mass: 0.5 });
  const noticeIn = usePop(T.notice, { damping: 15, mass: 0.7 });
  return (
    <div style={{ position: "relative" }}>
    <div
      style={{
        ...cardStyle,
        width: 420,
        height: 840,
        borderRadius: 64,
        border: "12px solid #15161c",
        background: C.appBg,
        overflow: "hidden",
        padding: "54px 22px 22px",
        display: "flex",
        flexDirection: "column",
        gap: 16,
      }}
    >
      {/* notch */}
      <div style={{ position: "absolute", top: 12, left: "50%", width: 120, height: 32, marginLeft: -60, borderRadius: 999, background: "#15161c", zIndex: 3 }} />
      <div style={{ display: "flex", alignItems: "center", gap: 14, marginTop: 8 }}>
        <span style={{ display: "grid", placeItems: "center", width: 56, height: 56, borderRadius: 999, background: "#fce7f3", fontWeight: 700, fontSize: 19, color: C.navy }}>IK</span>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 22, fontWeight: 700 }}>Ishita</div>
          <div style={{ fontSize: 15, color: C.text3, fontWeight: 500 }}>Grade 5 · B</div>
        </div>
        <span
          style={{
            padding: "7px 13px",
            borderRadius: 999,
            background: "#dcfce7",
            color: C.present,
            fontWeight: 700,
            fontSize: 14,
            opacity: present,
            transform: `scale(${0.6 + present * 0.4})`,
          }}
        >
          Present today
        </span>
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 }}>
        {TILES.map(([Ic, label, value, bg, ink], i) => {
          const p = ease(frame, T.tiles + i * 3, T.tiles + i * 3 + 14);
          return (
            <div
              key={label}
              style={{
                display: "flex",
                flexDirection: "column",
                gap: 4,
                padding: "16px 16px 18px",
                borderRadius: 22,
                background: bg,
                color: ink,
                opacity: p,
                transform: `translateY(${(1 - p) * 24}px)`,
              }}
            >
              <Ic size={26} weight="bold" />
              <span style={{ fontSize: 15, fontWeight: 600, marginTop: 6 }}>{label}</span>
              <strong style={{ fontSize: 18, fontWeight: 700, color: C.text }}>{value}</strong>
            </div>
          );
        })}
      </div>

      <Month />

      <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "flex-end", gap: 10, paddingBottom: 6 }}>
        <Bubble at={T.chatIn}>Ishita did well in the science quiz today!</Bubble>
        <Bubble at={T.chatOut} out>
          Thank you, ma’am 🙏
        </Bubble>
      </div>
    </div>
    <div
      style={{
        ...cardStyle,
        position: "absolute",
        left: -190,
        top: 556,
        width: 380,
        display: "flex",
        alignItems: "center",
        gap: 14,
        padding: "16px 20px 16px 16px",
        borderRadius: 26,
        opacity: Math.min(1, noticeIn * 1.5),
        transform: `translateY(${(1 - noticeIn) * -50}px) scale(${0.85 + noticeIn * 0.15})`,
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: 50, height: 50, borderRadius: 14, background: C.brandSoft, flex: "none" }}>
        <LogoMark size={32} />
      </span>
      <div style={{ flex: 1 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: 14, color: C.text3, fontWeight: 600 }}>
          <span>Godview</span>
          <span>now</span>
        </div>
        <div style={{ fontSize: 19, fontWeight: 700 }}>Annual day on 14 Nov</div>
        <div style={{ fontSize: 15, color: C.text2, fontWeight: 500 }}>New notice from school</div>
      </div>
    </div>
    </div>
  );
}

export function Parent() {
  return (
    <Split kicker="Parent app" icon={DeviceMobile} title="Parents in the loop, without the calls." accent={["without", "the", "calls."]} wideScale={1.08} tallScale={1.12}>
      <Phone />
    </Split>
  );
}
