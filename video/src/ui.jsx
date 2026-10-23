import { AbsoluteFill, Easing, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { C, GRADIENT, fontFamily } from "./theme.js";

export const useLayout = () => {
  const { width, height } = useVideoConfig();
  return { tall: height > width, width, height };
};

// 0 to 1 spring that starts at `delay` frames.
export const usePop = (delay = 0, config = { damping: 14, mass: 0.6 }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return spring({ frame: frame - delay, fps, config });
};

export const ease = (frame, from, to, a = 0, b = 1) =>
  interpolate(frame, [from, to], [a, b], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.bezier(0.22, 1, 0.36, 1),
  });

// Quick dip used when something is tapped at frame `at`.
export const pressScale = (frame, at) =>
  1 - 0.07 * interpolate(frame - at, [0, 3, 9], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

export function LogoMark({ size = 28 }) {
  return (
    <svg viewBox="0 0 100 86" width={size} height={(size * 86) / 100} aria-hidden="true">
      <polygon points="50,0 100,86 0,86" fill="#74bff2" />
      <circle cx="50" cy="56" r="26" fill="#070f99" />
      <circle cx="50" cy="56" r="14" fill="#fff" />
      <circle cx="50" cy="56" r="9" fill="#74bff2" />
      <circle cx="50" cy="56" r="4.5" fill="#150b14" />
    </svg>
  );
}

// Soft drifting blobs, the same backdrop the landing page uses.
export function Background() {
  const frame = useCurrentFrame();
  const blob = (color, size, x, y, phase) => (
    <div
      style={{
        position: "absolute",
        left: `${x + Math.sin(frame / 50 + phase) * 4}%`,
        top: `${y + Math.cos(frame / 60 + phase) * 4}%`,
        width: size,
        height: size,
        borderRadius: "50%",
        background: color,
        filter: "blur(140px)",
        opacity: 0.4,
        transform: "translate(-50%, -50%)",
      }}
    />
  );
  return (
    <AbsoluteFill style={{ background: C.appBg, overflow: "hidden" }}>
      {blob(C.sky, 900, 85, 15, 0)}
      {blob(C.gold, 700, 10, 90, 2)}
      {blob(C.brand, 600, 15, 10, 4)}
    </AbsoluteFill>
  );
}

// Words rise in one after another. Words listed in `accent` get the brand gradient.
export function Headline({ text, start = 0, size, accent = [], align = "left", style }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const words = text.split(" ");
  return (
    <h1
      style={{
        fontFamily,
        fontSize: size,
        fontWeight: 800,
        letterSpacing: "-0.035em",
        lineHeight: 1.06,
        margin: 0,
        color: C.text,
        textAlign: align,
        ...style,
      }}
    >
      {words.map((w, i) => {
        const p = spring({ frame: frame - start - i * 2.5, fps, config: { damping: 200 } });
        const hot = accent.includes(w);
        return (
          <span
            key={i}
            style={{
              display: "inline-block",
              marginRight: i < words.length - 1 ? "0.24em" : 0,
              opacity: p,
              transform: `translateY(${(1 - p) * 0.45}em)`,
              filter: `blur(${(1 - p) * 10}px)`,
              ...(hot && { backgroundImage: GRADIENT, WebkitBackgroundClip: "text", color: "transparent", paddingBottom: "0.08em" }),
            }}
          >
            {w}
          </span>
        );
      })}
    </h1>
  );
}

export function Kicker({ icon: Ic, children, start = 0, size = 26 }) {
  const p = usePop(start);
  return (
    <div
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: size * 0.45,
        padding: `${size * 0.35}px ${size * 0.8}px ${size * 0.35}px ${size * 0.35}px`,
        borderRadius: 999,
        background: "#fff",
        border: `1px solid ${C.border}`,
        boxShadow: "0 6px 20px -8px rgba(29,35,102,.25)",
        fontFamily,
        fontWeight: 600,
        fontSize: size,
        color: C.navy,
        opacity: p,
        transform: `translateY(${(1 - p) * 20}px) scale(${0.9 + p * 0.1})`,
        marginBottom: size * 1.1,
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: size * 1.6, height: size * 1.6, borderRadius: 999, background: C.brandSoft, color: C.brand }}>
        <Ic size={size * 0.95} weight="bold" />
      </span>
      {children}
    </div>
  );
}

