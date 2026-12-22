import { useLayoutEffect } from "react";
import { AbsoluteFill, Audio, Easing, Sequence, continueRender, delayRender, getInputProps, staticFile, useCurrentFrame } from "remotion";
import { fontFamily } from "../theme.js";
import { useLayout } from "../ui.jsx";
import { AiryBg, Blend, Linked } from "./look.jsx";
import { Iris } from "../fx.jsx";
import { BellOpen, Brand, ColdOpen, Hook } from "./Opening.jsx";
import { LightAttend, LightBus, LightFees, LightMap, LightParents } from "./Features.jsx";
import { LightAi, LightEnd, LightWall } from "./Closing.jsx";
import { Hud } from "./Hud.jsx";
import { Hero } from "./Hero.jsx";
import { AT_MARK, clamp01, inOut, meetOf, pivot, sceneShown } from "./links.js";
import { AT, CAM, LEN, LINK, SCENES } from "./timeline.mjs";

const MEASURE = getInputProps().measure;
// Which mix to play (scripts/mix-track.mjs writes them): light-mix.wav, or light-mix-launch.wav
// for the TallLaunch composition.
const MIX_PROP = getInputProps().mix;

// true: the licensed background track (light-mix.wav). false: the generated music.
const TRACK = true;

// The light cut: one school day, one idea per shot, each scene leading into the next.
const SCENE = {
  bell: BellOpen,
  cold: ColdOpen,
  hook: Hook,
  brand: Brand,
  attend: LightAttend,
  parents: LightParents,
  fees: LightFees,
  map: LightMap,
  bus: LightBus,
  ai: LightAi,
  wall: LightWall,
  end: LightEnd,
};

// The camera on one scene: how it leads out of the scene and into the next.
function Cam({ name, children }) {
  const frame = useCurrentFrame();
  const { tall, width, height } = useLayout();
  if (MEASURE) return children;
  const len = LEN[name];
  const lay = tall ? "tall" : "wide";
  const prev = SCENES[SCENES.findIndex(([n]) => n === name) - 1]?.[0];
  let scale = 1;
  let origin = [width / 2, height / 2];
  let y = 0;
  let opacity = 1;

  // word: the camera glides towards the word (see Hero, which carries the word itself) and
  // the scene falls away around it.
  if (LINK.word.includes(name) && AT_MARK[name]) {
    const [cx, cy, w] = AT_MARK[name].out[lay];
    const [mx, my, mw] = meetOf(name, lay);
    const S = mw / w;
    const u = inOut(clamp01((frame - (len - CAM.fade - CAM.push)) / CAM.push));
    if (u > 0) {
      scale = Math.pow(S, u);
      origin = pivot([cx, cy], [mx, my], S);
      // (and is gone by the time the word sits alone, however short the zoom)
      opacity = sceneShown(scale) * (1 - clamp01((frame - (len - CAM.fade - 8)) / 8));
    }
  }
  // ...and the next scene builds up around its matching word as the camera draws back.
  if (prev && LINK.word.includes(prev) && AT_MARK[prev]) {
    const [cx, cy, w] = AT_MARK[prev].in[lay];
    const [mx, my, mw] = meetOf(prev, lay);
    const S = mw / w;
    const v = inOut(clamp01((frame - CAM.fade) / CAM.pull));
    if (v < 1) {
      scale = Math.pow(S, 1 - v);
      origin = pivot([cx, cy], [mx, my], S);
      opacity = sceneShown(scale) * clamp01((frame - CAM.fade) / 8);
    }
  }
  // pan: both scenes move up together, as one long page.
  if (LINK.pan.includes(name)) {
    const u = inOut(clamp01((frame - (len - CAM.pan)) / CAM.pan));
    if (u > 0) {
      y = -height * u;
      scale = 1 - 0.05 * Math.sin(Math.PI * u);
    }
  }
  if (prev && LINK.pan.includes(prev)) {
    const u = inOut(clamp01(frame / CAM.pan));
    if (u < 1) {
      y = height * (1 - u);
      scale = 1 - 0.05 * Math.sin(Math.PI * u);
    }
  }
  // tile: the AI card shrinks into its tile on the wall, and hands over to it.
  if (LINK.tile.includes(name) && AT_MARK.ai) {
    const [cx, cy, w] = AT_MARK.ai[lay];
    const [tx, ty, tw] = AT_MARK.aiTile[lay];
    const S = tw / w;
    const u = inOut(clamp01((frame - (len - CAM.tile)) / CAM.tile));
    if (u > 0) {
      scale = Math.pow(S, u);
      origin = pivot([cx, cy], [tx, ty], S);
      opacity = 1 - clamp01((frame - (len - 10)) / 10);
    }
  }
  // collapse: everything draws into the centre, where the eye opens.
  if (LINK.collapse.includes(name)) {
    const k = clamp01((frame - (len - CAM.collapse)) / CAM.collapse);
    if (k > 0) {
      scale = Math.pow(0.03, Easing.in(Easing.cubic)(k));
      opacity = 1 - clamp01((frame - (len - 8)) / 8);
    }
  }
  if (scale === 1 && y === 0 && opacity === 1) return children;
  return (
    <AbsoluteFill style={{ opacity, transformOrigin: `${origin[0]}px ${origin[1]}px`, transform: `translateY(${y}px) scale(${scale})` }}>
      {children}
    </AbsoluteFill>
  );
}

