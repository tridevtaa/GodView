import { AbsoluteFill, useCurrentFrame } from "remotion";
import { C, fontFamily } from "../theme.js";
import { Headline, LogoMark, ease, useLayout, usePop } from "../ui.jsx";

export function Outro() {
  const { tall } = useLayout();
  const frame = useCurrentFrame();
  const logo = usePop(0, { damping: 11, mass: 0.6 });
  const pill = usePop(18, { damping: 13, mass: 0.6 });
  const shine = ease(frame, 28, 46);
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", flexDirection: "column", fontFamily, padding: tall ? "0 70px 120px" : 0 }}>
      <div style={{ opacity: logo, transform: `scale(${0.5 + logo * 0.5}) rotate(${(1 - logo) * -20}deg)`, marginBottom: 40 }}>
        <LogoMark size={tall ? 190 : 160} />
      </div>
      <Headline text="Every school deserves to shine." size={tall ? 104 : 96} align="center" accent={["shine."]} start={6} style={{ maxWidth: tall ? 900 : 1400 }} />
      <div
        style={{
          position: "relative",
          overflow: "hidden",
          marginTop: 56,
          padding: tall ? "24px 52px" : "22px 48px",
          borderRadius: 999,
          background: C.navy,
          color: "#fff",
          fontSize: tall ? 46 : 40,
          fontWeight: 700,
          letterSpacing: "-0.01em",
          opacity: pill,
          transform: `translateY(${(1 - pill) * 30}px) scale(${0.85 + pill * 0.15})`,
          boxShadow: "0 24px 50px -18px rgba(29,35,102,.6)",
        }}
      >
        godview.in
        <span
          style={{
            position: "absolute",
            top: 0,
            bottom: 0,
            width: 90,
            left: `${-20 + shine * 140}%`,
            background: "linear-gradient(100deg, transparent, rgba(255,255,255,.45), transparent)",
            transform: "skewX(-20deg)",
          }}
        />
      </div>
    </AbsoluteFill>
  );
}
