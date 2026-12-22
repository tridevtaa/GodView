// The 30 second cut: stretches of the full film, joined by transitions. Each stretch is
// [from, to, into] in beats of the film (beat 0 is the first cold-open card; "end" runs to
// the film's last frame); `into` is how it hands over to the next one:
//   fling: the stretch is thrown off, up and away, with a blur (the chaos clearing)
//   blur: it blurs out, the way the question leaves in the full film
//   pan: it moves up and the next comes up from below, as one page (as fees leads on)
//   match: the frames on both sides match, so the join does not show
// Every jump skips a whole number of bars, so the cut keeps the beat and the soundtrack is
// spliced at the same points (scripts/make-short-audio.mjs).
import { DURATION, beatAt } from "./timeline.mjs";

export const SHORT_BEATS = [
  [0, 5, "fling"], // the parents' group chat flooding
  [17, 24, "blur"], // the question, the music muffled
  [32, 34, "match"], // the logo lands as the music opens up
  [38, 71, "pan"], // into the eye; attendance > Kabir > parents know > Fees > collections climb
  [103, 110, "match"], // AI tells you what to fix; the card drops into the wall of features
  [114, "end"], // the wall draws into the eye; the burst; the end card
];

// How long each transition takes, in frames, and how much of it falls before the join.
export const JOIN = { fling: [12, 12], blur: [10, 10], pan: [18, 9], match: [0, 0] };

// [film from, film to, short start, into], in frames.
export const SHORT = [];
let at = 0;
for (const [a, b, into] of SHORT_BEATS) {
  const from = beatAt(a);
  const to = b === "end" ? DURATION : beatAt(b);
  SHORT.push([from, to, at, into]);
  at += to - from;
}
export const SHORT_DURATION = at;
