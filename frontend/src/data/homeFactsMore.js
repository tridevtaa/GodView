// More of Home's cards, the same way as homeFacts.js. The app has the same
// rules (mobile/lib/data/home_facts_more.dart).
import { DONE, bars, daysBefore, exams, inDays, markTone, none, pct, plural as s, ring, scored, shares, split, steps, weekday } from "./homeFacts.js";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"];
export const dayMonth = (iso) => `${Number(iso.slice(8, 10))} ${MONTHS[Number(iso.slice(5, 7)) - 1]}`;
const sum = (rows, of) => rows.reduce((t, r) => t + (Number(of(r)) || 0), 0);
const groupSum = (rows, keyOf, of = () => 1) => {
  const out = new Map();
  for (const r of rows) out.set(keyOf(r), (out.get(keyOf(r)) ?? 0) + (Number(of(r)) || 0));
  return [...out].sort((a, b) => b[1] - a[1]);
};

// ---------------------------------------------------------------- fees ---

// Dues coming in the next 30 days, by week. dues: [{ balance, due_date }]
export function dueSoon(dues, today, money) {
  const ends = [7, 14, 21, 30].map((n) => daysBefore(today, -n));
  const list = dues.filter((d) => d.due_date > today && d.due_date <= ends[3]);
  const by = ends.map((end, i) => sum(list.filter((d) => d.due_date <= end && (!i || d.due_date > ends[i - 1])), (d) => d.balance));
  const art = bars(by, ["Wk 1", "Wk 2", "Wk 3", "Wk 4"], 0);
  if (!list.length) return none("No fees due in the next 30 days", art);
  return { value: money(sum(list, (d) => d.balance)), text: "due in the next 30 days", art, rows: [{ key: "week", label: "Next 7 days", value: money(by[0]) }] };
}

// Payments cancelled in the last 30 days, and why.
export function cancelledPayments(rows, money) {
  if (!rows.length) return none("No payments cancelled in 30 days", DONE);
  const most = Math.max(...rows.map((r) => Number(r.amount)));
  return {
    value: money(sum(rows, (r) => r.amount)),
    text: `in ${rows.length} cancelled ${s(rows.length, "payment")}, last 30 days`,
    rows: rows.slice(0, 3).map((r) => ({ key: r.id, label: [r.student?.name ?? "A student", r.cancel_reason].filter(Boolean).join(": "), value: money(r.amount), share: Number(r.amount) / most, tone: "low" })),
  };
}

export function transportDues(dues, today, money) {
  const now = dues.filter((d) => !d.due_date || d.due_date <= today);
  const due = sum(now, (d) => d.balance);
  const later = sum(dues, (d) => d.balance) - due;
  const art = split([[due, "low"], [later, "soft"]]);
  const rows = later > 0 ? [{ key: "later", label: "Due later", value: money(later), tone: "soft" }] : [];
  if (!due) return { ...none("No transport fees due", later ? art : DONE), rows };
  const n = new Set(now.map((d) => d.student_id)).size;
  return { value: money(due), text: `transport fees due from ${n} ${s(n, "student")}`, art, rows };
}

// Concessions this session, by fee. rows: [{ student_id, concession, head }]
export function concessions(rows, money) {
  if (!rows.length) return none("No concessions this session");
  const list = groupSum(rows, (r) => r.head?.name ?? "Other", (r) => r.concession);
  const n = new Set(rows.map((r) => r.student_id)).size;
  return { value: money(sum(rows, (r) => r.concession)), text: `in concessions to ${n} ${s(n, "student")}`, rows: list.slice(0, 3).map(([name, t]) => ({ key: name, label: name, value: money(t), share: t / list[0][1] })) };
}

