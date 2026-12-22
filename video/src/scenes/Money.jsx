import { useCurrentFrame } from "remotion";
import { Check, Receipt } from "@phosphor-icons/react";
import { C, rupees, fontFamily } from "../theme.js";
import { Tap, cardStyle, ease, pressScale, useLayout } from "../ui.jsx";
import { Burst, Tilt, useLand } from "../fx.jsx";
import { Feature } from "./Feature.jsx";
import { MONEY } from "../timeline.mjs";

// Same made-up structure as the landing page mock.
const FEES = [
  ["Nursery", 2000],
  ["KG 1 to KG 2", 2100],
  ["Grade 1 to 5", 2400],
  ["Grade 6 to 8", 2600],
  ["Grade 9 to 10", 2800],
  ["Grade 11 · Non Medical", 3100],
];
const T = MONEY;

function Row({ grade, amount, i }) {
  const frame = useCurrentFrame();
  const at = T.rows + i * T.rowGap;
  const p = useLand(at, 14);
  const n = ease(frame, at + 4, at + 20);
  const paidAt = T.create + 4 + i * 2;
  const paid = frame >= paidAt;
  const flash = ease(frame, paidAt, paidAt + 10);
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        gap: 14,
        padding: "16px 22px",
        marginBottom: 10,
        borderRadius: 20,
        background: "#fff",
        boxShadow: "0 20px 40px -20px rgba(0,0,0,.5)",
        fontFamily,
        fontVariantNumeric: "tabular-nums",
        opacity: Math.min(1, p * 2),
        transform: `translateZ(${(1 - p) * -400}px) translateY(${(1 - p) * 160}px) rotateX(${(1 - p) * -70}deg)`,
        outline: paid ? `3px solid rgba(22,163,74,${1 - flash})` : "none",
      }}
    >
      <span style={{ flex: 1, fontSize: 21, fontWeight: 700, color: C.text }}>{grade}</span>
      <span style={{ fontSize: 22, fontWeight: 800, color: C.navy }}>{rupees(Math.round((amount * n) / 10) * 10)}</span>
      <span
        style={{
          display: "grid",
          placeItems: "center",
          width: 32,
          height: 32,
          borderRadius: 999,
          background: paid ? C.present : C.surface2,
          color: "#fff",
          transform: `scale(${paid ? 0.7 + flash * 0.3 : 0.8})`,
        }}
      >
        {paid && <Check size={18} weight="bold" />}
      </span>
    </div>
  );
}

function FeeStack() {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  const total = ease(frame, T.count, T.count + T.countLen, 0, 1.84);
  const created = frame >= T.create + 3;
  const paidCard = useLand(T.paid, 11);
  return (
    <div style={{ position: "relative", width: 620, transformStyle: "preserve-3d" }}>
      <div style={{ fontFamily, marginBottom: 18, color: "#fff" }}>
        <div style={{ fontSize: 20, fontWeight: 700, letterSpacing: "0.16em", color: C.sky }}>WHOLE SCHOOL · A YEAR</div>
        <div
          style={{
            fontSize: 128,
            fontWeight: 900,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            fontVariantNumeric: "tabular-nums",
            backgroundImage: `linear-gradient(100deg, #fff 0%, ${C.gold} 100%)`,
            WebkitBackgroundClip: "text",
            color: "transparent",
          }}
        >
          ₹{total.toFixed(2)} Cr
        </div>
      </div>
      {FEES.map(([g, a], i) => (
        <Row key={g} grade={g} amount={a} i={i} />
      ))}
      <div style={{ display: "flex", justifyContent: "flex-end", marginTop: 8 }}>
        <span
          style={{
            position: "relative",
            display: "inline-flex",
            alignItems: "center",
            gap: 10,
            padding: "18px 34px",
            borderRadius: 999,
            background: created ? C.present : C.gold,
            color: created ? "#fff" : C.night,
            fontFamily,
            fontWeight: 800,
            fontSize: 22,
            transform: `scale(${pressScale(frame, T.create)})`,
            boxShadow: `0 0 ${created ? 40 : 0}px rgba(22,163,74,.6)`,
          }}
        >
          {created && <Check size={22} weight="bold" />}
          {created ? "Dues created" : "Create dues"}
          <Tap at={T.create} />
          <Burst at={T.create + 1} radius={320} count={22} />
        </span>
      </div>
      <div
        style={{
          ...cardStyle,
          position: "absolute",
          left: tall ? "50%" : -60,
          bottom: tall ? -120 : -110,
          display: "flex",
          alignItems: "center",
          gap: 16,
          padding: "20px 28px 20px 20px",
          borderRadius: 24,
          whiteSpace: "nowrap",
          opacity: Math.min(1, paidCard * 2),
          transform: `${tall ? "translateX(-50%) " : ""}translateZ(140px) translateY(${(1 - paidCard) * 200}px) rotate(${(1 - paidCard) * -20 - 4}deg) scale(${0.5 + paidCard * 0.5})`,
          boxShadow: "0 40px 80px -20px rgba(22,163,74,.6)",
        }}
      >
        <span style={{ display: "grid", placeItems: "center", width: 54, height: 54, borderRadius: 999, background: C.present, color: "#fff" }}>
          <Receipt size={28} weight="fill" />
        </span>
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <strong style={{ fontSize: 23, fontWeight: 800 }}>₹7,200 received</strong>
          <span style={{ fontSize: 18, color: C.text3, fontWeight: 500 }}>UPI · Receipt ready to print</span>
        </div>
      </div>
    </div>
  );
}

export function Money() {
  const { tall } = useLayout();
  return (
    <Feature ghost="FEES ₹" kicker="FEES" lines={["Set once.", "Dues follow."]} glow={C.gold} glow2={C.brand}>
      <Tilt from={[-40, 40]} to={tall ? [6, 0] : [6, -14]} scale={tall ? 1.3 : 1.08}>
        <FeeStack />
      </Tilt>
    </Feature>
  );
}
