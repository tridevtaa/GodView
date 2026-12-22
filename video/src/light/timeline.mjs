// The light cut's timeline, shared with the soundtrack scripts. Frames at 30fps.
// The film is one school day: the morning bell, a cold open of the chaos, the question, Godview, then the
// day from 8 AM to evening (a clock and counter run along the bottom), the numbers, and
// a recap pulled into the eye.
// [name, length, overlap with the next scene].

export const FPS = 30;

// The cut follows a 126 BPM beat, counted from the first cut of the cold open (beat 0).
// Lengths are set so each scene's key moment lands on a beat:
//   cold: a card every bar (4 beats), the pile on beat 16 · hook: first word on beat 18, then a
//   word every half beat · brand: "Meet" on 28, the logo on 32 · attend: the eye opens on 40 ·
//   the word swaps on 52 (Kabir), 62 (Fees) · the pan on 72 · the map's bus lands on the
//   parent's phone on 84 · Routes on 96 · the AI card lands in its tile on 108 · the burst at
//   the end on 120 · the eye's last blink on 126. (Downbeats: every 4th.)
// Tracks with a drop at that burst (scripts/mix-track.mjs ... burst) sit right on it.
export const BEAT = (FPS * 60) / 126;

export const SCENES = [
  ["bell", 152, 0],
  ["cold", 259, 8],
  ["hook", 157, 10],
  ["brand", 185, 14],
  ["attend", 186, 12],
  ["parents", 155, 12],
  ["fees", 168, 26],
  ["map", 184, 12],
  ["bus", 183, 12],
  ["ai", 172, 10],
  ["wall", 131, 4],
  ["end", 200, 0],
];

// Start frame of each scene, and the total length.
export const AT = {};
export const LEN = {};
let t = 0;
for (const [name, len, overlap] of SCENES) {
  AT[name] = t;
  LEN[name] = len;
  t += len - overlap;
}
export const DURATION = t;

// In the feature scenes, the phrase shows alone first, then moves up and the product comes in.
export const UI = 52;

// Cues. Feature scenes count from UI (when the product appears); the rest from scene start.
// The morning bell: fade up from white, the clock flips to 8:00, the bell swings and rings.
// swing: frames per full swing; it strikes at each end of the swing. The chaos cuts in after.
export const BELL = { white: 40, flip: 76, ring: 84, swing: 16 };
export const BELL_STRIKES = Array.from({ length: 8 }, (_, k) => BELL.ring + BELL.swing / 4 + (k * BELL.swing) / 2);
// A new piece of the chaos every `cut` frames; the group's unread count rolls up over `count`.
export const COLD = { cut: 4 * BEAT, count: 32 };
// words: when the first word lands; gap: frames between words.
export const HOOK = { words: 6, gap: BEAT / 2, out: 135 };
export const BRAND = { meetOut: 49, logo: 59, blink: 121, look: [129, 135, 143, 149], out: 151, zoom: 161 };
export const ATTEND = { allTap: 26, cascade: 29, kabir: 60 };
// banners: when each notification lands. The first is already there: it is what the
// attendance scene zoomed into.
export const PARENTS = { banners: [-UI, 34, 56] };
export const FEES = { tap: 20, pull: 30, paid: 46, receipt: 82 };
// flips: when the phrase flips to "city", then "route" (from scene start).
export const MAP = { flips: [22, 40], villages: 6, busFrom: 34, busTo: 84, card: 84 };
// Parents track the bus (coming soon): it drives towards their stop as the arrival time
// counts down, then a notification says it is close. From UI.
export const BUS = { drive: [0, 100], ping: 70 };
export const AI = { scan: 8, rows: [40, 52, 64], tap: 94, sent: 96 };
export const WALL = { text: 8 };
// The end: earlier scenes fly into the eye, a burst of light, the name, orbiting features, the offer.
export const END = { recap: 4, recapGap: 9, burst: 54, word: 64, orbit: 76, line: 96, url: 114, offer: 124, blink: 140 };

// The day along the bottom: [scene, clock at its start (minutes after midnight)].
export const DAY = [
  ["attend", 8 * 60 + 5],
  ["parents", 9 * 60 + 5],
  ["fees", 11 * 60 + 30],
  ["map", 14 * 60 + 30],
  ["bus", 15 * 60 + 10],
  ["ai", 18 * 60],
  ["wall", 18 * 60 + 30],
];
// How each scene leads into the next (keyed by the scene that ends):
// word: the camera glides into a word; the word, alone in the middle, changes into its
//   match in the next scene (fade = how long it holds), and that scene builds up around it
//   as the camera draws back. Kabir > Kabir, Fees > Fees, the bus on the map > the bus on
//   the parent's phone (a shape, not a word), Route > Routes.
// pan: the camera tilts down from one scene to the next, as if they sit on one page.
// tile: the AI card shrinks into its tile on the wall of features.
// collapse: the wall of features draws into the eye at the centre.
// Overlaps in SCENES match: word = fade, pan = pan.
export const LINK = { word: ["attend", "parents", "map", "bus"], pan: ["fees"], tile: ["ai"], collapse: ["wall"] };
export const CAM = { push: 26, pull: 32, fade: 12, pan: 26, tile: 26, collapse: 22 };
// The scene each one leads into.
export const NEXT = Object.fromEntries(SCENES.slice(0, -1).map(([name], i) => [name, SCENES[i + 1][0]]));

// The frame of beat k.
export const beatAt = (k) => Math.round(AT.cold + k * BEAT);

// The music bed's level: silent under the bell, in with the first cut, a little lower under
// the question, a full stop for the beat of the dive into the eye (back on the downbeat as
// attendance opens), and near silence just before the burst at the end. [frame, gain].
export const TRACK_LEVEL = [
  [0, 0],
  [AT.cold - 1, 0],
  [AT.cold, 1],
  [beatAt(16.5), 1],
  [beatAt(18), 0.8],
  [beatAt(26.5), 0.8],
  [beatAt(28), 0.75],
  [beatAt(31.5), 0.85],
  [beatAt(32), 1],
  [beatAt(39) - 1, 1],
  [beatAt(39) + 2, 0.03],
  [beatAt(40) - 2, 0.03],
  [beatAt(40), 1],
  [AT.end - 10, 1],
  [AT.end + END.burst - 14, 0.15],
  [AT.end + END.burst, 1],
];
// The music bed's tone (a low-pass filter, Hz): muffled while the question reads, as if in
// the next room, then it opens back up into "Meet" and all the way as the logo lands.
export const TRACK_TONE = [
  [0, 20000],
  [beatAt(16.5), 20000],
  [beatAt(18), 650],
  [beatAt(26.5), 650],
  [beatAt(28), 3200],
  [beatAt(31), 4500],
  [beatAt(32), 20000],
];
