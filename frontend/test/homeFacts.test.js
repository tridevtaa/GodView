import test from "node:test";
import assert from "node:assert/strict";
import * as f from "../src/data/homeFacts.js";

const money = (n) => `₹${n}`;
const names = new Map([["a", "Asha"], ["b", "Bir"], ["c", "Charu"]]);
const lines = (x) => x.rows.map((r) => `${r.label}|${r.value}`);

test("Fees by how long they have waited", () => {
  const x = f.feeAgeing([{ due: 100, since: "2026-12-10" }, { due: 200, since: "2026-11-10" }, { due: 300, since: "2026-10-01" }, { due: 400, since: "2026-06-01" }, { due: 9 }], "2026-12-22", money);
  assert.equal(x.value, "₹900");
  assert.deepEqual(lines(x), ["30 to 60 days|₹200", "60 to 90 days|₹300", "Over 90 days|₹400"]);
  assert.equal(f.feeAgeing([], "2026-12-22", money).value, null);
});

test("Admissions: stages, callbacks and seats", () => {
  const rows = [
    { id: 1, stage: "enquiry", name: "X", follow_up: "2026-12-22", parent_phone: "98" },
    { id: 2, stage: "registered", name: "Y", follow_up: "2026-12-01" },
    { id: 3, stage: "enquiry", name: "Z", follow_up: "2026-12-23" },
    { id: 4, stage: "lost", name: "L", follow_up: "2026-12-01" },
  ];
  assert.deepEqual(lines(f.funnel(rows)), ["Still enquiring|2", "Registered|1", "Admitted|0"]);
  const due = f.callbacks(rows, "2026-12-22");
  assert.equal(due.value, 2);
  assert.deepEqual(due.rows.map((r) => [r.label, r.phone]), [["Y", null], ["X", "98"]]);
  const seats = f.seatsLeft([{ code: "4", seats: 10 }, { code: "5", seats: 5 }, { code: "6" }], new Map([["4", 7], ["5", 6]]), (c) => `Grade ${c}`);
  assert.equal(seats.value, 3);
  assert.deepEqual(lines(seats), ["Grade 5|Full", "Grade 4|3 left"]);
});

test("Attendance cards", () => {
  const abs = ["a", "a", "a", "b", "z", "z", "z"].map((student_id) => ({ student_id }));
  assert.deepEqual(lines(f.oftenAbsent(abs, names)), ["Asha|3 days"]);
  assert.equal(f.absentToday([], names).text, "No absences marked yet");
  assert.equal(f.absentToday([{ student_id: "a", status: "present" }], names).text, "No one absent today");
  assert.equal(f.absentToday([{ student_id: "a", status: "absent" }], names).value, 1);
  assert.equal(f.attendanceTrend({ marked: 100, away: 8, lastMarked: 50, lastAway: 5 }).value, "92%");
  assert.equal(f.attendanceTrend({ marked: 0, away: 0 }).value, null);
});

test("Results cards use the exam marked last", () => {
  const r = (student_id, exam, subject, marks, at) => ({ student_id, exam, subject, marks, max_marks: 100, updated_at: at });
  const rows = [r("a", "UT1", "Hindi", 80, "1"), r("a", "SA1", "Hindi", 60, "2"), r("b", "SA1", "Maths", 30, "2"), r("c", "SA1", "Maths", 90, "2"), r("c", "SA1", "Hindi", null, "3")];
  const cls = { a: "4", b: "5", c: "4" };
  const c = f.classMarks(rows, (id) => cls[id] ?? null);
  assert.equal(`${c.value} ${c.text}`, "60% average in SA1");
  assert.deepEqual(lines(c), ["Highest: 4|75%", "Lowest: 5|30%"]);
  assert.equal(f.subjectMarks(rows).value, "60%");
  assert.deepEqual(lines(f.needSupport(rows, names)), ["Bir|30%", "Asha|60%"]);
  assert.equal(f.needSupport([], names).value, null);
});

