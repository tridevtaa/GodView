import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { Bell, Bus, CalendarCheck, Check, CurrencyInr, GraduationCap, House, MapPin, Receipt } from "@phosphor-icons/react";
import { UpiMark } from "../brands.jsx";
import { EyeMark } from "../scenes/Eye.jsx";
import { C, GRADIENT, fontFamily, rupees } from "../theme.js";
import { useContext } from "react";
import { ease, pressScale, useLayout } from "../ui.jsx";
import { Burst } from "../fx.jsx";
import { Beat, INK, IconBadge, Linked, MUTE, Phrase, Pointer, Rise, sheet } from "./look.jsx";
import { BusMarker } from "./Hero.jsx";
import { ATTEND, BUS, FEES, LEN, MAP, PARENTS, UI } from "./timeline.mjs";

// ---------------------------------------------------------------- attendance

const CLASS = [
  ["AS", "Aarav Sharma", "#dbeafe"],
  ["IK", "Ishita Kaur", "#fce7f3"],
  ["KS", "Kabir Singh", "#ede9fe"],
  ["MJ", "Meera Joshi", "#fef3c7"],
  ["RV", "Rohan Verma", "#dcfce7"],
];
const TONE = { P: C.present, A: C.absent, L: C.leave };

export function Register() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const T = ATTEND;
  const markOf = (i) => {
    if (i === 2 && frame >= T.kabir) return ["A", T.kabir];
    const at = T.cascade + i * 3;
    return frame >= at ? ["P", at] : [null, 0];
  };
  const marked = Math.round(ease(frame, T.cascade, T.cascade + 16, 0, 40));
  const present = marked - (frame >= T.kabir ? 1 : 0);
  return (
    <div style={{ ...sheet, width: 720, padding: "30px 32px 28px" }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 18 }}>
        <div>
          <div style={{ fontSize: 30, fontWeight: 600, color: INK }}>Grade 3 · A</div>
          <div style={{ fontSize: 19, color: MUTE, fontWeight: 500, marginTop: 2 }}>Monday, 19 Oct</div>
        </div>
        <span style={{ padding: "10px 20px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontWeight: 600, fontSize: 21, fontVariantNumeric: "tabular-nums" }}>
          {present} of 40 present
        </span>
      </div>
      {CLASS.map(([ini, name, tint], i) => {
        const [mark, since] = markOf(i);
        return (
          <div key={name} style={{ display: "flex", alignItems: "center", gap: 16, padding: "12px 0", borderTop: "1px solid #eef0f6" }}>
            <span style={{ display: "grid", placeItems: "center", width: 52, height: 52, borderRadius: 999, background: tint, fontWeight: 600, fontSize: 18, color: C.navy }}>{ini}</span>
            <span style={{ flex: 1, fontSize: 23, fontWeight: 600, color: INK }}>
              <span data-mark={i === 2 ? "kabir-row" : undefined}>{name.split(" ")[0]}</span> {name.split(" ")[1]}
            </span>
            <span style={{ display: "flex", gap: 8 }}>
              {["P", "A", "L"].map((m) => {
                const on = mark === m;
                const p = on ? spring({ frame: frame - since, fps, config: { damping: 9, mass: 0.5 } }) : 0;
                return (
                  <i
                    key={m}
                    style={{
                      position: "relative",
                      display: "grid",
                      placeItems: "center",
                      width: 48,
                      height: 48,
                      borderRadius: 14,
                      fontStyle: "normal",
                      fontWeight: 600,
                      fontSize: 20,
                      background: on ? TONE[m] : "#f2f3f9",
                      color: on ? (m === "L" ? "#3d2a00" : "#fff") : "#a3a7c4",
                      transform: `scale(${on ? 0.6 + p * 0.4 : 1})`,
                    }}
                  >
                    {m}
                    {i === 2 && m === "A" && <Pointer at={T.kabir} from={[120, 120]} />}
                  </i>
                );
              })}
            </span>
          </div>
        );
      })}
      <div style={{ display: "flex", justifyContent: "space-between", marginTop: 16 }}>
        <span
          style={{
            position: "relative",
            display: "inline-flex",
            alignItems: "center",
            gap: 8,
            padding: "14px 24px",
            borderRadius: 999,
            border: `1.5px solid ${frame >= T.allTap ? C.brand : "#e3e5f0"}`,
            fontWeight: 600,
            fontSize: 20,
            transform: `scale(${pressScale(frame, T.allTap)})`,
            background: frame >= T.allTap ? C.brandSoft : "#fff",
            color: frame >= T.allTap ? C.brand : INK,
          }}
        >
          <Check size={20} weight="bold" /> All present
          <Pointer at={T.allTap} from={[180, 150]} />
          <Burst at={T.allTap + 1} radius={170} count={14} />
        </span>
        <span style={{ padding: "14px 26px", borderRadius: 999, background: C.brand, color: "#fff", fontWeight: 600, fontSize: 20 }}>Save attendance</span>
      </div>
    </div>
  );
}

