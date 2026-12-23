// What Home's cards say: one figure, a few words, and up to three lines.
// { value, text, rows: [{ key, label, value }] }; value is null when there's
// nothing to show, and the words say so. The app has the same rules
// (mobile/lib/data/home_facts.dart).
//
// art is the small chart beside or under the words (HomeArt.jsx), and a
// row's share (0 to 1) is the bar under it, its tone the colour or dot.
// Tones: brand, soft, good, mid, low.
export const ring = (share, tone = "brand") => ({ kind: "ring", share, tone });
export const split = (parts) => ({ kind: "split", parts }); // [[count, tone]]
export const bars = (values, labels, on = null) => ({ kind: "bars", values, labels, on });
export const steps = (total, on) => ({ kind: "steps", total, on });
export const DONE = { kind: "done" }; // a green tick: nothing left to do
export const none = (text, art = ring(0)) => ({ value: null, text, rows: [], art });
export const markTone = (share) => (share >= 0.75 ? "good" : share >= 0.5 ? "mid" : "low");
export const pct = (part, whole) => `${Math.round((part / whole) * 100)}%`;
const s = (n, one, many = `${one}s`) => (n === 1 ? one : many);
export const plural = s;
const day = (iso) => Date.parse(`${iso}T12:00:00Z`) / 864e5;
export const inDays = (date, today) => {
  const days = day(date) - day(today);
  return { days, text: days <= 0 ? "Today" : days === 1 ? "Tomorrow" : `In ${days} days` };
};
export const daysBefore = (today, n) => new Date((day(today) - n) * 864e5).toISOString().slice(0, 10);

// Fees due, by how long each student's oldest unpaid fee has waited.
// students: [{ due, since }]
const AGE_TONES = ["soft", "mid", "low"];
export function feeAgeing(students, today, money) {
  const ages = [["30-60 days", 60], ["60-90 days", 90], ["90+ days", Infinity]].map(([label, to]) => ({ key: label, label, to, sum: 0 }));
  for (const { due, since } of students) {
    const age = since ? day(today) - day(since) : 0;
    if (due > 0 && age > 30) ages.find((a) => age <= a.to).sum += due;
  }
  const total = ages.reduce((t, a) => t + a.sum, 0);
  if (!total) return none("No fees waiting over 30 days", DONE);
  return { value: money(total), text: "over 30 days", rows: ages.map((a, i) => ({ key: a.key, label: a.label, value: money(a.sum), tone: AGE_TONES[i] })), art: split(ages.map((a, i) => [a.sum, AGE_TONES[i]])) };
}

export const weekday = (iso) => "SMTWTFS"[new Date(`${iso}T12:00:00Z`).getUTCDay()];

export function funnel(admissions) {
  if (!admissions.length) return none("No admission enquiries yet", split([]));
  const count = (stage) => admissions.filter((a) => a.stage === stage).length;
  return {
    value: admissions.length,
    text: s(admissions.length, "enquiry", "enquiries"),
    rows: [["enquiry", "Enquired"], ["registered", "Registered"], ["admitted", "Admitted"]].map(([k, label]) => ({ key: k, label, value: count(k), share: count(k) / admissions.length })),
  };
}

// Families to call today, the longest waiting first. phone: to ring them.
export function callbacks(admissions, today) {
  const due = admissions
    .filter((a) => (a.stage === "enquiry" || a.stage === "registered") && a.follow_up && a.follow_up <= today)
    .sort((a, b) => a.follow_up.localeCompare(b.follow_up));
  const open = admissions.filter((a) => a.stage === "enquiry" || a.stage === "registered").length;
  if (!due.length) return none("No callbacks due", DONE);
  return { value: due.length, text: `due of ${open} open`,
    art: ring(due.length / open, "mid"),
    rows: due.slice(0, 3).map((a) => ({ key: a.id, label: a.name, value: a.parent_phone ? "Call" : "", phone: a.parent_phone || null })) };
}

// Seats left, the fullest classes first. taken: class -> students
export function seatsLeft(grades, taken, label) {
  const list = grades.filter((g) => g.seats > 0).map((g) => ({ code: g.code, seats: g.seats, left: g.seats - (taken.get(g.code) ?? 0) }));
  if (!list.length) return none("Class seats aren't set yet");
  const open = list.reduce((t, g) => t + Math.max(0, g.left), 0);
  return {
    value: open,
    text: `of ${list.reduce((t, g) => t + Number(g.seats), 0)} seats`,
    rows: list.sort((a, b) => a.left - b.left).slice(0, 3).map((g) => ({ key: g.code, label: label(g.code), value: g.left > 0 ? `${g.left} left` : "Full", share: Math.min(1, 1 - g.left / g.seats), tone: g.left > 0 ? "brand" : "low" })),
  };
}

