import { AbsoluteFill, interpolate, random, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { Notebook, PencilSimple, PhoneX } from "@phosphor-icons/react";
import { SheetMark, WhatsAppMark } from "../brands.jsx";
import { C, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { EyeMark } from "../scenes/Eye.jsx";
import { useContext } from "react";
import { INK, InShort, MUTE, Phrase } from "./look.jsx";
import { BELL, BELL_STRIKES, BRAND, COLD, HOOK, LEN } from "./timeline.mjs";

// ---------------------------------------------------------------- the morning bell

const ROMAN = ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"];
const CLOCK = { x: 450, y: 222 }; // the clock's centre in the school drawing
const TICKS = [BELL.flip - 60, BELL.flip - 30, BELL.flip, BELL.flip + 30, BELL.flip + 60];
// Birds on the roof: [x, y, flies off to dx, dy].
const BIRDS = [[232, 246, -260, -330], [262, 246, -180, -380], [618, 246, 220, -360], [652, 246, 300, -300], [700, 246, 260, -420]];

// A traditional clock face: Roman numerals, minute marks, a red second hand.
function ClockFace({ hour, minute, second }) {
  const hand = (deg, children) => <g transform={`rotate(${deg} ${CLOCK.x} ${CLOCK.y})`}>{children}</g>;
  const { x, y } = CLOCK;
  return (
    <g transform={`translate(${x} ${y}) scale(1.22) translate(${-x} ${-y})`}>
      <circle cx={x} cy={y} r="64" fill="#2b2f5e" />
      <circle cx={x} cy={y} r="58" fill="url(#clockFace)" />
      <circle cx={x} cy={y} r="53" fill="none" stroke="#c9a24a" strokeWidth="1.2" />
      {Array.from({ length: 60 }, (_, k) => {
        const a = (k * 6 * Math.PI) / 180;
        const r0 = k % 5 ? 51 : 47;
        return <line key={k} x1={x + Math.sin(a) * r0} y1={y - Math.cos(a) * r0} x2={x + Math.sin(a) * 53} y2={y - Math.cos(a) * 53} stroke="#2b2f5e" strokeWidth={k % 5 ? 0.8 : 2} />;
      })}
      {ROMAN.map((n, k) => {
        const a = (k * 30 * Math.PI) / 180;
        return (
          <text key={n} x={x + Math.sin(a) * 38} y={y - Math.cos(a) * 38} textAnchor="middle" dominantBaseline="central" fontFamily="Georgia, 'Times New Roman', serif" fontSize={n.length > 3 ? 9 : 10.5} fontWeight="600" fill="#2b2f5e">
            {n}
          </text>
        );
      })}
      {hand(hour * 30, <path d={`M${x - 3.2} ${y + 6} L${x - 2.4} ${y - 18} L${x} ${y - 28} L${x + 2.4} ${y - 18} L${x + 3.2} ${y + 6} Z`} fill="#1f2350" />)}
      {hand(minute * 6, <path d={`M${x - 2.2} ${y + 8} L${x - 1.4} ${y - 38} L${x} ${y - 45} L${x + 1.4} ${y - 38} L${x + 2.2} ${y + 8} Z`} fill="#1f2350" />)}
      {hand(
        second * 6,
        <>
          <line x1={x} y1={y + 12} x2={x} y2={y - 48} stroke="#d0453a" strokeWidth="1.2" strokeLinecap="round" />
          <circle cx={x} cy={y + 10} r="2.6" fill="#d0453a" />
        </>,
      )}
      <circle cx={x} cy={y} r="3.6" fill="#c9a24a" stroke="#1f2350" strokeWidth="1" />
    </g>
  );
}

// An arched window with a white frame.
function Window({ x, y, w = 40, h = 52 }) {
  const r = w / 2;
  const d = `M${x} ${y + h} V${y + r} A${r} ${r} 0 0 1 ${x + w} ${y + r} V${y + h} Z`;
  return (
    <g>
      <path d={d} fill="url(#glass)" stroke="#fff" strokeWidth="4" />
      <path d={d} fill="none" stroke="#c9cfe6" strokeWidth="1" />
      <line x1={x + r} y1={y + 3} x2={x + r} y2={y + h} stroke="#fff" strokeWidth="2.5" />
      <line x1={x} y1={y + r + 8} x2={x + w} y2={y + r + 8} stroke="#fff" strokeWidth="2.5" />
      <rect x={x - 5} y={y + h} width={w + 10} height="5" rx="2" fill="#e3e6f3" />
    </g>
  );
}

function Tree({ x, s = 1 }) {
  return (
    <g transform={`translate(${x} 480) scale(${s})`}>
      <rect x="-6" y="-70" width="12" height="70" rx="5" fill="#9b7653" />
      <circle cx="-26" cy="-92" r="34" fill="#9fd19a" />
      <circle cx="24" cy="-98" r="36" fill="#8ac486" />
      <circle cx="0" cy="-128" r="40" fill="#a9d8a3" />
      <circle cx="-12" cy="-138" r="16" fill="#c4e6bf" opacity="0.7" />
    </g>
  );
}

// A school, front on: two wings, a clock tower, a flag, and birds on the roof.
function School({ frame, hour, minute, second, birdsGo }) {
  const wave = Math.sin(frame / 7);
  return (
    <svg width="900" height="520" viewBox="0 -40 900 560" style={{ display: "block", overflow: "visible" }}>
      <defs>
        <linearGradient id="wall" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fffdf8" />
          <stop offset="1" stopColor="#f4ede0" />
        </linearGradient>
        <linearGradient id="tower" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fffaf0" />
          <stop offset="1" stopColor="#f1e7d4" />
        </linearGradient>
        <linearGradient id="roof" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#a9b2e6" />
          <stop offset="1" stopColor="#8d97d6" />
        </linearGradient>
        <linearGradient id="glass" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#e6f1fd" />
          <stop offset="1" stopColor="#b8d2f1" />
        </linearGradient>
        <linearGradient id="door" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#5b68c4" />
          <stop offset="1" stopColor="#3c479c" />
        </linearGradient>
        <linearGradient id="lawn" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#d6e8d2" />
          <stop offset="1" stopColor="#d6e8d2" stopOpacity="0" />
        </linearGradient>
        <radialGradient id="clockFace" cx="0.45" cy="0.4" r="0.7">
          <stop offset="0" stopColor="#ffffff" />
          <stop offset="1" stopColor="#f1ece0" />
        </radialGradient>
        <linearGradient id="flag" x1="0" x2="1">
          <stop offset="0" stopColor="#5b68c4" />
          <stop offset="1" stopColor="#74bff2" />
        </linearGradient>
      </defs>

      {/* lawn and path */}
      <rect x="-1200" y="492" width="3300" height="60" fill="url(#lawn)" />
      <path d="M408 492 L492 492 L530 552 L370 552 Z" fill="#efe8da" opacity="0.8" />
      <Tree x={92} s={1.05} />
      <Tree x={812} s={0.95} />

      {/* wings */}
      {[150, 540].map((x) => (
        <g key={x}>
          <rect x={x} y="258" width="210" height="222" fill="url(#wall)" />
          <rect x={x - 8} y="246" width="226" height="16" rx="4" fill="url(#roof)" />
          <rect x={x} y="262" width="210" height="6" fill="#e9e1d0" />
          {[0, 1, 2].map((k) => (
            <g key={k}>
              <Window x={x + 25 + k * 60} y={288} />
              <Window x={x + 25 + k * 60} y={380} />
            </g>
          ))}
        </g>
      ))}

      {/* tower */}
      <rect x="350" y="128" width="200" height="352" fill="url(#tower)" />
      <path d="M336 132 L450 50 L564 132 Z" fill="url(#roof)" />
      <rect x="336" y="128" width="228" height="12" rx="4" fill="#8d97d6" />
      <path d="M372 128 L450 72 L528 128" fill="none" stroke="#c3caf0" strokeWidth="3" />
      <ClockFace hour={hour} minute={minute} second={second} />
      {/* name, door and steps */}
      <rect x="395" y="312" width="110" height="26" rx="5" fill="#fff" stroke="#e3e6f3" />
      <text x="450" y="326" textAnchor="middle" dominantBaseline="central" fontFamily={fontFamily} fontSize="12" fontWeight="700" letterSpacing="3" fill={INK}>
        SCHOOL
      </text>
      <rect x="398" y="360" width="8" height="120" fill="#ece3d1" />
      <rect x="494" y="360" width="8" height="120" fill="#ece3d1" />
      <path d="M412 480 V396 A38 38 0 0 1 488 396 V480 Z" fill="url(#door)" />
      <line x1="450" y1="368" x2="450" y2="480" stroke="#2e3880" strokeWidth="2" />
      <circle cx="443" cy="430" r="3" fill="#e7c06a" />
      <circle cx="457" cy="430" r="3" fill="#e7c06a" />
      <rect x="388" y="480" width="124" height="6" rx="2" fill="#e6dfd0" />
      <rect x="378" y="486" width="144" height="6" rx="2" fill="#ddd5c4" />

      {/* flag */}
      <line x1="450" y1="52" x2="450" y2="-8" stroke="#6b6f8f" strokeWidth="2.5" strokeLinecap="round" />
      <path d={`M451 -6 Q466 ${-10 + wave * 3} 482 ${-6 + wave * 2} L482 ${16 + wave * 2} Q466 ${12 - wave * 3} 451 16 Z`} fill="url(#flag)" />

      {/* birds: sitting on the roof, then off when the bell goes */}
      {BIRDS.map(([bx, by, dx, dy], k) => {
        const t = birdsGo(k);
        const flap = t > 0 ? Math.sin(frame * 1.4 + k) : 0;
        const px = bx + dx * t * t + dx * 0.3 * t;
        const py = by + dy * t;
        if (t > 0) {
          return <path key={k} d={`M${px - 9} ${py} Q${px - 4} ${py - 7 * flap - 2} ${px} ${py} Q${px + 4} ${py - 7 * flap - 2} ${px + 9} ${py}`} fill="none" stroke="#5a5f86" strokeWidth="2.4" strokeLinecap="round" opacity={1 - t * 0.6} />;
        }
        const dir = k % 2 ? 1 : -1;
        return (
          <g key={k} fill="#5a5f86">
            <ellipse cx={px} cy={py - 4} rx="6" ry="4" />
            <circle cx={px + dir * 5} cy={py - 8} r="3" />
            <path d={`M${px - dir * 5} ${py - 4} L${px - dir * 11} ${py - 2} L${px - dir * 5} ${py - 1} Z`} />
          </g>
        );
      })}
    </svg>
  );
}

// The day begins: a quiet school, the clock ticks to 8:00, and the bell is heard.
export function BellOpen() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const white = 1 - ease(frame, 0, BELL.white);
  const rise = ease(frame, 4, 50);
  // Each tick snaps the hands on with a small overshoot, like a real clock.
  const snap = (at) => spring({ frame: frame - at, fps, config: { damping: 11, mass: 0.25, stiffness: 320 } });
  const second = 57 + TICKS.reduce((n, at) => n + snap(at), 0);
  const minute = 59 + snap(BELL.flip);
  const hour = 7 + minute / 60;
  const birdsGo = (k) => ease(frame, BELL_STRIKES[0] + k * 3, BELL_STRIKES[0] + k * 3 + 56);
  // A slow push in towards the clock.
  const push = interpolate(frame, [0, LEN.bell], [1, 1.16], { easing: (x) => x * x * (3 - 2 * x) });
  const size = tall ? 1.32 : 1.3;
  const originY = ((CLOCK.y + 40) / 560) * 100;
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
      <div style={{ transform: `translateY(${tall ? -40 : 30}px) scale(${size * push})`, transformOrigin: `50% ${originY}%` }}>
        <div style={{ opacity: rise, transform: `translateY(${(1 - rise) * 24}px)`, filter: rise < 0.98 ? `blur(${(1 - rise) * 8}px)` : undefined }}>
          <School frame={frame} hour={hour} minute={minute} second={second} birdsGo={birdsGo} />
        </div>
      </div>
      {/* the film opens from white */}
      <AbsoluteFill style={{ background: "#fff", opacity: white }} />
    </AbsoluteFill>
  );
}

