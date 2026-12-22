import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { ramp, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { NightBg } from "../fx.jsx";
import { EYE } from "../timeline.mjs";

// The logo draws itself, blinks, looks around, then the camera dives into the pupil.
export const ZOOM_AT = EYE.zoom;

export function Rays({ opacity = 0.14, speed = 0.3 }) {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
      <div
        style={{
          width: 3000,
          height: 3000,
          flex: "none",
          background: `repeating-conic-gradient(from 0deg, rgba(116,191,242,${opacity}) 0deg 3deg, transparent 3deg 15deg)`,
          maskImage: "radial-gradient(circle, black 0%, transparent 55%)",
          WebkitMaskImage: "radial-gradient(circle, black 0%, transparent 55%)",
          transform: `rotate(${frame * speed}deg)`,
        }}
      />
    </AbsoluteFill>
  );
}

// The Godview mark with a lid (blink) and a pupil that can look sideways.
export function EyeMark({ size, draw = 1, iris = 1, blink = 0, look = 0 }) {
  return (
    <svg viewBox="-4 -4 108 94" width={size} height={(size * 94) / 108} style={{ overflow: "visible" }}>
      <defs>
        <clipPath id="tri">
          <polygon points="50,0 100,86 0,86" />
        </clipPath>
      </defs>
      <polygon points="50,0 100,86 0,86" fill="#74bff2" opacity={Math.max(0, draw * 2 - 1)} />
      <polygon
        points="50,0 100,86 0,86"
        fill="none"
        stroke="#74bff2"
        strokeWidth={3}
        strokeLinejoin="round"
        pathLength={1}
        strokeDasharray={1}
        strokeDashoffset={1 - Math.min(1, draw * 1.4)}
      />
      <g transform={`translate(50 56) scale(${iris}, ${iris * (1 - blink * 0.92)}) translate(-50 -56)`}>
        <circle cx="50" cy="56" r="26" fill="#070f99" />
        <g transform={`translate(${look * 6} 0)`}>
          <circle cx="50" cy="56" r="14" fill="#fff" />
          <circle cx="50" cy="56" r="9" fill="#74bff2" />
          <circle cx="50" cy="56" r="4.5" fill="#150b14" />
        </g>
      </g>
    </svg>
  );
}

export function Eye() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { tall } = useLayout();
  const size = tall ? 380 : 330;

  const draw = ease(frame, 0, 16);
  const iris = spring({ frame: frame - 12, fps, config: { damping: 9, mass: 0.6 } });
  const blink = interpolate(frame, [30, 33, 37], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const look = interpolate(frame, [42, 47, 54, 59, 66, 70], [0, -1, -1, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

  // Dive: scale around the pupil. Exponential so it accelerates.
  const z = interpolate(frame, [ZOOM_AT, ZOOM_AT + 22], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const zoom = Math.pow(220, z * z);
  const textOut = ease(frame, ZOOM_AT - 4, ZOOM_AT + 4);

  // The pupil sits at (50, 56) of the 108 x 94 box that starts at (-4, -4).
  const originY = ((56 + 4) / 94) * 100;

  const letters = "See Everything.".split("");
  return (
    <AbsoluteFill style={{ fontFamily }}>
      <NightBg />
      <div style={{ opacity: 1 - z }}>
        <Rays />
      </div>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", flexDirection: "column" }}>
        <div
          style={{
            transform: `scale(${zoom})`,
            transformOrigin: `50% ${originY}%`,
            filter: `drop-shadow(0 0 ${40 * iris}px rgba(116,191,242,.55))`,
            marginTop: tall ? -200 : -160,
          }}
        >
          <EyeMark size={size} draw={draw} iris={iris} blink={blink} look={look} />
        </div>
        <div
          style={{
            position: "absolute",
            top: tall ? "62%" : "70%",
            textAlign: "center",
            fontSize: tall ? 150 : 150,
            fontWeight: 900,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            color: "#fff",
            opacity: 1 - textOut,
            transform: `scale(${1 + textOut * 0.3})`,
            width: "100%",
          }}
        >
          {letters.map((ch, i) => {
            const p = spring({ frame: frame - 22 - i * 1.4, fps, config: { damping: 14, mass: 0.5 } });
            const hot = i >= 4;
            const br = tall && i === 3;
            return (
              <span key={i}>
                {br && <br />}
                <span
                  style={{
                    display: "inline-block",
                    whiteSpace: "pre",
                    opacity: Math.min(1, p * 1.5),
                    transform: `translateY(${(1 - p) * 80}px) rotate(${(1 - p) * -20}deg)`,
                    ...(hot && { color: ramp((i - 4) / 10) }),
                  }}
                >
                  {br ? "" : ch}
                </span>
              </span>
            );
          })}
        </div>
      </AbsoluteFill>
      {/* The pupil's dark core fills the screen at the end of the dive */}
      <AbsoluteFill style={{ background: "#150b14", opacity: ease(frame, ZOOM_AT + 18, ZOOM_AT + 22) }} />
    </AbsoluteFill>
  );
}
