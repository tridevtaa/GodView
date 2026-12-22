import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { Clock } from "@phosphor-icons/react";
import { fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { MUTE } from "./look.jsx";
import { AT, DAY, LEN } from "./timeline.mjs";

// A small clock in the top corner while the school day plays, so the day moves on
// without pulling the eye away from the product.
const FROM = AT.attend + 14; // once the day has opened out of the eye
const TO = AT.wall + LEN.wall - 12;

const clock = (mins) => {
  const h = Math.floor(mins / 60);
  const m = Math.floor(mins % 60);
  return [`${((h + 11) % 12) + 1}:${String(m).padStart(2, "0")}`, h < 12 ? "AM" : "PM"];
};

export function Hud() {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  if (frame < FROM - 2 || frame > TO + 14) return null;
  const show = ease(frame, FROM, FROM + 16) * (1 - ease(frame, TO, TO + 14));

  // The clock runs from one scene's time to the next while the scene plays.
  const mins = interpolate(frame, DAY.map(([scene]) => AT[scene]), DAY.map(([, m]) => m), { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const [time, half] = clock(mins);
  const fs = tall ? 1.3 : 1;

  return (
    <AbsoluteFill style={{ fontFamily, pointerEvents: "none", opacity: show * 0.85 }}>
      <div
        style={{
          position: "absolute",
          top: tall ? 74 : 48,
          left: tall ? 70 : 64,
          display: "flex",
          alignItems: "center",
          gap: 8 * fs,
          fontSize: 18 * fs,
          fontWeight: 600,
          color: MUTE,
          fontVariantNumeric: "tabular-nums",
          letterSpacing: "0.02em",
        }}
      >
        <Clock size={20 * fs} weight="bold" />
        {time}
        <span style={{ fontSize: 13 * fs, letterSpacing: "0.12em" }}>{half}</span>
      </div>
    </AbsoluteFill>
  );
}