// Students absent three days or more. absences: [{ student_id }], one a day
export function oftenAbsent(absences, names) {
  const days = new Map();
  for (const a of absences) if (names.has(a.student_id)) days.set(a.student_id, (days.get(a.student_id) ?? 0) + 1);
  const list = [...days].filter(([, n]) => n >= 3).sort((a, b) => b[1] - a[1]);
  if (!list.length) return none("No one often absent", DONE);
  return { value: list.length, text: "in the last 30 days", rows: list.slice(0, 3).map(([id, n]) => ({ key: id, label: names.get(id), value: `${n} days`, student: id, share: n / list[0][1], tone: "low" })) };
}

export function absentToday(marks, names) {
  const known = marks.filter((m) => names.has(m.student_id));
  if (!known.length) return none("No absences marked yet");
  const out = known.filter((m) => m.status === "absent");
  if (!out.length) return none("No one absent today", DONE);
  return { value: out.length, text: `of ${known.length} marked`, art: ring(out.length / known.length, "low"), rows: out.slice(0, 3).map((m) => ({ key: m.student_id, label: names.get(m.student_id), value: "", student: m.student_id })) };
}

// Counts of marks in the last 30 days and the 30 before; away: absent or leave
export function attendanceTrend({ marked, away, lastMarked, lastAway }) {
  if (!marked) return none("No attendance in the last 30 days");
  return {
    value: pct(marked - away, marked),
    text: "present",
    art: ring(1 - away / marked, markTone(1 - away / marked)),
    rows: lastMarked ? [{ key: "last", label: "30 days before", value: pct(lastMarked - lastAway, lastMarked), share: 1 - lastAway / lastMarked, tone: "soft" }] : [],
  };
}

// Exams newest first, by when their marks were last changed.
export const scored = (results) => results.filter((r) => r.marks != null && Number(r.max_marks) > 0);
export function exams(results) {
  const at = new Map();
  for (const r of results) if (!at.has(r.exam) || String(r.updated_at) > at.get(r.exam)) at.set(r.exam, String(r.updated_at));
  return [...at].sort((a, b) => b[1].localeCompare(a[1])).map(([name]) => name);
}
export function shares(rows, keyOf) {
  const sums = new Map();
  for (const r of rows) {
    const key = keyOf(r);
    if (key == null) continue;
    const t = sums.get(key) ?? [0, 0];
    sums.set(key, [t[0] + Number(r.marks), t[1] + Number(r.max_marks)]);
  }
  return [...sums].map(([key, [got, max]]) => ({ key, share: got / max })).sort((a, b) => b.share - a.share);
}

// The latest exam: its average, and the highest and lowest class.
// classOf: student id -> class name, or null for one not in the list
export function classMarks(results, classOf) {
  const all = scored(results).filter((r) => classOf(r.student_id) != null);
  if (!all.length) return none("No class results yet");
  const [latest] = exams(all);
  const rows = all.filter((r) => r.exam === latest);
  const list = shares(rows, (r) => classOf(r.student_id));
  const average = shares(rows, () => "all")[0].share;
  const ends = list.length > 1 ? [["Highest", list[0]], ["Lowest", list.at(-1)]] : [];
  return {
    value: pct(average, 1),
    text: `average in ${latest}`,
    art: ring(average, markTone(average)),
    rows: ends.map(([word, c]) => ({ key: word, label: `${word}: ${c.key}`, value: pct(c.share, 1), share: c.share, tone: markTone(c.share) })),
  };
}

// A child's latest exam: the average, their best subject and their lowest.
export function childMarks(results) {
  const all = scored(results);
  if (!all.length) return none("No results yet");
  const [latest] = exams(all);
  const rows = all.filter((r) => r.exam === latest);
  const list = shares(rows, (r) => r.subject);
  const average = shares(rows, () => "all")[0].share;
  const ends = list.length > 1 ? [["Best", list[0]], ["Lowest", list.at(-1)]] : [];
  return {
    // One decimal, as on the Results page
    value: `${Math.round(average * 1000) / 10}%`,
    text: `in ${latest}`,
    art: ring(average, markTone(average)),
    rows: ends.map(([word, x]) => ({ key: word, label: `${word}: ${x.key}`, value: pct(x.share, 1), share: x.share, tone: markTone(x.share) })),
  };
}

