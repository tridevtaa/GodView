// The light cut's soundtrack: an upbeat 120 BPM track (drums, side-chained bass and pads,
// chord stabs, a lead hook) with an intro, a drop out of the eye dive, a breakdown and a
// finale, plus soft UI sound effects (clicks, swishes, woody taps), opening on a school bell.
// Run: node scripts/make-audio-light.mjs  ->  public/audio/light-music.wav, light-sfx.wav

import { BEAT, SR, createSynth } from "./synth.mjs";
import { AI, AT, ATTEND, BELL, BELL_STRIKES, BRAND, BUS, CAM, beatAt, COLD, DURATION, LEN, LINK, NEXT, END, FEES, FPS, HOOK, MAP, PARENTS, UI, WALL } from "../src/light/timeline.mjs";

const TOTAL = DURATION / FPS;
const S = createSynth(TOTAL);
const { N, bus, music, sfx, rnd, noise, add, biquad, saw, kick, hat, tone, tick, riser, pop, crash, pad, finish } = S;

const s = (frame) => frame / FPS;
const at = (scene, local = 0) => s(AT[scene] + local);
const ui = (scene, local = 0) => at(scene, UI + local);
const HZ = (m) => 440 * 2 ** ((m - 69) / 12);
const STEP = BEAT / 4; // a 16th note
const BAR = BEAT * 4;

// Pads and bass go on their own bus so they can duck under the kick.
const ducked = bus();
const kicks = [];
const kickHit = (t, amp = 0.9) => {
  kick(music, t, amp);
  kicks.push(t);
};

// ------------------------------------------------------------------ instruments

function snare(b, t0, amp = 0.5) {
  const st = Math.floor(t0 * SR);
  const bp = biquad("bp", 2200, 0.7);
  const hp = biquad("hp", 900);
  let ph = 0;
  for (let i = 0; i < SR * 0.3; i++) {
    const t = i / SR;
    ph += (2 * Math.PI * (180 + 60 * Math.exp(-t / 0.02))) / SR;
    const body = Math.sin(ph) * Math.exp(-t / 0.07) * 0.6;
    const rattle = hp(bp(noise())) * Math.exp(-t / 0.12) * 2.2;
    add(b, st + i, (body + rattle) * amp);
  }
}

// Filtered saw with an envelope on the filter: a short, bright chord stab or pluck.
function stab(b, t0, notes, dur, amp, { from = 4200, to = 700, pan = 0 } = {}) {
  const st = Math.floor(t0 * SR);
  const n = Math.floor(SR * (dur + 0.25));
  for (const [k, f] of notes.entries()) {
    const o1 = saw(), o2 = saw();
    const lp = biquad("lp", from, 1.1);
    const p = pan + (k - (notes.length - 1) / 2) * 0.15;
    for (let i = 0; i < n; i++) {
      const t = i / SR;
      if (i % 32 === 0) lp.set(to + (from - to) * Math.exp(-t / 0.09));
      const e = (t < 0.004 ? t / 0.004 : 1) * (t < dur ? 1 : Math.exp(-(t - dur) / 0.06));
      add(b, st + i, lp(o1(f * 1.004) + o2(f * 0.996)) * e * amp * 0.5, p);
    }
  }
}

// The lead: two saws an octave apart, soft filter, light vibrato, and a ping-pong echo.
function lead(b, t0, f, dur, amp = 0.07, cut = 3200) {
  for (const [delay, g, pan] of [[0, 1, 0], [0.375, 0.32, -0.5], [0.75, 0.14, 0.5]]) {
    const st = Math.floor((t0 + delay) * SR);
    const o1 = saw(), o2 = saw();
    const lp = biquad("lp", cut, 0.9);
    const n = Math.floor(SR * (dur + 0.2));
    for (let i = 0; i < n; i++) {
      const t = i / SR;
      const vib = 1 + Math.sin(2 * Math.PI * 5.5 * t) * 0.004 * Math.min(1, t / 0.25);
      const e = (t < 0.01 ? t / 0.01 : 1) * (t < dur ? 1 - 0.3 * Math.min(1, t / dur) : 0.7 * Math.exp(-(t - dur) / 0.08));
      add(b, st + i, lp(o1(f * vib) * 0.7 + o2(f * 2 * vib) * 0.3) * e * amp * g, pan);
    }
  }
}

