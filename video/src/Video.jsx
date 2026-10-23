import { AbsoluteFill, Sequence } from "remotion";
import { fontFamily } from "./theme.js";
import { Grain, Iris } from "./fx.jsx";
import { Hook } from "./scenes/Hook.jsx";
import { Eye } from "./scenes/Eye.jsx";
import { Attend } from "./scenes/Attend.jsx";
import { Money } from "./scenes/Money.jsx";
import { Parents } from "./scenes/Parents.jsx";
import { Radar } from "./scenes/Radar.jsx";
import { Wall } from "./scenes/Wall.jsx";
import { End } from "./scenes/End.jsx";

export const FPS = 30;
export const DURATION = 900; // 30s. Cuts land on 120 BPM beats (every 15 frames).

// [scene, start, length, wipe origin]. Later scenes sit on top and open with a circle wipe
// over the scene underneath, so each one overlaps the previous by 14 frames.
const SCENES = [
  [Hook, 0, 120],
  [Eye, 120, 100],
  [Attend, 206, 130, ["50%", "50%"]], // opens out of the pupil
  [Money, 322, 134, ["30%", "75%"]],
  [Parents, 442, 134, ["70%", "30%"]],
  [Radar, 562, 134, ["64%", "52%"]],
  [Wall, 682, 104, ["50%", "50%"]],
  [End, 780, 120],
];

export function Video() {
  return (
    <AbsoluteFill style={{ fontFamily, background: "#070a2b" }}>
      {SCENES.map(([Scene, from, len, wipe], i) => (
        <Sequence key={i} from={from} durationInFrames={len}>
          {wipe ? (
            <Iris x={wipe[0]} y={wipe[1]}>
              <Scene />
            </Iris>
          ) : (
            <Scene />
          )}
        </Sequence>
      ))}
      <Grain />
    </AbsoluteFill>
  );
}
