// Demi looking in from the left edge of a phone (DemiPeek.jsx; the app's
// demi_peek.dart does the same). The frames are one picture, drawn by
// GodView-demi/source/peek.py: 80 of them, 24 a second.
export const SHEET = "/demi/peek.webp";
export const SIZE = { width: 86, height: 140 }; // a frame on the page
const FPS = 24;
const HOLD = 67; // rests here, waiting
const GLANCE = 22; // a shy look goes no further than this
const DUCK = 68; // ducking away: 68 to 79
const IN_MS = 420;
const DUCK_MS = 500;
const SLIDE_MS = 320; // the end of the duck, sliding off
const OUT = -SIZE.width;

export const cellOf = (frame) => [frame % 10, Math.floor(frame / 10)];

// Without a touch, before Demi comes, and from one peek to the next
export const QUIET_MS = 30000;

// Mostly the whole hello; one in three is a quick shy look. Clear of the
// header at the top and the bars at the bottom.
export function newPeek(tall, chance = Math.random) {
  const shy = chance() < 1 / 3;
  const from = tall * 0.3;
  const to = Math.max(from, tall - 190 - SIZE.height);
  return {
    x: shy ? -28 : -5,
    last: shy ? GLANCE : HOLD,
    stay: Math.round(shy ? 300 + chance() * 600 : 500 + chance() * 2000),
    top: Math.round(from + chance() * (to - from)),
  };
}

const ends = (peek) => (peek.last / FPS) * 1000 + peek.stay;
// Sent off early: at once, though never later than Demi was going anyway
export const leaveAt = (peek, ms) => Math.min(ms, ends(peek));

const back = (k) => 1 + 2 * (k - 1) ** 3 + (k - 1) ** 2; // a little past, then back

// Where Demi is after ms, or null once gone. still: no movement at all.
export function frameAt(peek, ms, { left = null, still = false } = {}) {
  if (still) return ms < 5000 && left === null ? { frame: peek.last, x: peek.x } : null;
  const go = left ?? ends(peek);
  const slide = (t) => OUT + (peek.x - OUT) * back(Math.min(1, t / IN_MS));
  if (ms < go) return { frame: Math.min(peek.last, Math.floor((ms / 1000) * FPS)), x: slide(ms) };
  const t = ms - go;
  if (t >= DUCK_MS) return null;
  const k = Math.max(0, (t - (DUCK_MS - SLIDE_MS)) / SLIDE_MS);
  const from = slide(go);
  return { frame: DUCK + Math.min(11, Math.floor((t / 1000) * FPS)), x: from + (OUT - from) * k * k };
}