function bass(b, t0, f, dur, amp = 0.32) {
  const st = Math.floor(t0 * SR);
  const o = saw();
  const lp = biquad("lp", 900, 1.2);
  let ph = 0;
  for (let i = 0; i < SR * (dur + 0.06); i++) {
    const t = i / SR;
    if (i % 32 === 0) lp.set(260 + 900 * Math.exp(-t / 0.06));
    ph += (2 * Math.PI * f * 0.5) / SR;
    const e = (t < 0.004 ? t / 0.004 : 1) * (t < dur ? 1 : Math.exp(-(t - dur) / 0.02));
    add(b, st + i, (lp(o(f)) * 0.55 + Math.sin(ph) * 0.8) * e * amp);
  }
}

// Reverse cymbal: noise swelling up into a hit.
function swell(b, t0, dur, amp = 0.25) {
  const st = Math.floor(t0 * SR);
  const hpL = biquad("hp", 3000), hpR = biquad("hp", 3000);
  const n = Math.floor(dur * SR);
  for (let i = 0; i < n; i++) {
    const k = (i / n) ** 3;
    b[0][st + i] += hpL(noise()) * k * amp;
    b[1][st + i] += hpR(noise()) * k * amp;
  }
}

// Low, warm hit for logo moments.
function impact(b, t0, amp = 1) {
  kick(b, t0, amp);
  tone(b, t0, 44, 0.1, amp * 0.6, { d: 0.9 });
  crash(b, t0, amp * 0.12, 1.2);
}

// ------------------------------------------------------------------ the song

// Fmaj7, G, Em7, Am7.
const CHORDS = [
  { root: 41, pad: [53, 57, 60, 64], stab: [65, 69, 72, 76] },
  { root: 43, pad: [55, 59, 62, 67], stab: [67, 71, 74, 79] },
  { root: 40, pad: [52, 55, 59, 62], stab: [64, 67, 71, 74] },
  { root: 45, pad: [57, 60, 64, 67], stab: [69, 72, 76, 79] },
];
// The hook, one bar per chord: [16th step, midi note, length in 16ths].
const HOOK_LINE = [
  [[0, 72, 2], [3, 74, 1], [4, 76, 3], [8, 79, 2], [11, 77, 1], [12, 76, 4]],
  [[0, 74, 2], [3, 76, 1], [4, 79, 3], [8, 81, 2], [11, 79, 1], [12, 74, 4]],
  [[0, 71, 2], [3, 72, 1], [4, 74, 3], [8, 76, 2], [10, 74, 2], [12, 71, 4]],
  [[0, 72, 2], [3, 71, 1], [4, 69, 3], [8, 72, 2], [11, 74, 1], [12, 76, 4]],
];
const BASS_LINE = [[0, 0, 2], [3, 0, 1], [6, 0, 2], [8, 0, 2], [11, 12, 1], [14, 0, 2]];

