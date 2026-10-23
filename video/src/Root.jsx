import { Composition } from "remotion";
import { Video, FPS, DURATION } from "./Video.jsx";

export function Root() {
  return (
    <>
      <Composition id="Wide" component={Video} durationInFrames={DURATION} fps={FPS} width={1920} height={1080} />
      <Composition id="Tall" component={Video} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
    </>
  );
}