export function LightAttend() {
  const { tall } = useLayout();
  return (
    <Beat text="Attendance in *one tap.*" icon={[CalendarCheck, C.present]}>
      <Rise tilt={tall ? [8, 0] : [12, -10]} scale={tall ? 1.25 : 1.14} len={LEN.attend - UI}>
        <Register />
      </Rise>
    </Beat>
  );
}

// ---------------------------------------------------------------- parents

// [title, body]. Parents hear everything through the Godview app.
const BANNERS = [
  ["Kabir is absent today", "Marked at 9:05 by Ms. Rao"],
  ["Homework for tomorrow", "Maths: page 42, sums 1 to 10"],
  ["Fees due for October", "₹2,400 · Pay with UPI in the app"],
];
const BANNER_H = 124;

function Banner({ title, body, at, shift }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = spring({ frame: frame - at, fps, config: { damping: 15, mass: 0.7 } });
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: shift,
        display: "flex",
        alignItems: "center",
        gap: 14,
        padding: "16px 18px",
        borderRadius: 26,
        background: "rgba(255,255,255,.88)",
        boxShadow: "0 16px 30px -18px rgba(30,40,90,.45)",
        opacity: Math.min(1, p * 1.5),
        transform: `translateY(${(1 - p) * -70}px) scale(${0.92 + p * 0.08})`,
      }}
    >
      <span style={{ flex: "none", display: "grid", placeItems: "center", width: 58, height: 58, borderRadius: 14, background: "#fff", boxShadow: "0 0 0 1px #e6e8f2" }}>
        <EyeMark size={44} />
      </span>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: 15, fontWeight: 600, color: MUTE, letterSpacing: "0.06em" }}>
          <span>GODVIEW</span>
          <span style={{ letterSpacing: 0 }}>now</span>
        </div>
        <div style={{ fontSize: 23, fontWeight: 600, color: INK, marginTop: 2 }}>
          <span data-mark={`banner-${title.split(" ")[0].toLowerCase()}`}>{title.split(" ")[0]}</span> {title.split(" ").slice(1).join(" ")}
        </div>
        <div style={{ fontSize: 19, color: "#5d628a", fontWeight: 500 }}>{body}</div>
      </div>
    </div>
  );
}

export function Phone() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const at = PARENTS.banners;
  // Newer notifications push the older ones down, like a lock screen.
  const shiftOf = (i) => at.slice(i + 1).reduce((s, a) => s + spring({ frame: frame - a, fps, config: { damping: 15, mass: 0.7 } }) * (BANNER_H + 12), 0);
  return (
    <div
      style={{
        position: "relative",
        width: 500,
        height: 980,
        borderRadius: 72,
        border: "12px solid #1a1b22",
        overflow: "hidden",
        background: "linear-gradient(170deg, #c9bcf8 0%, #9fd3f7 45%, #eef4ff 100%)",
        boxShadow: "0 60px 120px -40px rgba(30,40,110,.5), 0 0 0 2px #2a2b33",
        fontFamily,
      }}
    >
      <div style={{ position: "absolute", top: 14, left: "50%", width: 130, height: 36, marginLeft: -65, borderRadius: 999, background: "#1a1b22" }} />
      <div style={{ textAlign: "center", marginTop: 90, color: "#fff", textShadow: "0 2px 18px rgba(40,50,130,.35)" }}>
        <div style={{ fontSize: 24, fontWeight: 600 }}>Monday, 19 October</div>
        <div style={{ fontSize: 120, fontWeight: 600, letterSpacing: "-0.04em", lineHeight: 1 }}>9:05</div>
      </div>
      <div style={{ position: "absolute", left: 18, right: 18, top: 300 }}>
        {BANNERS.map(([title, body], i) => (
          <Banner key={title} title={title} body={body} at={at[i]} shift={shiftOf(i)} />
        ))}
      </div>
    </div>
  );
}