// One bar of the groove. parts: which instruments play.
function bar(t, c, parts) {
  const ch = CHORDS[c % 4];
  if (parts.pad) pad(ducked, t, BAR, ch.pad.map(HZ), parts.pad, 2600);
  for (let q = 0; q < 16; q++) {
    const qt = t + q * STEP;
    if (parts.kick && q % 4 === 0) kickHit(qt, 0.9);
    if (parts.kick === "push" && q === 14 && c % 2 === 1) kickHit(qt, 0.6);
    if (parts.snare && (q === 4 || q === 12)) snare(music, qt, parts.snare);
    if (parts.shaker) hat(music, qt + (q % 2 ? 0.012 : 0), parts.shaker * [0.6, 0.3, 0.9, 0.35][q % 4], 0.02, (q % 2 ? 0.25 : -0.25));
    if (parts.open && q % 4 === 2) hat(music, qt, parts.open, 0.11, 0.15);
    if (parts.stab && q % 4 === 2) stab(music, qt, ch.stab.map(HZ), 0.09, parts.stab, { pan: q % 8 === 2 ? -0.2 : 0.2 });
    if (parts.arp && q % 2 === 0) stab(music, qt, [HZ(ch.stab[(q / 2) % 4] + 12)], 0.05, parts.arp, { from: 5000, to: 1500, pan: q % 4 ? 0.4 : -0.4 });
  }
  if (parts.bass) for (const [q, up, len] of BASS_LINE) bass(ducked, t + q * STEP, HZ(ch.root + up), len * STEP * 0.85, parts.bass);
  if (parts.lead) for (const [q, m, len] of HOOK_LINE[c % 4]) lead(music, t + q * STEP, HZ(m), len * STEP * 0.9, parts.lead, parts.leadCut ?? 3200);
}

const T_BRAND = at("brand");
const T_LOGO = at("brand", BRAND.logo);
const T_DROP = at("attend");
const T_WALL = at("wall");
const T_TAG = at("wall", Math.round(LEN.wall / 2)); // the groove builds back for the end
const T_END = at("end");

// Intro, after the bell: muffled chord stabs over a pad, a soft heartbeat kick.
const T_COLD = at("cold");
for (let t = T_COLD, c = 0; t < T_BRAND - 0.01; t += BAR, c++) {
  const ch = CHORDS[c % 4];
  pad(ducked, t, Math.min(BAR, T_BRAND - t), ch.pad.map(HZ), 0.016, 900);
  for (let q = 2; q < 16; q += 4) if (t + q * STEP < T_BRAND) stab(music, t + q * STEP, ch.stab.map(HZ), 0.08, 0.05, { from: 900 + (t - T_COLD) * 200, to: 400 });
  if (t - T_COLD >= 1.9) for (let q = 0; q < 16; q += 8) if (t + q * STEP < T_BRAND) kickHit(t + q * STEP, 0.45);
}
crash(music, at("brand", BRAND.logo + 8), 0.1, 1.2);
kickHit(at("brand", BRAND.logo + 8), 0.7);
swell(music, T_BRAND - 0.8, 0.8, 0.12);

// Brand: "Meet" over a pad, a warm hit as the logo lands, the hook hinted through a filter,
// then a riser while the camera dives into the eye.
pad(ducked, T_BRAND, T_LOGO - T_BRAND, CHORDS[3].pad.map(HZ), 0.022, 1400);
impact(music, T_LOGO, 0.8);
pad(ducked, T_LOGO, T_DROP - T_LOGO, CHORDS[0].pad.map(HZ), 0.026, 2200);
tone(ducked, T_LOGO, HZ(29), T_DROP - T_LOGO - 0.4, 0.2, { a: 0.1, d: 0.3 });
for (const [q, m, len] of [...HOOK_LINE[0], ...HOOK_LINE[1].map(([q, m, l]) => [q + 16, m, l])]) {
  const t = T_LOGO + 0.5 + q * STEP;
  if (t < T_DROP - 1.2) lead(music, t, HZ(m), len * STEP * 0.9, 0.035, 1200);
}
riser(music, T_DROP - 1.6, 1.6, 0.35);
swell(music, T_DROP - 1.0, 1.0, 0.2);

