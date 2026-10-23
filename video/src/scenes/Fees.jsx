import { useCurrentFrame } from "remotion";
import { Check, CurrencyInr } from "@phosphor-icons/react";
import { C, rupees } from "../theme.js";
import { Split, Tap, Toast, cardStyle, ease, pressScale } from "../ui.jsx";

// Same made-up structure as the landing page mock.
const FEES = [
  ["Nursery", 2000],
  ["KG 1 to KG 2", 2100],
  ["Grade 1 to 5", 2400],
  ["Grade 6 to 8", 2600],
  ["Grade 9 to 10", 2800],
  ["Grade 11 · Non Medical", 3100],
];
const T = { rows: 12, total: 40, create: 50, toast: 66 };

function FeeCard() {
  const frame = useCurrentFrame();
  const created = frame >= T.create + 3;
  const totalIn = ease(frame, T.total, T.total + 12);
  return (
    <div style={{ position: "relative" }}>
      <div style={{ ...cardStyle, width: 620, padding: "28px 30px 26px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 16 }}>
          <span style={{ fontSize: 26, fontWeight: 700 }}>Monthly fee</span>
          <span style={{ padding: "8px 16px", borderRadius: 999, background: C.surface2, fontWeight: 600, fontSize: 17, color: C.text2 }}>Monthly</span>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "1.7fr 1fr 1fr", fontSize: 15, fontWeight: 600, color: C.text3, textTransform: "uppercase", letterSpacing: "0.04em", paddingBottom: 8 }}>
          <span>Grade</span>
          <span style={{ textAlign: "right" }}>Per month</span>
          <span style={{ textAlign: "right" }}>Per year</span>
        </div>
        {FEES.map(([grade, amount], i) => {
          const p = ease(frame, T.rows + i * 4, T.rows + i * 4 + 16);
          return (
            <div
              key={grade}
              style={{
                display: "grid",
                gridTemplateColumns: "1.7fr 1fr 1fr",
                alignItems: "center",
                padding: "12px 0",
                borderTop: `1px solid ${C.border}`,
                fontSize: 20,
                fontWeight: 600,
                fontVariantNumeric: "tabular-nums",
              }}
            >
              <span>{grade}</span>
              <span style={{ textAlign: "right", color: C.navy, fontWeight: 700 }}>{p > 0 ? rupees(Math.round((amount * p) / 10) * 10) : "₹0"}</span>
              <span style={{ textAlign: "right", color: C.text3, opacity: p }}>{rupees(amount * 12)}</span>
            </div>
          );
        })}
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            marginTop: 12,
            paddingTop: 16,
            borderTop: `1px solid ${C.border}`,
          }}
        >
          <div style={{ opacity: totalIn, transform: `translateY(${(1 - totalIn) * 10}px)` }}>
            <div style={{ fontSize: 15, color: C.text3, fontWeight: 600 }}>Whole school</div>
            <div style={{ fontSize: 24, fontWeight: 800, color: C.navy }}>₹1.84 Cr / y</div>
          </div>
          <span
            style={{
              position: "relative",
              display: "inline-flex",
              alignItems: "center",
              gap: 8,
              padding: "14px 26px",
              borderRadius: 999,
              background: created ? C.present : C.brand,
              color: "#fff",
              fontWeight: 600,
              fontSize: 19,
              transform: `scale(${pressScale(frame, T.create)})`,
            }}
          >
            {created && <Check size={20} weight="bold" />}
            {created ? "Dues created" : "Create dues"}
            <Tap at={T.create} />
          </span>
        </div>
      </div>
      <Toast at={T.toast} icon={Check} tone={C.present} title="Payment recorded" body="₹7,200 by UPI · Receipt ready" style={{ left: -80, bottom: -100 }} />
    </div>
  );
}

export function Fees() {
  return (
    <Split kicker="Fees" icon={CurrencyInr} title="Set your fees once. Dues follow." accent={["Dues", "follow."]} wideScale={1.18} tallScale={1.34}>
      <FeeCard />
    </Split>
  );
}