export function LightParents() {
  const { tall } = useLayout();
  return (
    <Beat text="Parents know *instantly.*" icon={[Bell, "#4f8ff0"]}>
      <div style={{ transform: `translateY(${tall ? 40 : 190}px)` }}>
        <Rise tilt={tall ? [6, 0] : [8, -14]} scale={tall ? 1.12 : 1.1} len={LEN.parents - UI}>
          <Phone />
        </Rise>
      </div>
    </Beat>
  );
}

// ---------------------------------------------------------------- fees

const FEE_ROWS = [
  ["Nursery", 2000, 0.94],
  ["KG 1 to KG 2", 2100, 0.9],
  ["Grade 1 to 5", 2400, 0.88],
  ["Grade 6 to 8", 2600, 0.83],
  ["Grade 9 to 10", 2800, 0.91],
];

export function FeeCard() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const T = FEES;
  const created = frame >= T.tap + 2;
  // Starts as a close-up on the button, then pulls back to the whole card. When the scene
  // opens out of the fee notification, the camera has already pulled back, so no close-up.
  const linked = useContext(Linked);
  const pull = ease(frame, T.pull, T.pull + 26);
  const cam = linked ? 1 : interpolate(pull, [0, 1], [1.9, 1]);
  const total = ease(frame, T.paid, T.paid + 46, 0, 1.84);
  const receipt = spring({ frame: frame - T.receipt, fps, config: { damping: 13, mass: 0.7 } });
  return (
    <div style={{ position: "relative", transform: `scale(${cam})`, transformOrigin: "74% 90%" }}>
      <div style={{ ...sheet, width: 720, padding: "30px 32px 28px", fontVariantNumeric: "tabular-nums" }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-end", marginBottom: 14 }}>
          <div>
            <div style={{ fontSize: 30, fontWeight: 600, color: INK }}>Fees 2025-26</div>
            <div style={{ fontSize: 19, color: MUTE, fontWeight: 500, marginTop: 2 }}>1,240 students</div>
          </div>
          <div style={{ textAlign: "right" }}>
            <div style={{ fontSize: 16, fontWeight: 600, color: MUTE }}>Collected</div>
            <div style={{ fontSize: 36, fontWeight: 600, color: C.present, letterSpacing: "-0.02em" }}>₹{total.toFixed(2)} Cr</div>
          </div>
        </div>
        {FEE_ROWS.map(([grade, amount, share], i) => {
          const fill = ease(frame, T.paid + i * 4, T.paid + i * 4 + 34) * share;
          return (
            <div key={grade} style={{ padding: "12px 0", borderTop: "1px solid #eef0f6" }}>
              <div style={{ display: "flex", justifyContent: "space-between", fontSize: 21, fontWeight: 600, color: INK }}>
                <span>{grade}</span>
                <span style={{ color: C.navy, fontWeight: 600 }}>
                  {rupees(amount)} <span style={{ fontSize: 16, color: MUTE, fontWeight: 500 }}>a month</span>
                </span>
              </div>
              <div style={{ height: 8, borderRadius: 99, background: "#eef0f6", marginTop: 9, overflow: "hidden" }}>
                <div style={{ width: `${fill * 100}%`, height: "100%", borderRadius: 99, background: `linear-gradient(90deg, #7fd8a6, ${C.present})` }} />
              </div>
            </div>
          );
        })}
        <div style={{ display: "flex", justifyContent: "flex-end", marginTop: 16 }}>
          <span
            style={{
              position: "relative",
              display: "inline-flex",
              alignItems: "center",
              gap: 10,
              padding: "16px 30px",
              borderRadius: 999,
              background: created ? C.present : C.brand,
              color: "#fff",
              fontWeight: 600,
              fontSize: 21,
              transform: `scale(${pressScale(frame, T.tap)})`,
              boxShadow: `0 14px 30px -12px ${created ? "rgba(22,163,74,.6)" : "rgba(91,104,196,.6)"}`,
            }}
          >
            {created && <Check size={21} weight="bold" />}
            {created ? "Dues sent to 1,240 parents" : "Create dues"}
            <Pointer at={T.tap} from={[150, 140]} />
            <Burst at={T.tap + 1} radius={200} count={16} />
          </span>
        </div>
      </div>
      <div
        style={{
          ...sheet,
          position: "absolute",
          ...(tall ? { left: "50%", top: -96 } : { right: -150, top: -50 }),
          display: "flex",
          alignItems: "center",
          gap: 14,
          padding: "16px 26px 16px 16px",
          borderRadius: 24,
          whiteSpace: "nowrap",
          opacity: Math.min(1, receipt * 1.5),
          transform: `${tall ? "translateX(-50%) " : ""}translateZ(80px) translateY(${(1 - receipt) * -50}px) scale(${0.8 + receipt * 0.2})`,
          boxShadow: "0 30px 60px -24px rgba(22,163,74,.5)",
        }}
      >
        <span style={{ display: "grid", placeItems: "center", width: 52, height: 52, borderRadius: 999, background: C.present, color: "#fff" }}>
          <Receipt size={27} weight="fill" />
        </span>
        <div>
          <div style={{ fontSize: 23, fontWeight: 600, color: INK }}>₹7,200 received</div>
          <div style={{ display: "flex", alignItems: "center", gap: 7, fontSize: 18, color: MUTE, fontWeight: 500 }}>
            <UpiMark height={18} />
            <span>· Receipt sent to parent</span>
          </div>
        </div>
      </div>
    </div>
  );
}

