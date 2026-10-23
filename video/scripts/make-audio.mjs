// Synthesises the soundtrack: a 120 BPM music bed and frame-timed sound effects.
// Everything is generated here, so there is nothing to license.
// Run: node scripts/make-audio.mjs  ->  public/audio/music.wav, public/audio/sfx.wav

import { writeFileSync } from "node:fs";

const SR = 44100;
const LEN = 30;
const N = SR * LEN;
const FPS = 30;
const BEAT = 0.5;
const f2s = (f) => f / FPS;

// Seeded random so the track is the same every run.
let seed = 7;
const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const noise = () => rnd() * 2 - 1;

const bus = () => [new Float32Array(N), new Float32Array(N)];
const music = bus();
const sfx = bus();

function add(b, i, v, pan = 0) {
  if (i < 0 || i >= N) return;
  b[0][i] += v * Math.min(1, 1 - pan);
  b[1][i] += v * Math.min(1, 1 + pan);
}

// Biquad (RBJ). Returns a per-sample processor; call set() to move the frequency.
function biquad(type, f, q = 0.7) {
  let b0, b1, b2, a1, a2, x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  const set = (freq) => {
    const w = (2 * Math.PI * Math.min(freq, SR * 0.45)) / SR;
    const al = Math.sin(w) / (2 * q);
    const c = Math.cos(w);
    let a0;
    if (type === "lp") { b0 = (1 - c) / 2; b1 = 1 - c; b2 = (1 - c) / 2; }
    if (type === "hp") { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = (1 + c) / 2; }
    if (type === "bp") { b0 = al; b1 = 0; b2 = -al; }
    a0 = 1 + al; a1 = -2 * c; a2 = 1 - al;
    b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0;
  };
  set(f);
  const run = (x) => {
    const y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1; x1 = x; y2 = y1; y1 = y;
    return y;
  };
  run.set = set;
  return run;
}

// Band-limited saw (polyBLEP).
function saw() {
  let ph = 0;
  return (f) => {
    const dt = f / SR;
    ph += dt;
    if (ph >= 1) ph -= 1;
    let v = 2 * ph - 1;
    if (ph < dt) { const t = ph / dt; v -= t + t - t * t - 1; }
    else if (ph > 1 - dt) { const t = (ph - 1) / dt; v -= t * t + t + t + 1; }
    return v;
  };
}

const env = (t, a, d) => (t < 0 ? 0 : t < a ? t / a : Math.exp(-(t - a) / d));

// ------------------------------------------------------------------ voices

function kick(b, t0, amp = 1, pan = 0) {
  const s = Math.floor(t0 * SR);
  let ph = 0;
  for (let i = 0; i < SR * 0.45; i++) {
    const t = i / SR;
    const f = 45 + 110 * Math.exp(-t / 0.035);
    ph += (2 * Math.PI * f) / SR;
    const v = Math.sin(ph) * Math.exp(-t / 0.16) + (i < 90 ? noise() * 0.3 * (1 - i / 90) : 0);
    add(b, s + i, v * amp, pan);
  }
}

function clap(b, t0, amp = 1) {
  const s = Math.floor(t0 * SR);
  const bp = biquad("bp", 1400, 0.9);
  for (let i = 0; i < SR * 0.25; i++) {
    const t = i / SR;
    // three quick bursts then a tail, like hands
    const burst = t < 0.03 ? (Math.floor(t / 0.01) % 2 === 0 ? 1 : 0.3) : 1;
    const v = bp(noise()) * Math.exp(-t / 0.07) * burst * 3 + Math.sin(2 * Math.PI * 190 * t) * Math.exp(-t / 0.03) * 0.3;
    add(b, s + i, v * amp);
  }
}

function hat(b, t0, amp = 1, dec = 0.035, pan = 0) {
  const s = Math.floor(t0 * SR);
  const hp = biquad("hp", 7000, 0.7);
  for (let i = 0; i < SR * dec * 6; i++) add(b, s + i, hp(noise()) * Math.exp(-i / SR / dec) * amp, pan);
}

