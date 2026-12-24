// Home screen widgets: the figures Home shows, for a widget that refreshes on
// its own (iPhone and Android). Deploy with:
//   npx supabase functions deploy widget --no-verify-jwt
//
// POST { action: "link", school_id, student_id? } with the person's sign-in:
//   gives this phone a widget key (or moves an existing one to another school
//   or child) and returns it.
// POST { action: "unlink", key }: forgets the key (sign-out).
// POST { key }: the figures, read as that person under the database's own
//   rules (role "authenticated" with their id, as the app's requests run).
//
// SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and SUPABASE_DB_URL are provided by
// Supabase. Only a hash of each key is stored (widget_keys).

import { createClient } from "jsr:@supabase/supabase-js@2";
import postgres from "npm:postgres@3.4.5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1, idle_timeout: 20 });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const hash = async (key: string) =>
  Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key))), (b) => b.toString(16).padStart(2, "0")).join("");
const uuid = (v: unknown) => typeof v === "string" && /^[0-9a-f-]{36}$/i.test(v);

// ------------------------------------------------------------------ figures

// go: the page a tap opens (as a notification's ?go=).
type Stat = { label: string; value: string; go: string };
// ring 0..1 (null: nothing marked yet); ring_text: present out of the total.
// cards: the other widgets (Fees, Attendance, Today's plan, Messages), each
// filled in for this person, or a note when it isn't part of their access.
type Figures = { title: string; ring: number | null; ring_text: string; ring_label: string; stats: Stat[]; cards: Record<string, Card> };
// unit: the word beside the big figure ("updates"); tag: the pill at the top
// right ("Due 10 Sep"); top and more: the newest thing, and how many others,
// on a small widget; who: the child, on theirs.
type Card = { title: string; big: string; big_label: string; ring: number | null; rows: Stat[]; go: string; note: string; unit: string; tag: string; top: string; more: string; who: string };
const card = (title: string, go: string, c: Partial<Card> = {}): Card => ({ title, go, big: "", big_label: "", ring: null, rows: [], note: "", unit: "", tag: "", top: "", more: "", who: "", ...c });
const others = (n: number) => (n > 1 ? `+ ${n - 1} more` : "");
const shortDate = (d: Date | string) => {
  const x = new Date(d);
  return `${x.getUTCDate()} ${months[x.getUTCMonth()]}`;
};
const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;
type Tx = postgres.TransactionSql;

// Schools are in India: "today" is the day in India, as on the phones.
const ist = (d = new Date()) => new Date(d.getTime() + 330 * 60000);
const dayOf = (d: Date) => d.toISOString().slice(0, 10);

const inr = new Intl.NumberFormat("en-IN", { maximumFractionDigits: 0 });
const rupees = (n: number) => `₹${inr.format(Math.round(n))}`;
const short = (n: number) => (n >= 1e7 ? `₹${(n / 1e7).toFixed(1)}Cr` : n >= 1e5 ? `₹${(n / 1e5).toFixed(1)}L` : rupees(n));
const num = (v: unknown) => Number(v ?? 0) || 0;
const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

// The role's levels before the owner's settings (as api.dart's defaultLevel).
function defaultLevel(role: string, area: string) {
  if (role === "owner" || role === "admin") return 2;
  const byRole: Record<string, Record<string, number>> = {
    principal: { notices: 2, assistant: 2, admissions: 1, staff: 1, students: 1, attendance: 1, results: 1 },
    accountant: { fees: 2, transport: 1, students: 1, notices: 1 },
    academic_head: { results: 1, notices: 1 },
    receptionist: { admissions: 2, certificates: 2, students: 2, transport: 1, notices: 1 },
    teacher: { attendance: 2, results: 2, notices: 2 },
  };
  return byRole[role]?.[area] ?? 0;
}