// The month so far, a square a day. daily: collected on each day of the month
export function feeDays(daily, today, money) {
  const lead = (new Date(`${today.slice(0, 7)}-01T12:00:00Z`).getUTCDay() + 6) % 7; // Monday first
  const art = { kind: "heat", values: daily, lead };
  const days = daily.filter((v) => v > 0).length;
  if (!days) return none("No fees collected this month", art);
  const best = daily.indexOf(Math.max(...daily));
  return { value: days, text: `${s(days, "day")} with fees this month`, art, rows: [{ key: "best", label: `Best day: ${dayMonth(`${today.slice(0, 8)}${String(best + 1).padStart(2, "0")}`)}`, value: money(daily[best]) }] };
}

export function receipts(payments, money) {
  if (!payments.length) return none("No payments yet", bars([0, 0, 0, 0]));
  const amounts = payments.slice(0, 6).map((p) => Number(p.amount));
  return {
    value: money(amounts[0]),
    text: `paid on ${dayMonth(payments[0].paid_on)}`,
    art: bars([...amounts].reverse(), null, amounts.length - 1),
    rows: payments.slice(1, 4).map((p) => ({ key: p.id, label: dayMonth(p.paid_on), value: money(p.amount) })),
  };
}

// ------------------------------------------------------ people and buses ---

// Who joined and who left since the session began. students: this session's,
// the ones who left too: [{ joined, active }]
export function strength(students, start) {
  const joined = students.filter((p) => p.active && p.joined >= start).length;
  const left = students.filter((p) => !p.active).length;
  if (!joined && !left) return none("No one joined or left this session", split([]));
  const net = joined - left;
  return { value: `${net > 0 ? "+" : ""}${net}`, text: "students, net this session", art: split([[joined, "good"], [left, "low"]]), rows: [{ key: "in", label: "Joined", value: joined, tone: "good" }, { key: "out", label: "Left or inactive", value: left, tone: "low" }] };
}

// Late check-ins over the last seven days. days: [{ day, name, late }]
export function punctual(days, today) {
  const week = Array.from({ length: 7 }, (_, i) => daysBefore(today, 6 - i));
  const late = days.filter((d) => d.late);
  const art = bars(week.map((w) => late.filter((d) => d.day === w).length), week.map(weekday), 6);
  if (!days.length) return none("No check-ins in 7 days", art);
  if (!late.length) return none("No one late in 7 days", DONE);
  return { value: late.length, text: `late ${s(late.length, "arrival")} in 7 days`, art, rows: groupSum(late, (d) => d.name).slice(0, 3).map(([name, n]) => ({ key: name, label: name, value: n })) };
}

// What needs fixing with the buses. riders: route name -> students on it
const PAPERS = ["insurance_until", "fitness_until", "puc_until", "permit_until", "tax_until", "extinguisher_until", "licence_until"];
export function fleet(buses, routes, riders, today) {
  const running = buses.filter((b) => b.status !== "retired");
  if (!running.length && !routes.length) return none("No buses added yet");
  const soon = daysBefore(today, -30);
  const on = (b) => sum(routes.filter((r) => r.bus_id === b.id), (r) => riders.get(r.name) ?? 0);
  const list = [
    ["bus", "Routes with no bus", routes.filter((r) => !running.some((b) => b.id === r.bus_id)).length, "low"],
    ["full", "Over capacity", running.filter((b) => b.seats && on(b) > b.seats).length, "mid"],
    ["papers", "Papers ending in 30 days", running.filter((b) => PAPERS.some((k) => b[k] && b[k] <= soon)).length, "brand"],
  ].filter((x) => x[2]);
  if (!list.length) return none("Buses and routes are in order", DONE);
  const total = sum(list, (x) => x[2]);
  return { value: total, text: `${s(total, "thing")} to fix in transport`, art: split(list.map((x) => [x[2], x[3]])), rows: list.map(([key, label, value, tone]) => ({ key, label, value, tone })) };
}