// ---------------------------------------------------------------- cold open

// The mess a school runs on today. Each card acts out its problem over `t` frames.
const pop = (t, at, len = 5) => ease(t, at, at + len);
export const countUp = (t, to) => Math.round(interpolate(t, [2, 2 + COLD.count], [0, to], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: (x) => 1 - (1 - x) ** 3 }));

// The parents' group: the same question, again and again.
const CHAT = [
  ["Riya’s mom", "#c2410c", "Is tomorrow a holiday??"],
  ["Arjun’s dad", "#7c3aed", "Holiday tomorrow?"],
  ["Sana’s mom", "#0e7490", "Sir is school open tomorrow?"],
  ["Dev’s dad", "#b91c1c", "Anyone knows about tomorrow??"],
  ["Kabir’s dad", "#15803d", "Is tomorrow a holiday??"],
];
export const CHAT_AT = (k) => 3 + k * 7;
function Group({ t = 99 }) {
  return (
    <div style={{ width: 380, padding: 18, borderRadius: 24, background: "#fff", boxShadow: "0 30px 60px -30px rgba(30,40,90,.35)" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 12, paddingBottom: 12, borderBottom: "1px solid #eef0f6" }}>
        <WhatsAppMark size={46} variant="badge" />
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 19, fontWeight: 700, color: INK }}>Class 5B Parents</div>
          <div style={{ fontSize: 14, color: MUTE }}>214 members</div>
        </div>
        <span style={{ padding: "4px 10px", borderRadius: 999, background: "#25d366", color: "#fff", fontWeight: 800, fontSize: 15, fontVariantNumeric: "tabular-nums" }}>{countUp(t, 87)}</span>
      </div>
      {/* Newest at the bottom; older ones scroll up and out */}
      <div style={{ height: 268, overflow: "hidden", display: "flex", flexDirection: "column", justifyContent: "flex-end", gap: 8, paddingTop: 10, WebkitMaskImage: "linear-gradient(transparent, #000 40px)" }}>
        {CHAT.map(([who, tone, text], k) => {
          const p = pop(t, CHAT_AT(k));
          if (t < CHAT_AT(k)) return null;
          return (
            <div key={k} style={{ alignSelf: "flex-start", maxHeight: p * 80, opacity: p, transform: `translateY(${(1 - p) * 14}px) scale(${0.9 + 0.1 * p})`, transformOrigin: "0% 100%", padding: "8px 14px", borderRadius: "4px 16px 16px 16px", background: "#f1f3f8" }}>
              <div style={{ fontSize: 13, fontWeight: 700, color: tone }}>{who}</div>
              <div style={{ fontSize: 17, color: INK }}>{text}</div>
            </div>
          );
        })}
      </div>
    </div>
  );
}