test("Class fees and latest payments", () => {
  const x = f.classFees([{ class: "4", billed: 100, collected: 90 }, { class: "5", billed: 100, collected: 20 }, { class: "6", billed: 0, collected: 0 }], (c) => `Grade ${c}`);
  assert.equal(`${x.value} ${x.text}`, "20% collected in Grade 5, the lowest class");
  assert.equal(f.latestPayments([{ id: 1, amount: 5, student: { name: "Asha" } }], money).text, "from Asha, the latest payment");
});

test("Parent cards", () => {
  const base = { closed: null, periods: 6, homework: ["Maths", "Maths"], exams: [], events: [] };
  assert.deepEqual(lines(f.tomorrow(base)), ["Homework due|Maths"]);
  assert.equal(f.tomorrow({ ...base, closed: "Sunday" }).text, "No school tomorrow: Sunday");
  assert.equal(f.tomorrow({ ...base, periods: 0, homework: [] }).text, "Nothing set for tomorrow");
  const q = f.requestStatus([{ id: 1, kind: "leave", subject: "Leave", status: "open" }, { id: 2, kind: "certificate", subject: "TC", status: "rejected" }, { id: 3, kind: "leave", subject: "x", status: "cancelled" }]);
  assert.equal(q.value, 1);
  assert.deepEqual(lines(q), ["Leave|Waiting", "TC|Declined"]);
  assert.equal(f.requestStatus([{ id: 1, kind: "leave", subject: "Leave", status: "approved" }]).text, "No requests waiting");
  const fam = f.familyFees([{ id: "a", name: "Asha" }, { id: "b", name: "Bir" }], [{ student_id: "a", balance: 5, due_date: "2026-12-01" }, { student_id: "b", balance: 7, due_date: "2027-01-01" }], "2026-12-22", money);
  assert.equal(fam.value, "₹5");
});

test("The charts", () => {
  const day = "2026-12-22"; // a Tuesday
  const born = f.birthdays([{ id: "a", name: "Asha", dob: "2016-12-22", klass: "4" }, { id: "b", name: "Bir", dob: "2015-12-24", klass: "5" }], day);
  assert.deepEqual(born, { today: true, text: "Birthday today", lead: ["a"], soon: [{ id: "b", day: "Thu" }] });
  const next = f.birthdays([{ id: "c", name: "Cyrus", dob: "2016-12-24" }, { id: "b", name: "Bir", dob: "2015-12-24" }, { id: "z", name: "Zoya", dob: "2015-12-29" }], day);
  assert.deepEqual(next, { today: false, text: "2 birthdays on Thursday", lead: ["b", "c"], soon: [] });
  assert.equal(f.birthdays([{ id: "n", name: "No date", dob: null }], day).text, "No birthdays in the next 7 days");
  const hw = f.homeworkDue([{ id: 1, due_date: "2026-12-23", label: "Maths", klass: "4" }], day);
  assert.equal(hw.value, 1);
  assert.equal(hw.art.values[1], 1);
  const papers = f.papersPending([{ id: 1, label: "Maths", entered: 5, total: 20 }, { id: 2, label: "Hindi", entered: 15, total: 20 }]);
  assert.equal(papers.art.share, 0.5);
  assert.equal(papers.rows[0].share, 0.25);
  assert.equal(f.papersPending([]).art.kind, "done");
  const gone = f.missing([{ key: "p", label: "Photo", count: 5 }, { key: "n", label: "Phone", count: 10 }, { key: "b", label: "Birth", count: 0 }], 10, "missing", "Complete");
  assert.equal(gone.value, 15);
  assert.equal(gone.rows[0].label, "Phone");
  assert.equal(gone.art.share, 0.5);
  assert.deepEqual(lines(f.paidToday([["UPI", 300], ["Cash", 100]], money)), ["Cash|₹100"]);
  assert.equal(f.staffIn(2, 4).art.tone, "mid");
  assert.equal(f.absentToday([{ student_id: "a", status: "absent" }, { student_id: "b", status: "present" }], names).text, "absent of 2 marked today");
});