function crash(b, t0, amp = 1, dec = 1.4) {
  const s = Math.floor(t0 * SR);
  const hpL = biquad("hp", 4000), hpR = biquad("hp", 4000);
  for (let i = 0; i < SR * dec * 4; i++) {
    const e = Math.exp(-i / SR / dec) * amp;
    b[0][s + i] += hpL(noise()) * e;
    b[1][s + i] += hpR(noise()) * e;
  }
}

function tone(b, t0, f, dur, amp, { a = 0.005, d = dur / 3, type = "sine", lp = 0, pan = 0, glide = 0 } = {}) {
  const s = Math.floor(t0 * SR);
  const osc = saw();
  const filt = lp ? biquad("lp", lp, 0.8) : null;
  let ph = 0;
  for (let i = 0; i < SR * (dur + d * 4); i++) {
    const t = i / SR;
    const ff = f * (1 + glide * Math.exp(-t / 0.05));
    ph += (2 * Math.PI * ff) / SR;
    let v = type === "saw" ? osc(ff) : Math.sin(ph);
    if (filt) v = filt(v);
    const e = t < a ? t / a : t < dur ? 1 : Math.exp(-(t - dur) / d);
    add(b, s + i, v * e * amp, pan);
  }
}

// Bell: inharmonic partials, long decay.
function bell(b, t0, f, amp = 0.3, dec = 0.9, pan = 0) {
  const parts = [[1, 1], [2.76, 0.45], [5.4, 0.22], [8.9, 0.1]];
  const s = Math.floor(t0 * SR);
  for (let i = 0; i < SR * dec * 5; i++) {
    const t = i / SR;
    let v = 0;
    for (const [m, g] of parts) v += Math.sin(2 * Math.PI * f * m * t) * g * Math.exp(-t / (dec / m ** 0.5));
    add(b, s + i, v * amp * Math.min(1, t / 0.002), pan);
  }
}

// Filtered noise sweep. dir 1 rises, -1 falls. Pans across while it plays.
function whoosh(b, t0, dur, amp = 0.5, dir = 1, panFrom = -0.6, panTo = 0.6) {
  const s = Math.floor(t0 * SR);
  const bp = biquad("bp", 500, 1.2);
  const n = Math.floor(dur * SR);
  for (let i = 0; i < n; i++) {
    const k = i / n;
    if (i % 32 === 0) bp.set(dir > 0 ? 300 * Math.pow(25, k) : 7000 * Math.pow(1 / 25, k));
    const shape = Math.sin(Math.PI * Math.pow(k, dir > 0 ? 1.6 : 0.6));
    add(b, s + i, bp(noise()) * shape * amp * 2.2, panFrom + (panTo - panFrom) * k);
  }
}

function riser(b, t0, dur, amp = 0.4) {
  const s = Math.floor(t0 * SR);
  const n = Math.floor(dur * SR);
  const hp = biquad("hp", 200);
  const o1 = saw(), o2 = saw();
  for (let i = 0; i < n; i++) {
    const k = i / n;
    if (i % 32 === 0) hp.set(200 + 6000 * k * k);
    const f = 110 * Math.pow(8, k * k);
    const v = hp(noise()) * 0.9 + (o1(f) + o2(f * 1.01)) * 0.12;
    add(b, s + i, v * amp * Math.pow(k, 1.8));
  }
}

function pop(b, t0, f = 600, amp = 0.35, pan = 0) {
  tone(b, t0, f, 0.01, amp, { d: 0.05, glide: 1.2, pan });
}

function tick(b, t0, f = 2400, amp = 0.15, pan = 0) {
  tone(b, t0, f, 0.004, amp, { d: 0.012, pan });
}

function tap(b, t0, amp = 0.45) {
  const s = Math.floor(t0 * SR);
  const bp = biquad("bp", 3000, 2);
  for (let i = 0; i < SR * 0.05; i++) {
    const t = i / SR;
    add(b, s + i, (bp(noise()) * 2 + Math.sin(2 * Math.PI * 1800 * t) * 0.6) * Math.exp(-t / 0.008) * amp);
  }
}

// Two-note notification chime.
function ding(b, t0, f = 1046.5, amp = 0.28, pan = 0) {
  bell(b, t0, f, amp, 0.5, pan);
  bell(b, t0 + 0.09, f * 1.5, amp * 0.9, 0.7, pan);
}