// The phone, before the first bell: calls nobody could pick up.
const CALLS = [
  ["Unknown", "7:31"],
  ["Meera’s mother", "7:40"],
  ["Bus driver", "7:46"],
  ["Kabir’s father", "7:52"],
];
export const CALL_AT = (k) => 3 + k * 9;
function MissedCalls({ t = 99 }) {
  return (
    <div style={{ width: 360, padding: "16px 18px 8px", borderRadius: 24, background: "#fff", boxShadow: "0 30px 60px -30px rgba(30,40,90,.35)" }}>
      <div style={{ fontSize: 15, fontWeight: 700, color: MUTE, letterSpacing: "0.06em", paddingBottom: 6 }}>MISSED CALLS</div>
      {/* Newest on top, pushing the others down */}
      {[...CALLS.keys()].reverse().map((k) => {
        const [who, at] = CALLS[k];
        const p = pop(t, CALL_AT(k));
        if (t < CALL_AT(k)) return null;
        const ring = t - CALL_AT(k) < 10 ? Math.sin((t - CALL_AT(k)) * 2.6) * 12 * (1 - (t - CALL_AT(k)) / 10) : 0;
        return (
          <div key={k} style={{ display: "flex", alignItems: "center", gap: 12, maxHeight: p * 70, opacity: p, padding: `${9 * p}px 0`, borderTop: "1px solid #eef0f6", overflow: "hidden" }}>
            <span style={{ display: "grid", placeItems: "center", width: 40, height: 40, borderRadius: 999, background: "#fdeeeb", color: C.absent, transform: `rotate(${ring}deg)` }}>
              <PhoneX size={20} weight="fill" />
            </span>
            <span style={{ flex: 1, fontSize: 18, fontWeight: 600, color: C.absent }}>{who}</span>
            <span style={{ fontSize: 14, color: MUTE }}>{at} AM</span>
          </div>
        );
      })}
    </div>
  );
}

