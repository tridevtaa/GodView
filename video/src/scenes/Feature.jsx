import { AbsoluteFill, interpolate, useCurrentFrame, useVideoConfig } from "remotion";
import { Caption, GhostWord, NightBg } from "../fx.jsx";
import { useLayout } from "../ui.jsx";

// Night backdrop, a drifting ghost word, caption and a product stage.
// The whole frame pushes in slowly so nothing ever sits still.
export function Feature({ ghost, kicker, lines, children, glow, glow2, stageW = 900, wideShift = 0 }) {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const { tall } = useLayout();
  const push = interpolate(frame, [0, durationInFrames], [1.0, 1.06]);
  return (
    <AbsoluteFill>
      <NightBg glow={glow} glow2={glow2} />
      <GhostWord text={ghost} y={tall ? "86%" : "82%"} />
      <AbsoluteFill style={{ transform: `scale(${push})` }}>
        {tall ? (
          <AbsoluteFill style={{ flexDirection: "column", padding: "220px 80px 260px" }}>
            <Caption kicker={kicker} lines={lines} />
            <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center" }}>{children}</div>
          </AbsoluteFill>
        ) : (
          <AbsoluteFill style={{ flexDirection: "row", alignItems: "center", padding: "0 100px 0 140px" }}>
            <div style={{ width: 760, flex: "none" }}>
              <Caption kicker={kicker} lines={lines} />
            </div>
            <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center", transform: `translateX(${wideShift}px)`, width: stageW }}>
              {children}
            </div>
          </AbsoluteFill>
        )}
      </AbsoluteFill>
    </AbsoluteFill>
  );
}
