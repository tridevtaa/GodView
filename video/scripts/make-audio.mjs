// The dark cut's soundtrack: a 120 BPM music bed and frame-timed sound effects.
// Run: node scripts/make-audio.mjs  ->  public/audio/music.wav, public/audio/sfx.wav

import { BEAT, createSynth } from "./synth.mjs";
import { AI, AT, ATTEND, DURATION, END, EYE, FPS, HOOK, MONEY, PARENTS, RADAR, WALL } from "../src/timeline.mjs";

const LEN = DURATION / FPS;
const { music, sfx, rnd, kick, clap, hat, crash, tone, bell, whoosh, riser, pop, tick, tap, ding, chaChing, sparkle, boom, slam, NOTE, CHORDS, pad, finish } = createSynth(LEN);
const s = (frame) => frame / FPS;
const at = (scene, local = 0) => s(AT[scene] + local);

// 0 to 3s: the hook. Pulsing bass under the slams, hats getting busier.
for (let k = 0; k < 6; k++) {
  for (let e = 0; e < 2; e++) {
    tone(music, k * BEAT + e * 0.25, NOTE.A1 * 2, 0.12, 0.45, { type: "saw", lp: 700, d: 0.05 });
    tone(music, k * BEAT + e * 0.25, NOTE.A1, 0.12, 0.4, { d: 0.06 });
  }
  for (let h = 0; h < (k < 3 ? 2 : 4); h++) hat(music, k * BEAT + h * (k < 3 ? 0.25 : 0.125), 0.25 + k * 0.05);
}
// The question hangs on a low pad while it is read, then a riser pulls everything into the eye.
pad(music, at("hook", HOOK.question), s(HOOK.shrink - HOOK.question), CHORDS[0].pad, 0.04, 1200);
tone(music, at("hook", HOOK.question), NOTE.A1, s(HOOK.shrink - HOOK.question), 0.25, { a: 0.3, d: 0.3 });
riser(music, at("eye") - 1.0, 1.0, 0.6);

// The eye. Soft pad and a slow bell line.
const EYE_T = at("eye");
const DIVE = at("eye", EYE.zoom);
pad(music, EYE_T, 1.6, CHORDS[0].pad, 0.06, 1500);
pad(music, EYE_T + 1.6, DIVE - EYE_T - 1.4, CHORDS[1].pad, 0.06, 1700);
tone(music, EYE_T, NOTE.A1, DIVE - EYE_T, 0.35, { a: 0.4, d: 0.4 });
[NOTE.E5, NOTE.C5, NOTE.A4, NOTE.E5, NOTE.G5, NOTE.E5].forEach((f, i) => bell(music, EYE_T + 0.25 + i * 0.5, f, 0.13, 0.8, i % 2 ? 0.4 : -0.4));
riser(music, DIVE - 0.5, at("attend") - DIVE + 0.5, 0.5);

// The groove, from the first feature to the wall. Chord per bar (2s).
const GROOVE_START = at("attend");
const GROOVE_END = at("wall");
for (let t = GROOVE_START, bar = 0; t < GROOVE_END - 0.01; t += 2, bar++) {
  const c = CHORDS[bar % 4];
  pad(music, t, Math.min(1.9, GROOVE_END - t), c.pad, 0.028, 2200);
  for (let beat = 0; beat < 4; beat++) {
    const bt = t + beat * BEAT;
    if (bt >= GROOVE_END - 0.01) break;
    kick(music, bt, 0.85);
    if (beat % 2 === 1) clap(music, bt, 0.55);
    hat(music, bt + 0.25, 0.22, 0.04, 0.3);
    hat(music, bt + 0.125, 0.07, 0.02, -0.3);
    hat(music, bt + 0.375, 0.07, 0.02, -0.3);
    // offbeat bass with an octave jump
    tone(music, bt + 0.25, c.bass * (beat === 3 ? 4 : 2), 0.18, 0.2, { type: "saw", lp: 700, d: 0.05 });
    tone(music, bt + 0.25, c.bass, 0.18, 0.25, { d: 0.05 });
    // 16th pluck arp
    for (let q = 0; q < 4; q++) tone(music, bt + q * 0.125, c.arp[(beat * 4 + q) % 4], 0.03, 0.045, { type: "saw", lp: 3200, d: 0.07, pan: q % 2 ? 0.35 : -0.35 });
  }
}
crash(music, GROOVE_START, 0.25);
crash(music, at("parents"), 0.15);
crash(music, at("ai"), 0.18);