// The fee sheet: nobody knows who has paid.
const SHEET = [
  ["Aarav", "2,400", "2,400"],
  ["Kabir", "2,400", "?"],
  ["Meera", "2,600", "1,300"],
  ["Rohan", "2,400", "#REF!"],
  ["Sana", "2,100", "?"],
];
const BAD = [1, 3, 4];
export const BAD_AT = (k) => 10 + k * 10;
function Sheet({ t = 99 }) {
  return (
    <div style={{ width: 400, borderRadius: 14, overflow: "hidden", background: "#fff", boxShadow: "0 30px 60px -30px rgba(30,60,40,.35)" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "10px 16px", background: "#1d7a46", color: "#fff", fontSize: 16, fontWeight: 700 }}>
        <span style={{ display: "grid", placeItems: "center", width: 30, height: 30, borderRadius: 7, background: "#fff" }}>
          <SheetMark size={24} />
        </span>
        fees_final_v3 (2).xlsx
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1.3fr 1fr 1fr", fontSize: 16, color: "#445" }}>
        {["Name", "Fee", "Paid"].map((h) => (
          <span key={h} style={{ padding: "8px 12px", fontWeight: 700, background: "#f4f6f4", borderBottom: "1px solid #e6e8ee" }}>{h}</span>
        ))}
        {SHEET.map((row, r) =>
          row.map((c, j) => {
            const k = BAD.indexOf(r);
            const flag = j === 2 && k >= 0 ? pop(t, BAD_AT(k), 6) : 0;
            return (
              <span key={`${r}${j}`} style={{ position: "relative", padding: "8px 12px", borderBottom: "1px solid #e6e8ee", borderRight: j < 2 ? "1px solid #e6e8ee" : 0, fontWeight: j === 2 && flag ? 700 : 500, color: flag ? C.absent : undefined }}>
                {flag > 0 && <span style={{ position: "absolute", inset: 3, borderRadius: 6, background: "#fde4df", border: `2px solid ${C.absent}`, opacity: flag, transform: `scale(${1.4 - 0.4 * flag})` }} />}
                <span style={{ position: "relative" }}>{c}</span>
              </span>
            );
          }),
        )}
      </div>
    </div>
  );
}

