// Automations: the jobs the AI staff may do by themselves, as ai_auto_list gives
// them (supabase/migrations/20270102200000_ai_automations.sql).

// "09:30" -> "9:30 am"
export function clock(at) {
  const [h, m] = at.split(":").map(Number);
  return `${h % 12 || 12}${m ? `:${String(m).padStart(2, "0")}` : ""} ${h < 12 ? "am" : "pm"}`;
}

// Every half hour there is to choose from
export function times(early, late) {
  const mins = (t) => t.split(":").reduce((h, m) => h * 60 + Number(m), 0);
  const list = [];
  for (let t = mins(early); t <= mins(late); t += 30) list.push(`${String(Math.floor(t / 60)).padStart(2, "0")}:${t % 60 ? "30" : "00"}`);
  return list;
}

const days = (n) => (n === 1 ? "1 day" : `${n} days`);
const ON = { school: "on school days", week: "Monday to Saturday", all: "every day" };

// When it goes, in one line
export function ruleOf(a) {
  if (a.everys) return `${clock(a.at)}, from ${days(a.after)} late, then every ${days(a.every)}`;
  if (a.afters) return `${clock(a.at)}, ${days(a.after)} before`;
  return `${clock(a.at)} ${ON[a.days]}`;
}

// Who it is about now, as AI_JOBS' lines take it
export const nowOf = (a, after = a.after) => a.found?.[after] ?? a.now ?? { count: 0, rupees: 0 };
