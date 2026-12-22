// Mixes a licensed background track with the light cut's sound effects into one file.
// Run after make-audio-light.mjs:
//   node scripts/mix-track.mjs <track.mp3> <drop in seconds> [attend|burst] [out.wav] [repeat=<at>:<len>] [cut=<at>:<len>]
// drop: where the track's big drop is. The track is started so the drop lands as attendance
// opens out of the eye (attend, the default) or on the burst of light at the end (burst).
// out: a file name in public/audio (default light-mix.wav); pick it with the "mix" prop.
//   "Infraction - Do It": 85.92 attend
// repeat: plays the <len> seconds of the track before <at> twice (a loop of whole bars), to
// stretch a track over a longer cut without moving its beat. cut: skips <len> seconds from
// <at>. Times are in the original track.
//   "Hitslab - Product Launch" (126 BPM, on the cut's beat grid; beat k at 0.987 + k * 0.47619s):
//     54.32 burst light-mix-launch.wav repeat=40.987:5.714 cut=46.701:1.905 cut=56.225:3.810
//     (beats 72 to 84 again for the bus scene; the first bar of the quiet break, beats 96 to
//     100, left out so the break runs from the wall of features to the burst; and beats 116
//     to 124 after the drop, so the song's last hit lands on the eye's last blink)

import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { AT, DURATION, END, FPS, TRACK_LEVEL, TRACK_TONE } from "../src/light/timeline.mjs";

const [track, dropArg, anchor = "attend", outName = "light-mix.wav", ...edits] = process.argv.slice(2);
// Where the output jumps in the track: [output track time, offset added from there on], where
// output track time is where the original would be at that moment without any edits.
const JUMPS = [];
let offset = 0;
for (const e of edits
  .map((x) => x.split("="))
  .map(([kind, v]) => [kind, ...v.split(":").map(Number)])
  .sort((a, b) => a[1] - b[1])) {
  const [kind, at, len] = e;
  const next = offset + (kind === "repeat" ? -len : len);
  JUMPS.push([at - offset, next]); // reached when the track gets to `at`
  offset = next;
}
const toOut = (tau) => {
  let o = tau;
  for (const [at, off] of JUMPS) if (tau - off >= at) o = tau - off;
  return o;
};
if (!track || dropArg == null) {
  console.error("usage: node scripts/mix-track.mjs <track.mp3> <drop in seconds>");
  process.exit(1);
}
const dropAt = anchor === "burst" ? AT.end + END.burst : AT.attend + 2;
const dropOut = toOut(Number(dropArg));
const startArg = (dropOut - dropAt / FPS).toFixed(3);
// A track that starts after the film does gets silence in front of it.
const lead = Math.max(0, -Number(startArg));
const SR = 44100;
const LEN = DURATION / FPS;
const N = Math.round(LEN * SR);
const TRACK_GAIN = 10 ** (-5 / 20);
const SFX_GAIN = 10 ** (4 / 20);

// Decode the needed stretch of the track to 16-bit stereo WAV (the bundled ffmpeg has no raw output).
const dec = spawnSync("npx", ["remotion", "ffmpeg", "-v", "error", "-ss", String(Math.max(0, Number(startArg))), "-t", String(LEN), "-i", track, "-f", "wav", "-ac", "2", "-ar", String(SR), "-"], {
  maxBuffer: 1 << 30,
});
if (dec.status !== 0) {
  console.error(dec.stderr.toString());
  process.exit(1);
}
const tw = dec.stdout;
let to = 12;
while (tw.toString("ascii", to, to + 4) !== "data") to += 8 + tw.readUInt32LE(to + 4);
const LEAD = Math.round(lead * 44100);
const SS = Math.max(0, Number(startArg));
const rawAt = (j, ch) => (j >= 0 && to + 8 + (j * 2 + ch) * 2 + 1 < tw.length ? tw.readInt16LE(to + 8 + (j * 2 + ch) * 2) / 32768 : 0);
const XF = 0.03; // crossfade at the loop point, seconds
const trackAt = (i, ch) => {
  const j = i - LEAD;
  const u = j / 44100 + SS; // where the original would be at this moment
  let off = 0;
  for (const [at, next] of JUMPS) {
    if (u < at) break;
    if (u < at + XF) {
      const w = (u - at) / XF;
      return rawAt(j + Math.round(off * 44100), ch) * (1 - w) + rawAt(j + Math.round(next * 44100), ch) * w;
    }
    off = next;
  }
  return rawAt(j + Math.round(off * 44100), ch);
};