// The drop, out of the pupil, then the groove builds every 4 bars until the wall.
crash(music, T_DROP, 0.18, 1.6);
tone(music, T_DROP, 44, 0.1, 0.5, { d: 0.6 });
const grooveBars = Math.floor((T_WALL - T_DROP) / BAR);
for (let k = 0; k < grooveBars; k++) {
  const t = T_DROP + k * BAR;
  const sec = Math.floor(k / 4);
  bar(t, k, {
    pad: 0.018,
    kick: sec >= 1 ? "push" : true,
    snare: 0.42,
    shaker: 0.16,
    open: sec >= 1 ? 0.07 : 0,
    stab: 0.06,
    bass: 0.3,
    lead: sec >= 1 ? 0.055 : 0,
    arp: sec >= 2 ? 0.03 : 0,
  });
}
// Whatever is left before the wall: a snare roll and a riser.
const FILL = T_DROP + grooveBars * BAR;
pad(ducked, FILL, T_WALL - FILL, CHORDS[grooveBars % 4].pad.map(HZ), 0.02, 3000);
for (let t = FILL, k = 0; t < T_WALL - 0.05; t += STEP, k++) snare(music, t, 0.12 + 0.3 * ((t - FILL) / (T_WALL - FILL)));
riser(music, FILL, T_WALL - FILL, 0.3);

// The wall: drums drop out; open pad, the hook through a slowly opening filter.
crash(music, T_WALL, 0.14, 1.8);
for (let k = 0; T_WALL + k * BAR < T_TAG - 0.01; k++) {
  const t = T_WALL + k * BAR;
  const ch = CHORDS[k % 4];
  pad(ducked, t, Math.min(BAR, T_TAG - t), ch.pad.map(HZ), 0.026, 2400 + k * 800);
  tone(ducked, t, HZ(ch.root - 12), Math.min(BAR, T_TAG - t), 0.18, { a: 0.1, d: 0.2 });
  for (const [q, m, len] of HOOK_LINE[k % 4]) if (t + q * STEP < T_TAG - 0.3) lead(music, t + q * STEP, HZ(m), len * STEP * 0.9, 0.05, 1400 + k * 900);
}
swell(music, T_TAG - 1.2, 1.2, 0.2);

// The numbers: the groove comes back.
for (let k = 0; T_TAG + k * BAR < T_END - 0.01; k++) {
  bar(T_TAG + k * BAR, k, { pad: 0.018, kick: true, snare: 0.4, shaker: 0.14, open: 0.06, stab: 0.06, bass: 0.3, lead: 0.05 });
}

// End: a warm hit, the home chord with a long tail.
impact(music, T_END, 0.9);
pad(ducked, T_END, TOTAL - T_END - 0.5, [HZ(48), HZ(55), HZ(60), HZ(62), HZ(64), HZ(67)], 0.026, 2600);
tone(ducked, T_END, HZ(36), TOTAL - T_END - 0.6, 0.25, { a: 0.02, d: 0.6 });
stab(music, at("end", END.url), [HZ(72), HZ(76), HZ(79), HZ(83)], 0.12, 0.07);
lead(music, at("end", END.url) + 0.25, HZ(84), 0.6, 0.04, 2400);

// Side-chain: duck the pads and bass under every kick, then mix them in.
const duck = new Float32Array(N).fill(1);
for (const k of kicks) {
  const st = Math.floor(k * SR);
  for (let i = 0; i < SR * 0.3; i++) {
    const g = 1 - 0.75 * Math.exp(-i / SR / 0.09);
    if (st + i < N) duck[st + i] = Math.min(duck[st + i], g);
  }
}
for (let ch = 0; ch < 2; ch++) for (let i = 0; i < N; i++) music[ch][i] += ducked[ch][i] * duck[i];

// ------------------------------------------------------------------ effects

