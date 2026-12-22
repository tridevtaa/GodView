import { createContext, useContext } from "react";
import { AbsoluteFill, Freeze, Sequence, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { C, GRADIENT, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { UI } from "./timeline.mjs";
import { capAlign } from "../brands.jsx";

// Light, airy look: off-white stage, pastel glows, calm medium-weight type, one idea at a time.
export const INK = "#1b1f4b";
export const MUTE = "#8a8fb3";
export const PASTEL = { sky: "#9fd3f7", lilac: "#c9bcf8", peach: "#ffd4ab", mint: "#bfe8d3", butter: "#f8dc8f" };

// The stage behind every scene. It sits under the whole film so scene blends never flash.
// offset: the scene's start, when drawn inside a scene, so the glows line up with the film's.
export function AiryBg({ offset = 0 }) {
  const frame = useCurrentFrame() + offset;
  const glow = (color, size, x, y, phase, o) => (
    <div
      style={{
        position: "absolute",
        left: `${x + Math.sin(frame / 70 + phase) * 5}%`,
        top: `${y + Math.cos(frame / 80 + phase) * 5}%`,
        width: size,
        height: size,
        borderRadius: "50%",
        background: color,
        filter: "blur(170px)",
        opacity: o,
        transform: "translate(-50%, -50%)",
      }}
    />
  );
  return (
    <AbsoluteFill style={{ background: "#f6f7fc", overflow: "hidden" }}>
      {glow(PASTEL.sky, 1000, 88, 8, 0, 0.45)}
      {glow(PASTEL.lilac, 900, 8, 92, 2, 0.45)}
      {glow(PASTEL.peach, 700, 92, 95, 4, 0.3)}
      <AbsoluteFill style={{ background: "radial-gradient(70% 55% at 50% 45%, rgba(255,255,255,.85), transparent 75%)" }} />
    </AbsoluteFill>
  );
}

// Words rise in one by one out of a blur. Wrap accent words in *stars*; a lone "/" breaks the line.
// icon: [Icon, colour] for an app-style badge centred above the words, so wrapped lines
// stay balanced.
// shown: how many leading words are already in place from the first frame (a scene that
// opens out of a matching word).
export function Phrase({ text, start = 0, size, color = INK, weight = 600, gap = 3, out, icon, shown = 0 }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const words = text.split(" ");
  let hot = false;
  let n = -1; // the word's place in the order they rise in (line breaks don't count)
  const leave = out == null ? 0 : ease(frame, out, out + 10);
  return (
    <div
      style={{
        fontFamily,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: "-0.035em",
        lineHeight: 1.12,
        textWrap: "balance",
        color,
        opacity: 1 - leave,
        filter: leave ? `blur(${leave * 14}px)` : undefined,
      }}
    >
      {icon && (
        <div style={{ marginBottom: "0.24em", lineHeight: 0 }}>
          <IconBadge icon={icon[0]} tone={icon[1]} at={start} h={0.9} block />
        </div>
      )}
      {words.map((raw, i) => {
        if (raw === "/") return <br key={i} />;
        n += 1;
        if (raw.startsWith("*")) hot = true;
        const accent = hot;
        if (raw.endsWith("*")) hot = false;
        const w = raw.replaceAll("*", "");
        const p = n < shown ? 1 : spring({ frame: frame - start - n * gap, fps, config: { damping: 200, mass: 0.8 } });
        return (
          <span
            key={i}
            data-word={w}
            style={{
              display: "inline-block",
              marginRight: i < words.length - 1 && words[i + 1] !== "/" ? "0.25em" : 0,
              opacity: p,
              transform: `translateY(${(1 - p) * 0.4}em)`,
              filter: p < 0.99 ? `blur(${(1 - p) * 12}px)` : undefined,
              ...(accent && { backgroundImage: GRADIENT, WebkitBackgroundClip: "text", color: "transparent", paddingBottom: "0.1em" }),
            }}
          >
            {w}
          </span>
        );
      })}
    </div>
  );
}

// Rounded app-icon badge: one SVG. Inline, it is centred on the capitals; block, it stands alone.
export function IconBadge({ icon: Ic, tone, at = 0, h = 0.92, block = false }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = spring({ frame: frame - at, fps, config: { damping: 11, mass: 0.6 } });
  const id = `ib${tone.replace(/[^a-z0-9]/gi, "")}`;
  return (
    <svg
      viewBox="0 0 100 100"
      width={`${h}em`}
      height={`${h}em`}
      style={{
        ...(block ? { display: "inline-block" } : { verticalAlign: capAlign(h), marginRight: "0.3em" }),
        overflow: "visible",
        opacity: Math.min(1, p * 1.5),
        transform: `scale(${p}) rotate(${(1 - p) * -20}deg)`,
        filter: `drop-shadow(0 0.06em 0.12em color-mix(in srgb, ${tone} 45%, transparent))`,
      }}
    >
      <defs>
        <linearGradient id={id} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={`color-mix(in srgb, ${tone} 62%, #fff)`} />
          <stop offset="1" stopColor={tone} />
        </linearGradient>
      </defs>
      <rect width="100" height="100" rx="26" fill={`url(#${id})`} />
      <Ic x={21} y={21} size={58} weight="fill" color="#fff" />
    </svg>
  );
}

// Text typed out letter by letter with a blinking caret. Accent text is passed separately.
// "@" in the text stands for a logo: logo(at) draws it, at the frame it gets typed.
export function Typed({ text, start, speed, size, accent = false, caret = true, logo }) {
  const frame = useCurrentFrame();
  const n = Math.max(0, Math.min(text.length, Math.floor((frame - start) * speed)));
  const typing = frame >= start && n < text.length;
  const showCaret = caret && frame >= start && (typing || Math.floor(frame / 15) % 2 === 0);
  const ink = accent ? { backgroundImage: GRADIENT, WebkitBackgroundClip: "text", color: "transparent" } : undefined;
  // Split into runs of letters and logos, shown up to the n-th character.
  const render = (upto) =>
    text
      .slice(0, upto)
      .split(/(@)/)
      .filter(Boolean)
      .map((part, i, all) => {
        if (part === "@") {
          const idx = all.slice(0, i).join("").length;
          return <span key={i}>{logo(start + idx / speed)}</span>;
        }
        return (
          <span key={i} style={ink}>
            {part}
          </span>
        );
      });
  return (
    // The full line is laid out invisibly so the typed part grows from a fixed left edge.
    <div style={{ position: "relative", fontFamily, fontSize: size, fontWeight: 600, letterSpacing: "-0.035em", lineHeight: 1.15, color: INK, whiteSpace: "pre" }}>
      <span style={{ visibility: "hidden" }}>{render(text.length)}</span>
      <span style={{ position: "absolute", left: 0, top: 0 }}>
        {render(n)}
        <span style={{ display: "inline-block", width: "0.06em", height: "0.9em", marginLeft: "0.04em", verticalAlign: "-0.08em", background: C.brand, opacity: showCaret ? 1 : 0 }} />
      </span>
    </div>
  );
}

// A mouse pointer that glides in from (dx, dy), clicks at `at`, then drifts off.
// Put it inside a relative parent: the tip lands on the parent's centre.
export function Pointer({ at, from = [140, 170], size = 46 }) {
  const frame = useCurrentFrame();
  const t = frame - at;
  if (t < -20 || t > 34) return null;
  const inP = ease(frame, at - 18, at - 2);
  const outP = ease(frame, at + 12, at + 30);
  const x = from[0] * (1 - inP) + from[0] * 0.5 * outP;
  const y = from[1] * (1 - inP) + from[1] * 0.4 * outP;
  const press = 1 - 0.18 * interpolate(t, [0, 3, 8], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const ring = ease(frame, at, at + 16);
  return (
    <div style={{ position: "absolute", left: "50%", top: "50%", width: 0, height: 0, zIndex: 20, pointerEvents: "none" }}>
      {t >= 0 && (
        <div
          style={{
            position: "absolute",
            width: 70,
            height: 70,
            left: -35,
            top: -35,
            borderRadius: 999,
            background: "rgba(91,104,196,.18)",
            border: `2px solid ${C.brand}`,
            opacity: 0.7 * (1 - ring),
            transform: `scale(${0.4 + ring * 1.4})`,
          }}
        />
      )}
      <svg
        width={size}
        height={size * 1.4}
        viewBox="0 0 20 28"
        style={{
          position: "absolute",
          left: x - 2,
          top: y - 1,
          opacity: Math.min(inP * 2, 1 - outP),
          transform: `scale(${press})`,
          transformOrigin: "2px 1px",
          filter: "drop-shadow(0 6px 10px rgba(20,24,70,.35))",
        }}
      >
        <path d="M2 1 L2 22 L7.5 17 L11 25.5 L14.5 24 L11 15.8 L18.5 15.8 Z" fill={INK} stroke="#fff" strokeWidth="1.6" strokeLinejoin="round" />
      </svg>
    </div>
  );
}

// Scene blend: each scene fades and un-blurs in, and blurs out at its end.
// fadeIn / fadeOut false: that edge is handled by the scene (the eye dive).
export function Blend({ len, fadeIn = true, fadeOut = true, children }) {
  const frame = useCurrentFrame();
  const a = fadeIn ? ease(frame, 0, 12) : 1;
  const b = fadeOut ? 1 - ease(frame, len - 12, len) : 1;
  const blur = (1 - a) * 16 + (1 - b) * 16;
  return (
    <AbsoluteFill style={{ opacity: Math.min(a, b), filter: blur > 0.2 ? `blur(${blur}px)` : undefined, transform: `scale(${1.03 - a * 0.03 - (1 - b) * 0.02})` }}>
      {children}
    </AbsoluteFill>
  );
}

// Linked: the scene opens out of the one before (the camera pulls back from its product),
// so the product is already in place and only the heading comes in.
export const Linked = createContext(false);
// true inside the 30 second cut, where a scene may play a shorter version of itself.
export const InShort = createContext(false);
// Settled: the product is already on screen, so Rise skips its entrance.
const Settled = createContext(false);

// Feature scene: the phrase shows alone in the middle, then glides up and stays as a heading
// while the product comes in under it (from frame UI). Linked: the product is there from the
// first frame, held still until UI, with the heading already on top.
// Where the product sits in a feature scene, under the heading.
const areaOf = (tall) => ({ top: tall ? 470 : 200, bottom: tall ? 230 : 120, height: "auto", alignItems: "center", justifyContent: "center" });

export function Beat({ text, icon, phrase, children }) {
  const frame = useCurrentFrame();
  const { height } = useVideoConfig();
  const { tall } = useLayout();
  const linked = useContext(Linked);
  const area = areaOf(tall);
  const move = linked ? 1 : ease(frame, UI - 8, UI + 10);
  const top = interpolate(move, [0, 1], [height / 2, tall ? 300 : 140]);
  const scale = interpolate(move, [0, 1], [1, tall ? 0.72 : 0.6]);
  return (
    <AbsoluteFill>
      <div style={{ position: "absolute", left: 0, right: 0, top, padding: "0 90px", textAlign: "center", transform: `translateY(-50%) scale(${scale})` }}>
        {phrase ? phrase(tall ? 100 : 108) : <Phrase text={text} start={linked ? 12 : 4} size={tall ? 100 : 108} icon={icon} shown={linked ? 1 : 0} />}
      </div>
      <Settled.Provider value={linked}>
        {linked && frame < UI ? (
          <Freeze frame={0}>
            <AbsoluteFill style={area}>{children}</AbsoluteFill>
          </Freeze>
        ) : (
          <Sequence from={UI} layout="none">
            <AbsoluteFill style={area}>{children}</AbsoluteFill>
          </Sequence>
        )}
      </Settled.Provider>
    </AbsoluteFill>
  );
}

// The product rises in out of a blur, settles at a gentle 3D angle, and the camera keeps
// pushing in slowly so nothing sits still.
export function Rise({ tilt = [10, -10], scale = 1, len = 120, children }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const settled = useContext(Settled);
  const p = settled ? 1 : spring({ frame, fps, config: { damping: 16, mass: 0.9 } });
  const push = interpolate(frame, [0, len], [0.98, 1.05], { extrapolateRight: "clamp" });
  return (
    <div style={{ perspective: 2000 }}>
      <div
        style={{
          transformStyle: "preserve-3d",
          opacity: Math.min(1, p * 1.6),
          filter: p < 0.98 ? `blur(${(1 - p) * 18}px)` : undefined,
          transform: `translateY(${(1 - p) * 160}px) rotateX(${tilt[0] + (1 - p) * 20 + Math.sin(frame / 40) * 1.2}deg) rotateY(${tilt[1] + Math.cos(frame / 46) * 1.5}deg) scale(${scale * push})`,
        }}
      >
        {children}
      </div>
    </div>
  );
}

// White product card, softer than the dark cut's.
export const sheet = {
  position: "relative",
  background: "#fff",
  borderRadius: 28,
  border: "1px solid #e8e9f3",
  boxShadow: "0 50px 100px -40px rgba(40,46,120,.35), 0 12px 30px -18px rgba(40,46,120,.2)",
  fontFamily,
  color: C.text,
};
