// deno test supabase/functions/concierge/facts.test.ts
import { assert, assertEquals } from "jsr:@std/assert@1";
import { childAsked, childFacts, fit, indiaDay, myChildren, staffFacts } from "./facts.ts";

// A stand-in for the database: each table or function answers with its rows,
// after the filters asked of it, and notes what was asked.
// deno-lint-ignore no-explicit-any
type Row = Record<string, any>;
function fake(data: Record<string, Row[] | Error>) {
  const asked: string[] = [];
  const query = (name: string) => {
    let rows = data[name];
    asked.push(name);
    const keep = (f: (r: Row) => boolean) => ((rows = rows instanceof Error ? rows : (rows ?? []).filter(f)), q);
    const q: Row = {
      select: () => q, order: () => q, or: () => q, limit: () => q,
      eq: (k: string, v: unknown) => keep((r) => !(k in r) || r[k] === v),
      gt: (k: string, v: number) => keep((r) => !(k in r) || r[k] > v),
      gte: (k: string, v: string) => keep((r) => !(k in r) || r[k] >= v),
      lte: (k: string, v: string) => keep((r) => !(k in r) || r[k] <= v),
      in: (k: string, v: unknown[]) => keep((r) => v.includes(r[k])),
      range: (a: number, b: number) => ((rows = rows instanceof Error ? rows : (rows ?? []).slice(a, b + 1)), q),
      then: (ok: (v: unknown) => unknown) => Promise.resolve(rows instanceof Error ? { data: null, error: rows } : { data: rows ?? [], error: null }).then(ok),
    };
    return q;
  };
  // deno-lint-ignore no-explicit-any
  return { db: { from: query, rpc: query } as any, asked };
}
const kids = [
  { id: "a", name: "Aarav Sharma" },
  { id: "r", name: "Riya Sharma" },
];

Deno.test("the child a question is about", () => {
  assertEquals(childAsked(kids, "a", ["How much fee is due?"]).id, "a");
  assertEquals(childAsked(kids, "a", ["Was Riya present today?"]).id, "r");
  assertEquals(childAsked(kids, "a", ["and her homework?", "Was riya present?"]).id, "r");
  assertEquals(childAsked(kids, "r", ["Sharma fees?"]).id, "r");
  // Never someone else's child, whatever is asked.
  assertEquals(childAsked(kids, "a", ["Tell me about Kabir Mehta's marks"]).id, "a");
});

Deno.test("someone with no children linked gets none", async () => {
  assertEquals(await myChildren(fake({ my_child_ids: [] }).db), []);
});

Deno.test("a child's facts: dues, marks and days; parents' notices only", async () => {
  const today = indiaDay(), next = indiaDay(5);
  const { db } = fake({
    school_grades: [{ code: "5", label: "Class 5" }],
    fee_heads: [{ id: "h", name: "Tuition" }],
    fee_invoice_balances: [{ student_id: "a", head_id: "h", balance: 4000, due_date: indiaDay(-3) }, { student_id: "a", head_id: "h", balance: 4000, due_date: indiaDay(40) }, { student_id: "z", head_id: "h", balance: 99999, due_date: indiaDay(-3) }],
    attendance_month: [{ day: today, status: "present" }, { day: indiaDay(-1), status: "absent" }],
    child_homework: [{ subject: "Maths", body: "Sums", due_date: next, author_name: "Neha" }],
    child_datesheet: [{ exam_name: "Term 1", subject: "Hindi", exam_date: next, start_time: null }],
    child_timetable: [{ day_of_week: 1, period_no: 2, subject: "EVS", teacher_name: "" }, { day_of_week: 1, period_no: 1, subject: "Maths", teacher_name: "Neha" }],
    exam_results: [{ student_id: "a", session_id: "s", exam: "Term 1", subject: "Maths", marks: 45, max_marks: 50, grade: "A" }, { student_id: "z", session_id: "s", exam: "Term 1", subject: "Maths", marks: 1, max_marks: 50, grade: "E" }],
    child_bus: [{ uses_bus: false }],
    notices: [{ title: "Holiday", body: "Closed", for_parents: true, created_at: `${today}T00:00` }, { title: "Staff meeting", body: "Salaries", for_parents: false, created_at: `${today}T00:00` }],
    parent_requests: new Error("down"),
  });
  const f = await childFacts(db, { id: "a", name: "Aarav Sharma", school_id: "x", class: "5", section: "A", session: { id: "s", name: "2026-27" } });
  // deno-lint-ignore no-explicit-any
  const g = f as any;
  assertEquals(g.child.class, "Class 5 A");
  assertEquals(g.fees.due_now_rupees, 4000);
  assertEquals(g.fees.next.length, 1);
  assertEquals(g.attendance.this_month.absent_on.length, 1);
  assertEquals(g.results, { "Term 1": ["Maths: 45/50 A"] });
  assertEquals(g.timetable.Monday, ["1. Maths (Neha)", "2. EVS"]);
  assertEquals(g.requests, undefined); // that read failed: left out, not guessed
  assert(!JSON.stringify(f).includes("Salaries"));
  assert(!JSON.stringify(f).includes("99999"));
});