// The paper register: every name, ticked by hand, every day.
const NAMES = ["Aarav", "Ishita", "Kabir", "Meera"];
const MARKS = ["✓✓✗✓✓", "✓✓✓✓✗", "✗✓✓✗✓", "✓✓✓✓✓"];
const CELL = { name: 112, w: 40, h: 40, top: 76, left: 24 };
export const MARK_AT = (n) => 4 + n * 1.9;
function Register({ t = 99 }) {
  const done = Math.min(20, Math.max(0, Math.floor((t - 4) / 1.9) + 1));
  const cur = Math.min(19, done);
  const pen = [CELL.left + CELL.name + (cur % 5) * CELL.w + 22, CELL.top + Math.floor(cur / 5) * CELL.h - 6];
  return (
    <div style={{ position: "relative", width: 360, padding: "22px 24px 20px", borderRadius: 10, background: "#fffaf0", boxShadow: "0 30px 60px -30px rgba(80,60,20,.35)", borderLeft: "3px solid #f2a7a0" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 8, fontSize: 22, fontWeight: 700, color: "#5b4a2a", height: 30 }}>
        <Notebook size={26} weight="fill" color="#b4553f" />
        Attendance Register
      </div>
      <div style={{ fontSize: 15, color: "#9b8a6a", height: 24 }}>Class 5 B · Mon to Fri</div>
      {NAMES.map((name, r) => (
        <div key={name} style={{ display: "flex", alignItems: "center", height: CELL.h, borderBottom: "1px solid #e9dfc8" }}>
          <span style={{ width: CELL.name, fontSize: 17, color: "#6b5a3a" }}>{name}</span>
          {[...MARKS[r]].map((m, j) => {
            const n = r * 5 + j;
            const p = pop(t, MARK_AT(n), 3);
            return (
              <span key={j} style={{ width: CELL.w, textAlign: "center", fontSize: 22, fontWeight: 700, color: m === "✗" ? "#c0392b" : "#2b4bb3", opacity: p, transform: `scale(${0.6 + 0.4 * p}) rotate(${-8 + (n % 3) * 6}deg)` }}>
                {m}
              </span>
            );
          })}
        </div>
      ))}
      {t < 99 && done < 20 && (
        <PencilSimple size={34} weight="fill" color="#2b4bb3" style={{ position: "absolute", left: pen[0], top: pen[1] + 6, transform: `rotate(${Math.sin(t * 1.7) * 6}deg)`, filter: "drop-shadow(0 4px 4px rgba(0,0,0,.2))" }} />
      )}
    </div>
  );
}