function chaChing(b, t0) {
  tap(b, t0, 0.5);
  for (let k = 0; k < 6; k++) bell(b, t0 + 0.06 + k * 0.035, 2600 + rnd() * 1800, 0.09, 0.25, rnd() - 0.5);
  bell(b, t0 + 0.12, 1568, 0.3, 0.9);
  bell(b, t0 + 0.12, 2093, 0.22, 1.1);
}

function sparkle(b, t0, dur, count = 14, amp = 0.08) {
  for (let k = 0; k < count; k++) bell(b, t0 + rnd() * dur, 2500 + rnd() * 3500, amp * (0.5 + rnd()), 0.2, rnd() * 1.6 - 0.8);
}

function boom(b, t0, amp = 1) {
  kick(b, t0, amp * 1.3);
  tone(b, t0, 41, 0.05, amp * 0.9, { d: 1.2 });
  crash(b, t0, amp * 0.35, 1.6);
  whoosh(b, t0, 0.5, amp * 0.3, -1, 0, 0);
}

// The hook's word slams: punch plus a short chord stab, rising each beat.
function slam(b, t0, k) {
  kick(b, t0, 1.1);
  const root = [110, 130.8, 146.8, 164.8, 174.6, 196][k];
  for (const m of [1, 1.5, 2]) tone(b, t0, root * m, 0.06, 0.09, { type: "saw", lp: 2500, d: 0.08, pan: (m - 1.5) * 0.6 });
  const s = Math.floor(t0 * SR);
  const hp = biquad("hp", 2500);
  for (let i = 0; i < SR * 0.12; i++) add(b, s + i, hp(noise()) * Math.exp(-i / SR / 0.03) * 0.5);
}

// ------------------------------------------------------------------ music

const NOTE = { A1: 55, F1: 43.65, C2: 65.41, G1: 49, A3: 220, C4: 261.63, E4: 329.63, F3: 174.61, G3: 196, B3: 246.94, D4: 293.66, G4: 392, C3: 130.81, E3: 164.81, C5: 523.25, E5: 659.25, G5: 783.99, A4: 440, F4: 349.23, D5: 587.33, B4: 493.88 };
const CHORDS = [
  { bass: NOTE.A1, pad: [NOTE.A3, NOTE.C4, NOTE.E4], arp: [NOTE.A4, NOTE.C5, NOTE.E5, NOTE.C5] },
  { bass: NOTE.F1, pad: [NOTE.F3, NOTE.A3, NOTE.C4], arp: [NOTE.F4, NOTE.A4, NOTE.C5, NOTE.A4] },
  { bass: NOTE.C2, pad: [NOTE.C4, NOTE.E4, NOTE.G4], arp: [NOTE.C5, NOTE.E5, NOTE.G5, NOTE.E5] },
  { bass: NOTE.G1, pad: [NOTE.G3, NOTE.B3, NOTE.D4], arp: [NOTE.G4, NOTE.B4, NOTE.D5, NOTE.B4] },
];

function pad(b, t0, dur, notes, amp = 0.05, lp = 1800) {
  for (const f of notes) for (const det of [-0.004, 0, 0.004]) tone(b, t0, f * (1 + det), dur, amp, { type: "saw", a: 0.25, d: 0.5, lp, pan: det * 120 });
}

// 0 to 3s: the hook. Pulsing bass under the slams, hats getting busier.
for (let k = 0; k < 6; k++) {
  for (let e = 0; e < 2; e++) {
    tone(music, k * BEAT + e * 0.25, NOTE.A1 * 2, 0.12, 0.45, { type: "saw", lp: 700, d: 0.05 });
    tone(music, k * BEAT + e * 0.25, NOTE.A1, 0.12, 0.4, { d: 0.06 });
  }
  for (let h = 0; h < (k < 3 ? 2 : 4); h++) hat(music, k * BEAT + h * (k < 3 ? 0.25 : 0.125), 0.25 + k * 0.05);
}
// 3 to 4s: the question hangs, a riser pulls everything in.
riser(music, 3.0, 1.0, 0.6);

