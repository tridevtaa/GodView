import { AbsoluteFill, interpolate, random, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { C, SKY_GRADIENT, fontFamily } from "./theme.js";
import { ease, useLayout } from "./ui.jsx";

// Film grain over everything; the noise pattern changes every 2 frames.
export function Grain({ opacity = 0.07 }) {
  const frame = useCurrentFrame();
  const seed = Math.floor(frame / 2);
  return (
    <AbsoluteFill style={{ pointerEvents: "none", mixBlendMode: "overlay", opacity }}>
      <svg width="100%" height="100%">
        <filter id={`g${seed}`}>
          <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed={seed} stitchTiles="stitch" />
          <feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 1.4 0" />
        </filter>
        <rect width="100%" height="100%" filter={`url(#g${seed})`} />
      </svg>
    </AbsoluteFill>
  );
}

// Deep navy with two slow glows.
export function NightBg({ glow = C.brand, glow2 = C.sky }) {
  const frame = useCurrentFrame();
  const { width, height } = useVideoConfig();
  const g = (color, x, y, size, phase, o) => (
    <div
      style={{
        position: "absolute",
        left: x + Math.sin(frame / 40 + phase) * width * 0.04,
        top: y + Math.cos(frame / 50 + phase) * height * 0.04,
        width: size,
        height: size,
        marginLeft: -size / 2,
        marginTop: -size / 2,
        borderRadius: "50%",
        background: color,
        filter: "blur(160px)",
        opacity: o,
      }}
    />
  );
  return (
    <AbsoluteFill style={{ background: `radial-gradient(120% 90% at 50% 40%, ${C.night2} 0%, ${C.night} 70%)`, overflow: "hidden" }}>
      {g(glow, width * 0.8, height * 0.2, 900, 0, 0.45)}
      {g(glow2, width * 0.15, height * 0.85, 800, 2, 0.25)}
    </AbsoluteFill>
  );
}

// Huge outlined word drifting sideways behind a scene.
export function GhostWord({ text, y = "50%", speed = 3, size }) {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  const s = size ?? (tall ? 360 : 440);
  return (
    <div
      style={{
        position: "absolute",
        top: y,
        left: 0,
        whiteSpace: "nowrap",
        fontFamily,
        fontWeight: 900,
        fontSize: s,
        letterSpacing: "-0.04em",
        lineHeight: 1,
        color: "transparent",
        WebkitTextStroke: "2px rgba(116,191,242,.16)",
        transform: `translate(${120 - frame * speed}px, -50%)`,
      }}
    >
      {text} {text}
    </div>
  );
}

// Kicker plus lines that slide up out of a mask. The last line gets the glow gradient.
export function Caption({ kicker, lines, start = 8, size, align = "left", style }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const fs = size ?? (tall ? 104 : 108);
  const k = ease(frame, start - 4, start + 8);
  return (
    <div style={{ fontFamily, textAlign: align, ...style }}>
      <div
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 14,
          fontSize: tall ? 28 : 26,
          fontWeight: 700,
          letterSpacing: "0.22em",
          color: C.sky,
          marginBottom: 22,
          opacity: k,
          transform: `translateX(${(1 - k) * -30}px)`,
        }}
      >
        <span style={{ width: 40 * k, height: 3, background: C.gold, borderRadius: 2 }} />
        {kicker}
      </div>
      {lines.map((line, i) => {
        const p = spring({ frame: frame - start - i * 6, fps, config: { damping: 18, mass: 0.7 } });
        const last = i === lines.length - 1;
        return (
          <div key={line} style={{ overflow: "hidden", paddingBottom: "0.08em", marginBottom: "-0.08em" }}>
            <div
              style={{
                fontSize: fs,
                fontWeight: 900,
                letterSpacing: "-0.045em",
                lineHeight: 1.02,
                color: "#fff",
                transform: `translateY(${(1 - p) * 110}%) rotate(${(1 - p) * 4}deg)`,
                transformOrigin: "left bottom",
                ...(last && { backgroundImage: SKY_GRADIENT, WebkitBackgroundClip: "text", color: "transparent" }),
              }}
            >
              {line}
            </div>
          </div>
        );
      })}
    </div>
  );
}