// The mess, in cuts, one card per bar: each acts out its problem on its own.
const CHAOS = [Group, MissedCalls, Sheet, Register];

export function ColdOpen() {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  // The 30 second cut shows only the group chat.
  const short = useContext(InShort);
  const i = short ? 0 : Math.min(CHAOS.length - 1, Math.floor(frame / COLD.cut));
  const t = frame - i * COLD.cut;
  const pile = !short && frame >= CHAOS.length * COLD.cut;
  if (short && frame >= CHAOS.length * COLD.cut) return null;
  const Card = CHAOS[i];
  const slam = ease(frame, i * COLD.cut, i * COLD.cut + 7);
  const shake = t < 3 ? (random(`c${frame}`) - 0.5) * 14 : 0;

  // After the last cut the pieces pile up in the middle, smaller and turned. Then the pile
  // blows apart towards the corners as the camera pushes through, clearing the way for the question.
  if (pile) {
    const p = ease(frame, CHAOS.length * COLD.cut, CHAOS.length * COLD.cut + 16);
    const go = interpolate(frame, [LEN.cold - 18, LEN.cold], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }) ** 2;
    const away = [[-1, -0.8], [1, -0.7], [-1, 0.8], [1, 0.7]];
    return (
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        {CHAOS.map((C2, k) => {
          const [ax, ay] = away[k];
          const x = (k - 1.5) * 26 * p + ax * 1100 * go;
          const y = (k % 2 ? -18 : 14) * p + ay * 900 * go;
          return (
            <div key={k} style={{ position: "absolute", transform: `translate(${x}px, ${y}px) rotate(${(k - 1.5) * 9 * p + ax * 35 * go}deg) scale(${((tall ? 1.3 : 1.15) - 0.25 * p) * (1 + go * 0.8)})`, opacity: 0.55 + 0.45 * (k === CHAOS.length - 1 ? 1 : p), filter: go > 0.02 ? `blur(${go * 10}px)` : undefined }}>
              <C2 />
            </div>
          );
        })}
      </AbsoluteFill>
    );
  }
  // The card alone, in the middle.
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", fontFamily }}>
      <div style={{ opacity: Math.min(1, slam * 2), transform: `translate(${shake}px, ${shake * 0.5}px) scale(${(tall ? 2.25 : 1.95) * (1.06 - slam * 0.06)}) rotate(${(i % 2 ? 1.5 : -1.5) * slam}deg)` }}>
        <Card t={t} />
      </div>
    </AbsoluteFill>
  );
}