// 4 to 7s: the eye. Soft pad and a slow bell line.
pad(music, 4.0, 1.4, CHORDS[0].pad, 0.06, 1500);
pad(music, 5.5, 1.3, CHORDS[1].pad, 0.06, 1700);
tone(music, 4.0, NOTE.A1, 2.8, 0.35, { a: 0.4, d: 0.4 });
[NOTE.E5, NOTE.C5, NOTE.A4, NOTE.E5, NOTE.G5, NOTE.E5].forEach((f, i) => bell(music, 4.25 + i * 0.5, f, 0.13, 0.8, i % 2 ? 0.4 : -0.4));
riser(music, 6.2, 0.8, 0.5);

// 7 to 23s: the groove. Chord per bar (2s).
const GROOVE_START = 7.0;
const GROOVE_END = 22.75;
for (let t = GROOVE_START, bar = 0; t < GROOVE_END - 0.01; t += 2, bar++) {
  const c = CHORDS[bar % 4];
  pad(music, t, 1.9, c.pad, 0.028, 2200);
  for (let beat = 0; beat < 4; beat++) {
    const bt = t + beat * BEAT;
    if (bt >= GROOVE_END) break;
    kick(music, bt, 0.85);
    if (beat % 2 === 1) clap(music, bt, 0.55);
    hat(music, bt + 0.25, 0.22, 0.04, 0.3);
    hat(music, bt + 0.125, 0.07, 0.02, -0.3);
    hat(music, bt + 0.375, 0.07, 0.02, -0.3);
    // offbeat bass with an octave jump
    tone(music, bt + 0.25, c.bass * (beat === 3 ? 4 : 2), 0.18, 0.2, { type: "saw", lp: 700, d: 0.05 });
    tone(music, bt + 0.25, c.bass, 0.18, 0.25, { d: 0.05 });
    // 16th pluck arp
    for (let s = 0; s < 4; s++) tone(music, bt + s * 0.125, c.arp[(beat * 4 + s) % 4], 0.03, 0.045, { type: "saw", lp: 3200, d: 0.07, pan: s % 2 ? 0.35 : -0.35 });
  }
}
crash(music, GROOVE_START, 0.25);
crash(music, 15.0, 0.15);

// 22.75 to 26s: the wall. Snare roll speeds up, riser, then a beat of silence.
pad(music, 22.75, 3.0, CHORDS[3].pad, 0.03, 3000);
for (let t = 22.75; t < 24; t += BEAT) kick(music, t, 0.7);
for (let t = 24, step = 0.25; t < 25.75; t += step) {
  clap(music, t, 0.5 + (t - 24) * 0.3);
  if (t > 25) step = 0.0625;
  else if (t > 24.5) step = 0.125;
}
riser(music, 24.0, 1.75, 0.55);

// 26 to 30s: the end. Big chord with a long tail and sparkles.
const END = 26.0;
pad(music, END, 3.4, [NOTE.C3, NOTE.E3, NOTE.G3, NOTE.C4, NOTE.E4, NOTE.G4], 0.03, 2600);
tone(music, END, NOTE.C2 / 2, 3.2, 0.3, { a: 0.01, d: 0.6 });
[NOTE.C5, NOTE.E5, NOTE.G5, NOTE.C5 * 2, NOTE.G5, NOTE.E5].forEach((f, i) => bell(music, END + 0.5 + i * 0.25, f, 0.06, 1.0, i % 2 ? 0.5 : -0.5));

// ------------------------------------------------------------------ effects (by video frame)

// Hook (0 to 120)
for (let k = 0; k < 6; k++) slam(sfx, f2s(k * 15), k);
for (let k = 0; k < 12; k++) pop(sfx, f2s(30 + (k + 1) * 5), 500 + rnd() * 600, 0.12, rnd() * 1.6 - 0.8);
for (let k = 0; k < 7; k++) tick(sfx, f2s(90 + k * 2), 1800 + k * 120, 0.12);
whoosh(sfx, f2s(104), f2s(18), 0.6, -1, 0.8, 0);

// Eye (120 to 220)
whoosh(sfx, f2s(120), f2s(16), 0.25, 1, -0.3, 0.3);
pop(sfx, f2s(132), 300, 0.5);
sparkle(sfx, f2s(142), 0.6, 16, 0.06);
tone(sfx, f2s(150), 1400, 0.02, 0.12, { d: 0.04, glide: -0.4 }); // blink
tick(sfx, f2s(162), 1500, 0.12, -0.5);
tick(sfx, f2s(174), 1500, 0.12, 0.5);
whoosh(sfx, f2s(190), f2s(28), 0.8, 1, 0, 0); // dive into the pupil

