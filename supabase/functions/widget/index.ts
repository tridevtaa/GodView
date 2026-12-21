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
type Figures = { title: string; ring: number | null; ring_text: string; ring_label: string; stats: Stat[] };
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
  const mine = session && !leads
    ? await tx`select class, coalesce(section, '') as section from public.teacher_classes
        where school_id = ${schoolId} and session_id = ${session.id} and email = ${email} and is_class_teacher`
    : [];
  const seesAttendance = (leads || mine.length > 0) && level("attendance") >= 1 && weekday !== 7;

  // Attendance today: the whole school for leads, their classes for teachers.
  let here = 0, marked = 0, total = 0, classes: string | null = null;
  if (session && seesAttendance && leads) {
    const rows = (await tx`select * from public.attendance_overview(${session.id}, ${today})`).filter((r) => num(r.students) > 0);
    for (const r of rows) {
      here += num(r.present) + num(r.late);
      marked += num(r.present) + num(r.late) + num(r.absent) + num(r.on_leave);
      total += num(r.students);
    }
    classes = `${rows.filter((r) => num(r.unmarked) === 0 && num(r.students) > 0).length}/${rows.length}`;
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
  }

  const stats: Stat[] = [];
  if (seesFees) {
    const [t] = await tx`select coalesce(sum(amount), 0) as n from public.fee_payments where school_id = ${schoolId} and status = 'success' and paid_on = ${today}`;
    stats.push({ label: "Collected today", value: rupees(num(t.n)), go: "fees" });
    if (session) {
      const [f] = await tx`select * from public.fee_session_summary(${session.id})`.catch(() => []);
      if (f?.due_now != null) stats.push({ label: "Due now", value: short(num(f.due_now)), go: "fees" });
    }
  }
  if (leads && classes) stats.push({ label: "Classes marked", value: classes, go: "attendance" });
  if (session && classroom && weekday !== 7) {
    const slots = await tx`select class, coalesce(section, '') as section, teacher_email from public.timetable_slots
      where school_id = ${schoolId} and session_id = ${session.id} and day_of_week = ${weekday}`;
    let n = slots.filter((s) => `${s.teacher_email ?? ""}`.toLowerCase() === email).length;
    if (n === 0 && mine[0]) n = slots.filter((s) => s.class === mine[0].class && s.section === mine[0].section).length;
    if (n > 0) stats.push({ label: "Periods today", value: `${n}`, go: "timetable" });
  }
  if (classroom) {
    const inbox = await tx`select * from public.staff_inbox(${schoolId})`.catch(() => []);
    stats.push({ label: "Messages waiting", value: `${inbox.filter((t) => num(t.unread) > 0 || num(t.open_requests) > 0).length}`, go: "inbox" });
  }
  return {
    title: m.name,
    ring: marked > 0 && total > 0 ? here / total : null,
    ring_text: marked > 0 ? `${here}/${total}` : "–",
    ring_label: "Present today",
    stats: stats.slice(0, 3),
  };
}

async function parent(tx: Tx, studentId: string, today: string): Promise<Figures | null> {
  const [kid] = await tx`select name from public.students where id = ${studentId}`;
  if (!kid) return null;
  const days = await tx`select * from public.attendance_month(${studentId}, ${today})`.catch(() => []);
  const here = days.filter((d) => d.status === "present" || d.status === "late").length;
  const [due] = await tx`select coalesce(sum(balance), 0) as n from public.fee_invoice_balances
    where student_id = ${studentId} and balance > 0 and (due_date is null or due_date <= ${today})`;
  const exams = await tx`select * from public.child_datesheet(${studentId})`.catch(() => []);
  const next = exams.filter((e) => dayOf(new Date(e.exam_date)) >= today).sort((a, b) => +new Date(a.exam_date) - +new Date(b.exam_date))[0];
  const stats: Stat[] = [{ label: "Fees due", value: num(due.n) > 0 ? rupees(num(due.n)) : "None", go: "fees" }];
  if (next) {
    const d = new Date(next.exam_date);
    stats.push({ label: "Next exam", value: `${next.subject} · ${d.getUTCDate()} ${months[d.getUTCMonth()]}`, go: "datesheet" });
  }
  return {
    title: kid.name,
    ring: days.length ? here / days.length : null,
    ring_text: days.length ? `${here}/${days.length}` : "–", // days present out of days marked
    ring_label: "Present this month",
    stats,
  };
}

// ------------------------------------------------------------------ requests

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
  const claims = JSON.stringify({ sub: row.user_id, role: "authenticated", aud: "authenticated" });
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
