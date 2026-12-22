import { Easing } from "remotion";
import { C, fontFamily } from "../theme.js";
import { INK } from "./look.jsx";
import { AT, CAM, LEN, NEXT } from "./timeline.mjs";

// How the word links move. Shared by the camera (Film) and the word itself (Hero).

// Where the matched words sit on screen, in px: [centre x, centre y, width], measured with
// --props='{"measure":true}' (see Marks in Film). out: the word at the start of the push in
// the scene that ends; in: its match on the first frame of the next.
export const AT_MARK = {
  attend: { out: { wide: [703, 598, 70], tall: [247, 1089, 81] }, in: { wide: [858, 640, 64], tall: [432, 982, 68] } },
  parents: { out: { wide: [850, 635, 58], tall: [423, 975, 63] }, in: { wide: [629, 174, 159], tall: [384, 294, 176] } },
  map: { out: { wide: [961, 581, 58], tall: [541, 1081, 56] }, in: { wide: [859, 426, 43], tall: [402, 852, 59] } },
  bus: { out: { wide: [870, 441, 60], tall: [419, 873, 81] }, in: { wide: [762, 383, 94], tall: [315, 851, 109] } },
  // The AI card as it starts to shrink, and the AI tile on the wall it shrinks into.
  ai: { wide: [978, 576, 804], tall: [542, 1088, 882] },
  aiTile: { wide: [420, 285, 252], tall: [285, 460, 252] },
};

// The word at each end of a link, and the element it stands in for (hidden while the
// word is in flight). gradient: the brand gradient instead of a colour. ls: letter spacing
// (em). pill: a pill shape around the word, padded like the AI card's source chips.
export const HERO = {
  attend: {
    from: { text: "Kabir", color: INK, ls: 0, el: '[data-mark="kabir-row"]' },
    to: { text: "Kabir", color: INK, ls: 0, el: '[data-mark="banner-kabir"]' },
  },
  parents: {
    from: { text: "Fees", color: INK, ls: 0, el: '[data-mark="banner-fees"]' },
    to: { text: "Fees,", color: INK, ls: -0.035, el: '[data-word="Fees,"]' },
  },
  // The bus on the map becomes the bus on the parent's phone: a shape, held smaller.
  map: {
    meet: 300,
    from: { shape: "bus", el: '[data-mark="bus-map"]' },
    to: { shape: "bus", el: '[data-mark="bus-phone"]' },
  },
  bus: {
    from: { text: "Route", color: INK, ls: 0, el: '[data-mark="route-phone"]' },
    to: { text: "Routes", color: C.text3, ls: 0, pill: C.surface2, el: '[data-mark="chip-routes"]' },
  },
};
// The chips' padding, in em of their text: 7px 14px around 16px type.
export const PILL = { x: 14 / 16, y: 7 / 16 };

// Where the word meets, alone, between the scenes: middle of the frame, this wide.
export const MEET = { wide: [960, 500, 700], tall: [540, 900, 660] };
// The scene rides the same camera as the word but dissolves as it gets close, before its
// enlarged pixels show; the word, drawn at its real size every frame, stays sharp.
export const sceneShown = (scale) => 1 - Math.min(1, Math.max(0, (scale - 1.5) / 1.5));

export const inOut = Easing.bezier(0.65, 0, 0.35, 1);
export const clamp01 = (v) => Math.min(1, Math.max(0, v));
// Scale around the point that carries `from` to `to` as the scale reaches `S`.
export const pivot = (from, to, S) => [(to[0] - S * from[0]) / (1 - S), (to[1] - S * from[1]) / (1 - S)];

// Glyph widths, in em, for the film's type at weight 600.
let ctx;
export const glyphW = (ch) => {
  if (!ch) return 0;
  ctx ??= document.createElement("canvas").getContext("2d");
  ctx.font = `600 100px ${fontFamily}`;
  return ctx.measureText(ch).width / 100;
};
// Where a link's word meets, and how wide it is there.
export const meetOf = (name, lay) => [MEET[lay][0], MEET[lay][1], HERO[name]?.meet ?? MEET[lay][2]];
// A word's width in em, with its letter spacing (and pill padding). A shape is 1em wide.
export const wordW = (end) => end.shape ? 1 : [...end.text].reduce((s, ch) => s + glyphW(ch) + end.ls, 0) + (end.pill ? PILL.x * 2 : 0);

// The frames of a word link, in film time. push: the camera glides in; hold: the word sits
// alone and changes into its match; pull: the next scene draws back around it.
export const linkTimes = (name) => {
  const next = NEXT[name];
  const pushAt = AT[name] + LEN[name] - CAM.fade - CAM.push;
  return { next, pushAt, holdAt: AT[next], pullAt: AT[next] + CAM.fade, endAt: AT[next] + CAM.fade + CAM.pull };
};