// A child's bus. row: child_bus
const clock = (t) => {
  const [h, m] = t.split(":").map(Number);
  return `${h % 12 || 12}:${String(m).padStart(2, "0")} ${h < 12 ? "am" : "pm"}`;
};
export function childBus(row) {
  if (!row?.uses_bus) return none("Doesn't use the school bus");
  const rows = [row.route && ["route", "Route", row.route], row.bus && ["bus", "Bus", row.bus], row.drop_at && ["drop", "Back home", clock(row.drop_at)]].filter(Boolean).map(([key, label, value]) => ({ key, label, value }));
  const art = steps(3, 1); // home, the bus, school
  if (row.pickup_at) return { value: clock(row.pickup_at), text: `pickup${row.stop ? ` at ${row.stop}` : ""}`, art, rows };
  return { value: row.stop ?? row.route ?? "School bus", text: row.stop ? "is the pickup stop" : "is the bus route", art, rows: row.stop ? rows : rows.filter((r) => r.key !== "route") };
}

// The next holiday, and when school opens again. items: [{ title, start, end }]
export function nextHoliday(items, today) {
  const next = items.filter((h) => (h.end ?? h.start) >= today).sort((a, b) => a.start.localeCompare(b.start))[0];
  if (!next) return none("No holidays coming up", steps(7, 0));
  let back = daysBefore(next.end ?? next.start, -1);
  if (new Date(`${back}T12:00:00Z`).getUTCDay() === 0) back = daysBefore(back, -1);
  const left = Math.max(0, Math.min(7, 7 - inDays(next.start, today).days));
  return { value: inDays(next.start, today).text, text: next.title, art: steps(7, left), rows: [{ key: "from", label: next.end && next.end !== next.start ? "From" : "On", value: dayMonth(next.start) }, { key: "back", label: "School opens", value: dayMonth(back) }] };
}

// ---------------------------------------------------------- front office ---

// Certificates in the last 30 days, the newest first.
export function certificates(rows, today, names, kind) {
  const list = rows.filter((c) => String(c.issued_on) >= daysBefore(today, 30));
  if (!list.length) return none("No certificates in 30 days", split([]));
  const gone = list.filter((c) => c.cancelled_at).length;
  const n = list.length - gone;
  return {
    value: n,
    text: `${s(n, "certificate")} issued in 30 days`,
    art: split([[n, "good"], [gone, "low"]]),
    rows: list.slice(0, 3).map((c) => ({ key: c.id, label: names.get(c.student_id) ?? "Former student", value: c.cancelled_at ? "Cancelled" : kind(c.kind), tone: c.cancelled_at ? "low" : "good" })),
  };
}

export function recentlyAdmitted(admissions, today) {
  const from = daysBefore(today, 27);
  const list = admissions.filter((a) => a.stage === "admitted" && a.admitted_on >= from && a.admitted_on <= today).sort((a, b) => b.admitted_on.localeCompare(a.admitted_on));
  const weeks = [21, 14, 7, 0].map((n) => list.filter((a) => a.admitted_on <= daysBefore(today, n) && a.admitted_on > daysBefore(today, n + 7)).length);
  const art = bars(weeks, ["Wk 1", "Wk 2", "Wk 3", "Now"], 3);
  if (!list.length) return none("No admissions in 4 weeks", art);
  return { value: list.length, text: "admitted in 4 weeks", art, rows: list.slice(0, 3).map((a) => ({ key: a.id, label: a.name, value: dayMonth(a.admitted_on) })) };
}

export function admissionTests(admissions, today) {
  const week = Array.from({ length: 7 }, (_, i) => daysBefore(today, -i));
  const list = admissions.filter((a) => a.stage === "registered" && !a.test_result && a.test_on >= today).sort((a, b) => a.test_on.localeCompare(b.test_on));
  const art = bars(week.map((d) => list.filter((a) => a.test_on === d).length), week.map(weekday), 0);
  if (!list.length) return none("No admission tests coming up", art);
  return { value: list.length, text: `admission ${s(list.length, "test")} coming up`, art, rows: list.slice(0, 3).map((a) => ({ key: a.id, label: a.name, value: inDays(a.test_on, today).text })) };
}

