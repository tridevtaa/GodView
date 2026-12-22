import { AbsoluteFill, interpolate, random, useCurrentFrame, useVideoConfig } from "remotion";
import { C, BEAT, fontFamily } from "../theme.js";
import { ease, useLayout } from "../ui.jsx";
import { HOOK } from "../timeline.mjs";

// One word per beat, each on its own colour. Earlier words pile up as clutter.
const WORDS = [
  ["Attendance.", C.night, "#fff"],
  ["Fees.", "#fff", C.navy],
  ["Homework.", C.gold, C.night],
  ["Results.", C.sky, C.night],
  ["Bus routes.", C.navy, C.gold],
  ["Parents.", "#fff", C.brand],
];
const CHAOS_END = WORDS.length * BEAT; // 90
const SUCK = HOOK.suck; // clutter starts collapsing to the centre

// Extra clutter so the screen feels crowded by the end.
const EXTRA = ["Receipts", "Datesheet", "Notices", "Marks", "Calendar", "Chats", "Dues", "Syllabus", "Exams", "Leave", "Holidays", "Stops"];

export function Hook() {
  const frame = useCurrentFrame();
  const { width, height } = useVideoConfig();
  const { tall } = useLayout();
  const idx = Math.min(WORDS.length - 1, Math.floor(frame / BEAT));
  const inChaos = frame < CHAOS_END;
  const [word, bg, fg] = inChaos ? WORDS[idx] : ["", C.night, "#fff"];
  const t = frame - idx * BEAT;
  const fit = (w) => Math.min(tall ? 170 : 250, (width * 0.9) / (w.length * 0.7));

  const slam = ease(frame, idx * BEAT, idx * BEAT + 5);
  const shake = inChaos && t < 4 ? (random(`sh${frame}`) - 0.5) * 18 : 0;
  const suck = ease(frame, SUCK, SUCK + 18);

  // Every word shown so far, plus extras after the third beat, scattered around.
  const stickers = [
    ...WORDS.slice(0, inChaos ? idx : WORDS.length).map(([w]) => w),
    ...EXTRA.slice(0, Math.max(0, Math.floor((frame - 2 * BEAT) / 5))),
  ];

  return (
    <AbsoluteFill style={{ background: bg, fontFamily, overflow: "hidden" }}>
      {stickers.map((w, i) => {
        const x = (random(`x${w}`) * 0.84 + 0.08) * width;
        const y = (random(`y${w}`) * 0.84 + 0.08) * height;
        const rot = (random(`r${w}`) - 0.5) * 50;
        const born = i < WORDS.length ? (i + 1) * BEAT : 2 * BEAT + (i - WORDS.length + 1) * 5;
        const pop = ease(frame, born, born + 6);
        return (
          <span
            key={w}
            style={{
              position: "absolute",
              left: interpolate(suck, [0, 1], [x, width / 2]),
              top: interpolate(suck, [0, 1], [y, height / 2]),
              transform: `translate(-50%,-50%) rotate(${rot + suck * 360}deg) scale(${pop * (1 - suck)})`,
              fontSize: tall ? 54 : 64,
              fontWeight: 800,
              letterSpacing: "-0.03em",
              color: inChaos ? fg : "#fff",
              opacity: 0.22,
              whiteSpace: "nowrap",
            }}
          >
            {w}
          </span>
        );
      })}

      {inChaos && (
        <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
          <div
            style={{
              fontSize: fit(word),
              fontWeight: 900,
              letterSpacing: "-0.05em",
              color: fg,
              transform: `translate(${shake}px, ${shake * 0.6}px) scale(${interpolate(slam, [0, 1], [1.9, 1])}) rotate(${(idx % 2 ? 1 : -1) * (1 - slam) * 6}deg)`,
              filter: `blur(${(1 - slam) * 18}px)`,
              whiteSpace: "nowrap",
            }}
          >
            {word}
          </div>
        </AbsoluteFill>
      )}

      {!inChaos && <Question frame={frame} tall={tall} suck={suck} />}
    </AbsoluteFill>
  );
}

function Question({ frame, tall, suck }) {
  const words = ["Too", "much", "to", "keep", "an", "eye", "on?"];
  // Holds for about a second and a half so it can be read, then shrinks into the eye.
  const shrink = ease(frame, HOOK.shrink, HOOK.shrink + 12);
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", padding: tall ? "0 90px" : "0 200px" }}>
      <div
        style={{
          textAlign: "center",
          fontSize: tall ? 120 : 140,
          fontWeight: 900,
          letterSpacing: "-0.045em",
          lineHeight: 1.02,
          color: "#fff",
          transform: `scale(${1 - shrink * 0.95})`,
          opacity: 1 - shrink,
        }}
      >
        {words.map((w, i) => {
          const p = ease(frame, CHAOS_END + i * 2, CHAOS_END + i * 2 + 7);
          const eye = w === "eye";
          return (
            <span
              key={i}
              style={{
                display: "inline-block",
                marginRight: "0.22em",
                opacity: p,
                transform: `translateY(${(1 - p) * 60}px) scale(${eye ? 1 + Math.sin(frame / 3) * 0.04 : 1})`,
                color: eye ? C.gold : "#fff",
              }}
            >
              {w}
            </span>
          );
        })}
      </div>
    </AbsoluteFill>
  );
}