export const cardStyle = {
  position: "relative",
  background: "#fff",
  borderRadius: 28,
  border: `1px solid ${C.border}`,
  boxShadow: "0 40px 90px -30px rgba(29,35,102,.35), 0 2px 6px rgba(0,0,0,.04)",
  fontFamily,
  color: C.text,
};

// Small floating notice that springs in at `at`.
// In 9:16 it sits centred under the card so it never touches the screen edge.
export function Toast({ at, icon: Ic, tone = C.brand, title, body, style }) {
  const p = usePop(at, { damping: 13, mass: 0.7 });
  const { tall } = useLayout();
  return (
    <div
      style={{
        ...cardStyle,
        position: "absolute",
        display: "flex",
        alignItems: "center",
        gap: 16,
        padding: "18px 26px 18px 18px",
        borderRadius: 22,
        whiteSpace: "nowrap",
        opacity: Math.min(1, p * 1.5),
        transform: `${tall ? "translateX(-50%) " : ""}translateY(${(1 - p) * 40}px) scale(${0.85 + p * 0.15})`,
        ...(tall ? { left: "50%", bottom: -110 } : style),
      }}
    >
      <span style={{ display: "grid", placeItems: "center", width: 48, height: 48, borderRadius: 999, background: tone, color: "#fff" }}>
        <Ic size={24} weight="bold" />
      </span>
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <strong style={{ fontSize: 21, fontWeight: 700 }}>{title}</strong>
        <span style={{ fontSize: 17, color: C.text3, fontWeight: 500 }}>{body}</span>
      </div>
    </div>
  );
}

// A finger tap: dot lands, presses, ripples out. Centre it in a relative parent.
export function Tap({ at, size = 64 }) {
  const frame = useCurrentFrame();
  const t = frame - at;
  if (t < -8 || t > 20) return null;
  const dot = interpolate(t, [-8, -2, 4, 12], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const dotScale = interpolate(t, [-8, -2, 0, 3, 8], [1.6, 1.1, 1, 0.8, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const ring = ease(frame, at, at + 18);
  return (
    <div style={{ position: "absolute", left: "50%", top: "50%", width: 0, height: 0, pointerEvents: "none", zIndex: 5 }}>
      <div
        style={{
          position: "absolute",
          width: size,
          height: size,
          left: -size / 2,
          top: -size / 2,
          borderRadius: 999,
          background: "rgba(17,17,17,.22)",
          border: "3px solid rgba(255,255,255,.9)",
          opacity: dot,
          transform: `scale(${dotScale})`,
        }}
      />
      {t >= 0 && (
        <div
          style={{
            position: "absolute",
            width: size,
            height: size,
            left: -size / 2,
            top: -size / 2,
            borderRadius: 999,
            border: `3px solid ${C.brand}`,
            opacity: 0.6 * (1 - ring),
            transform: `scale(${1 + ring * 1.8})`,
          }}
        />
      )}
    </div>
  );
}

// Copy on one side, product on the other (stacked for 9:16).
export function Split({ kicker, icon, title, accent, children, wideScale = 1.2, tallScale = 1.35 }) {
  const { tall } = useLayout();
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const enter = usePop(6, { damping: 16, mass: 0.8 });
  const drift = interpolate(frame, [0, durationInFrames], [0.97, 1.02]);
  const mock = (
    <div
      style={{
        transform: `translateY(${(1 - enter) * 120}px) scale(${(tall ? tallScale : wideScale) * drift})`,
        opacity: Math.min(1, enter * 1.4),
      }}
    >
      {children}
    </div>
  );
  if (tall) {
    return (
      <AbsoluteFill style={{ padding: "230px 80px 300px", flexDirection: "column" }}>
        <div>
          <Kicker icon={icon} size={30}>
            {kicker}
          </Kicker>
          <Headline text={title} accent={accent} size={94} start={3} />
        </div>
        <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center" }}>{mock}</div>
      </AbsoluteFill>
    );
  }
  return (
    <AbsoluteFill style={{ flexDirection: "row", alignItems: "center", padding: "0 110px 0 140px", gap: 60 }}>
      <div style={{ width: 720, flex: "none" }}>
        <Kicker icon={icon}>{kicker}</Kicker>
        <Headline text={title} accent={accent} size={88} start={3} />
      </div>
      <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center" }}>{mock}</div>
    </AbsoluteFill>
  );
}
