// The 30 second cut's soundtrack: the beat-matched launch mix, spliced at the cut's jumps
// (src/light/short.mjs) with a short crossfade at each, so the beat runs straight through,
// plus a whoosh under each moving transition.
//   node scripts/make-short-audio.mjs   (after mix-track.mjs has written light-mix-launch.wav)
import { readFileSync, writeFileSync } from "node:fs";
import { AT, BEAT, DURATION, FPS } from "../src/light/timeline.mjs";
import { JOIN, SHORT_BEATS, SHORT_DURATION } from "../src/light/short.mjs";

const SR = 44100;
const wav = readFileSync(new URL("../public/audio/light-mix-launch.wav", import.meta.url));
let o = 12;
while (wav.toString("ascii", o, o + 4) !== "data") o += 8 + wav.readUInt32LE(o + 4);
const n = wav.readUInt32LE(o + 4) / 4;
const at = (i, ch) => (i >= 0 && i < n ? wav.readInt16LE(o + 8 + (i * 2 + ch) * 2) / 32768 : 0);

const N = Math.round((SHORT_DURATION / FPS) * SR);
const XF = Math.round(0.012 * SR); // half the crossfade, either side of a jump
const S = (f) => Math.round((f / FPS) * SR);
// Stretches at their exact beat times (the picture rounds them to frames), so each jump
// moves the music by exactly a whole number of bars.
const beat = (k) => (k === "end" ? DURATION : AT.cold + k * BEAT);
const SPANS = [];
let t = 0;
for (const [a, b, into] of SHORT_BEATS) {
  SPANS.push([S(t), S(beat(a)) - S(t), into]); // [short start, film sample - short sample, into]
  t += beat(b) - beat(a);
}
const mix = [new Float32Array(N), new Float32Array(N)];
for (let k = 0; k < SPANS.length; k++) {
  const [a, off] = SPANS[k];
  const b = k + 1 < SPANS.length ? SPANS[k + 1][0] : N;
  const prevOff = k > 0 ? SPANS[k - 1][1] : null;
  const nextOff = k + 1 < SPANS.length ? SPANS[k + 1][1] : null;
  for (let i = a; i < b; i++) {
    for (let ch = 0; ch < 2; ch++) {
      let v = at(i + off, ch);
      // equal power crossfades around the jumps in and out of this stretch
      if (prevOff !== null && i < a + XF) {
        const w = 0.5 + (i - a) / (2 * XF);
        v = v * Math.sin((w * Math.PI) / 2) + at(i + prevOff, ch) * Math.cos((w * Math.PI) / 2);
      } else if (nextOff !== null && i >= b - XF) {
        const w = 0.5 - (b - i) / (2 * XF);
        v = v * Math.cos((w * Math.PI) / 2) + at(i + nextOff, ch) * Math.sin((w * Math.PI) / 2);
      }
      if (i < SR * 0.01) v *= i / (SR * 0.01); // no click at the very start
      mix[ch][i] = v;
    }
  }
}

// A whoosh: noise through a band that sweeps from `lo` to `hi` Hz, swelling to its peak
// at the join and gone just after it; panned from `pan` to -`pan`.
let seed = 7;
const noise = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 1073741824) - 1;
function whoosh(join, before, after, gain, lo, hi, pan) {
  const a = join - Math.round(before * SR);
  const len = Math.round((before + after) * SR);
  let l1 = 0, l2 = 0;
  for (let j = 0; j < len; j++) {
    const i = a + j;
    if (i < 0 || i >= N) continue;
    const x = j / len;
    const peak = before / (before + after);
    const env = x < peak ? (x / peak) ** 2 : (1 - (x - peak) / (1 - peak)) ** 1.5;
    const hz = lo * Math.pow(hi / lo, Math.min(1, x / peak));
    const c = Math.exp((-2 * Math.PI * hz) / SR);
    const w = noise();
    l1 = w + (l1 - w) * c; // low-pass at hz
    l2 = l1 + (l2 - l1) * Math.exp((-2 * Math.PI * hz * 0.35) / SR); // minus a lower one: a band
    const v = (l1 - l2) * env * gain;
    const p = pan * (1 - 2 * x);
    mix[0][i] += v * (1 - p) * 0.7;
    mix[1][i] += v * (1 + p) * 0.7;
  }
}
for (let k = 1; k < SPANS.length; k++) {
  const into = SPANS[k - 1][2];
  const join = SPANS[k][0];
  const [len, before] = JOIN[into];
  if (into === "fling") whoosh(join, before / FPS, 0.12, 0.55, 400, 5000, 0.6);
  if (into === "blur") whoosh(join, before / FPS, 0.06, 0.35, 300, 3500, 0);
  if (into === "pan") whoosh(join, before / FPS, (len - before) / FPS, 0.45, 250, 3000, 0);
}

const data = Buffer.alloc(N * 4);
for (let i = 0; i < N; i++)
  for (let ch = 0; ch < 2; ch++) data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, mix[ch][i])) * 32767), (i * 2 + ch) * 2);
const h = Buffer.alloc(44);
h.write("RIFF", 0); h.writeUInt32LE(36 + data.length, 4); h.write("WAVE", 8);
h.write("fmt ", 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(2, 22);
h.writeUInt32LE(SR, 24); h.writeUInt32LE(SR * 4, 28); h.writeUInt16LE(4, 32); h.writeUInt16LE(16, 34);
h.write("data", 36); h.writeUInt32LE(data.length, 40);
writeFileSync(new URL("../public/audio/short-mix.wav", import.meta.url), Buffer.concat([h, data]));
console.log(`wrote short-mix.wav (${(N / SR).toFixed(2)}s, ${SPANS.length} stretches)`);