// ---------------------------------------------------------------- the question

// The question alone, word by word, then it blurs away into a beat of quiet.
export function Hook() {
  const { tall } = useLayout();
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", textAlign: "center", padding: tall ? "0 70px" : "0 80px" }}>
      <Phrase text={tall ? "Still using / *registers & WhatsApp* / in your school?" : "Still using *registers & WhatsApp* / in your school?"} start={HOOK.words} size={tall ? 96 : 104} out={HOOK.out} gap={HOOK.gap} />
    </AbsoluteFill>
  );
}

// ---------------------------------------------------------------- the brand

// "Meet", then the logo and name, alone in the frame. The eye blinks and looks
// around, everything else folds away, and the camera dives into the pupil. The day
// begins out of it.
export function Brand() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const draw = ease(frame, BRAND.logo, BRAND.logo + 16);
  const iris = spring({ frame: frame - BRAND.logo - 8, fps, config: { damping: 9, mass: 0.6 } });
  const word = ease(frame, BRAND.logo + 8, BRAND.logo + 26);
  const blink = interpolate(frame, [BRAND.blink, BRAND.blink + 3, BRAND.blink + 7], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const look = interpolate(frame, BRAND.look, [0, -1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const out = ease(frame, BRAND.out, BRAND.out + 10);
  // Dive: scale around the pupil, accelerating.
  const z = interpolate(frame, [BRAND.zoom, BRAND.zoom + 22], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const zoom = Math.pow(220, z * z) * (1 + out * 0.25);
  const originY = ((56 + 4) / 94) * 100; // the pupil, in the mark's 108 x 94 box
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", fontFamily }}>
      {frame < BRAND.meetOut + 12 && (
        <div style={{ position: "absolute" }}>
          <Phrase text="Meet" start={2} size={150} weight={600} out={BRAND.meetOut} />
        </div>
      )}
      {frame >= BRAND.logo && (
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center" }}>
          <div style={{ display: "flex", flexDirection: tall ? "column" : "row", alignItems: "center" }}>
            <div style={{ lineHeight: 0, transform: `scale(${zoom})`, transformOrigin: `50% ${originY}%`, filter: z < 0.5 ? `drop-shadow(0 20px 30px rgba(7,15,153,${0.25 * iris}))` : undefined }}>
              <EyeMark size={tall ? 280 : 220} draw={draw} iris={iris} blink={blink} look={look} />
            </div>
            <div
              style={{
                overflow: "hidden",
                paddingBottom: "0.1em",
                ...(tall ? { maxHeight: (1 - out) * 250, marginTop: (1 - out) * 34 } : { maxWidth: (1 - out) * 1100, marginLeft: (1 - out) * 40 }),
                opacity: 1 - out,
              }}
            >
              <div
                style={{
                  fontSize: tall ? 196 : 200,
                  fontWeight: 600,
                  letterSpacing: "-0.045em",
                  lineHeight: 1,
                  color: INK,
                  whiteSpace: "nowrap",
                  padding: "0 0.08em",
                  opacity: word,
                  filter: word < 0.98 ? `blur(${(1 - word) * 14}px)` : undefined,
                  transform: `translateX(${(1 - word) * (tall ? 0 : -60)}px) translateY(${tall ? (1 - word) * 40 : 0}px)`,
                }}
              >
                Godview
              </div>
            </div>
          </div>
        </div>
      )}
      {/* The pupil's dark core fills the screen at the end of the dive */}
      <AbsoluteFill style={{ background: "#150b14", opacity: ease(frame, BRAND.zoom + 18, BRAND.zoom + 22) }} />
    </AbsoluteFill>
  );
}