export function LightFees() {
  const { tall } = useLayout();
  return (
    <Beat text="Fees, *without the chasing.*" icon={[CurrencyInr, "#f0a020"]}>
      <Rise tilt={tall ? [6, 0] : [10, -10]} scale={tall ? 1.22 : 1.12} len={LEN.fees - UI}>
        <FeeCard />
      </Rise>
    </Beat>
  );
}

// ---------------------------------------------------------------- map

// Made-up villages: [name, students, angle (deg, clockwise from up), distance (0 to 1)].
const VILLAGES = [
  ["Rampur", 64, 300, 0.3],
  ["Moga", 15, 250, 0.42],
  ["Saha", 27, 215, 0.66],
  ["Kalpi", 18, 330, 0.66],
  ["Alipur", 12, 40, 0.52],
  ["Nangal", 5, 5, 0.45],
  ["Khera", 6, 75, 0.8],
  ["Barwala", 9, 115, 0.62],
  ["Bihta", 7, 160, 0.48],
  ["Tandwal", 4, 135, 0.9],
  ["Dheen", 3, 190, 0.9],
  ["Sohana", 2, 285, 0.92],
];
const TIERS = [
  [50, "#f5b83d", INK],
  [20, "#74bff2", INK],
  [10, "#5b68c4", "#fff"],
  [5, "#9aa3ea", "#fff"],
  [0, "#f08a7a", "#fff"],
];
const ROUTE = ["Dheen", "Saha", "Moga"];
const polar = (a, d) => [Math.sin((a * Math.PI) / 180) * d, -Math.cos((a * Math.PI) / 180) * d];
const byName = Object.fromEntries(VILLAGES.map((v) => [v[0], v]));

function along(points, t) {
  const segs = points.slice(1).map((p, i) => Math.hypot(p[0] - points[i][0], p[1] - points[i][1]));
  let d = t * segs.reduce((a, b) => a + b, 0);
  for (let i = 0; i < segs.length; i++) {
    if (d <= segs[i] || i === segs.length - 1) {
      const k = Math.min(1, d / segs[i]);
      return [points[i][0] + (points[i + 1][0] - points[i][0]) * k, points[i][1] + (points[i + 1][1] - points[i][1]) * k];
    }
    d -= segs[i];
  }
  return points[points.length - 1];
}