// Attendance (206)
boom(sfx, f2s(210), 0.7);
tap(sfx, f2s(234));
sparkle(sfx, f2s(235), 0.25, 8, 0.07);
for (let k = 0; k < 5; k++) pop(sfx, f2s(237 + k * 3), 700 + k * 90, 0.18);
tap(sfx, f2s(264));
tap(sfx, f2s(272));
ding(sfx, f2s(280), 880, 0.3, -0.3);
whoosh(sfx, f2s(278), 0.3, 0.25, 1, -0.5, 0.2);

// Fees (322)
whoosh(sfx, f2s(320), 0.4, 0.45, 1, -0.7, 0.3);
for (let k = 0; k < 6; k++) whoosh(sfx, f2s(332 + k * 4), 0.15, 0.12, 1, 0.3, 0.3);
for (let f = 336; f < 376; f += 2) tick(sfx, f2s(f), 2800 + (f - 336) * 20, 0.06, 0.4);
tap(sfx, f2s(384));
chaChing(sfx, f2s(385));
for (let k = 0; k < 6; k++) tick(sfx, f2s(388 + k * 2), 2000 + k * 200, 0.12);
ding(sfx, f2s(406), 1318.5, 0.22, 0.2);

// Parents (442)
whoosh(sfx, f2s(440), 0.45, 0.45, 1, 0.7, -0.3);
whoosh(sfx, f2s(446), 0.5, 0.3, -1, -0.6, 0.4);
[[464, 1046.5, -0.5], [476, 1174.7, 0.5], [488, 1318.5, -0.5], [500, 1568, 0.5]].forEach(([f, hz, p]) => {
  whoosh(sfx, f2s(f - 6), 0.22, 0.2, 1, p * 2, p);
  ding(sfx, f2s(f + 4), hz, 0.2, p);
});
pop(sfx, f2s(492), 900, 0.2, 0.3);
pop(sfx, f2s(506), 1100, 0.2, 0.4);

// Map (562)
whoosh(sfx, f2s(560), 0.45, 0.45, 1, -0.3, 0.6);
for (let t = 570; t < 696; t += 60) tone(sfx, f2s(t), 1200, 0.01, 0.12, { d: 0.5 }); // sweep start, once per turn
[[620, 64], [611.7, 15], [607, 27], [625, 18], [576.7, 12], [629.2, 5], [582.5, 6], [589.2, 9], [596.7, 7], [592.5, 4], [602.5, 3], [618.3, 2]].forEach(([f, n]) =>
  pop(sfx, f2s(f), 1400 - Math.sqrt(n) * 110, 0.16 + Math.min(0.14, n / 300), rnd() - 0.5),
);
tone(sfx, f2s(606), 80, 2.2, 0.06, { type: "saw", lp: 300, a: 0.2, d: 0.3 }); // bus engine
[606, 630, 652].forEach((f) => bell(sfx, f2s(f), 1760, 0.08, 0.2, -0.2)); // bus stops
pop(sfx, f2s(646), 800, 0.25);

// Wall (682)
whoosh(sfx, f2s(680), 0.5, 0.5, -1, 0, 0);
for (let k = 0; k < 20; k++) pop(sfx, f2s(684 + rnd() * 16), 500 + rnd() * 900, 0.08, rnd() * 1.6 - 0.8);
kick(sfx, f2s(712), 0.8);
crash(sfx, f2s(712), 0.12, 0.8);
whoosh(sfx, f2s(754), f2s(24), 0.6, 1, 0.8, -0.8);

// End (780)
boom(sfx, f2s(780), 1.0);
sparkle(sfx, f2s(788), 0.6, 20, 0.06);
pop(sfx, f2s(814), 420, 0.35);
sparkle(sfx, f2s(832), 0.5, 10, 0.05);
bell(sfx, f2s(846), 2093, 0.12, 0.6); // final blink
tone(sfx, f2s(846), 1700, 0.02, 0.1, { d: 0.04, glide: -0.4 });

