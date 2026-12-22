import { Composition } from "remotion";
import { Video, FPS, DURATION } from "./Video.jsx";
import { Film } from "./light/Film.jsx";
import { DURATION as LIGHT_DURATION, FPS as LIGHT_FPS } from "./light/timeline.mjs";
import { Short } from "./light/Short.jsx";
import { SHORT_DURATION } from "./light/short.mjs";

// Wide and Tall are the light cut. The earlier dark cut is kept as DarkWide and DarkTall.
export function Root() {
  return (
    <>
      <Composition id="Wide" component={Film} durationInFrames={LIGHT_DURATION} fps={LIGHT_FPS} width={1920} height={1080} />
      <Composition id="Tall" component={Film} durationInFrames={LIGHT_DURATION} fps={LIGHT_FPS} width={1080} height={1920} />
      {/* The tall cut on the Hitslab "Product Launch" track, beat matched */}
      <Composition id="TallLaunch" component={Film} durationInFrames={LIGHT_DURATION} fps={LIGHT_FPS} width={1080} height={1920} defaultProps={{ mix: "light-mix-launch.wav" }} />
      {/* The 30 second cut, for Reels and Shorts (and a wide copy) */}
      <Composition id="ShortTall" component={Short} durationInFrames={SHORT_DURATION} fps={LIGHT_FPS} width={1080} height={1920} />
      <Composition id="ShortWide" component={Short} durationInFrames={SHORT_DURATION} fps={LIGHT_FPS} width={1920} height={1080} />
      <Composition id="DarkWide" component={Video} durationInFrames={DURATION} fps={FPS} width={1920} height={1080} />
      <Composition id="DarkTall" component={Video} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
    </>
  );
}