async function staff(tx: Tx, schoolId: string, today: string, weekday: number): Promise<Figures | null> {
  const [m] = await tx`
    select m.role, s.name from public.school_members m join public.schools s on s.id = m.school_id
    where m.school_id = ${schoolId} and m.email = public.current_email()`;
  if (!m) return null;
  const role: string = m.role;
  const [p] = await tx`select public.my_permissions(${schoolId}) as p`.catch(() => [{ p: null }]);
  const level = (area: string) => (p?.p && area in p.p ? num(p.p[area]) : defaultLevel(role, area));
  const leads = role !== "teacher";
  const classroom = !["accountant", "academic_head", "receptionist"].includes(role);
  const seesFees = level("fees") >= 1;

  const sessions = await tx`select id, name, starts_on, ends_on from public.academic_sessions where school_id = ${schoolId} order by name desc`;
  const session = sessions.find((s) => s.starts_on && s.ends_on && dayOf(s.starts_on) <= today && today <= dayOf(s.ends_on)) ?? sessions[0];
  const email: string = (await tx`select public.current_email() as e`)[0]?.e ?? "";
  const grades = new Map((await tx`select code, label from public.school_grades where school_id = ${schoolId}`).map((g) => [g.code, g.label]));
  const classText = (c: string, sec?: string | null) => {
    const g = grades.get(c) ?? (/^\d+$/.test(c) ? `Grade ${c}` : c);
    return sec ? `${g} · ${sec}` : g;
  };
  const mine = session && !leads
    ? await tx`select class, coalesce(section, '') as section from public.teacher_classes
        where school_id = ${schoolId} and session_id = ${session.id} and email = ${email} and is_class_teacher`
    : [];
  const seesAttendance = (leads || mine.length > 0) && level("attendance") >= 1 && weekday !== 7;

  // Attendance today: the whole school for leads, their classes for teachers.
  let here = 0, marked = 0, total = 0, classes: string | null = null;
  const attRows: Stat[] = [];
  if (session && seesAttendance && leads) {
    const rows = (await tx`select * from public.attendance_overview(${session.id}, ${today})`).filter((r) => num(r.students) > 0);
    for (const r of rows) {
      here += num(r.present) + num(r.late);
      marked += num(r.present) + num(r.late) + num(r.absent) + num(r.on_leave);
      total += num(r.students);
    }
    classes = `${rows.filter((r) => num(r.unmarked) === 0 && num(r.students) > 0).length}/${rows.length}`;
    // The card: classes still to mark first, else the lowest share present.
    const todo = rows.filter((r) => num(r.unmarked) > 0);
    if (todo.length) {
      attRows.push({ label: "Still to mark", value: plural(todo.length, "class", "classes"), go: "attendance" });
      for (const r of todo.slice(0, 3)) attRows.push({ label: classText(r.class, r.section), value: "Not marked", go: "attendance" });
    } else {
      const share = (r: typeof rows[number]) => (num(r.present) + num(r.late)) / Math.max(1, num(r.students));
      for (const r of [...rows].sort((a, b) => share(a) - share(b)).slice(0, 4)) {
        attRows.push({ label: classText(r.class, r.section), value: `${num(r.present) + num(r.late)}/${num(r.students)}`, go: "attendance" });
      }
    }
  } else if (session && seesAttendance) {
    const rows = await tx`
      select a.status from public.student_enrolments e
      left join public.attendance a on a.student_id = e.student_id and a.day = ${today}
      where e.session_id = ${session.id} and e.status = 'active'
        and exists (select 1 from jsonb_to_recordset(${JSON.stringify(mine)}::jsonb) c(class text, section text)
                    where c.class = e.class and (c.section = '' or c.section = coalesce(e.section, '')))`;
    for (const r of rows) {
      if (r.status === "present" || r.status === "late") here++;
      if (r.status) marked++;
    }
    total = rows.length;
    const count = (st: string | null) => rows.filter((r) => r.status === st).length;
    attRows.push(
      { label: "Present", value: `${count("present")}`, go: "attendance" },
      { label: "Absent", value: `${count("absent")}`, go: "attendance" },
      { label: "Late", value: `${count("late")}`, go: "attendance" },
    );
    if (total - marked > 0) attRows.push({ label: "Not marked", value: `${total - marked}`, go: "attendance" });
  }

  const stats: Stat[] = [];
  const cards: Record<string, Card> = {};
  if (seesFees) {
    const weekAgo = dayOf(new Date(Date.parse(today) - 6 * 86400000));
    const pay = await tx`select paid_on, amount from public.fee_payments
      where school_id = ${schoolId} and status = 'success' and paid_on between ${weekAgo} and ${today}`;
    const todays = pay.filter((r) => dayOf(new Date(r.paid_on)) === today);
    const collected = todays.reduce((t, r) => t + num(r.amount), 0);
    stats.push({ label: "Collected today", value: rupees(collected), go: "fees" });
    const rows: Stat[] = [];
    if (session) {
      const [f] = await tx`select * from public.fee_session_summary(${session.id})`.catch(() => []);
      if (f?.due_now != null) {
        stats.push({ label: "Due now", value: short(num(f.due_now)), go: "fees" });
        rows.push({ label: "Due now", value: short(num(f.due_now)), go: "fees" });
      }
      // Overdue: something due for over 15 days (as the Fees page).
      const since = dayOf(new Date(Date.parse(today) - 15 * 86400000));
      const [o] = await tx`select count(*) as n from public.fee_student_totals t
        join public.student_enrolments e on e.student_id = t.student_id and e.session_id = t.session_id and e.status = 'active'
        where t.school_id = ${schoolId} and t.session_id = ${session.id} and t.due_now > 0 and t.next_due_date < ${since}`.catch(() => [{ n: null }]);
      if (o?.n != null) rows.push({ label: "Overdue", value: plural(num(o.n), "student"), go: "fees" });
    }
    rows.push({ label: "Last 7 days", value: short(pay.reduce((t, r) => t + num(r.amount), 0)), go: "fees" });
    cards.fees = card("Fees", "fees", { big: rupees(collected), big_label: todays.length ? `collected today · ${plural(todays.length, "payment")}` : "collected today", unit: "Collected today", tag: todays.length ? plural(todays.length, "payment") : "", rows });
  } else {
    cards.fees = card("Fees", "home", { note: "Fees aren’t part of your access." });
  }
  if (leads && classes) stats.push({ label: "Classes marked", value: classes, go: "attendance" });
  // Today's periods: the ones they teach, or else their class's.
  let periods: { period_no: number; subject: string; class: string; section: string }[] = [];
  if (session && classroom && weekday !== 7) {
    const slots = await tx`select period_no, subject, class, coalesce(section, '') as section, teacher_email from public.timetable_slots
      where school_id = ${schoolId} and session_id = ${session.id} and day_of_week = ${weekday} order by period_no`;
    periods = slots.filter((s) => `${s.teacher_email ?? ""}`.toLowerCase() === email) as unknown as typeof periods;
    if (periods.length === 0 && mine[0]) periods = slots.filter((s) => s.class === mine[0].class && s.section === mine[0].section) as unknown as typeof periods;
    if (periods.length > 0) stats.push({ label: "Periods today", value: `${periods.length}`, go: "timetable" });
  }
  if (periods.length) {
    cards.plan = card("Today’s periods", "timetable", {
      big: `${periods.length}`,
      big_label: periods.length === 1 ? "period today" : "periods today",
      unit: periods.length === 1 ? "period" : "periods",
      top: `${periods[0].subject} · ${classText(periods[0].class, periods[0].section)}`,
      more: others(periods.length),
      rows: periods.slice(0, 6).map((p) => ({ label: `Period ${p.period_no}`, value: `${p.subject} · ${classText(p.class, p.section)}`, go: "timetable" })),
    });
  } else {
    // No periods (the office, or Sunday): what's coming up on the calendar.
    const events = await tx`select title, starts_on from public.calendar_events where school_id = ${schoolId} and coalesce(ends_on, starts_on) >= ${today} order by starts_on limit 6`;
    const week = dayOf(new Date(Date.parse(today) + 7 * 86400000));
    const soon = events.filter((e) => dayOf(new Date(e.starts_on)) <= week).length;
    cards.plan = card("Coming up", "calendar", {
      big: `${soon}`,
      big_label: soon === 1 ? "event in the next 7 days" : "events in the next 7 days",
      unit: "this week",
      top: events[0]?.title ?? "",
      more: others(events.length),
      rows: events.map((e) => ({ label: dayOf(new Date(e.starts_on)) <= today ? "Today" : shortDate(e.starts_on), value: e.title, go: "calendar" })),
      note: events.length ? "" : "Nothing on the calendar yet.",
    });
  }
  if (classroom) {
    const inbox = await tx`select * from public.staff_inbox(${schoolId})`.catch(() => []);
    const waiting = inbox.filter((t) => num(t.unread) > 0 || num(t.open_requests) > 0)
      .sort((a, b) => +new Date(b.last_at) - +new Date(a.last_at));
    stats.push({ label: "Messages waiting", value: `${waiting.length}`, go: "inbox" });
    const ids = waiting.slice(0, 6).map((t) => t.student_id);
    const names = new Map(ids.length ? (await tx`select id, name from public.students where id = any(${ids})`).map((r) => [r.id, r.name]) : []);
    cards.messages = card("Messages", "inbox", {
      big: `${waiting.length}`,
      big_label: waiting.length === 1 ? "parent waiting on a reply" : "parents waiting on a reply",
      unit: "to reply",
      top: waiting.length ? names.get(waiting[0].student_id) ?? "A parent" : "",
      more: others(waiting.length),
      rows: waiting.slice(0, 6).map((t) => ({
        label: names.get(t.student_id) ?? "A parent",
        value: num(t.open_requests) > 0 ? "Request" : `${num(t.unread)} new`,
        go: "inbox",
      })),
      note: waiting.length ? "" : "All caught up.",
    });
  } else {
    cards.messages = card("Messages", "home", { note: "Messages aren’t part of your access." });
  }
  cards.attendance = !seesAttendance
    ? card("Attendance", "home", { note: weekday === 7 ? "No school today." : "Attendance isn’t part of your access." })
    : card(leads ? "Attendance" : mine.length === 1 ? `${classText(mine[0].class, mine[0].section)} today` : "Your classes today", "attendance", {
      big: marked > 0 ? `${here}/${total}` : "–",
      big_label: marked > 0 ? "present today" : "not marked yet",
      unit: "present",
      ring: marked > 0 && total > 0 ? here / total : null,
      rows: attRows,
    });
  return {
    title: m.name,
    ring: marked > 0 && total > 0 ? here / total : null,
    ring_text: marked > 0 ? `${here}/${total}` : "–",
    ring_label: "Present today",
    stats: stats.slice(0, 3),
    cards,
  };
}