export function subjectMarks(results) {
  const all = scored(results);
  if (!all.length) return none("No subject results yet");
  const [latest] = exams(all);
  const list = shares(all.filter((r) => r.exam === latest), (r) => r.subject).reverse();
  return { value: pct(list[0].share, 1), text: `in ${list[0].key}, the lowest subject`, art: ring(list[0].share, markTone(list[0].share)), rows: list.slice(1, 4).map((x) => ({ key: x.key, label: x.key, value: pct(x.share, 1), share: x.share, tone: markTone(x.share) })) };
}

// Under 40% in the latest exam, or 15 points down on the one before.
export function needSupport(results, names) {
  const all = scored(results).filter((r) => names.has(r.student_id));
  if (!all.length) return none("No one needs support yet");
  const [latest, before] = exams(all);
  const by = (exam) => new Map(shares(all.filter((r) => r.exam === exam), (r) => r.student_id).map((x) => [x.key, x.share]));
  const last = by(before);
  const now = by(latest);
  const list = [...now].filter(([id, share]) => share < 0.4 || (last.has(id) && last.get(id) - share >= 0.15)).sort((a, b) => a[1] - b[1]);
  if (!list.length) return none(`No one needs support after ${latest}`, DONE);
  return { value: list.length, text: `in ${latest}`, art: ring(list.length / now.size, "low"), rows: list.slice(0, 3).map(([id, share]) => ({ key: id, label: names.get(id), value: pct(share, 1), student: id, share, tone: markTone(share) })) };
}

// Each class's fees collected, the lowest first. rows: fee_class_summary
export function classFees(rows, label) {
  const list = rows
    .filter((r) => Number(r.billed) > 0)
    .map((r) => ({ key: r.class, share: Number(r.collected) / Number(r.billed) }))
    .sort((a, b) => a.share - b.share);
  if (!list.length) return none("No class fees yet");
  return { value: pct(list[0].share, 1), text: `collected in ${label(list[0].key)}, the lowest class`, art: ring(list[0].share, markTone(list[0].share)), rows: list.slice(1, 4).map((x) => ({ key: x.key, label: label(x.key), value: pct(x.share, 1), share: x.share, tone: markTone(x.share) })) };
}

export function latestPayments(rows, money) {
  if (!rows.length) return none("No payments yet", bars([0, 0, 0, 0]));
  const name = (r) => r.student?.name ?? "a student";
  const amounts = rows.map((r) => Number(r.amount));
  const most = Math.max(...amounts);
  return { value: money(rows[0].amount), text: `from ${name(rows[0])}`, art: bars([...amounts].reverse(), null, amounts.length - 1), rows: rows.slice(1, 4).map((r) => ({ key: r.id, label: name(r), value: money(r.amount), share: Number(r.amount) / most, tone: "soft" })) };
}

// A child's next day. closed: why there's no school, if there isn't
export function tomorrow({ closed, periods, homework, exams: papers, events }) {
  const list = (xs) => [...new Set(xs.filter(Boolean))].join(", ");
  const rows = [
    papers.length > 0 && { key: "exam", label: "Exam", value: list(papers) },
    homework.length > 0 && { key: "homework", label: "Homework due", value: list(homework) },
    events.length > 0 && { key: "event", label: "At school", value: list(events) },
  ].filter(Boolean);
  if (closed) return { ...none(`No school tomorrow: ${closed}`, steps(6, 0)), rows };
  if (periods) return { value: periods, text: s(periods, "period"), art: steps(periods, periods), rows };
  return { ...none(rows.length ? `${rows.length} ${s(rows.length, "thing")} to remember` : "Nothing set for tomorrow", steps(6, 0)), rows };
}

const ANSWER_TONE = { open: "mid", approved: "good", rejected: "low", resolved: "good" };
const ANSWER = { open: "Waiting", approved: "Approved", rejected: "Declined", resolved: "Done" };
export function requestStatus(requests) {
  const list = requests.filter((r) => r.kind !== "message" && ANSWER[r.status]);
  if (!list.length) return none("No requests sent", split([]));
  const open = list.filter((r) => r.status === "open").length;
  const rows = list.slice(0, 3).map((r) => ({ key: r.id, label: r.subject, value: ANSWER[r.status], tone: ANSWER_TONE[r.status] }));
  const art = split(["mid", "good", "low"].map((tone) => [list.filter((r) => ANSWER_TONE[r.status] === tone).length, tone]));
  return open ? { value: open, text: `${s(open, "request")} waiting for an answer`, rows, art } : { ...none("No requests waiting", art), rows };
}

