// One timeline for the picture and the soundtrack (scripts/make-audio.mjs reads it too),
// so sound effects stay on their cues when scenes are retimed. All values are frames at 30fps.

export const FPS = 30;
export const BEAT = 15; // 120 BPM

// Scene start frames. Wiped scenes overlap the one before by 14 frames.
export const AT = {
  hook: 0,
  eye: 150,
  attend: 255,
  money: 420,
  parents: 585,
  radar: 750,
  ai: 915,
  wall: 1080,
  end: 1215,
};
export const DURATION = 1365; // 45.5s

// Cues inside each scene, counted from that scene's start.
export const HOOK = { question: 90, suck: 100, shrink: 136 };
export const EYE = { zoom: 93 };
export const ATTEND = { allTap: 34, cascade: 37, kabir: 70, rohan: 82, alert: 94 };
export const MONEY = { rows: 10, rowGap: 5, count: 14, countLen: 50, create: 76, paid: 98 };
export const PARENTS = { pings: [24, 40, 56, 72], chats: [90, 106] };
export const RADAR = { sweep: 8, degPerFrame: 6, bus: 50, busEnd: 130, card: 110 };
export const AI = { scan: 10, rows: [46, 60, 74], tap: 118, sent: 120 };
export const WALL = { text: 30, collapse: 110 };
export const END = { pill: 34, blink: 66 };