async function parent(tx: Tx, studentId: string, today: string): Promise<Figures | null> {
  const [kid] = await tx`select name from public.students where id = ${studentId}`;
  if (!kid) return null;
  const days = await tx`select * from public.attendance_month(${studentId}, ${today})`.catch(() => []);
  const here = days.filter((d) => d.status === "present" || d.status === "late").length;
  const [due] = await tx`select coalesce(sum(balance), 0) as n from public.fee_invoice_balances
    where student_id = ${studentId} and balance > 0 and (due_date is null or due_date <= ${today})`;
  const open = await tx`select coalesce(h.name, nullif(b.label, ''), 'Fee') as name, b.balance, b.due_date
    from public.fee_invoice_balances b left join public.fee_heads h on h.id = b.head_id
    where b.student_id = ${studentId} and b.balance > 0 order by b.due_date nulls first`.catch(() => []);
  const exams = await tx`select * from public.child_datesheet(${studentId})`.catch(() => []);
  const next = exams.filter((e) => dayOf(new Date(e.exam_date)) >= today).sort((a, b) => +new Date(a.exam_date) - +new Date(b.exam_date))[0];
  const stats: Stat[] = [{ label: "Fees due", value: rupees(num(due.n)), go: "fees" }];
  if (next) {
    const d = new Date(next.exam_date);
    stats.push({ label: "Next exam", value: `${next.subject} · ${d.getUTCDate()} ${months[d.getUTCMonth()]}`, go: "datesheet" });
  }
  const first = `${kid.name}`.trim().split(/\s+/)[0];
  const cards: Record<string, Card> = {};
  // What makes up the amount due now (or next), by kind of fee: the largest
  // two and the rest together, so they add up.
  const dueDay = (d: typeof open[number]) => (d.due_date ? dayOf(new Date(d.due_date)) : "");
  const dueNow = open.filter((d) => dueDay(d) <= today);
  const nextDay = open.map(dueDay).find((d) => d > today);
  const kinds = new Map<string, number>();
  for (const d of dueNow.length ? dueNow : open.filter((d) => dueDay(d) === nextDay)) {
    const kind = `${d.name}`.replace(/\s+fees?$/i, "").trim() || "Fee";
    kinds.set(kind, (kinds.get(kind) ?? 0) + num(d.balance));
  }
  const parts = [...kinds].sort((a, b) => b[1] - a[1]);
  if (parts.length > 3) parts.splice(2, parts.length, ["Other", parts.slice(2).reduce((t, x) => t + x[1], 0)]);
  const since = dueNow.map(dueDay).find((d) => d);
  cards.fees = card("Fees", "fees", {
    big: num(due.n) > 0 ? rupees(num(due.n)) : "₹0",
    big_label: "due now",
    unit: "Due now",
    tag: since ? `Due ${shortDate(since)}` : !dueNow.length && nextDay ? `Next ${shortDate(nextDay)}` : "",
    rows: parts.map(([label, n]) => ({ label, value: rupees(n), go: "fees" })),
    note: open.length ? "" : "Nothing due. All paid.",
  });
  const n = (st: string) => days.filter((d) => d.status === st).length;
  cards.attendance = card(`${first}’s attendance`, "attendance", {
    big: days.length ? `${here}/${days.length}` : "–",
    big_label: days.length ? "days present this month" : "nothing marked this month",
    unit: "days",
    who: kid.name,
    ring: days.length ? here / days.length : null,
    rows: [
      { label: "Absent", value: `${n("absent")}`, go: "attendance" },
      { label: "Late", value: `${n("late")}`, go: "attendance" },
      { label: "On leave", value: `${n("leave")}`, go: "attendance" },
    ],
  });
  // Today's periods, else the exams coming up.
  const now = ist();
  const weekday = now.getUTCDay() === 0 ? 7 : now.getUTCDay();
  const slots = weekday === 7 ? [] : (await tx`select * from public.child_timetable(${studentId})`.catch(() => []))
    .filter((p) => num(p.day_of_week) === weekday).sort((a, b) => num(a.period_no) - num(b.period_no));
  const upcoming = exams.filter((e) => dayOf(new Date(e.exam_date)) >= today).sort((a, b) => +new Date(a.exam_date) - +new Date(b.exam_date));
  cards.plan = slots.length
    ? card("Today’s periods", "timetable", {
      big: `${slots.length}`,
      big_label: slots.length === 1 ? "period today" : "periods today",
      unit: slots.length === 1 ? "period" : "periods",
      top: `${slots[0].subject}`,
      more: others(slots.length),
      rows: slots.slice(0, 6).map((p) => ({ label: `Period ${p.period_no}`, value: p.teacher_name ? `${p.subject} · ${p.teacher_name}` : `${p.subject}`, go: "timetable" })),
    })
    : card("Exams", "datesheet", {
      big: `${upcoming.length}`,
      big_label: upcoming.length === 1 ? "exam coming up" : "exams coming up",
      unit: upcoming.length === 1 ? "exam" : "exams",
      tag: upcoming.length ? shortDate(upcoming[0].exam_date) : "",
      top: upcoming.length ? `${upcoming[0].subject}` : "",
      more: others(upcoming.length),
      rows: upcoming.slice(0, 6).map((e) => ({ label: shortDate(e.exam_date), value: e.subject, go: "datesheet" })),
      note: upcoming.length ? "" : "No exams coming up.",
    });
  // What's new for this child since the parent last looked.
  const unread = (await tx`select * from public.parent_unread()`.catch(() => [])).filter((u) => u.student_id === studentId && num(u.unread) > 0);
  const sections: Record<string, [string, string]> = {
    inbox: ["Messages", "inbox"], homework: ["Homework", "homework"], notices: ["Notices", "notices"],
    results: ["Results", "results"], datesheet: ["Datesheet", "datesheet"], fees: ["Fees", "fees"],
  };
  const total = unread.reduce((t, u) => t + num(u.unread), 0);
  // The one to name on a small widget: a notice by its title, else what it is
  // (never a message's own words: anyone can see a home screen).
  const has = (section: string) => unread.some((u) => u.section === section);
  let newest = "";
  if (has("notices")) {
    const [notice] = await tx`select n.title from public.notices n join public.students s on s.school_id = n.school_id
      where s.id = ${studentId} and n.for_parents order by n.created_at desc limit 1`.catch(() => []);
    newest = notice?.title ?? "New notice";
  } else if (has("results")) newest = "Results are out";
  else if (has("datesheet")) newest = "New datesheet";
  else if (has("inbox")) newest = "Message from school";
  else if (has("homework")) newest = "New homework";
  else if (has("fees")) newest = "Fees updated";
  cards.messages = card("What’s new", "inbox", {
    big: `${total}`,
    big_label: "new from school",
    unit: total === 1 ? "update" : "updates",
    top: newest,
    more: others(total),
    rows: unread.map((u) => ({ label: sections[u.section]?.[0] ?? u.section, value: `${num(u.unread)} new`, go: sections[u.section]?.[1] ?? "home" })),
    note: total ? "" : "All caught up.",
  });
  return {
    title: kid.name,
    ring: days.length ? here / days.length : null,
    ring_text: days.length ? `${here}/${days.length}` : "–", // days present out of days marked
    ring_label: "Present this month",
    stats,
    cards,
  };
}