export function MapCard() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const W = tall ? 860 : 1080;
  const H = tall ? 860 : 640;
  const R = tall ? 380 : 290;
  const cx = W / 2;
  const cy = H / 2;
  const P = ([x, y]) => [cx + x * R, cy + y * R];
  const path = (pts) => pts.map((p, i) => `${i ? "L" : "M"}${P(p).join(" ")}`).join(" ");
  const route = [...ROUTE.map((n) => polar(byName[n][2], byName[n][3])), [0, 0]];
  const busT = ease(frame, MAP.busFrom, MAP.busTo);
  const [bx, by] = P(along(route, busT));
  const saha = P(polar(byName.Saha[2], byName.Saha[3]));
  const card = spring({ frame: frame - MAP.card, fps, config: { damping: 13, mass: 0.7 } });
  // villages pop nearest first
  const order = [...VILLAGES].sort((a, b) => a[3] - b[3]).map((v) => v[0]);
  return (
    <div style={{ ...sheet, width: W, height: H, overflow: "visible", background: "linear-gradient(180deg, #ffffff, #f7f8fd)" }}>
      <div
        style={{
          position: "absolute",
          inset: 0,
          borderRadius: 28,
          backgroundImage: "linear-gradient(rgba(91,104,196,.06) 1px, transparent 1px), linear-gradient(90deg, rgba(91,104,196,.06) 1px, transparent 1px)",
          backgroundSize: "48px 48px",
        }}
      />
      <svg width={W} height={H} style={{ position: "absolute", inset: 0 }}>
        {[1 / 3, 2 / 3, 1].map((f, i) => (
          <circle key={f} cx={cx} cy={cy} r={f * R * spring({ frame: frame - i * 4, fps, config: { damping: 16 } })} fill="none" stroke="#c9bcf8" strokeWidth={2} strokeDasharray="8 10" />
        ))}
        <path d={path(route)} fill="none" stroke="#f5b83d" strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" pathLength={1} strokeDasharray={`${busT} 1`} />
      </svg>
      {[["5 km", 1 / 3], ["10 km", 2 / 3], ["15 km", 1]].map(([km, f], i) => {
        const [lx, ly] = P(polar(140, f));
        return (
          <span key={km} style={{ position: "absolute", left: lx, top: ly, transform: `translate(-50%,-50%) scale(${ease(frame, 8 + i * 4, 18 + i * 4)})`, padding: "4px 11px", borderRadius: 999, background: "#fff", border: "1px solid #e3e0f6", color: "#7a6cc0", fontSize: 16, fontWeight: 600 }}>
            {km}
          </span>
        );
      })}
      {VILLAGES.map(([name, n, a, d]) => {
        const at = MAP.villages + order.indexOf(name) * 2.5;
        const p = spring({ frame: frame - at, fps, config: { damping: 9, mass: 0.5 } });
        const [x, y] = P(polar(a, d));
        const [, bg, ink] = TIERS.find(([min]) => n >= min);
        const s = 38 + Math.min(32, Math.sqrt(n) * 3.8);
        return (
          <span
            key={name}
            style={{
              position: "absolute",
              left: x - s / 2,
              top: y - s / 2,
              width: s,
              height: s,
              display: "grid",
              placeItems: "center",
              borderRadius: 999,
              background: bg,
              color: ink,
              fontWeight: 600,
              fontSize: s * 0.38,
              transform: `scale(${p})`,
              boxShadow: `0 8px 18px -6px ${bg}, 0 0 0 3px #fff`,
            }}
          >
            {n}
          </span>
        );
      })}
      <span style={{ position: "absolute", left: cx - 34, top: cy - 34, width: 68, height: 68, display: "grid", placeItems: "center", borderRadius: 20, background: INK, color: "#fff", boxShadow: "0 12px 26px -10px rgba(27,31,75,.6), 0 0 0 4px #fff", transform: `scale(${spring({ frame, fps, config: { damping: 10 } })})` }}>
        <GraduationCap size={36} weight="fill" />
      </span>
      {frame >= MAP.busFrom && (
        <span data-mark="bus-map" style={{ position: "absolute", left: bx - 26, top: by - 26, width: 52, height: 52, display: "grid", placeItems: "center", borderRadius: 999, background: "#fff", color: INK, boxShadow: "0 0 0 3px #f5b83d, 0 10px 22px -8px rgba(245,184,61,.9)", transform: `scale(${ease(frame, MAP.busFrom, MAP.busFrom + 8)})`, zIndex: 3 }}>
          <Bus size={28} weight="fill" />
        </span>
      )}
      <div
        style={{
          ...sheet,
          position: "absolute",
          left: tall ? saha[0] - 160 : saha[0] - 400,
          top: tall ? saha[1] + 40 : saha[1] - 40,
          padding: "18px 22px",
          borderRadius: 22,
          opacity: Math.min(1, card * 1.5),
          transform: `translateY(${(1 - card) * 40}px) scale(${0.8 + card * 0.2})`,
          zIndex: 4,
        }}
      >
        <div style={{ fontSize: 25, fontWeight: 600, color: INK }}>Saha</div>
        <div style={{ fontSize: 19, color: MUTE, fontWeight: 500, marginBottom: 10 }}>27 students · 19 by bus</div>
        <div style={{ display: "flex", gap: 6 }}>
          {["Grade 2 · 6", "Grade 5 · 4", "KG 1 · 3"].map((c) => (
            <span key={c} style={{ padding: "5px 11px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontSize: 15, fontWeight: 600, whiteSpace: "nowrap" }}>
              {c}
            </span>
          ))}
        </div>
      </div>
    </div>
  );
}

// "Every town." flips to "Every city.", then "Every route.". The slot's width follows the word.
const FLIP_WORDS = ["town.", "city.", "route."];
let measureCtx;
function measure(word, size) {
  measureCtx ??= document.createElement("canvas").getContext("2d");
  measureCtx.font = `600 ${size}px ${fontFamily}`;
  return measureCtx.measureText(word).width - word.length * size * 0.035;
}

function FlipPhrase({ size }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const starts = [4, ...MAP.flips];
  const k = Math.max(0, starts.findLastIndex((f) => frame >= f));
  const flip = k > 0 ? ease(frame, starts[k], starts[k] + 10) : 1;
  const width = k > 0 ? measure(FLIP_WORDS[k - 1], size) + (measure(FLIP_WORDS[k], size) - measure(FLIP_WORDS[k - 1], size)) * flip : measure(FLIP_WORDS[0], size);
  const p = spring({ frame: frame - 4, fps, config: { damping: 200, mass: 0.8 } });
  const word = (i, rot, shift, o) => (
    <span
      key={i}
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        whiteSpace: "nowrap",
        backgroundImage: GRADIENT,
        WebkitBackgroundClip: "text",
        color: "transparent",
        paddingBottom: "0.1em",
        opacity: o,
        transform: `translateY(${shift}em) rotateX(${rot}deg)`,
        transformOrigin: "50% 50%",
        backfaceVisibility: "hidden",
      }}
    >
      <span data-mark={`flip-${i}`}>{FLIP_WORDS[i]}</span>
    </span>
  );
  return (
    <div style={{ fontFamily, fontSize: size, fontWeight: 600, letterSpacing: "-0.035em", lineHeight: 1.12, color: INK }}>
      <div style={{ marginBottom: "0.24em", lineHeight: 0 }}>
        <IconBadge icon={MapPin} tone={C.absent} at={4} h={0.9} block />
      </div>
      <span style={{ display: "inline-block", marginRight: "0.25em", opacity: p, transform: `translateY(${(1 - p) * 0.4}em)`, filter: p < 0.99 ? `blur(${(1 - p) * 12}px)` : undefined }}>Every</span>
      <span style={{ position: "relative", display: "inline-block", width, height: "1.12em", verticalAlign: "top", perspective: "4em", opacity: p }}>
        {k > 0 && flip < 1 && word(k - 1, flip * 90, -flip * 0.35, 1 - flip)}
        {word(k, k > 0 ? (1 - flip) * -90 : 0, k > 0 ? (1 - flip) * 0.35 : 0, k > 0 ? flip : 1)}
      </span>
    </div>
  );
}