// Mouse click: a press and a release.
const click = (t, amp = 0.3, pan = 0) => {
  for (const [dt, g] of [[0, 1], [0.045, 0.6]]) {
    const st = Math.floor((t + dt) * SR);
    const bp = biquad("bp", 3600, 2.5);
    for (let i = 0; i < SR * 0.02; i++) add(sfx, st + i, (bp(noise()) * 2.5 + Math.sin((2 * Math.PI * 1400 * i) / SR) * 0.3) * Math.exp(-i / SR / 0.004) * amp * g, pan);
  }
};
// Soft woody tap (marimba-ish).
const wood = (t, f, amp = 0.14, pan = 0) => {
  tone(sfx, t, f, 0.004, amp, { d: 0.07, pan });
  tone(sfx, t, f * 4, 0.002, amp * 0.18, { d: 0.015, pan });
};
// A rising pair of woody taps for "done".
const done = (t, base = 660, amp = 0.12) => [1, 1.25, 1.5].forEach((m, i) => wood(t + i * 0.06, base * m, amp, (i - 1) * 0.2));
// A soft keyboard key.
const key = (t) => {
  const st = Math.floor(t * SR);
  const bp = biquad("bp", 1700 + rnd() * 600, 1.6);
  const pan = rnd() * 0.4 - 0.2;
  for (let i = 0; i < SR * 0.03; i++) add(sfx, st + i, (bp(noise()) * 1.6 + Math.sin((2 * Math.PI * 260 * i) / SR) * 0.4) * Math.exp(-i / SR / 0.007) * 0.12, pan);
};
// Low, soft landing.
const thump = (t, amp = 0.2) => tone(sfx, t, 90, 0.01, amp, { d: 0.07, glide: 0.6 });

// Moving air, for things that travel: soft, dark noise (separate in each ear for width)
// through a gentle filter sweep, with a smooth swell in and a long, soft tail.
const air = (t0, dur, amp, { from = 350, to = 1400, panFrom = 0, panTo = 0 } = {}) => {
  const st = Math.floor(t0 * SR);
  const n = Math.floor(dur * SR);
  const bp = [biquad("bp", from, 0.55), biquad("bp", from, 0.55)];
  for (let i = 0; i < n; i++) {
    const k = i / n;
    if (i % 64 === 0) for (const f of bp) f.set(from * Math.pow(to / from, Math.sin((Math.PI * k) / 2)));
    const e = Math.sin(Math.PI * Math.pow(k, 0.7)) ** 2 * amp * 1.6;
    const pan = panFrom + (panTo - panFrom) * k;
    sfx[0][st + i] += bp[0](noise()) * e * Math.min(1, 1 - pan);
    sfx[1][st + i] += bp[1](noise()) * e * Math.min(1, 1 + pan);
  }
};
// A sheet of paper slapped down on a desk: a crisp crack, a little rustle, a soft thud.
const paperSlap = (t, amp = 0.4, pan = 0) => {
  const st = Math.floor(t * SR);
  const crack = biquad("bp", 2400, 0.8);
  const rustle = biquad("bp", 4200, 1.2);
  for (let i = 0; i < SR * 0.18; i++) {
    const tt = i / SR;
    add(sfx, st + i, (crack(noise()) * Math.exp(-tt / 0.012) * 1.6 + rustle(noise()) * Math.exp(-tt / 0.05) * 0.35) * amp, pan);
  }
  tone(sfx, t, 120, 0.01, amp * 0.45, { d: 0.05, glide: 0.4, pan });
};
// Papers shuffling into a pile.
const shuffle = (t, amp = 0.2) => {
  for (let k = 0; k < 6; k++) {
    const st = Math.floor((t + k * 0.055 + rnd() * 0.02) * SR);
    const bp = biquad("bp", 2600 + rnd() * 1800, 1);
    const g = amp * (0.6 + rnd() * 0.4);
    const pan = rnd() * 0.8 - 0.4;
    for (let i = 0; i < SR * 0.05; i++) add(sfx, st + i, bp(noise()) * Math.sin((Math.PI * i) / (SR * 0.05)) * g, pan);
  }
};
// A card set down: a muted, low tap.
const setDown = (t, amp = 0.16) => {
  const st = Math.floor(t * SR);
  const lp = biquad("lp", 500, 0.7);
  for (let i = 0; i < SR * 0.06; i++) add(sfx, st + i, lp(noise()) * Math.exp(-i / SR / 0.012) * amp * 2);
  tone(sfx, t, 150, 0.006, amp * 0.6, { d: 0.04 });
};