// today's visitors, and anyone still here from before.
export function onCampus(visitors) {
  const here = visitors.filter((v) => !v.out_at);
  if (!visitors.length) return none("No visitors today");
  if (!here.length) return none(visitors.length === 1 ? "The one visitor has left" : `All ${visitors.length} visitors have left`, DONE);
  return { value: here.length, text: `on campus, of ${visitors.length} ${s(visitors.length, "visitor")}`, art: ring(here.length / visitors.length, "mid"), rows: here.slice(0, 3).map((v) => ({ key: v.id, label: v.name, value: v.meeting || v.purpose })) };
}

// ------------------------------------------------------------- classroom ---

// How far today's class work is. Each part: [done, of]
export function teaching({ homework, attendance, marks }) {
  if (!homework[1]) return none("No classes yet");
  const line = (key, label, [n, of]) => of > 0 && { key, label, value: `${n}/${of}`, share: n / of, tone: markTone(n / of) };
  return { value: `${homework[0]} of ${homework[1]}`, text: "classes given homework this week", art: ring(homework[0] / homework[1], markTone(homework[0] / homework[1])), rows: [line("att", "Attendance marked today", attendance), line("marks", "Marks entered", marks)].filter(Boolean) };
}

// The exams ahead. sheet: [{ id, exam_name, subject, exam_date, klass }]
export function examsAhead(sheet, today) {
  const list = sheet.filter((e) => e.exam_date >= today).sort((a, b) => a.exam_date.localeCompare(b.exam_date));
  if (!list.length) return none("No exams coming up", steps(7, 0));
  const first = inDays(list[0].exam_date, today);
  return { value: first.text, text: `${list[0].exam_name}, ${list.length} ${s(list.length, "paper")} ahead`, art: steps(7, Math.max(0, 7 - first.days)), rows: list.slice(0, 3).map((e) => ({ key: e.id, label: `${e.subject} · ${e.klass}`, value: dayMonth(e.exam_date) })) };
}

const latestShares = (results, names) => {
  const all = scored(results).filter((r) => names.has(r.student_id));
  const [latest, before] = exams(all);
  return { all, latest, before };
};

// How the latest exam's students spread, from under 40% to over 80%.
export function markSpread(results, names) {
  const { all, latest } = latestShares(results, names);
  if (!latest) return none("No results to spread yet", bars([0, 0, 0, 0]));
  const list = shares(all.filter((r) => r.exam === latest), (r) => r.student_id).map((x) => x.share);
  const top = [0.4, 0.6, 0.8, Infinity];
  const by = top.map((to, i) => list.filter((x) => x < to && x >= (top[i - 1] ?? 0)).length);
  return { value: by[3], text: `of ${list.length} over 80% in ${latest}`, art: bars(by, ["0-40", "40-60", "60-80", "80+"], 3), rows: [] };
}

// The latest exam beside the one before, on the marks both have.
export function improvement(results, names) {
  const { all, latest, before } = latestShares(results, names);
  const keyOf = (r) => `${r.student_id}|${r.subject}`;
  const inBoth = new Set(all.filter((r) => r.exam === before).map(keyOf));
  const now = all.filter((r) => r.exam === latest && inBoth.has(keyOf(r)));
  if (!before || !now.length) return none("No two exams to compare yet");
  const kept = new Set(now.map(keyOf));
  const a = shares(now, () => "x")[0].share;
  const b = shares(all.filter((r) => r.exam === before && kept.has(keyOf(r))), () => "x")[0].share;
  const diff = Math.round(a * 100) - Math.round(b * 100);
  return { value: `${diff > 0 ? "+" : ""}${diff}%`, text: "since the last exam", rows: [[latest, a, markTone(a)], [before, b, "soft"]].map(([name, share, tone]) => ({ key: name, label: name, value: pct(share, 1), share, tone })) };
}

