import { AbsoluteFill, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { C, GRADIENT, fontFamily } from "../theme.js";
import { Headline, LogoMark, useLayout, usePop } from "../ui.jsx";

const WORDS = ["student", "fee", "result"];
const AT = [12, 28, 44];

// "See every [student / fee / result] at a glance."
function RotatingWord() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  return (
    <span style={{ display: "inline-grid", justifyItems: "center", overflow: "hidden", verticalAlign: "bottom", padding: "0 0.05em 0.1em" }}>
      {WORDS.map((w, i) => {
        const inP = spring({ frame: frame - AT[i], fps, config: { damping: 16 } });
        const outP = i < WORDS.length - 1 ? spring({ frame: frame - AT[i + 1], fps, config: { damping: 16 } }) : 0;
        return (
          <span
            key={w}
            style={{
              gridArea: "1 / 1",
              backgroundImage: GRADIENT,
              WebkitBackgroundClip: "text",
              color: "transparent",
              transform: `translateY(${(1 - inP) * 105 - outP * 105}%)`,
              opacity: inP - outP,
            }}
          >
            {w}
          </span>
        );
      })}
    </span>
  );
}

export function Intro() {
  const { tall } = useLayout();
  const logo = usePop(0, { damping: 12, mass: 0.6 });
  const line = usePop(10, { damping: 200 });
  const size = tall ? 128 : 136;
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", flexDirection: "column", fontFamily, paddingBottom: tall ? 80 : 0 }}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 18,
          marginBottom: 48,
          opacity: logo,
          transform: `scale(${0.6 + logo * 0.4})`,
        }}
      >
        <LogoMark size={tall ? 92 : 84} />
        <span style={{ fontSize: tall ? 64 : 58, fontWeight: 800, letterSpacing: "-0.03em", color: C.navy }}>Godview</span>
      </div>
      <Headline text="See every" size={size} align="center" start={6} />
      <div style={{ fontSize: size, fontWeight: 800, letterSpacing: "-0.035em", lineHeight: 1.06, opacity: line }}>
        <RotatingWord />
      </div>
      <Headline text="at a glance." size={size} align="center" start={14} />
    </AbsoluteFill>
  );
}