// The product arriving, set down softly: attendance rises in on its own; the others are
// already there, and settle as the camera finishes pulling back or panning in.
setDown(ui("attend", 10));
for (const name of [...LINK.word, ...LINK.pan]) {
  const next = NEXT[name];
  if (next !== "stats") setDown(at(next, LINK.pan.includes(name) ? CAM.pan - 4 : CAM.fade + CAM.pull - 8), 0.13);
}
// The camera moves between scenes: a breath of air as it glides in, pulls back, pans,
// or draws something away.
for (const name of LINK.word) {
  air(at(name, LEN[name] - CAM.fade - CAM.push), s(CAM.push + 4), 0.05, { from: 400, to: 1800 });
  air(at(NEXT[name], CAM.fade), s(CAM.pull), 0.04, { from: 1600, to: 450 });
}
for (const name of LINK.pan) air(at(name, LEN[name] - CAM.pan), s(CAM.pan + 4), 0.05, { from: 500, to: 1100, panFrom: 0, panTo: 0 });
for (const name of [...LINK.tile, ...LINK.collapse]) air(at(name, LEN[name] - CAM.tile), s(CAM.tile + 4), 0.05, { from: 1600, to: 420 });

// A deep, short hit for big landings.
const hit = (t, amp = 0.4) => tone(sfx, t, 52, 0.04, amp, { d: 0.32, glide: 1.6 });

// The morning bell: a quiet room, the clock ticking to 8:00, then the bell rings.
// A brass hand bell struck once: a bright strike, then inharmonic partials ringing out.
const BELL_PARTIALS = [[0.5, 0.16, 2.2], [1, 1, 1.8], [2, 0.5, 1.2], [2.76, 0.32, 0.8], [3.02, 0.2, 0.7], [4.1, 0.13, 0.45], [5.4, 0.07, 0.3]];
const schoolBell = (t0, f0, amp, pan) => {
  const st = Math.floor(t0 * SR);
  for (const [r, g, d] of BELL_PARTIALS) {
    const w1 = (2 * Math.PI * f0 * r) / SR;
    const w2 = w1 * 1.0025; // a slow shimmer
    let p1 = rnd() * 6.28, p2 = rnd() * 6.28;
    for (let i = 0; i < SR * d * 5; i++) {
      const t = i / SR;
      p1 += w1;
      p2 += w2;
      add(sfx, st + i, (Math.sin(p1) + Math.sin(p2)) * 0.5 * g * amp * Math.exp(-t / d) * Math.min(1, t / 0.002), pan);
    }
  }
  const bp = biquad("bp", 5000, 1.2);
  for (let i = 0; i < SR * 0.015; i++) add(sfx, st + i, bp(noise()) * Math.exp(-i / SR / 0.003) * amp * 1.5, pan);
};
// Room tone: a soft, dark hush that fades up from silence.
{
  const lpL = biquad("lp", 500), lpR = biquad("lp", 500);
  const end = Math.floor(T_COLD * SR);
  for (let i = 0; i < end + SR * 0.4; i++) {
    const g = 0.035 * Math.min(1, i / (SR * 1.5)) * Math.min(1, Math.max(0, (end + SR * 0.4 - i) / (SR * 0.4)));
    sfx[0][i] += lpL(noise()) * g;
    sfx[1][i] += lpR(noise()) * g;
  }
}
// Two birds outside, far off.
for (const [t0, pan] of [[0.9, 0.6], [1.9, -0.5]]) {
  for (let k = 0; k < 3; k++) {
    const st = Math.floor((t0 + k * 0.11) * SR);
    let ph = 0;
    for (let i = 0; i < SR * 0.07; i++) {
      const t = i / SR;
      ph += (2 * Math.PI * (3300 + 1300 * (t / 0.07))) / SR;
      add(sfx, st + i, Math.sin(ph) * Math.sin((Math.PI * t) / 0.07) * 0.018, pan);
    }
  }
}
// Tick, tock, tick: the minute turns to 8:00 on the last one.
[BELL.flip - 60, BELL.flip - 30, BELL.flip].forEach((f, i) => wood(s(f), i % 2 ? 980 : 1240, 0.09));
BELL_STRIKES.forEach((f, k) => schoolBell(s(f), 830, k ? 0.13 : 0.09, k % 2 ? -0.2 : 0.2));
// The birds on the roof take off at the first stroke: a quick flutter of wings either side.
for (const [k, pan] of [[0, -0.5], [2, 0.5], [4, 0.4]]) {
  for (let w = 0; w < 9; w++) {
    const st = Math.floor(s(BELL_STRIKES[0] + k * 3 + w * 1.4) * SR);
    const bp = biquad("bp", 900 + rnd() * 500, 0.9);
    for (let i = 0; i < SR * 0.04; i++) add(sfx, st + i, bp(noise()) * Math.sin((Math.PI * i) / (SR * 0.04)) * 0.05 * (1 - w / 12), pan);
  }
}