// The wall. Kicks, then a snare roll that speeds up with a riser, then a beat of silence.
const WALL_T = at("wall");
const ROLL = at("wall", WALL.text) + 1.0;
const END_T = at("end");
pad(music, WALL_T, END_T - WALL_T, CHORDS[3].pad, 0.03, 3000);
for (let t = WALL_T; t < ROLL; t += BEAT) kick(music, t, 0.7);
for (let t = ROLL, step = 0.25; t < END_T - 0.25; t += step) {
  clap(music, t, 0.5 + (t - ROLL) * 0.3);
  if (t > ROLL + 1) step = 0.0625;
  else if (t > ROLL + 0.5) step = 0.125;
}
riser(music, ROLL, END_T - 0.25 - ROLL, 0.55);

// The end. Big chord with a long tail and sparkles.
pad(music, END_T, LEN - END_T - 0.6, [NOTE.C3, NOTE.E3, NOTE.G3, NOTE.C4, NOTE.E4, NOTE.G4], 0.03, 2600);
tone(music, END_T, NOTE.C2 / 2, LEN - END_T - 0.8, 0.3, { a: 0.01, d: 0.6 });
[NOTE.C5, NOTE.E5, NOTE.G5, NOTE.C5 * 2, NOTE.G5, NOTE.E5].forEach((f, i) => bell(music, END_T + 0.5 + i * 0.25, f, 0.06, 1.0, i % 2 ? 0.5 : -0.5));

// ------------------------------------------------------------------ effects (by video frame)

// Hook
for (let k = 0; k < 6; k++) slam(sfx, s(k * 15), k);
for (let k = 0; k < 12; k++) pop(sfx, s(30 + (k + 1) * 5), 500 + rnd() * 600, 0.12, rnd() * 1.6 - 0.8);
for (let k = 0; k < 7; k++) tick(sfx, s(HOOK.question + k * 2), 1800 + k * 120, 0.12);
whoosh(sfx, s(HOOK.suck), s(18), 0.6, -1, 0.8, 0);
whoosh(sfx, s(HOOK.shrink), s(14), 0.3, -1, 0, 0);

// Eye
whoosh(sfx, at("eye"), s(16), 0.25, 1, -0.3, 0.3);
pop(sfx, at("eye", 12), 300, 0.5);
sparkle(sfx, at("eye", 22), 0.6, 16, 0.06);
tone(sfx, at("eye", 30), 1400, 0.02, 0.12, { d: 0.04, glide: -0.4 }); // blink
tick(sfx, at("eye", 42), 1500, 0.12, -0.5);
tick(sfx, at("eye", 54), 1500, 0.12, 0.5);
whoosh(sfx, at("eye", EYE.zoom - 4), s(28), 0.8, 1, 0, 0); // dive into the pupil

// Attendance
boom(sfx, at("attend", 4), 0.7);
tap(sfx, at("attend", ATTEND.allTap));
sparkle(sfx, at("attend", ATTEND.allTap + 1), 0.25, 8, 0.07);
for (let k = 0; k < 5; k++) pop(sfx, at("attend", ATTEND.cascade + k * 3), 700 + k * 90, 0.18);
tap(sfx, at("attend", ATTEND.kabir));
tap(sfx, at("attend", ATTEND.rohan));
ding(sfx, at("attend", ATTEND.alert), 880, 0.3, -0.3);
whoosh(sfx, at("attend", ATTEND.alert - 2), 0.3, 0.25, 1, -0.5, 0.2);

// Fees
whoosh(sfx, at("money", -2), 0.4, 0.45, 1, -0.7, 0.3);
for (let k = 0; k < 6; k++) whoosh(sfx, at("money", MONEY.rows + k * MONEY.rowGap), 0.15, 0.12, 1, 0.3, 0.3);
for (let f = 0; f < MONEY.countLen; f += 2) tick(sfx, at("money", MONEY.count + f), 2800 + f * 20, 0.06, 0.4);
tap(sfx, at("money", MONEY.create));
chaChing(sfx, at("money", MONEY.create + 1));
for (let k = 0; k < 6; k++) tick(sfx, at("money", MONEY.create + 4 + k * 2), 2000 + k * 200, 0.12);
ding(sfx, at("money", MONEY.paid), 1318.5, 0.22, 0.2);