// Measuring: sends where every tagged word sits to a local receiver, for AT_MARK.
function Marks() {
  const frame = useCurrentFrame();
  const { width } = useLayout();
  useLayoutEffect(() => {
    const handle = delayRender("measuring");
    // Measure once the frame is laid out at its real size (it starts in a zero-size holder).
    const measure = (tries) => {
      const corner = document.querySelector("[data-corner='a']");
      const film = corner.parentElement;
      if (film.getBoundingClientRect().width === 0 && tries > 0) return setTimeout(() => measure(tries - 1), 50);
      const a = corner.getBoundingClientRect();
      const b = document.querySelector("[data-corner='b']").getBoundingClientRect();
      const k = (width - 100) / (b.x - a.x);
      const out = {};
      film.querySelectorAll("[data-mark],[data-word]").forEach((el) => {
        const r = el.getBoundingClientRect();
        if (r.width) out[el.dataset.mark ?? `w:${el.dataset.word}`] = [(r.x - a.x + r.width / 2) * k, (r.y - a.y + r.height / 2) * k, r.width * k].map(Math.round);
      });
      fetch("http://127.0.0.1:3999", { method: "POST", body: JSON.stringify({ frame, width, out }) })
        .catch(() => {})
        .finally(() => continueRender(handle));
    };
    measure(60);
  });
  return null;
}

export function Film({ mix, mute, bare }) {
  const { width } = useLayout();
  return (
    <AbsoluteFill data-film style={{ fontFamily }}>
      {!bare && <AiryBg />}
      {SCENES.map(([name]) => {
        const Scene = SCENE[name];
        const prev = SCENES[SCENES.findIndex(([n]) => n === name) - 1]?.[0];
        const linkedIn = prev && (LINK.word.includes(prev) || LINK.pan.includes(prev));
        const linkedOut = Object.values(LINK).some((l) => l.includes(name));
        // Scenes that lead in or out with a camera move skip the soft blend on that edge.
        const fadeIn = !["bell", "cold", "hook"].includes(name) && !linkedIn;
        const fadeOut = !["bell", "cold", "brand"].includes(name) && !linkedOut;
        return (
          <Sequence key={name} from={AT[name]} durationInFrames={LEN[name]} name={name}>
            <Linked.Provider value={linkedIn}>
              {/* The brand dives into the eye's pupil and attendance opens out of it */}
              {name === "attend" ? (
                <Iris>
                  <AiryBg offset={AT[name]} />
                  <Cam name={name}>
                    <Blend len={LEN[name]} fadeIn={false} fadeOut={fadeOut}>
                      <Scene />
                    </Blend>
                  </Cam>
                </Iris>
              ) : (
                <Cam name={name}>
                  <Blend len={LEN[name]} fadeIn={fadeIn} fadeOut={fadeOut}>
                    <Scene />
                  </Blend>
                </Cam>
              )}
            </Linked.Provider>
          </Sequence>
        );
      })}
      {/* The word that carries one scene into the next */}
      {!MEASURE && <Hero />}
      {MEASURE && (
        <>
          <div data-corner="a" style={{ position: "absolute", left: 0, top: 0, width: 1, height: 1 }} />
          <div data-corner="b" style={{ position: "absolute", left: width - 100, top: 0, width: 1, height: 1 }} />
          <Marks />
        </>
      )}
      {/* A small clock in the corner through the day */}
      <Hud />
      {mute ? null : TRACK ? (
        // Background track plus sound effects, mixed by scripts/mix-track.mjs
        <Audio src={staticFile(`audio/${MIX_PROP ?? mix ?? "light-mix.wav"}`)} />
      ) : (
        // Generated by scripts/make-audio-light.mjs
        <>
          <Audio src={staticFile("audio/light-music.wav")} />
          <Audio src={staticFile("audio/light-sfx.wav")} />
        </>
      )}
    </AbsoluteFill>
  );
}