// Cold open: a hit on every cut, then the pile.
for (let k = 0; k < 4; k++) {
  const t = at("cold", k * COLD.cut);
  paperSlap(t, 0.45, k % 2 ? 0.25 : -0.25);
  tone(sfx, t, 58, 0.03, 0.26, { d: 0.18, glide: 0.8 }); // weight under the cut
}
// What each card acts out (timings match the cards in Opening.jsx).
for (let m = 0; m < 5; m++) wood(at("cold", 3 + m * 7), 1250 + m * 40, 0.07, m % 2 ? 0.2 : -0.2); // messages land
for (let c = 0; c < 4; c++) {
  const t = at("cold", COLD.cut + 3 + c * 9); // calls come in
  [0, 0.09].forEach((d) => tone(sfx, t + d, 165, 0.004, 0.09, { d: 0.06 }));
}
for (let b = 0; b < 3; b++) tick(sfx, at("cold", 2 * COLD.cut + 10 + b * 10), 900, 0.08, 0); // bad cells flag
for (let n = 0; n < 20; n += 2) click(at("cold", 3 * COLD.cut + 4 + n * 1.9), 0.035, 0.15); // the pen
shuffle(at("cold", 4 * COLD.cut), 0.22);
thump(at("cold", 4 * COLD.cut + 10), 0.24);
// The pile blows apart: papers flutter away.
shuffle(at("cold", LEN.cold - 16), 0.14);
air(at("cold", LEN.cold - 18), 0.7, 0.06, { from: 700, to: 2600 });

// The question: a soft key as each word lands, a beat on the last, then it falls away.
for (let w = 0; w < 9; w++) key(at("hook", HOOK.words + w * HOOK.gap + 4));
wood(at("hook", HOOK.words + 8 * HOOK.gap + 6), 523, 0.1);

// Brand and the eye
air(at("brand", BRAND.logo - 4), 0.7, 0.07, { from: 500, to: 2200 }); // the mark draws
thump(at("brand", BRAND.logo + 10), 0.25);
click(at("brand", BRAND.blink), 0.08);
BRAND.look.slice(1, 3).forEach((f, i) => click(at("brand", f - 3), 0.05, i ? 0.5 : -0.5));
air(at("brand", BRAND.zoom - 6), s(32), 0.2, { from: 250, to: 2600 }); // the dive

// Attendance
click(ui("attend", ATTEND.allTap));
for (let k = 0; k < 5; k++) wood(ui("attend", ATTEND.cascade + k * 3), [523, 587, 659, 698, 784][k], 0.1, (k - 2) * 0.15);
click(ui("attend", ATTEND.kabir));
wood(ui("attend", ATTEND.kabir + 1), 392, 0.12);