export function LightMap() {
  const { tall } = useLayout();
  return (
    <Beat phrase={(size) => <FlipPhrase size={size} />}>
      <Rise tilt={tall ? [10, 0] : [18, -6]} scale={tall ? 1.05 : 1.08} len={LEN.map - UI}>
        <MapCard />
      </Rise>
    </Beat>
  );
}

// ---------------------------------------------------------------- bus tracking (coming soon)

// The route on the parent's phone, in phone px: from the last village, past Dheen, to the
// family's stop at Saha, then on to school.
const LIVE_ROUTE = [[60, 150], [150, 250], [330, 330], [350, 470], [300, 560], [170, 640], [230, 760]];
const LIVE_STOPS = [["Dheen", 0.16], ["Saha", 0.52], ["School", 1]];
const BUS_TRIP = [0.08, 0.4]; // where the bus is along the route as the scene runs

function BusPhone() {
  const frame = useCurrentFrame();
  const drive = ease(frame, BUS.drive[0], BUS.drive[1]);
  const t = BUS_TRIP[0] + (BUS_TRIP[1] - BUS_TRIP[0]) * drive;
  const [bx, by] = along(LIVE_ROUTE, t);
  const mins = Math.max(2, Math.ceil(6 - drive * 4));
  const pts = LIVE_ROUTE.map((p) => p.join(" ")).join(" L");
  const live = 0.5 + 0.5 * Math.sin(frame / 5);
  // The alert pushes the route header down as it lands.
  const nudge = spring({ frame: frame - BUS.ping, fps: 30, config: { damping: 15, mass: 0.7 } }) * (BANNER_H + 12);
  return (
    <div style={{ position: "relative", width: 500, height: 980, borderRadius: 72, border: "12px solid #1a1b22", overflow: "hidden", background: "#eef1f7", boxShadow: "0 60px 120px -40px rgba(30,40,110,.5), 0 0 0 2px #2a2b33", fontFamily }}>
      {/* the map: roads, a park and a canal under the route */}
      <svg width={476} height={956} style={{ position: "absolute", inset: 0 }}>
        <rect x={250} y={120} width={190} height={120} rx={30} fill="#dcf1df" />
        <path d="M-20 520 C 120 480, 260 600, 520 540" fill="none" stroke="#cfe6fb" strokeWidth={34} />
        {["M-20 300 L520 230", "M90 -20 L250 980", "M-20 700 L520 640", "M420 -20 L380 980"].map((d) => (
          <path key={d} d={d} fill="none" stroke="#fff" strokeWidth={22} strokeLinecap="round" />
        ))}
        <path d={`M${pts}`} fill="none" stroke="#c9cde0" strokeWidth={10} strokeLinecap="round" strokeLinejoin="round" strokeDasharray="2 16" />
        <path d={`M${pts}`} fill="none" stroke="#f5b83d" strokeWidth={10} strokeLinecap="round" strokeLinejoin="round" pathLength={1} strokeDasharray={`${1 - t} 1`} strokeDashoffset={-t} />
      </svg>
      {LIVE_STOPS.map(([name, at]) => {
        const [x, y] = along(LIVE_ROUTE, at);
        const mine = name === "Saha";
        const passed = at < t;
        return mine ? (
          <div key={name} style={{ position: "absolute", left: x, top: y, transform: "translate(calc(-100% + 23px), -100%)", display: "flex", alignItems: "center" }}>
            <span style={{ padding: "6px 14px", borderRadius: 999, background: INK, color: "#fff", fontSize: 18, fontWeight: 600, whiteSpace: "nowrap", marginRight: 10, marginBottom: 14 }}>Your stop · Saha</span>
            <span style={{ display: "grid", placeItems: "center", width: 46, height: 46, borderRadius: "50% 50% 50% 0", transform: "rotate(-45deg)", background: C.brand, boxShadow: "0 8px 16px -6px rgba(91,104,196,.8)" }}>
              <House size={24} weight="fill" color="#fff" style={{ transform: "rotate(45deg)" }} />
            </span>
          </div>
        ) : (
          <span key={name} style={{ position: "absolute", left: x - 11, top: y - 11, width: 22, height: 22, borderRadius: 999, background: "#fff", boxShadow: `0 0 0 5px ${passed ? "#c9cde0" : "#f5b83d"}` }} />
        );
      })}
      <div data-mark="bus-phone" style={{ position: "absolute", left: bx, top: by, transform: "translate(-50%, -50%)", fontSize: 56, lineHeight: 0, zIndex: 2 }}>
        <BusMarker />
      </div>
      {/* the route, live */}
      <div style={{ position: "absolute", left: 18, right: 18, top: 62 + nudge, display: "flex", alignItems: "center", gap: 12, padding: "12px 16px", borderRadius: 22, background: "rgba(255,255,255,.95)", boxShadow: "0 14px 30px -18px rgba(30,40,90,.5)" }}>
        <span style={{ display: "grid", placeItems: "center", width: 44, height: 44, borderRadius: 13, background: "#fff4dc", color: "#c98a12" }}>
          <Bus size={26} weight="fill" />
        </span>
        <span style={{ flex: 1, fontSize: 24, fontWeight: 600, color: INK }}>
          <span data-mark="route-phone">Route</span> 2 <span style={{ color: MUTE, fontWeight: 500 }}>· Bus 4</span>
        </span>
        <span style={{ display: "flex", alignItems: "center", gap: 7, fontSize: 15, fontWeight: 700, color: C.absent, letterSpacing: "0.06em" }}>
          <span style={{ width: 10, height: 10, borderRadius: 99, background: C.absent, opacity: 0.4 + 0.6 * live, boxShadow: `0 0 0 ${4 * live}px rgba(220,80,60,.18)` }} />
          LIVE
        </span>
      </div>
      {/* when it reaches the family's stop */}
      <div style={{ position: "absolute", left: 0, right: 0, bottom: 0, padding: "26px 28px 34px", borderRadius: "34px 34px 0 0", background: "#fff", boxShadow: "0 -18px 40px -24px rgba(30,40,90,.45)" }}>
        <div style={{ fontSize: 19, fontWeight: 500, color: MUTE }}>Arriving at your stop in</div>
        <div style={{ display: "flex", alignItems: "baseline", gap: 10, marginTop: 2 }}>
          <span style={{ fontSize: 76, fontWeight: 600, letterSpacing: "-0.04em", color: INK, lineHeight: 1, fontVariantNumeric: "tabular-nums" }}>{mins}</span>
          <span style={{ fontSize: 30, fontWeight: 600, color: INK }}>min</span>
        </div>
        <div style={{ display: "flex", alignItems: "center", marginTop: 18 }}>
          {LIVE_STOPS.map(([name, at], i) => {
            const passed = at < t;
            const mine = name === "Saha";
            return (
              <div key={name} style={{ display: "flex", alignItems: "center", flex: i < 2 ? 1 : "none" }}>
                <span style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 6 }}>
                  <span style={{ display: "grid", placeItems: "center", width: 24, height: 24, borderRadius: 99, background: passed ? C.present : mine ? C.brand : "#e6e8f2", color: "#fff" }}>
                    {passed && <Check size={14} weight="bold" />}
                  </span>
                  <span style={{ fontSize: 15, fontWeight: mine ? 700 : 500, color: mine ? INK : MUTE }}>{name}</span>
                </span>
                {i < 2 && <span style={{ flex: 1, height: 4, margin: "0 8px 22px", borderRadius: 4, background: i === 0 ? `linear-gradient(90deg, ${C.present} ${Math.min(100, ((t - 0.16) / 0.36) * 100)}%, #e6e8f2 0)` : "#e6e8f2" }} />}
              </div>
            );
          })}
        </div>
      </div>
      {/* and a nudge when it is close */}
      <div style={{ position: "absolute", left: 18, right: 18, top: 50, zIndex: 3 }}>
        {frame >= BUS.ping - 2 && <Banner title="Bus is 2 min away" body="Kabir gets off at Saha" at={BUS.ping} shift={0} />}
      </div>
    </div>
  );
}