// ------------------------------------------------------------------ requests

// A claim from a JWT already checked by getUser.
function claimOf(jwt: string, name: string): unknown {
  try {
    const part = jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    return JSON.parse(atob(part + "=".repeat((4 - (part.length % 4)) % 4)))[name];
  } catch {
    return undefined;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "method" }, 405);
  const body = await req.json().catch(() => ({}));

  if (body.action === "link") {
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data, error } = await admin.auth.getUser(jwt);
    if (error || !data.user) return reply({ error: "signin" }, 401);
    if (!uuid(body.school_id) || (body.student_id != null && !uuid(body.student_id))) return reply({ error: "input" }, 400);
    const user = data.user.id;
    // Someone with two-step login set up links a widget only from a session
    // that passed it: the widget then reads as two-step (aal2, below).
    // A remembered device counts too: current_email() answers for both.
    if ((data.user.factors ?? []).some((f) => f.status === "verified") && claimOf(jwt, "aal") !== "aal2") {
      const [seen] = await sql.begin(async (tx) => {
        const claims = JSON.stringify({ sub: user, role: "authenticated", aal: "aal1", session_id: claimOf(jwt, "session_id") ?? "" });
        await tx`select set_config('request.jwt.claims', ${claims}, true), set_config('request.jwt.claim.sub', ${user}, true)`;
        return await tx`select public.current_email() is not null as passed`;
      });
      if (!seen?.passed) return reply({ error: "two-step" }, 403);
    }
    // An existing key for this phone moves to the new school or child.
    if (typeof body.key === "string" && body.key.length >= 32) {
      const moved = await sql`update public.widget_keys set school_id = ${body.school_id}, student_id = ${body.student_id ?? null}, used_at = now()
        where key_hash = ${await hash(body.key)} and user_id = ${user} returning 1`;
      if (moved.length) return reply({ key: body.key });
    }
    const key = Array.from(crypto.getRandomValues(new Uint8Array(32)), (b) => b.toString(16).padStart(2, "0")).join("");
    await sql`insert into public.widget_keys (key_hash, user_id, school_id, student_id) values (${await hash(key)}, ${user}, ${body.school_id}, ${body.student_id ?? null})`;
    // Phones long gone (no refresh for 60 days) are forgotten.
    await sql`delete from public.widget_keys where user_id = ${user} and used_at < now() - interval '60 days'`;
    return reply({ key });
  }

  if (typeof body.key !== "string" || body.key.length < 32 || body.key.length > 128) return reply({ error: "key" }, 400);
  const keyHash = await hash(body.key);

  if (body.action === "unlink") {
    await sql`delete from public.widget_keys where key_hash = ${keyHash}`;
    return reply({ ok: true });
  }

  const [row] = await sql`update public.widget_keys set used_at = now() where key_hash = ${keyHash}
    returning user_id, school_id, student_id`;
  if (!row) return reply({ error: "signedout" }, 401);

  const now = ist();
  const today = dayOf(now);
  const weekday = now.getUTCDay() === 0 ? 7 : now.getUTCDay(); // Monday 1 … Sunday 7
  // aal2: keys are only made by sessions that passed two-step login when
  // the person has it (see link), and current_email() asks for it.
  const claims = JSON.stringify({ sub: row.user_id, role: "authenticated", aud: "authenticated", aal: "aal2" });
  try {
    const figures = await sql.begin(async (tx) => {
      // From here on, every read is as this person, as the app's are.
      await tx`select set_config('request.jwt.claims', ${claims}, true), set_config('request.jwt.claim.sub', ${row.user_id}, true), set_config('role', 'authenticated', true)`;
      return row.student_id ? await parent(tx, row.student_id, today) : await staff(tx, row.school_id, today, weekday);
    });
    if (!figures) return reply({ error: "signedout" }, 401);
    return reply(figures);
  } catch (e) {
    console.error(e);
    return reply({ error: "failed" }, 500);
  }
});