// A teacher's week, a bar a day. slots: their own [{ day_of_week }]
export function weekPeriods(slots, dow) {
  const by = [1, 2, 3, 4, 5, 6].map((d) => slots.filter((r) => Number(r.day_of_week) === d).length);
  const art = bars(by, ["M", "T", "W", "T", "F", "S"], dow >= 1 && dow <= 6 ? dow - 1 : null);
  if (!slots.length) return none("No periods on your timetable", art);
  return { value: slots.length, text: `${s(slots.length, "period")} a week`, art, rows: [] };
}

// Homework due in the last seven days and who has handed it in.
// list: [{ id, label, klass, done, late, total }]
export function handedIn(list) {
  const total = sum(list, (h) => h.total);
  if (!total) return none("No homework due this week", split([]));
  const done = sum(list, (h) => h.done);
  const late = sum(list, (h) => h.late);
  return {
    value: `${done + late} of ${total}`,
    text: "handed in, due this week",
    art: split([[done, "good"], [late, "mid"], [total - done - late, "soft"]]),
    rows: list.filter((h) => h.total).slice(0, 3).map((h) => ({ key: h.id, label: `${h.label} · ${h.klass}`, value: `${h.done + h.late}/${h.total}`, share: (h.done + h.late) / h.total, tone: "good" })),
  };
}

// Units done, the furthest behind first. rows: syllabus_progress
export function syllabusDone(rows, label) {
  const units = sum(rows, (r) => r.units);
  if (!units) return none("No syllabus posted yet");
  const share = sum(rows, (r) => r.done) / units;
  const list = rows.map((r) => ({ key: `${r.class}|${r.section ?? ""}|${r.subject}`, label: `${r.subject} · ${label(r.class, r.section)}`, done: Number(r.done), units: Number(r.units) })).sort((a, b) => a.done / a.units - b.done / b.units);
  return { value: pct(share, 1), text: "of the syllabus done", art: ring(share, "good"), rows: list.slice(0, 3).map((r) => ({ key: r.key, label: r.label, value: `${r.done}/${r.units}`, share: r.done / r.units })) };
}

// Awards, newest first. names: for staff, whose they are
const AWARD_TONE = { sports: "brand", academic: "good", cultural: "mid", environment: "soft", other: "low" };
export function awards(rows, names = null) {
  const list = names ? rows.filter((r) => names.has(r.student_id)) : rows;
  if (!list.length) return none("No awards yet", steps(5, 0));
  const kinds = groupSum(list, (r) => r.category);
  return {
    value: list.length,
    text: `${s(list.length, "award")} this session`,
    art: split(kinds.map(([k, n]) => [n, AWARD_TONE[k] ?? "low"])),
    rows: list.slice(0, 3).map((r) => ({ key: r.id, label: names ? `${names.get(r.student_id)}: ${r.title}` : r.title, value: dayMonth(r.won_on), student: names ? r.student_id : undefined, tone: AWARD_TONE[r.category] ?? "low" })),
  };
}

// An owner's schools side by side. rows: my_schools_overview
export function schoolsBeside(rows) {
  const n = sum(rows, (r) => r.students);
  return {
    value: n.toLocaleString("en-IN"),
    text: `students in ${rows.length} ${s(rows.length, "school")}`,
    rows: rows.map((r) => {
      const fees = Number(r.billed) > 0 ? Number(r.collected) / Number(r.billed) : null;
      const here = Number(r.marked) > 0 ? pct(r.present, r.marked) : null;
      return { key: r.school_id, label: r.name, value: [here && `${here} in`, fees !== null && `${pct(fees, 1)} fees`].filter(Boolean).join(" · ") || `${r.students}`, share: fees ?? 0, tone: fees === null ? "soft" : markTone(fees) };
    }),
  };
}
