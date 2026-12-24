// What Demi may know about a person's question, read here on the server with
// that person's own sign-in. The database's rules decide which rows come back
// (a parent: their own children; a teacher: their own classes; the office:
// what the owner switched on for them), and the reads below narrow that
// further. Nothing the app sends is used as a fact for these people.

import type { SupabaseClient } from "jsr:@supabase/supabase-js@2";

// deno-lint-ignore no-explicit-any
type Row = Record<string, any>;
type Db = SupabaseClient;
type Facts = Record<string, unknown>;

const DAYS = ["", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
const num = (v: unknown) => Number(v ?? 0) || 0;
const text = (v: unknown, n = 160) => String(v ?? "").replace(/\s+/g, " ").trim().slice(0, n);
// Schools are in India: "today" is the day there.
export const indiaDay = (add = 0) => new Date(Date.now() + 330 * 60000 + add * 86400000).toISOString().slice(0, 10);
const weekday = () => {
  const d = new Date(Date.now() + 330 * 60000).getUTCDay();
  return d === 0 ? 7 : d;
};
// A read that fails leaves its part out: Demi says it doesn't have it.
// deno-lint-ignore no-explicit-any
const rows = async (q: PromiseLike<any>): Promise<Row[] | null> => {
  try {
    const { data, error } = await q;
    return error ? null : Array.isArray(data) ? data : data ? [data] : [];
  } catch {
    return null;
  }
};
const page = (r: Row[] | null | undefined, n: number) => (r ?? []).slice(0, n);

async function classNames(db: Db, school: string) {
  const grades = new Map((await rows(db.from("school_grades").select("code, label").eq("school_id", school)) ?? []).map((g) => [g.code, g.label]));
  return (c: unknown, s?: unknown) => {
    const g = grades.get(c) ?? (/^\d+$/.test(String(c)) ? `Grade ${c}` : String(c ?? ""));
    return s ? `${g} ${s}` : g;
  };
}

async function board(db: Db, school: string, parents: boolean): Promise<Facts> {
  const today = indiaDay();
  let notes = db.from("notices").select("title, body, event_on, created_at").eq("school_id", school);
  let dates = db.from("calendar_events").select("title, kind, starts_on, ends_on").eq("school_id", school).or(`starts_on.gte.${today},ends_on.gte.${today}`);
  if (parents) {
    notes = notes.eq("for_parents", true);
    dates = dates.eq("for_parents", true);
  }
  const [n, c] = await Promise.all([rows(notes.order("created_at", { ascending: false }).limit(5)), rows(dates.order("starts_on").limit(10))]);
  return {
    notices: n?.map((x) => ({ title: text(x.title, 90), says: text(x.body, 200), posted: String(x.created_at).slice(0, 10), ...(x.event_on ? { for_day: x.event_on } : {}) })),
    calendar: c?.map((x) => ({ what: text(x.title, 80), kind: x.kind, from: x.starts_on, ...(x.ends_on && x.ends_on !== x.starts_on ? { to: x.ends_on } : {}) })),
  };
}

// ------------------------------------------------------------------ parents

const words = (s: unknown) => String(s ?? "").toLowerCase().match(/[\p{L}\p{N}]+/gu) ?? [];

// Which child a question is about: the one named in it (or, for a short
// follow-up, in the latest question that named one), else the one open.
export function childAsked<T extends { id: string; name: string }>(kids: T[], open: string, questions: string[]): T {
  const current = kids.find((k) => k.id === open) ?? kids[0];
  for (const q of questions) {
    const said = new Set(words(q));
    const named = kids.filter((k) => said.has(words(k.name)[0] ?? ""));
    if (named.length === 1) return named[0];
    if (named.length > 1) return named.find((k) => words(k.name).every((w) => said.has(w))) ?? named.find((k) => k.id === current.id) ?? named[0];
  }
  return current;
}

export type Kid = { id: string; name: string; school_id: string; class: string; section: string; session: { id: string; name: string } | null };

// The signed-in parent's own children; empty for anyone who isn't one.
export async function myChildren(db: Db): Promise<Kid[]> {
  const { data: ids } = await db.rpc("my_child_ids");
  if (!Array.isArray(ids) || !ids.length) return [];
  const kids = await rows(db.from("students").select("id, name, school_id, enrolments:student_enrolments(class, section, session:academic_sessions(id, name))").in("id", ids)) ?? [];
  return kids.map((k) => {
    const e = [...(k.enrolments ?? [])].sort((a: Row, b: Row) => String(b.session?.name).localeCompare(String(a.session?.name)))[0];
    return { id: k.id, name: k.name, school_id: k.school_id, class: e?.class ?? "", section: e?.section ?? "", session: e?.session ?? null };
  });
}

export async function childFacts(db: Db, kid: Kid): Promise<Facts> {
  const today = indiaDay();
  const month = `${today.slice(0, 7)}-01`;
  const before = new Date(Date.parse(month) - 86400000).toISOString().slice(0, 10);
  const session = kid.session?.id ?? "";
  const none = Promise.resolve(null);
  const [className, dues, heads, paid, claims, now, last, homework, exams, slots, marks, teachers, bus, asks, awards, notes, school] = await Promise.all([
    classNames(db, kid.school_id),
    rows(db.from("fee_invoice_balances").select("head_id, label, balance, due_date").eq("student_id", kid.id).gt("balance", 0).order("due_date", { nullsFirst: true })),
    rows(db.from("fee_heads").select("id, name").eq("school_id", kid.school_id)),
    rows(db.from("fee_payments").select("amount, paid_on, method, receipt_no").eq("student_id", kid.id).eq("status", "success").order("paid_on", { ascending: false }).limit(5)),
    rows(db.from("upi_claims").select("amount, paid_on, status").eq("student_id", kid.id).eq("status", "pending")),
    rows(db.rpc("attendance_month", { student: kid.id, month })),
    rows(db.rpc("attendance_month", { student: kid.id, month: before })),
    rows(db.rpc("child_homework", { student: kid.id })),
    rows(db.rpc("child_datesheet", { student: kid.id })),
    rows(db.rpc("child_timetable", { student: kid.id })),
    session ? rows(db.from("exam_results").select("exam, subject, marks, max_marks, grade, updated_at").eq("student_id", kid.id).eq("session_id", session).order("updated_at", { ascending: false }).limit(80)) : none,
    session ? rows(db.rpc("class_teachers_for_student", { student: kid.id, session })) : none,
    rows(db.rpc("child_bus", { p_student: kid.id })),
    rows(db.from("parent_requests").select("kind, subject, status, created_at").eq("student_id", kid.id).order("created_at", { ascending: false }).limit(5)),
    rows(db.from("student_achievements").select("title, won_on").eq("student_id", kid.id).order("won_on", { ascending: false }).limit(5)),
    board(db, kid.school_id, true),
    rows(db.from("schools").select("phone, email, address, city, office_hours").eq("id", kid.school_id)),
  ]);

  const head = new Map((heads ?? []).map((h) => [h.id, h.name]));
  const fee = (d: Row) => ({ fee: text(d.label || head.get(d.head_id) || "Fee", 60), rupees: num(d.balance), due: d.due_date });
  const due = dues?.filter((d) => !d.due_date || d.due_date <= today);
  const later = dues?.filter((d) => d.due_date && d.due_date > today);
  const attendance = (list: Row[] | null) => {
    if (!list) return undefined;
    const days = (s: string) => list.filter((d) => d.status === s).map((d) => String(d.day));
    return { days_marked: list.length, present: days("present").length, late_on: days("late"), absent_on: days("absent"), leave_on: days("leave") };
  };
  const timetable: Record<string, string[]> = {};
  for (const p of [...(slots ?? [])].sort((a, b) => num(a.period_no) - num(b.period_no))) {
    (timetable[DAYS[num(p.day_of_week)] ?? "?"] ??= []).push(`${p.period_no}. ${text(p.subject, 30)}${p.teacher_name ? ` (${text(p.teacher_name, 30)})` : ""}`);
  }
  const results: Record<string, string[]> = {};
  for (const r of marks ?? []) (results[text(r.exam, 40)] ??= []).push(`${text(r.subject, 30)}: ${r.marks != null ? `${num(r.marks)}/${num(r.max_marks)}` : ""}${r.grade ? ` ${r.grade}` : ""}`.trim());
  const ride = bus?.[0];

  return {
    child: { name: kid.name, class: className(kid.class, kid.section), session: kid.session?.name },
    teachers: teachers?.map((t) => ({ name: t.name, subjects: t.subjects, ...(t.is_class_teacher ? { class_teacher: true } : {}) })),
    fees: dues && {
      due_now_rupees: due!.reduce((t, d) => t + num(d.balance), 0),
      due_now: page(due!, 8).map(fee),
      next: page(later!, 3).map(fee),
      payments_made_for_this_child: paid?.map((p) => ({ rupees: num(p.amount), on: p.paid_on, by: p.method, receipt: p.receipt_no })),
      waiting_for_the_school_to_confirm: claims?.map((c) => ({ rupees: num(c.amount), on: c.paid_on })),
    },
    attendance: { this_month: attendance(now), last_month: attendance(last) },
    homework: homework && page(homework.filter((h) => !h.due_date || h.due_date >= indiaDay(-3)), 10).map((h) => ({ subject: h.subject, task: text(h.body), due: h.due_date, by: h.author_name })),
    exams: exams && page(exams.filter((e) => e.exam_date >= today).sort((a, b) => String(a.exam_date).localeCompare(String(b.exam_date))), 12).map((e) => ({ exam: e.exam_name, subject: e.subject, on: e.exam_date, at: e.start_time || undefined })),
    results: marks && results,
    timetable: slots && timetable,
    bus: ride && (ride.uses_bus ? { route: ride.route, stop: ride.stop, picks_up: ride.pickup_at, drops: ride.drop_at, bus: ride.bus } : "Doesn't use the school bus"),
    requests: asks?.map((r) => ({ kind: r.kind, about: text(r.subject, 80), status: r.status, sent: String(r.created_at).slice(0, 10) })),
    awards: awards?.map((a) => ({ won: text(a.title, 80), on: a.won_on })),
    ...notes,
    school_contact: school?.[0] && { phone: school[0].phone, email: school[0].email, office_hours: school[0].office_hours, address: [school[0].address, school[0].city].filter(Boolean).join(", ") },
  };
}

// ------------------------------------------------------------ other staff

// Every row of a long list, a thousand at a time (up to `most`).
// deno-lint-ignore no-explicit-any
async function all(q: () => any, most = 4000): Promise<Row[] | null> {
  const parts = await Promise.all(Array.from({ length: most / 1000 }, (_, i) => rows(q().range(i * 1000, i * 1000 + 999))));
  return parts[0] && parts.flatMap((p) => p ?? []);
}

export async function staffFacts(db: Db, school: string, role: string, email: string, level: (area: string) => number): Promise<Facts> {
  const today = indiaDay();
  const sessions = (await rows(db.from("academic_sessions").select("id, name, starts_on, ends_on").eq("school_id", school)) ?? []).sort((a, b) => String(b.name).localeCompare(String(a.name)));
  const session = sessions.find((s) => s.starts_on && s.ends_on && s.starts_on <= today && today <= s.ends_on) ?? sessions[0];
  if (!session) return {};
  const className = await classNames(db, school);
  const facts: Facts = { session: session.name };
  const parts: Promise<unknown>[] = [];
  const teacher = role === "teacher";

  // Who is in which class. A teacher's list is their own classes.
  const enrolled = all(() => db.from("student_enrolments").select("student_id, class, section, student:students(name, dob)").eq("session_id", session.id).eq("status", "active").order("student_id"));
  const mine = teacher
    ? await rows(db.from("teacher_classes").select("class, section, is_class_teacher").eq("school_id", school).eq("session_id", session.id).eq("email", email)) ?? []
    : [];
  const inMine = (c: unknown, s: unknown) => !teacher || mine.some((m) => m.class === c && (!m.section || !s || m.section === s));

  parts.push(enrolled.then((list) => {
    if (!list) return;
    const kids = list.filter((k) => inMine(k.class, k.section));
    const by: Record<string, number> = {};
    for (const k of kids) by[className(k.class, k.section)] = (by[className(k.class, k.section)] ?? 0) + 1;
    facts.students = { total: kids.length, by_class: by };
    const soon = new Set(Array.from({ length: 7 }, (_, i) => indiaDay(i).slice(5)));
    facts.birthdays_next_7_days = page(kids.filter((k) => k.student?.dob && soon.has(String(k.student.dob).slice(5))), 12).map((k) => ({ name: k.student.name, class: className(k.class, k.section), on: String(k.student.dob).slice(5) }));
  }));
  parts.push(board(db, school, false).then((b) => Object.assign(facts, level("notices") >= 1 ? b : { calendar: b.calendar })));

  if (teacher) {
    facts.my_classes = mine.map((m) => `${className(m.class, m.section)}${m.is_class_teacher ? " (class teacher)" : ""}`);
    parts.push(rows(db.from("timetable_slots").select("day_of_week, period_no, subject, class, section").eq("school_id", school).eq("session_id", session.id).eq("teacher_email", email).order("period_no")).then((slots) => {
      if (!slots) return;
      const week: Record<string, string[]> = {};
      for (const p of slots) (week[DAYS[num(p.day_of_week)] ?? "?"] ??= []).push(`${p.period_no}. ${text(p.subject, 30)}, ${className(p.class, p.section)}`);
      facts.my_periods = week;
      facts.today_is = DAYS[weekday()];
    }));
    parts.push(rows(db.from("homework").select("class, section, subject, body, due_date").eq("school_id", school).eq("session_id", session.id).gte("due_date", today).order("due_date").limit(12)).then((h) => {
      facts.homework_due = h?.filter((x) => inMine(x.class, x.section)).map((x) => ({ class: className(x.class, x.section), subject: x.subject, task: text(x.body, 100), due: x.due_date }));
    }));
    parts.push(rows(db.from("datesheets").select("class, section, exam_name, subject, exam_date, start_time").eq("school_id", school).eq("session_id", session.id).gte("exam_date", today).order("exam_date").limit(40)).then((d) => {
      facts.exams = page(d?.filter((x) => inMine(x.class, x.section)) ?? null, 15).map((x) => ({ class: className(x.class, x.section), exam: x.exam_name, subject: x.subject, on: x.exam_date, at: x.start_time || undefined }));
    }));
    parts.push(Promise.all([rows(db.rpc("staff_inbox", { school })), enrolled]).then(([box, list]) => {
      if (!box) return;
      const name = new Map((list ?? []).map((k) => [k.student_id, k.student?.name]));
      const waiting = box.filter((t) => num(t.unread) > 0 || num(t.open_requests) > 0);
      facts.parents_waiting_for_a_reply = { total: waiting.length, about: page(waiting, 10).map((t) => ({ student: name.get(t.student_id) ?? "A student", new_messages: num(t.unread), requests: num(t.open_requests) })) };
    }));
  }

  // Today's register: a class teacher's own class, else the whole school.
  const register = teacher ? mine.filter((m) => m.is_class_teacher) : null;
  if (level("attendance") >= 1 && (!register || register.length)) {
    parts.push(Promise.all([all(() => db.from("attendance").select("student_id, status").eq("session_id", session.id).eq("day", today).order("student_id")), enrolled]).then(([marks, list]) => {
      if (!marks || !list) return;
      const mark = new Map(marks.map((m) => [m.student_id, m.status]));
      const kids = list.filter((k) => !register || register.some((m) => m.class === k.class && (!m.section || m.section === k.section)));
      const by: Record<string, Record<string, number>> = {};
      for (const k of kids) {
        const c = (by[className(k.class, k.section)] ??= {});
        const st = mark.get(k.student_id) ?? "not_marked";
        c[st] = (c[st] ?? 0) + 1;
      }
      facts.attendance_today = { by_class: by, absent: page(kids.filter((k) => mark.get(k.student_id) === "absent"), 40).map((k) => `${k.student?.name}, ${className(k.class, k.section)}`) };
    }));
  }

  if (level("results") >= 1) {
    parts.push(Promise.all([all(() => db.from("exam_results").select("student_id, exam, subject, marks, max_marks").eq("session_id", session.id).order("id"), 5000), enrolled]).then(([marks, list]) => {
      if (!marks || !list) return;
      const kid = new Map(list.filter((k) => inMine(k.class, k.section)).map((k) => [k.student_id, className(k.class, k.section)]));
      const sums = new Map<string, [number, number, number]>();
      for (const r of marks) {
        const c = kid.get(r.student_id);
        if (!c || r.marks == null || !num(r.max_marks)) continue;
        const key = `${text(r.exam, 40)} | ${c} | ${text(r.subject, 30)}`;
        const t = sums.get(key) ?? [0, 0, 0];
        sums.set(key, [t[0] + num(r.marks), t[1] + num(r.max_marks), t[2] + 1]);
      }
      facts.results_average_percent = Object.fromEntries([...sums].slice(0, 90).map(([k, [m, max, n]]) => [k, `${Math.round((m / max) * 100)}% (${n} students)`]));
    }));
  }

  if (!teacher && level("fees") >= 1) {
    parts.push(Promise.all([
      rows(db.rpc("fee_session_summary", { session: session.id })),
      rows(db.from("fee_student_totals").select("student_id, due_now, next_due_date").eq("session_id", session.id).gt("due_now", 0).order("due_now", { ascending: false }).limit(1000)),
      rows(db.from("fee_payments").select("amount, paid_on").eq("school_id", school).eq("status", "success").gte("paid_on", indiaDay(-6)).lte("paid_on", today).limit(1000)),
      rows(db.rpc("fee_class_summary", { session: session.id })),
      enrolled,
    ]).then(([sum, owing, paid, classes, list]) => {
      const kid = new Map((list ?? []).map((k) => [k.student_id, k]));
      const active = owing?.filter((o) => kid.has(o.student_id));
      const total = (r: Row[]) => r.reduce((t, x) => t + num(x.amount), 0);
      const todays = paid?.filter((p) => p.paid_on === today);
      facts.fees = {
        ...(sum?.[0] ? { collected_this_session: num(sum[0].collected), due_now: num(sum[0].due_now), students_owing: num(sum[0].students_due) } : {}),
        overdue_students: active?.filter((o) => o.next_due_date && o.next_due_date < indiaDay(-15)).length,
        collected_today: todays && total(todays),
        payments_today: todays?.length,
        collected_last_7_days: paid && total(paid),
        by_class: classes?.map((c) => ({ class: className(c.class), due_now: num(c.due_now), students_owing: num(c.students_due) })),
      };
      facts.most_due = page(active ?? null, 10).map((o) => ({ name: kid.get(o.student_id)!.student?.name, class: className(kid.get(o.student_id)!.class, kid.get(o.student_id)!.section), due: num(o.due_now) }));
    }));
  }

  if (!teacher && level("admissions") >= 1) {
    parts.push(all(() => db.from("admissions").select("stage, name, class_wanted, follow_up").eq("school_id", school).order("id"), 2000).then((list) => {
      if (!list) return;
      const stages: Record<string, number> = {};
      for (const a of list) stages[a.stage] = (stages[a.stage] ?? 0) + 1;
      const due = list.filter((a) => ["enquiry", "registered"].includes(a.stage) && a.follow_up && a.follow_up <= today);
      facts.admissions = { by_stage: stages, follow_ups_due: due.length, call_first: page(due, 8).map((a) => ({ name: a.name, class: className(a.class_wanted), since: a.follow_up })) };
    }));
  }

  // One part failing leaves only itself out.
  await Promise.allSettled(parts);
  return facts;
}

// Whole JSON within `most` characters: the longest lists give way first, so
// the model never reads text cut in the middle.
export function fit(facts: Facts, most = 9000, giveWay = ["classes", "timetable", "results", "results_average_percent", "notices", "calendar", "most_due", "awards", "teachers"]): string {
  const f = { ...facts };
  const size = () => JSON.stringify(f).length;
  while (Array.isArray(f.classes) && f.classes.length && size() > most) f.classes = f.classes.slice(0, -5);
  for (const key of giveWay) {
    if (size() <= most) break;
    const v = f[key];
    if (key === "classes") continue;
    if (Array.isArray(v)) f[key] = v.slice(0, 3);
    else if (v && typeof v === "object") f[key] = Object.fromEntries(Object.entries(v).slice(0, 3));
    if (size() > most) delete f[key];
  }
  return JSON.stringify(f).slice(0, most);
}