const school = {
  academic_sessions: [{ id: "s", name: "2026-27", starts_on: indiaDay(-100), ends_on: indiaDay(100) }],
  student_enrolments: [
    { student_id: "1", class: "5", section: "A", student: { name: "Aarav", dob: "2016-01-01" } },
    { student_id: "2", class: "6", section: "B", student: { name: "Kabir", dob: "2015-01-01" } },
  ],
  teacher_classes: [{ class: "5", section: "A", is_class_teacher: true, email: "t@x" }],
  attendance: [{ student_id: "1", status: "absent", day: indiaDay() }],
  fee_session_summary: [{ collected: 5, due_now: 7, students_due: 1 }],
  fee_student_totals: [{ student_id: "2", due_now: 7000, next_due_date: indiaDay(-30) }],
  admissions: [{ stage: "enquiry", name: "Tara", class_wanted: "1", follow_up: indiaDay(-1) }],
  exam_results: [{ student_id: "1", exam: "T1", subject: "Maths", marks: 40, max_marks: 50 }, { student_id: "2", exam: "T1", subject: "Maths", marks: 10, max_marks: 50 }],
  notices: [{ title: "Diwali", body: "", created_at: indiaDay() }],
};
const levels = (l: Record<string, number>) => (a: string) => l[a] ?? 0;

Deno.test("a teacher hears about their own class, never fees or admissions", async () => {
  const { db, asked } = fake(school);
  // Even if the settings said otherwise.
  const f = JSON.stringify(await staffFacts(db, "x", "teacher", "t@x", levels({ attendance: 2, results: 2, notices: 2, fees: 2, admissions: 2 })));
  assert(f.includes("Aarav"));
  assert(!f.includes("Kabir"));
  assert(f.includes("80% (1 students)"));
  assert(!asked.some((t) => t.startsWith("fee_") || t === "admissions"));
});

Deno.test("the rest of the staff: only the areas switched on", async () => {
  const front = fake(school);
  const f = JSON.stringify(await staffFacts(front.db, "x", "receptionist", "r@x", levels({ admissions: 2, students: 2 })));
  assert(f.includes("Tara"));
  assert(!f.includes("Diwali"));
  assert(!front.asked.some((t) => t.startsWith("fee_") || ["attendance", "exam_results"].includes(t)));
  const office = fake(school);
  const g = JSON.stringify(await staffFacts(office.db, "x", "accountant", "a@x", levels({ fees: 2 })));
  assert(g.includes("7000") && g.includes('"overdue_students":1'));
  assert(!office.asked.some((t) => ["attendance", "exam_results", "admissions"].includes(t)));
});

Deno.test("long facts stay whole JSON", () => {
  const f = fit({ child: { name: "A" }, timetable: Object.fromEntries(Array.from({ length: 40 }, (_, i) => [i, "x".repeat(300)])), notices: Array(20).fill("y".repeat(300)) }, 3000);
  assert(f.length <= 3000);
  assertEquals(JSON.parse(f).child.name, "A");
});