// Circle wipe: the scene opens from a point over `dur` frames.
export function Iris({ x = "50%", y = "50%", dur = 14, children }) {
  const frame = useCurrentFrame();
  const { width, height } = useVideoConfig();
  const ref = Math.sqrt(width * width + height * height) / Math.SQRT2; // what circle() % is measured against
  const r = interpolate(frame, [0, dur], [0, 150], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: (t) => t * t * (3 - 2 * t),
  });
  const ring = frame <= dur + 2;
  return (
    <AbsoluteFill style={{ clipPath: r >= 150 ? undefined : `circle(${r}% at ${x} ${y})` }}>
      {children}
      {ring && (
        <AbsoluteFill style={{ pointerEvents: "none" }}>
          <div
            style={{
              position: "absolute",
              left: x,
              top: y,
              width: (r / 50) * ref,
              height: (r / 50) * ref,
              transform: "translate(-50%,-50%)",
              borderRadius: "50%",
              boxShadow: `inset 0 0 0 6px ${C.gold}, inset 0 0 60px rgba(245,184,61,.5)`,
              opacity: 1 - frame / (dur + 2),
            }}
          />
        </AbsoluteFill>
      )}
    </AbsoluteFill>
  );
}

// 3D stage: child swings in from (rx, ry) and settles near (erx, ery), then drifts.
export function Tilt({ from = [40, -40], to = [8, -12], delay = 4, children, scale = 1 }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const p = spring({ frame: frame - delay, fps, config: { damping: 15, mass: 0.9 } });
  const rx = interpolate(p, [0, 1], [from[0], to[0]]) + Math.sin(frame / 30) * 1.5;
  const ry = interpolate(p, [0, 1], [from[1], to[1]]) + Math.cos(frame / 36) * 2;
  const z = interpolate(p, [0, 1], [-600, 0]);
  return (
    <div style={{ perspective: 1800 }}>
      <div
        style={{
          transformStyle: "preserve-3d",
          transform: `translateZ(${z}px) rotateX(${rx}deg) rotateY(${ry}deg) scale(${scale})`,
          opacity: Math.min(1, p * 2),
        }}
      >
        {children}
      </div>
    </div>
  );
}

// Dots that burst out from the centre of their parent at `at`.
export function Burst({ at, count = 18, radius = 260, colors = [C.present, C.gold, C.sky, "#fff"] }) {
  const frame = useCurrentFrame();
  const t = frame - at;
  if (t < 0 || t > 30) return null;
  const p = ease(frame, at, at + 26);
  return (
    <div style={{ position: "absolute", left: "50%", top: "50%", width: 0, height: 0, pointerEvents: "none", zIndex: 6 }}>
      {Array.from({ length: count }, (_, i) => {
        const a = (i / count) * Math.PI * 2 + random(`a${i}`) * 0.4;
        const d = radius * (0.6 + random(`d${i}`) * 0.6) * p;
        const s = 10 + random(`s${i}`) * 14;
        return (
          <span
            key={i}
            style={{
              position: "absolute",
              left: Math.cos(a) * d - s / 2,
              top: Math.sin(a) * d - s / 2,
              width: s,
              height: s,
              borderRadius: i % 3 ? 999 : 3,
              background: colors[i % colors.length],
              opacity: 1 - p,
              transform: `scale(${1 - p * 0.5}) rotate(${p * 180}deg)`,
            }}
          />
        );
      })}
    </div>
  );
}

// Fly-in factor with overshoot, for things landing from far away.
export const useLand = (at, damping = 13) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return spring({ frame: frame - at, fps, config: { damping, mass: 0.8 } });
};