// The effects stem, 16-bit stereo WAV.
const wav = readFileSync(new URL("../public/audio/light-sfx.wav", import.meta.url));
let o = 12;
while (wav.toString("ascii", o, o + 4) !== "data") o += 8 + wav.readUInt32LE(o + 4);
const sfxAt = (i, ch) => (o + 8 + (i * 2 + ch) * 2 < wav.length ? wav.readInt16LE(o + 8 + (i * 2 + ch) * 2) / 32768 : 0);

// The track's level over time (dips before the big reveals), from the timeline.
const keys = TRACK_LEVEL.map(([f, g]) => [Math.round((f / FPS) * SR), g]);
const level = (i) => {
  if (i <= keys[0][0]) return keys[0][1];
  for (let k = 1; k < keys.length; k++) {
    if (i <= keys[k][0]) {
      const [a, ga] = keys[k - 1];
      const [b, gb] = keys[k];
      return ga + ((gb - ga) * (i - a)) / Math.max(1, b - a);
    }
  }
  return keys[keys.length - 1][1];
};

// The track's tone over time, as a cutoff in Hz, from the timeline.
const toneKeys = TRACK_TONE.map(([f, hz]) => [Math.round((f / FPS) * SR), hz]);
const tone = (i) => {
  if (i <= toneKeys[0][0]) return toneKeys[0][1];
  for (let k = 1; k < toneKeys.length; k++) {
    if (i <= toneKeys[k][0]) {
      const [a, ha] = toneKeys[k - 1];
      const [b, hb] = toneKeys[k];
      // sweep evenly in pitch, not in Hz
      return ha * Math.pow(hb / ha, (i - a) / Math.max(1, b - a));
    }
  }
  return toneKeys[toneKeys.length - 1][1];
};
// Two one-pole low-passes in a row (12 dB per octave), per channel.
const lp = [[0, 0], [0, 0]];
const filtered = (i, ch, v) => {
  const hz = tone(i);
  if (hz >= 19000) {
    lp[ch][0] = lp[ch][1] = v;
    return v;
  }
  const a = Math.exp((-2 * Math.PI * hz) / SR);
  lp[ch][0] = v + (lp[ch][0] - v) * a;
  lp[ch][1] = lp[ch][0] + (lp[ch][1] - lp[ch][0]) * a;
  return lp[ch][1];
};

// Track: short fade in, 2 second fade out at the end.
const fadeIn = SR * 0.3 + LEAD;
const fadeOut = SR * 0.8;
const mix = [new Float32Array(N), new Float32Array(N)];
for (let i = 0; i < N; i++) {
  const g = TRACK_GAIN * level(i) * Math.min(1, i / fadeIn) * Math.min(1, (N - i) / fadeOut);
  for (let ch = 0; ch < 2; ch++) mix[ch][i] = filtered(i, ch, trackAt(i, ch)) * g + sfxAt(i, ch) * SFX_GAIN;
}

// Look-ahead limiter: peaks stay under -1 dBFS.
const CEIL = 10 ** (-1 / 20);
const LOOK = Math.floor(SR * 0.005);
const need = new Float32Array(N);
for (let i = 0; i < N; i++) need[i] = Math.min(1, CEIL / (Math.max(Math.abs(mix[0][i]), Math.abs(mix[1][i])) + 1e-9));
const rel = 1 - Math.exp(-1 / (SR * 0.1));
let g = 1;
const data = Buffer.alloc(N * 4);
for (let i = 0; i < N; i++) {
  let m = 1;
  for (let j = i; j < Math.min(N, i + LOOK); j++) if (need[j] < m) m = need[j];
  g = m < g ? m : g + (m - g) * rel;
  for (let ch = 0; ch < 2; ch++) data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, mix[ch][i] * g)) * 32767), (i * 2 + ch) * 2);
}
const h = Buffer.alloc(44);
h.write("RIFF", 0); h.writeUInt32LE(36 + data.length, 4); h.write("WAVE", 8);
h.write("fmt ", 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(2, 22);
h.writeUInt32LE(SR, 24); h.writeUInt32LE(SR * 4, 28); h.writeUInt16LE(4, 32); h.writeUInt16LE(16, 34);
h.write("data", 36); h.writeUInt32LE(data.length, 40);
writeFileSync(new URL(`../public/audio/${outName}`, import.meta.url), Buffer.concat([h, data]));
console.log(`wrote ${outName} (${LEN.toFixed(2)}s, track starts at ${startArg}s)`);