// The heading, with a tag: this one is on its way.
function BusHeading({ size }) {
  const frame = useCurrentFrame();
  const linked = useContext(Linked);
  const start = linked ? 14 : 4;
  const tag = ease(frame, start + 22, start + 34);
  return (
    <div style={{ display: "flex", flexDirection: "column", alignItems: "center" }}>
      <Phrase text="Parents track the *bus.*" start={start} size={size} icon={[Bus, "#f0a52a"]} />
      <span style={{ marginTop: size * 0.28, padding: `${size * 0.1}px ${size * 0.26}px`, borderRadius: 999, background: "#fff4dc", border: "2px solid #f6d58c", color: "#a86b07", fontSize: size * 0.3, fontWeight: 700, letterSpacing: "0.1em", opacity: tag, transform: `translateY(${(1 - tag) * 14}px)` }}>
        COMING SOON
      </span>
    </div>
  );
}

export function LightBus() {
  const { tall } = useLayout();
  return (
    <Beat phrase={(size) => <BusHeading size={size} />}>
      <div style={{ transform: `translateY(${tall ? 60 : 64}px)` }}>
        <Rise tilt={tall ? [6, 0] : [6, 12]} scale={tall ? 1.08 : 0.8} len={LEN.bus - UI}>
          <BusPhone />
        </Rise>
      </div>
    </Beat>
  );
}
