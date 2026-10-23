import { AbsoluteFill } from "remotion";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { fade } from "@remotion/transitions/fade";
import { fontFamily } from "./theme.js";
import { Background } from "./ui.jsx";
import { Intro } from "./scenes/Intro.jsx";
import { Attendance } from "./scenes/Attendance.jsx";
import { Fees } from "./scenes/Fees.jsx";
import { Parent } from "./scenes/Parent.jsx";
import { MapScene } from "./scenes/MapScene.jsx";
import { Outro } from "./scenes/Outro.jsx";

export const FPS = 30;
const CROSS = 12; // frames each cross-fade overlaps

// Scene lengths include the overlap, so the cut lands on the storyboard times.
const SCENES = [
  [Intro, 72], // 0 to 2s
  [Attendance, 102], // 2 to 5s
  [Fees, 102], // 5 to 8s
  [Parent, 102], // 8 to 11s
  [MapScene, 72], // 11 to 13s
  [Outro, 60], // 13 to 15s
];

export const DURATION = SCENES.reduce((t, [, d]) => t + d, 0) - CROSS * (SCENES.length - 1); // 450 = 15s

export function Video() {
  return (
    <AbsoluteFill style={{ fontFamily }}>
      <Background />
      <TransitionSeries>
        {SCENES.flatMap(([Scene, d], i) => [
          <TransitionSeries.Sequence key={`s${i}`} durationInFrames={d}>
            <Scene />
          </TransitionSeries.Sequence>,
          i < SCENES.length - 1 && <TransitionSeries.Transition key={`t${i}`} presentation={fade()} timing={linearTiming({ durationInFrames: CROSS })} />,
        ]).filter(Boolean)}
      </TransitionSeries>
    </AbsoluteFill>
  );
}
