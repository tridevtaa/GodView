import { AbsoluteFill, Freeze, interpolate, random, spring, useCurrentFrame, useVideoConfig } from "remotion";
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
  Gift,
  MapPin,
  Exam,
  FileXls,
  Lock,
  MapTrifold,
  MegaphoneSimple,
  Notebook,
  Receipt,
  ShieldCheck,
  Sparkle,
  Users,
} from "@phosphor-icons/react";
import { C, GRADIENT, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { AiCard } from "../scenes/Insights.jsx";
import { Beat, INK, IconBadge, MUTE, Phrase, Pointer, Rise } from "./look.jsx";
import { FeeCard, MapCard, Phone as PhoneMock, Register } from "./Features.jsx";
import { EyeMark } from "../scenes/Eye.jsx";
import { AI, END, LEN, UI, WALL } from "./timeline.mjs";

// ---------------------------------------------------------------- AI insights

export function LightAi() {
  const { tall } = useLayout();
  return (
    <Beat text="AI tells you *what to fix.*" icon={[Sparkle, "#8b5cf6"]}>
      <Rise tilt={tall ? [6, 0] : [10, -12]} scale={tall ? 1.3 : 1.2} len={LEN.ai - UI}>
        <div data-mark="ai-card">
          <AiCard t={AI} pointer={(at) => <Pointer at={at} from={[150, 130]} />} />
        </div>
      </Rise>
    </Beat>
  );
}

// ---------------------------------------------------------------- everything

const TILES = [
  [CalendarCheck, "Attendance", C.present],
  [DeviceMobile, "Parent app", C.sky],
  [BookOpenText, "Homework", C.leave],
  [Exam, "Datesheet", "#c2417a"],
  [CalendarBlank, "Calendar", C.brand],
  [MegaphoneSimple, "Noticeboard", C.gold],
  [Bell, "Notifications", C.absent],
  [CurrencyInr, "Fees", C.present],
  [Receipt, "Receipts", C.sky],
  [MapTrifold, "Student map", C.brand],
  [Bus, "Bus routes", C.gold],
  [ChartBar, "Results", C.violet],
  [Notebook, "Marks", C.leave],
  [FileXls, "Excel import", C.present],
  [ChatCircleText, "Chat", C.sky],
  [Users, "Staff & roles", C.brand],
  [Brain, "AI insights", C.violet],
  [Lock, "Access rules", C.gold],
  [ShieldCheck, "Data in India", C.present],
];

// The AI tile sits flat at a set spot, so the AI card can shrink straight into it:
// [centre x, centre y, width] in px at the wall's first frame.
export const AI_TILE = { wide: [430, 290, 252], tall: [290, 470, 252] };

function Tile({ icon: Ic, label, tone, style }) {
  return (
    <div
      data-mark="ai-tile"
      style={{
        position: "absolute",
        display: "flex",
        alignItems: "center",
        gap: 14,
        padding: "16px 24px 16px 16px",
        borderRadius: 24,
        background: "#fff",
        boxShadow: "0 30px 60px -30px rgba(40,46,120,.4)",
        whiteSpace: "nowrap",
        ...style,
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: 54, height: 54, borderRadius: 16, background: tone, color: "#fff" }}>
        <Ic size={30} weight="fill" />
      </span>
      <span style={{ fontSize: 26, fontWeight: 600, color: INK, letterSpacing: "-0.01em" }}>{label}</span>
    </div>
  );
}

// Every feature floats around the line in depth and drifts towards the camera.
export function LightWall() {
  const frame = useCurrentFrame();
  const { fps, width, height } = useVideoConfig();
  const { tall } = useLayout();
  return (
    <AbsoluteFill style={{ perspective: 1400, overflow: "hidden", fontFamily }}>
      {TILES.map(([Ic, label, tone], i) => {
        if (label === "AI insights") return null;
        const a = (i / TILES.length) * Math.PI * 2 + random(`a${i}`) * 0.25;
        const ring = 0.85 + random(`r${i}`) * 0.45;
        const x = Math.cos(a) * width * (tall ? 0.36 : 0.4) * ring;
        const y = Math.sin(a) * height * (tall ? 0.38 : 0.36) * ring;
        const z0 = -80 - random(`z${i}`) * 650;
        const z = z0 + frame * 5;
        const p = spring({ frame: frame - i * 1.5, fps, config: { damping: 15, mass: 0.8 } });
        const depth = Math.min(1, Math.max(0, -z / 1100));
        return (
          <div
            key={label}
            style={{
              position: "absolute",
              left: "50%",
              top: "50%",
              display: "flex",
              alignItems: "center",
              gap: 14,
              padding: "16px 24px 16px 16px",
              borderRadius: 24,
              background: "#fff",
              boxShadow: "0 30px 60px -30px rgba(40,46,120,.4)",
              whiteSpace: "nowrap",
              opacity: Math.min(1, p * 1.5),
              filter: depth > 0.45 ? `blur(${(depth - 0.45) * 8}px)` : undefined,
              transform: `translate(-50%,-50%) translate3d(${x}px, ${y + (1 - p) * 120}px, ${z}px) rotateY(${-x / 60}deg) rotateX(${y / 60}deg)`,
            }}
          >
            <span style={{ display: "grid", placeItems: "center", width: 54, height: 54, borderRadius: 16, background: tone, color: "#fff" }}>
              <Ic size={30} weight="fill" />
            </span>
            <span style={{ fontSize: 26, fontWeight: 600, color: INK, letterSpacing: "-0.01em" }}>{label}</span>
          </div>
        );
      })}
      {(() => {
        const [x, y] = AI_TILE[tall ? "tall" : "wide"];
        const ai = TILES.find((t) => t[1] === "AI insights");
        return (
          <Tile
            icon={ai[0]}
            label={ai[1]}
            tone={ai[2]}
            style={{ left: x, top: y, transform: `translate(-50%,-50%) scale(${1 + frame * 0.0012})`, opacity: ease(frame, 0, 10) }}
          />
        );
      })()}
      <AbsoluteFill style={{ background: "radial-gradient(38% 26% at 50% 50%, rgba(246,247,252,.97) 35%, rgba(246,247,252,0) 100%)" }} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", textAlign: "center", padding: "0 80px" }}>
        <Phrase text="All in *one place.*" start={WALL.text} size={tall ? 130 : 150} />
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

// ---------------------------------------------------------------- the numbers

// ---------------------------------------------------------------- end

// The day, recapped: each scene's product flies into the eye. [component, scale, from side]
const RECAP = [
  [Register, 0.75, [-1, -0.5]],
  [PhoneView, 0.55, [1, -0.45]],
  [FeeCard, 0.72, [-1, 0.5]],
  [MapCard, 0.6, [1, 0.5]],
  [AiView, 0.75, [0, 1]],
];
function PhoneView() {
  return <PhoneMock />;
}
function AiView() {
  return <AiCard t={AI} />;
}

// Features that orbit the logo at the end: [icon, colour].
const ORBIT = [
  [CalendarCheck, C.present],
  [Bell, "#4f8ff0"],
  [CurrencyInr, "#f0a020"],
  [MapPin, C.absent],
  [Sparkle, "#8b5cf6"],
  [ChartBar, C.brand],
  [Bus, "#e8a317"],
  [BookOpenText, "#e2702b"],
];

// The day flies into the eye, it opens in a burst of light, the name writes itself in,
// the features orbit it, and the offer lands.
export function LightEnd() {
  const frame = useCurrentFrame();
  const { fps, width, height } = useVideoConfig();
  const { tall } = useLayout();
  const grow = spring({ frame: frame - END.burst, fps, config: { damping: 12, mass: 0.8 } });
  const word = ease(frame, END.word, END.word + 22);
  const url = spring({ frame: frame - END.url, fps, config: { damping: 12, mass: 0.6 } });
  const offer = spring({ frame: frame - END.offer, fps, config: { damping: 10, mass: 0.7 } });
  const shine = ease(frame, END.offer + 10, END.offer + 32);
  const blink = interpolate(frame, [END.blink, END.blink + 3, END.blink + 7], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const look = interpolate(frame, [END.blink + 12, END.blink + 18, END.blink + 28, END.blink + 34], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const eye = tall ? 220 : 180;
  // The eye takes in each piece as it arrives: a small pulse.
  const gulp = RECAP.reduce((m, _, k) => Math.max(m, 1 - Math.min(1, Math.abs(frame - (END.recap + k * END.recapGap + 14)) / 4)), 0);
  const eyeScale = frame < END.burst ? 0.55 + gulp * 0.08 : 0.55 + 0.45 * grow;
  const letters = "Godview".split("");
  const after = ease(frame, END.line - 8, END.line + 14);
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", fontFamily, overflow: "hidden" }}>
      {/* the recap: each scene flies in from the side and is taken in by the eye */}
      {RECAP.map(([Card, sc, [sx, sy]], k) => {
        const at = END.recap + k * END.recapGap;
        const p = ease(frame, at, at + 14);
        if (frame < at || p >= 1) return null;
        const x = sx * width * 0.3 * (1 - p);
        const y = sy * height * 0.3 * (1 - p);
        return (
          <div key={k} style={{ position: "absolute", transform: `translate(${x}px, ${y}px) scale(${sc * (1 - p * 0.92)}) rotate(${sx * 8 * (1 - p)}deg)`, opacity: 1 - p * 0.6, filter: p > 0.5 ? `blur(${(p - 0.5) * 12}px)` : undefined }}>
            <Freeze frame={240}>
              <Card />
            </Freeze>
          </div>
        );
      })}
      {/* the burst of light as the eye opens up */}
      <Bloom at={END.burst} />
      <Orbit tall={tall} />
      <div style={{ position: "relative", transform: `translateY(${-after * (tall ? 170 : 100)}px)` }}>
        <div style={{ display: "flex", flexDirection: tall ? "column" : "row", alignItems: "center" }}>
          <div style={{ lineHeight: 0, transform: `scale(${eyeScale})`, filter: "drop-shadow(0 20px 30px rgba(7,15,153,.22))" }}>
            <EyeMark size={eye} blink={blink} look={look} />
          </div>
          <div style={{ overflow: "hidden", paddingBottom: "0.1em", ...(tall ? { maxHeight: word * 220, marginTop: word * 26 } : { maxWidth: word * 820, marginLeft: word * 30 }) }}>
            <div style={{ fontSize: tall ? 160 : 150, fontWeight: 600, letterSpacing: "-0.045em", lineHeight: 1, color: INK, whiteSpace: "nowrap", padding: "0 0.08em" }}>
              {letters.map((ch, i) => {
                const p = spring({ frame: frame - END.word - 4 - i * 2, fps, config: { damping: 14, mass: 0.6 } });
                return (
                  <span key={i} style={{ display: "inline-block", opacity: Math.min(1, p * 1.5), transform: `translateY(${(1 - p) * 0.4}em)` }}>
                    {ch}
                  </span>
                );
              })}
            </div>
          </div>
        </div>
        <div style={{ position: "absolute", top: "100%", left: "50%", width: "max-content", transform: "translateX(-50%)", display: "flex", flexDirection: "column", alignItems: "center", whiteSpace: "nowrap" }}>
          <div style={{ marginTop: tall ? 34 : 24 }}>
            <Phrase text="See *everything.*" start={END.line} size={tall ? 62 : 54} weight={500} />
          </div>
          {/* One call to action: where to go, with the offer riding inside it */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              gap: tall ? 22 : 18,
              marginTop: tall ? 56 : 44,
              padding: tall ? "12px 12px 12px 44px" : "10px 10px 10px 38px",
              borderRadius: 999,
              background: INK,
              boxShadow: "0 24px 48px -20px rgba(27,31,75,.65)",
              opacity: Math.min(1, url * 1.5),
              transform: `translateY(${(1 - url) * 24}px) scale(${0.92 + url * 0.08})`,
            }}
          >
            <span style={{ color: "#fff", fontSize: tall ? 44 : 38, fontWeight: 600, letterSpacing: "-0.01em" }}>godview.in</span>
            <span
              style={{
                position: "relative",
                overflow: "hidden",
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: tall ? "12px 26px 12px 14px" : "10px 22px 10px 12px",
                borderRadius: 999,
                background: "linear-gradient(135deg, #ffe08a 0%, #f5b83d 55%, #f29d2e 100%)",
                boxShadow: "inset 0 2px 0 rgba(255,255,255,.6)",
                color: INK,
                fontSize: tall ? 34 : 30,
                fontWeight: 500,
                letterSpacing: "-0.02em",
                opacity: Math.min(1, offer * 2),
                transform: `scale(${0.6 + offer * 0.4})`,
                maxWidth: offer > 0 ? undefined : 0,
              }}
            >
              <span style={{ display: "grid", placeItems: "center", width: "1.2em", height: "1.2em", borderRadius: 999, background: "#fff", color: "#e8862a" }}>
                <Gift size="0.72em" weight="fill" />
              </span>
              <span>
                <b style={{ fontWeight: 700 }}>1 year</b> free
              </span>
              <span style={{ position: "absolute", top: 0, bottom: 0, width: 70, left: `${-30 + shine * 160}%`, background: "linear-gradient(100deg, transparent, rgba(255,255,255,.75), transparent)", transform: "skewX(-20deg)" }} />
            </span>
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
}

// A soft bloom of light from the centre, with motes drifting outward.
function Bloom({ at }) {
  const frame = useCurrentFrame();
  const t = frame - at;
  if (t < -2) return null;
  const b = ease(frame, at, at + 30);
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", pointerEvents: "none" }}>
      <div style={{ position: "absolute", width: 1600 * (0.3 + b), height: 1600 * (0.3 + b), borderRadius: "50%", background: "radial-gradient(circle, rgba(255,255,255,.95) 0%, rgba(214,232,255,.6) 25%, rgba(201,188,248,.25) 50%, transparent 70%)", opacity: 1 - b * 0.85 }} />
      {Array.from({ length: 26 }, (_, i) => {
        const a = random(`ma${i}`) * Math.PI * 2;
        const d = (160 + random(`md${i}`) * 520) * ease(frame, at, at + 70);
        const s = 4 + random(`ms${i}`) * 8;
        return (
          <span
            key={i}
            style={{
              position: "absolute",
              width: s,
              height: s,
              borderRadius: 99,
              background: i % 3 ? "#74bff2" : i % 2 ? "#f5b83d" : C.brand,
              transform: `translate(${Math.cos(a) * d}px, ${Math.sin(a) * d}px)`,
              opacity: t < 0 ? 0 : 0.8 * (1 - ease(frame, at + 20, at + 80)),
              boxShadow: "0 0 10px rgba(116,191,242,.8)",
            }}
          />
        );
      })}
    </AbsoluteFill>
  );
}

// The features on a slow, even ring around the logo, on a faint orbit path: everything the
// eye sees, at a glance.
function Orbit({ tall }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const rx = tall ? 470 : 720;
  const ry = tall ? 700 : 360;
  const path = ease(frame, END.orbit - 6, END.orbit + 30);
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", pointerEvents: "none" }}>
      <svg width={rx * 2 + 8} height={ry * 2 + 8} style={{ position: "absolute", overflow: "visible" }}>
        <ellipse cx={rx + 4} cy={ry + 4} rx={rx} ry={ry} fill="none" stroke="#8f9be0" strokeOpacity={0.28} strokeWidth={2} strokeDasharray="2 12" strokeLinecap="round" pathLength={1000} strokeDashoffset={(1 - path) * 1000} style={{ opacity: path }} />
      </svg>
      {ORBIT.map(([Ic, tone], i) => {
        const p = spring({ frame: frame - END.orbit - i * 3, fps, config: { damping: 13, mass: 0.7 } });
        const a = (i / ORBIT.length) * Math.PI * 2 + frame * 0.006 + 0.3;
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              fontSize: tall ? 92 : 84,
              lineHeight: 0,
              opacity: Math.min(1, p * 1.5),
              transform: `translate(${Math.cos(a) * rx}px, ${Math.sin(a) * ry}px) scale(${p})`,
            }}
          >
            <IconBadge icon={Ic} tone={tone} at={END.orbit + i * 3} h={1} block />
          </div>
        );
      })}
    </AbsoluteFill>
  );
}