// ------------------------------------------------------------------ reverb, mix, write

// Small Schroeder reverb so everything sits in one room.
function reverb(b, mix = 0.18) {
  const combs = [1116, 1188, 1277, 1356];
  const aps = [556, 441];
  for (let ch = 0; ch < 2; ch++) {
    const x = b[ch];
    const wet = new Float32Array(N);
    for (const d0 of combs) {
      const d = d0 + ch * 23;
      const buf = new Float32Array(d);
      let idx = 0, lp = 0;
      for (let i = 0; i < N; i++) {
        const y = buf[idx];
        lp = y * 0.7 + lp * 0.3;
        buf[idx] = x[i] + lp * 0.8;
        wet[i] += y;
        idx = (idx + 1) % d;
      }
    }
    for (const d of aps) {
      const buf = new Float32Array(d);
      let idx = 0;
      for (let i = 0; i < N; i++) {
        const v = buf[idx];
        const y = -wet[i] + v;
        buf[idx] = wet[i] + v * 0.5;
        wet[i] = y;
        idx = (idx + 1) % d;
      }
    }
    for (let i = 0; i < N; i++) x[i] += wet[i] * mix * 0.25;
  }
}
reverb(music, 0.22);
reverb(sfx, 0.15);

// Fade the last half second.
const MUSIC_GAIN = 0.75;
for (const b of [music, sfx]) for (const ch of b) for (let i = N - SR * 0.5; i < N; i++) ch[i] *= (N - i) / (SR * 0.5);

// Master level: bring the groove (8 to 22s) to about -15 dBFS RMS, then a look-ahead limiter
// holds peaks under -1 dBFS. The same gain curve goes on both stems so they still add up.
const mixAt = (i) => Math.max(Math.abs(music[0][i] * MUSIC_GAIN + sfx[0][i]), Math.abs(music[1][i] * MUSIC_GAIN + sfx[1][i]));
let sq = 0;
for (let i = 8 * SR; i < 22 * SR; i++) sq += ((music[0][i] * MUSIC_GAIN + sfx[0][i]) ** 2 + (music[1][i] * MUSIC_GAIN + sfx[1][i]) ** 2) / 2;
const g0 = 10 ** (-15 / 20) / Math.sqrt(sq / (14 * SR));
const CEIL = 10 ** (-1 / 20);
const LOOK = Math.floor(SR * 0.005);
const need = new Float32Array(N);
for (let i = 0; i < N; i++) need[i] = Math.min(1, CEIL / (mixAt(i) * g0 + 1e-9));
const gain = new Float32Array(N);
const rel = 1 - Math.exp(-1 / (SR * 0.12));
let g = 1;
for (let i = 0; i < N; i++) {
  let m = 1;
  for (let j = i; j < Math.min(N, i + LOOK); j++) if (need[j] < m) m = need[j];
  g = m < g ? m : g + (m - g) * rel;
  gain[i] = g * g0;
}
for (const b of [music, sfx]) for (const ch of b) for (let i = 0; i < N; i++) ch[i] *= gain[i];
const k = 1;

function writeWav(path, b, gain) {
  const data = Buffer.alloc(N * 4);
  for (let i = 0; i < N; i++) for (let ch = 0; ch < 2; ch++) data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, b[ch][i] * gain)) * 32767), (i * 2 + ch) * 2);
  const h = Buffer.alloc(44);
  h.write("RIFF", 0); h.writeUInt32LE(36 + data.length, 4); h.write("WAVE", 8);
  h.write("fmt ", 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(2, 22);
  h.writeUInt32LE(SR, 24); h.writeUInt32LE(SR * 4, 28); h.writeUInt16LE(4, 32); h.writeUInt16LE(16, 34);
  h.write("data", 36); h.writeUInt32LE(data.length, 40);
  writeFileSync(path, Buffer.concat([h, data]));
}
const out = new URL("../public/audio/", import.meta.url);
writeWav(new URL("music.wav", out), music, MUSIC_GAIN * k);
writeWav(new URL("sfx.wav", out), sfx, k);
console.log(`wrote music.wav and sfx.wav (base gain ${g0.toFixed(2)})`);
