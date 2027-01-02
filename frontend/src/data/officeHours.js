// A school's office hours are kept as the line parents read ("Mon to Sat,
// 8:30 am to 2:00 pm"). The form works with days and times: this reads such a
// line into them, and writes them back as one.

export const DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

const DAY = /\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\b/gi;
const TIME = /\b(\d{1,2})(?:\s*[:.]\s*(\d{2}))?\s*([ap])\.?\s*m\b\.?/gi;
const SPAN = /^\s*(?:to|till|until|[-\u2013\u2014])\s*$/i;

// { days: [true × 7], from, to } in minutes, or null if the line says
// anything more than days and two times.
export function readHours(text) {
  const line = String(text ?? "");
  const times = [...line.matchAll(TIME)].map((m) => {
    const h = Number(m[1]), min = Number(m[2] ?? 0);
    return h < 1 || h > 12 || min > 59 ? NaN : (h % 12) * 60 + min + (m[3].toLowerCase() === "p" ? 720 : 0);
  });
  if (times.length !== 2 || !(times[0] < times[1])) return null;
  const found = [...line.matchAll(DAY)];
  const days = Array(7).fill(false);
  const at = (m) => DAYS.findIndex((d) => d.toLowerCase() === m[1].toLowerCase());
  found.forEach((m, i) => {
    days[at(m)] = true;
    const next = found[i + 1];
    if (!next || !SPAN.test(line.slice(m.index + m[0].length, next.index))) return;
    for (let d = at(m); d !== at(next); d = (d + 1) % 7) days[d] = true;
  });
  const every = /\b(every ?day|daily|all days)\b/gi;
  if (every.test(line)) days.fill(true);
  const rest = line.replace(every, "").replace(DAY, "").replace(TIME, "").replace(/\b(to|till|until|and|from|open)\b|[-\u2013\u2014,;:&.\s]/gi, "");
  return rest || !days.some(Boolean) ? null : { days, from: times[0], to: times[1] };
}

export const timeText = (min) => `${Math.floor(min / 60) % 12 || 12}:${String(min % 60).padStart(2, "0")} ${min < 720 ? "am" : "pm"}`;

export function hoursText({ days, from, to }) {
  if (!days.some(Boolean)) return "";
  const runs = [];
  days.forEach((on, i) => {
    if (on && days[i - 1]) runs.at(-1)[1] = i;
    else if (on) runs.push([i, i]);
  });
  const names = days.every(Boolean) ? "Every day" : runs.map(([a, b]) => (a === b ? DAYS[a] : `${DAYS[a]} ${b === a + 1 ? "and" : "to"} ${DAYS[b]}`)).join(", ");
  return `${names}, ${timeText(from)} to ${timeText(to)}`;
}