// Parents: each notification slides in with a soft double tap.
PARENTS.banners.forEach((f, i) => {
  wood(ui("parents", f), 784, 0.1, (i - 1) * 0.2);
  wood(ui("parents", f) + 0.08, 1047, 0.08, (i - 1) * 0.2);
});

// Fees
click(ui("fees", FEES.tap));
done(ui("fees", FEES.tap + 2));
thump(ui("fees", FEES.receipt), 0.22);
done(ui("fees", FEES.receipt + 2), 784);

// Map: a soft tick as the phrase flips, then the villages.
MAP.flips.forEach((f) => {
  click(at("map", f), 0.07);
});
for (let k = 0; k < 12; k++) pop(sfx, ui("map", MAP.villages + k * 2.5), 700 - k * 20, 0.06, rnd() - 0.5);
tone(sfx, ui("map", MAP.busFrom), 85, s(MAP.busTo - MAP.busFrom), 0.03, { type: "saw", lp: 300, a: 0.2, d: 0.3 });
thump(ui("map", MAP.card), 0.2);
click(ui("map", MAP.card), 0.1);

// The music opens back up after the question: a rising rush into "Meet".
air(s(beatAt(26.25)), s(beatAt(28) - beatAt(26.25)), 0.07, { from: 300, to: 5200 });

// Bus tracking: the engine as the bus drives, a tick as each minute drops, the alert chime.
tone(sfx, ui("bus", BUS.drive[0]), 80, s(BUS.drive[1] - BUS.drive[0]), 0.025, { type: "saw", lp: 280, a: 0.3, d: 0.4 });
[25, 50, 75].forEach((f) => tick(sfx, ui("bus", f), 1900, 0.04, 0.1));
wood(ui("bus", BUS.ping), 784, 0.1, 0.1);
wood(ui("bus", BUS.ping) + 0.08, 1047, 0.08, 0.1);

// AI: a soft scanning sweep, a tap per insight, then the click and "sent".
air(ui("ai", AI.scan), s(AI.rows[0] - AI.scan), 0.04, { from: 900, to: 2400, panFrom: -0.4, panTo: 0.4 });
AI.rows.forEach((f, i) => wood(ui("ai", f), [587, 659, 784][i], 0.1, (i - 1) * 0.3));
click(ui("ai", AI.tap));
done(ui("ai", AI.sent), 698);

// Wall and end
for (let k = 0; k < 20; k++) pop(sfx, at("wall", k * 1.5 + 2), 500 + rnd() * 400, 0.035, rnd() * 1.6 - 0.8);
thump(at("wall", WALL.text + 4), 0.18);

// End: the day flies into the eye, a swell, the burst, the name, the orbit, the offer.
for (let k = 0; k < 5; k++) {
  const f = END.recap + k * END.recapGap;
  air(at("end", f), 0.5, 0.06, { from: 400, to: 1500, panFrom: k % 2 ? 0.6 : -0.6, panTo: 0 });
  tone(sfx, at("end", f + 14), 160, 0.02, 0.12, { d: 0.08, glide: -0.5 }); // taken in by the eye
}
riser(sfx, at("end", END.burst) - 0.8, 0.8, 0.22);
hit(at("end", END.burst), 0.5);
air(at("end", END.burst), 1.4, 0.08, { from: 2400, to: 500 });
for (let k = 0; k < 7; k++) key(at("end", END.word + 4 + k * 2));
for (let k = 0; k < 8; k++) pop(sfx, at("end", END.orbit + k * 3), 600 + k * 40, 0.05, k % 2 ? 0.5 : -0.5);
wood(at("end", END.line + 6), 659, 0.08);
click(at("end", END.url), 0.12);
thump(at("end", END.offer), 0.22);
done(at("end", END.offer + 3), 784, 0.12);
click(at("end", END.blink), 0.06);

finish({ from: T_DROP + 2, to: T_WALL - 2, prefix: "light-", musicGain: 0.85, wet: [0.24, 0.16] });