// Parents
whoosh(sfx, at("parents", -2), 0.45, 0.45, 1, 0.7, -0.3);
whoosh(sfx, at("parents", 4), 0.5, 0.3, -1, -0.6, 0.4);
PARENTS.pings.forEach((f, i) => {
  const p = i % 2 ? 0.5 : -0.5;
  whoosh(sfx, at("parents", f - 6), 0.22, 0.2, 1, p * 2, p);
  ding(sfx, at("parents", f + 4), [1046.5, 1174.7, 1318.5, 1568][i], 0.2, p);
});
pop(sfx, at("parents", PARENTS.chats[0]), 900, 0.2, 0.3);
pop(sfx, at("parents", PARENTS.chats[1]), 1100, 0.2, 0.4);

// Map. Villages light up as the sweep passes them: [frame, students].
whoosh(sfx, at("radar", -2), 0.45, 0.45, 1, -0.3, 0.6);
for (let t = RADAR.sweep; t < AT.ai - AT.radar; t += 360 / RADAR.degPerFrame) tone(sfx, at("radar", t), 1200, 0.01, 0.12, { d: 0.5 }); // once per turn
[[58, 64], [49.7, 15], [45, 27], [63, 18], [14.7, 12], [67.2, 5], [20.5, 6], [27.2, 9], [34.7, 7], [30.5, 4], [40.5, 3], [56.3, 2]].forEach(([f, n]) =>
  pop(sfx, at("radar", f), 1400 - Math.sqrt(n) * 110, 0.16 + Math.min(0.14, n / 300), rnd() - 0.5),
);
const busLen = RADAR.busEnd - RADAR.bus;
tone(sfx, at("radar", RADAR.bus), 80, s(busLen) + 0.2, 0.06, { type: "saw", lp: 300, a: 0.2, d: 0.3 }); // bus engine
[0, 0.353, 0.676].forEach((k) => bell(sfx, at("radar", RADAR.bus + k * busLen), 1760, 0.08, 0.2, -0.2)); // bus stops
pop(sfx, at("radar", RADAR.card), 800, 0.25);

// AI insights: a soft shimmer while it reads, a chime per insight, then the tap.
whoosh(sfx, at("ai", -2), 0.45, 0.45, 1, 0.6, -0.4);
sparkle(sfx, at("ai", AI.scan), s(AI.rows[0] - AI.scan), 18, 0.04);
for (let k = 0; k < 3; k++) tick(sfx, at("ai", AI.scan + 8 + k * 9), 1600 + k * 200, 0.12, k - 1);
AI.rows.forEach((f, i) => {
  pop(sfx, at("ai", f), 600 + i * 120, 0.2);
  bell(sfx, at("ai", f + 2), [1318.5, 1568, 2093][i], 0.12, 0.6, (i - 1) * 0.4);
});
tap(sfx, at("ai", AI.tap));
ding(sfx, at("ai", AI.sent), 1568, 0.24, 0.1);
sparkle(sfx, at("ai", AI.sent), 0.3, 8, 0.06);

// Wall
whoosh(sfx, at("wall", -2), 0.5, 0.5, -1, 0, 0);
for (let k = 0; k < 20; k++) pop(sfx, at("wall", 2 + rnd() * 16), 500 + rnd() * 900, 0.08, rnd() * 1.6 - 0.8);
kick(sfx, at("wall", WALL.text), 0.8);
crash(sfx, at("wall", WALL.text), 0.12, 0.8);
whoosh(sfx, at("wall", WALL.collapse - 2), s(24), 0.6, 1, 0.8, -0.8);

// End
boom(sfx, at("end"), 1.0);
sparkle(sfx, at("end", 8), 0.6, 20, 0.06);
pop(sfx, at("end", END.pill), 420, 0.35);
sparkle(sfx, at("end", 52), 0.5, 10, 0.05);
bell(sfx, at("end", END.blink), 2093, 0.12, 0.6); // final blink
tone(sfx, at("end", END.blink), 1700, 0.02, 0.1, { d: 0.04, glide: -0.4 });

// ------------------------------------------------------------------ reverb, mix, write

finish({ from: GROOVE_START + 1, to: GROOVE_END - 1 });
