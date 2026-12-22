import { AbsoluteFill, Audio, Easing, Sequence, staticFile, useCurrentFrame } from "remotion";
import { useLayout } from "../ui.jsx";
import { Film } from "./Film.jsx";
import { AiryBg, InShort } from "./look.jsx";
import { inOut, clamp01 } from "./links.js";
import { JOIN, SHORT } from "./short.mjs";

// One stretch of the film, shown from `pre` frames before its slot to `post` frames after,
// for the transitions on either side. Outside its own frames the film holds still, so a
// stretch never shows what comes before or after it in the full film.
// (The film is placed in time with a Sequence offset each frame, not <Freeze>: a frozen
// frame counts from the start of the short and is capped at its length.)
function Stretch({ from, to, pre, post, style }) {
  const local = useCurrentFrame();
  const frame = local - pre; // 0 at the stretch's start in the short
  const film = Math.min(to - 1, Math.max(from, from + frame));
  return (
    <AbsoluteFill style={style(frame, to - from)}>
      <Sequence from={local - film} layout="none">
        <Film mute bare />
      </Sequence>
    </AbsoluteFill>
  );
}

// The 30 second cut: the full film in stretches (see short.mjs), over one background that
// keeps drifting through the joins, with its own soundtrack.
export function Short() {
  const { height } = useLayout();
  return (
    <InShort.Provider value>
      <AbsoluteFill style={{ background: "#fff" }}>
        <AiryBg />
        {SHORT.map(([from, to, at, into], k) => {
          const prev = SHORT[k - 1]?.[3];
          const [inLen, inBefore] = JOIN[prev] ?? [0, 0];
          const [outLen, outBefore] = JOIN[into] ?? [0, 0];
          // only a pan shows the incoming stretch before the join
          const pre = prev === "pan" ? inBefore : 0;
          const post = into === "pan" ? outLen - outBefore : 0;
          const len = to - from;
          const style = (f, n) => {
            // leaving: u runs 0 > 1 over the transition into the next stretch
            const u = outLen ? clamp01((f - (n - outBefore)) / outLen) : 0;
            // arriving: v runs 0 > 1 over the transition from the previous stretch
            const v = inLen ? clamp01((f + inBefore) / inLen) : 1;
            const s = {};
            if (into === "fling" && u > 0) {
              const e = Easing.in(Easing.cubic)(u);
              s.transform = `translate(${-e * 260}px, ${-e * 520}px) rotate(${-e * 16}deg) scale(${1 + e * 0.5})`;
              s.filter = `blur(${e * 22}px)`;
              s.opacity = 1 - Easing.in(Easing.quad)(u);
            }
            if (into === "blur" && u > 0) {
              s.filter = `blur(${u * 16}px)`;
              s.opacity = 1 - u;
              s.transform = `scale(${1 + u * 0.06})`;
            }
            if (into === "pan" && u > 0) {
              const e = inOut(u);
              s.transform = `translateY(${-height * e}px) scale(${1 - 0.05 * Math.sin(Math.PI * e)})`;
            }
            if (prev === "pan" && v < 1) {
              const e = inOut(v);
              s.transform = `translateY(${height * (1 - e)}px) scale(${1 - 0.05 * Math.sin(Math.PI * e)})`;
            }
            return s;
          };
          return (
            <Sequence key={from} from={at - pre} durationInFrames={len + pre + post} name={`film ${from} to ${to}`}>
              <Stretch from={from} to={to} pre={pre} post={post} style={style} />
            </Sequence>
          );
        })}
        <Audio src={staticFile("audio/short-mix.wav")} />
      </AbsoluteFill>
    </InShort.Provider>
  );
}
