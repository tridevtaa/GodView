// Shared synth for the soundtracks: instruments, effects, reverb and mastering.
// Everything is generated, so there is nothing to license.

import { writeFileSync } from "node:fs";

export const SR = 44100;
export const BEAT = 0.5; // 120 BPM

export function createSynth(LEN) {
  const N = Math.round(SR * LEN);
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

  // Scene starts and cues come from the video's timeline, in frames.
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
  // Reverb, fade out, bring the busiest stretch (from, to in seconds) to about -15 dBFS RMS,
  // then a look-ahead limiter holds peaks under -1 dBFS. The same gain curve goes on both
  // stems so they still add up. Writes <prefix>music.wav and <prefix>sfx.wav.
  function finish({ from, to, prefix = "", musicGain = 0.75, wet = [0.22, 0.15] }) {
    reverb(music, wet[0]);
    reverb(sfx, wet[1]);
    for (const b of [music, sfx]) for (const ch of b) for (let i = N - Math.round(SR * 0.5); i < N; i++) ch[i] *= (N - i) / (SR * 0.5);
    const mixAt = (i) => Math.max(Math.abs(music[0][i] * musicGain + sfx[0][i]), Math.abs(music[1][i] * musicGain + sfx[1][i]));
    let sq = 0;
    const G0 = Math.round(from * SR), G1 = Math.round(to * SR);
    for (let i = G0; i < G1; i++) sq += ((music[0][i] * musicGain + sfx[0][i]) ** 2 + (music[1][i] * musicGain + sfx[1][i]) ** 2) / 2;
    const g0 = 10 ** (-15 / 20) / Math.sqrt(sq / (G1 - G0));
    const CEIL = 10 ** (-1 / 20);
    const LOOK = Math.floor(SR * 0.005);
    const need = new Float32Array(N);
    for (let i = 0; i < N; i++) need[i] = Math.min(1, CEIL / (mixAt(i) * g0 + 1e-9));
    const rel = 1 - Math.exp(-1 / (SR * 0.12));
    let g = 1;
    for (let i = 0; i < N; i++) {
      let m = 1;
      for (let j = i; j < Math.min(N, i + LOOK); j++) if (need[j] < m) m = need[j];
      g = m < g ? m : g + (m - g) * rel;
      for (const b of [music, sfx]) for (const ch of b) ch[i] *= g * g0;
    }
    const out = new URL("../public/audio/", import.meta.url);
    writeWav(new URL(`${prefix}music.wav`, out), music, musicGain);
    writeWav(new URL(`${prefix}sfx.wav`, out), sfx, 1);
    console.log(`wrote ${prefix}music.wav and ${prefix}sfx.wav (base gain ${g0.toFixed(2)})`);
  }

  return { N, bus, music, sfx, rnd, noise, add, biquad, saw, env, kick, clap, hat, crash, tone, bell, whoosh, riser, pop, tick, tap, ding, chaChing, sparkle, boom, slam, NOTE, CHORDS, pad, finish };
}