// What's due now across a parent's children. dues: [{ student_id, balance, due_date }]
export function familyFees(children, dues, today, money) {
  const sum = (id) => dues.filter((d) => d.student_id === id && (!d.due_date || d.due_date <= today)).reduce((t, d) => t + Number(d.balance), 0);
  const list = children.map((c) => ({ key: c.id, label: c.name, due: sum(c.id) }));
  const total = list.reduce((t, c) => t + c.due, 0);
  if (!total) return none("No fees due for the family", DONE);
  return { value: money(total), text: "due now", rows: list.map((c) => ({ key: c.key, label: c.label, value: money(c.due), share: c.due / total })) };
}

// Whose birthday is today, or whose is next, then the ones after them in the
// next seven days. students: [{ id, name, dob }]
// lead: up to three ids, all on one day. soon: [{ id, day: "Wed" }].
export function birthdays(students, today) {
  const week = Array.from({ length: 7 }, (_, i) => daysBefore(today, -i));
  const name = (d, weekday = "short") => new Date(`${d}T12:00:00Z`).toLocaleDateString("en-IN", { weekday, timeZone: "UTC" });
  const list = week.map((d) => students.filter((p) => p.dob?.slice(5) === d.slice(5)).sort((a, b) => a.name.localeCompare(b.name)));
  const at = list.findIndex((l) => l.length);
  if (at < 0) return { today: false, text: "No birthdays in the next 7 days", lead: [], soon: [] };
  const n = list[at].length;
  const what = n === 1 ? "Birthday" : `${n} birthdays`;
  return {
    today: at === 0,
    text: `${what} ${at === 0 ? "today" : at === 1 ? "tomorrow" : `on ${name(week[at], "long")}`}`,
    lead: list[at].slice(0, 3).map((p) => p.id),
    soon: list.flatMap((l, i) => (i > at ? l.map((p) => ({ id: p.id, day: name(week[i]) })) : [])).slice(0, 5),
  };
}

// Homework due tomorrow, and on each of the next seven days.
// homework: [{ id, due_date, label, klass }]
export function homeworkDue(homework, today) {
  const week = Array.from({ length: 7 }, (_, i) => daysBefore(today, -i));
  const art = bars(week.map((d) => homework.filter((h) => h.due_date === d).length), week.map(weekday), 1);
  const list = homework.filter((h) => h.due_date === week[1]);
  if (!list.length) return none("No homework due tomorrow", art);
  return { value: list.length, text: "to hand in", art, rows: list.slice(0, 3).map((h) => ({ key: h.id, label: h.label, value: h.klass })) };
}

// Papers sat whose marks aren't all in. papers: [{ id, label, entered, total }]
export function papersPending(papers) {
  if (!papers.length) return none("All marks are in", DONE);
  const sum = (k) => papers.reduce((t, p) => t + p[k], 0);
  return {
    value: papers.length,
    text: s(papers.length, "paper needs marks", "papers need marks"),
    art: ring(sum("entered") / sum("total"), "mid"),
    rows: papers.slice(0, 3).map((p) => ({ key: p.id, label: p.label, value: `${p.entered}/${p.total}`, share: p.entered / p.total, tone: "mid" })),
  };
}

// What's missing, the most first. gaps: [{ key, label, count }]
export function missing(gaps, students, text, clear) {
  const list = gaps.filter((g) => g.count > 0).sort((a, b) => b.count - a.count);
  if (!list.length || !students) return none(clear, DONE);
  const total = list.reduce((t, g) => t + g.count, 0);
  return { value: total, text, art: ring(1 - total / (students * gaps.length), "good"), rows: list.slice(0, 3).map((g) => ({ key: g.key, label: g.label, value: g.count, share: g.count / students, tone: "low" })) };
}

// Today's fees by how they were paid, the largest first. methods: [[name, sum]]
export function paidToday(methods, money) {
  if (!methods.length) return none("No payments today", split([]));
  const tones = ["brand", "good", "mid", "soft"];
  return {
    value: money(methods[0][1]),
    text: `by ${methods[0][0]}`,
    art: split(methods.map(([, sum], i) => [sum, tones[Math.min(i, 3)]])),
    rows: methods.slice(1, 4).map(([name, sum], i) => ({ key: name, label: name, value: money(sum), tone: tones[i + 1] })),
  };
}

export function staffIn(present, all) {
  if (!all) return none("No staff to check in");
  return { value: `${present} of ${all}`, text: "staff checked in", art: ring(present / all, markTone(present / all)), rows: [] };
}
