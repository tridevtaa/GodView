import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { C, ramp, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { NightBg } from "../fx.jsx";
import { EyeMark, Rays } from "./Eye.jsx";

export function End() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();

  const flash = interpolate(frame, [0, 2, 10], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const ring = ease(frame, 0, 24);
  const logo = spring({ frame: frame - 1, fps, config: { damping: 8, mass: 0.6 } });
  const blink = interpolate(frame, [66, 69, 73], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const look = interpolate(frame, [80, 86, 96, 102], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const pill = spring({ frame: frame - 34, fps, config: { damping: 12, mass: 0.6 } });
  const shine = ease(frame, 52, 72);
  const sub = ease(frame, 44, 58);

  const letters = "See Everything.".split("");
  return (
    <AbsoluteFill style={{ fontFamily, alignItems: "center", justifyContent: "center", flexDirection: "column" }}>
      <NightBg />
      <Rays opacity={0.12} speed={0.4} />
      {/* shockwave from the collapse */}
      <div
        style={{
          position: "absolute",
          left: "50%",
          top: tall ? "36%" : "33%",
          width: 2400 * ring,
          height: 2400 * ring,
          transform: "translate(-50%,-50%)",
          borderRadius: "50%",
          border: `${10 * (1 - ring)}px solid ${C.gold}`,
          opacity: 1 - ring,
        }}
      />
      <div
        style={{
          position: "relative",
          transform: `scale(${logo}) rotate(${(1 - logo) * 90}deg)`,
          filter: "drop-shadow(0 0 50px rgba(116,191,242,.6))",
          marginBottom: tall ? 50 : 30,
        }}
      >
        <EyeMark size={tall ? 330 : 250} blink={blink} look={look} />
      </div>
      <div style={{ position: "relative", textAlign: "center", fontSize: tall ? 160 : 170, fontWeight: 900, letterSpacing: "-0.05em", lineHeight: 1, color: "#fff" }}>
        {letters.map((ch, i) => {
          const p = spring({ frame: frame - 8 - i * 1.3, fps, config: { damping: 12, mass: 0.5 } });
          const hot = i >= 4;
          if (tall && i === 3) return <br key={i} />;
          return (
            <span
              key={i}
              style={{
                display: "inline-block",
                whiteSpace: "pre",
                opacity: Math.min(1, p * 1.5),
                transform: `translateY(${(1 - p) * 100}px) scale(${0.5 + p * 0.5})`,
                ...(hot && { color: ramp(0.5 + 0.5 * Math.sin((i - 4) / 2.2 - frame / 9)) }),
              }}
            >
              {ch}
            </span>
          );
        })}
      </div>
      <div
        style={{
          position: "relative",
          marginTop: 30,
          fontSize: tall ? 34 : 30,
          fontWeight: 600,
          color: "rgba(255,255,255,.75)",
          opacity: sub,
          transform: `translateY(${(1 - sub) * 20}px)`,
        }}
      >
        School management for Indian schools
      </div>
      <div
        style={{
          position: "relative",
          overflow: "hidden",
          marginTop: 44,
          padding: tall ? "26px 60px" : "22px 54px",
          borderRadius: 999,
          background: C.gold,
          color: C.night,
          fontSize: tall ? 48 : 42,
          fontWeight: 800,
          opacity: pill,
          transform: `scale(${0.6 + pill * 0.4})`,
          boxShadow: "0 0 60px rgba(245,184,61,.55)",
        }}
      >
        godview.in
        <span
          style={{
            position: "absolute",
            top: 0,
            bottom: 0,
            width: 100,
            left: `${-30 + shine * 160}%`,
            background: "linear-gradient(100deg, transparent, rgba(255,255,255,.75), transparent)",
            transform: "skewX(-20deg)",
          }}
        />
      </div>
      <AbsoluteFill style={{ background: "#fff", opacity: flash, pointerEvents: "none" }} />
    </AbsoluteFill>
  );
}
