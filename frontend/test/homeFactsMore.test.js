import test from "node:test";
import assert from "node:assert/strict";
import * as f from "../src/data/homeFactsMore.js";

// The same cases as mobile/test/home_facts_more_test.dart
const money = (n) => `₹${n}`;
const day = "2026-12-22"; // a Tuesday
const names = new Map([["a", "Asha"], ["b", "Bir"], ["c", "Charu"]]);
const lines = (x) => x.rows.map((r) => `${r.label}|${r.value}`);
const says = (x) => `${x.value ?? "none"}: ${x.text}`;

test("Fees: due soon, cancelled, transport, concessions, the month, receipts", () => {
  const due = f.dueSoon([{ balance: 5, due_date: "2026-12-22" }, { balance: 10, due_date: "2026-12-29" }, { balance: 20, due_date: "2026-12-30" }, { balance: 40, due_date: "2027-01-21" }, { balance: 80, due_date: "2027-01-22" }], day, money);
  assert.equal(says(due), "₹70: due in the next 30 days");
  assert.deepEqual(due.art.values, [10, 20, 0, 40]);
  assert.deepEqual(lines(due), ["Next 7 days|₹10"]);
  assert.equal(says(f.cancelledPayments([{ id: 1, amount: "50", cancel_reason: "Twice", student: { name: "Asha" } }], money)), "₹50: in 1 cancelled payment, last 30 days");
  assert.equal(f.cancelledPayments([], money).art.kind, "done");
  const bus = f.transportDues([{ student_id: "a", balance: 5, due_date: day }, { student_id: "a", balance: 6 }, { student_id: "b", balance: 9, due_date: "2027-01-01" }], day, money);
  assert.equal(says(bus), "₹11: transport fees due from 1 student");
  assert.deepEqual(lines(bus), ["Due later|₹9"]);
  const cut = f.concessions([{ student_id: "a", concession: 10, head: { name: "Tuition" } }, { student_id: "a", concession: 5, head: { name: "Bus" } }, { student_id: "b", concession: 10, head: { name: "Tuition" } }], money);
  assert.equal(says(cut), "₹25: in concessions to 2 students");
  assert.deepEqual(lines(cut), ["Tuition|₹20", "Bus|₹5"]);
  const month = f.feeDays([0, 5, 0, 9], "2026-12-04", money);
  assert.equal(says(month), "2: days with fees this month");
  assert.equal(month.art.lead, 1); // 1 December 2026 is a Tuesday
  assert.deepEqual(lines(month), ["Best day: 4 Dec|₹9"]);
  const paid = f.receipts([{ id: 1, amount: 3, paid_on: "2026-12-01" }, { id: 2, amount: 2, paid_on: "2026-11-01" }], money);
  assert.equal(says(paid), "₹3: paid on 1 Dec");
  assert.deepEqual(paid.art.values, [2, 3]);
});

test("People and buses", () => {
  const st = f.strength([{ joined: "2026-05-01", active: true }, { joined: "2026-06-01", active: true }, { joined: "2020-01-01", active: true }, { joined: "2026-05-01", active: false }], "2026-04-01");
  assert.equal(says(st), "+1: students, net this session");
  assert.deepEqual(lines(st), ["Joined|2", "Left or inactive|1"]);
  const late = f.punctual([{ day, name: "Asha", late: true }, { day: "2026-12-21", name: "Asha", late: true }, { day, name: "Bir", late: false }], day);
  assert.equal(says(late), "2: late arrivals in 7 days");
  assert.deepEqual(late.art.values, [0, 0, 0, 0, 0, 1, 1]);
  assert.equal(says(f.punctual([], day)), "none: No check-ins in 7 days");
  const fl = f.fleet([{ id: "x", seats: 2, puc_until: "2027-01-21" }, { id: "old", status: "retired", puc_until: "2020-01-01" }], [{ name: "R1", bus_id: "x" }, { name: "R2", bus_id: "old" }], new Map([["R1", 3]]), day);
  assert.equal(says(fl), "3: things to fix in transport");
  assert.deepEqual(lines(fl), ["Routes with no bus|1", "Over capacity|1", "Papers ending in 30 days|1"]);
  assert.equal(says(f.fleet([{ id: "x" }], [{ name: "R1", bus_id: "x" }], new Map(), day)), "none: Buses and routes are in order");
});

test("Child's bus and the next holiday", () => {
  const bus = f.childBus({ uses_bus: true, route: "R1", stop: "Model Town", pickup_at: "07:05:00", drop_at: "14:40:00", bus: "PB 1" });
  assert.equal(says(bus), "7:05 am: pickup at Model Town");
  assert.deepEqual(lines(bus), ["Route|R1", "Bus|PB 1", "Back home|2:40 pm"]);
  assert.equal(says(f.childBus({ uses_bus: true, route: "R1" })), "R1: is the bus route");
  assert.equal(f.childBus(null).value, null);
  const off = f.nextHoliday([{ title: "Break", start: "2026-12-24", end: "2026-12-26" }, { title: "Old", start: "2026-12-01" }], day);
  assert.equal(says(off), "In 2 days: Break");
  assert.deepEqual(lines(off), ["From|24 Dec", "School opens|28 Dec"]);
});

test("Front office", () => {
  const cert = f.certificates([{ id: 1, student_id: "a", kind: "slc", issued_on: "2026-12-20" }, { id: 2, student_id: "z", kind: "slc", issued_on: "2026-12-10", cancelled_at: "x" }, { id: 3, student_id: "b", kind: "slc", issued_on: "2026-10-10" }], day, names, () => "Leaving");
  assert.equal(says(cert), "1: certificate issued in 30 days");
  assert.deepEqual(lines(cert), ["Asha|Leaving", "Former student|Cancelled"]);
  const adm = f.recentlyAdmitted([{ id: 1, stage: "admitted", name: "Zoya", admitted_on: day }, { id: 2, stage: "admitted", name: "Old", admitted_on: "2026-11-01" }, { id: 3, stage: "admitted", name: "Ira", admitted_on: "2026-11-25" }], day);
  assert.equal(says(adm), "2: admitted in 4 weeks");
  assert.deepEqual(adm.art.values, [1, 0, 0, 1]);
  const exam = f.admissionTests([{ id: 1, stage: "registered", name: "Ira", test_on: "2026-12-23" }, { id: 2, stage: "registered", name: "Done", test_on: "2026-12-23", test_result: "Pass" }], day);
  assert.equal(says(exam), "1: admission test coming up");
  assert.deepEqual(lines(exam), ["Ira|Tomorrow"]);
  assert.equal(says(f.onCampus([{ id: 1, name: "Sethi", purpose: "Fees", in_at: "x" }, { id: 2, name: "Gill", out_at: "x" }])), "1: on campus, of 2 visitors");
  assert.equal(says(f.onCampus([{ id: 2, out_at: "x" }])), "none: The one visitor has left");
});

test("Classroom", () => {
  const work = f.teaching({ homework: [3, 4], attendance: [2, 4], marks: [0, 0] });
  assert.equal(says(work), "3 of 4: classes given homework this week");
  assert.deepEqual(lines(work), ["Attendance marked today|2/4"]);
  assert.equal(says(f.examsAhead([{ id: 1, exam_name: "Annual", subject: "Maths", exam_date: "2026-12-24", klass: "4" }, { id: 2, exam_name: "Half", subject: "x", exam_date: "2026-12-01", klass: "4" }], day)), "In 2 days: Annual, 1 paper ahead");
  const r = (student_id, exam, marks, updated_at, subject = "Maths") => ({ student_id, exam, subject, marks, max_marks: 100, updated_at });
  const results = [r("a", "One", 50, "1"), r("b", "One", 50, "1"), r("a", "Two", 90, "2"), r("b", "Two", 30, "2"), r("c", "Two", 80, "2")];
  const spread = f.markSpread(results, names);
  assert.equal(says(spread), "2: of 3 over 80% in Two");
  assert.deepEqual(spread.art.values, [1, 0, 0, 2]);
  const up = f.improvement(results, names);
  assert.equal(says(up), "+10%: since the last exam");
  assert.deepEqual(lines(up), ["Two|60%", "One|50%"]);
  assert.equal(f.improvement(results.slice(0, 2), names).value, null);
  const week = f.weekPeriods([{ day_of_week: 1 }, { day_of_week: 2 }, { day_of_week: 2 }], 2);
  assert.equal(says(week), "3: periods a week");
  assert.deepEqual([week.art.values, week.art.on], [[1, 2, 0, 0, 0, 0], 1]);
  const hw = f.handedIn([{ id: 1, label: "Maths", klass: "4", done: 3, late: 1, total: 5 }]);
  assert.equal(says(hw), "4 of 5: handed in, due this week");
  const syl = f.syllabusDone([{ class: "4", section: "A", subject: "Hindi", units: 4, done: 4 }, { class: "4", section: "A", subject: "Maths", units: 4, done: 1 }], (c, s) => c + s);
  assert.equal(says(syl), "63%: of the syllabus done");
  assert.deepEqual(lines(syl), ["Maths · 4A|1/4", "Hindi · 4A|4/4"]);
});

test("Awards and schools", () => {
  const rows = [{ id: 1, student_id: "a", title: "Relay", category: "sports", won_on: "2026-12-01" }, { id: 2, student_id: "gone", title: "Quiz", category: "academic", won_on: "2026-11-01" }];
  assert.deepEqual(lines(f.awards(rows, names)), ["Asha: Relay|1 Dec"]);
  assert.equal(says(f.awards(rows)), "2: awards this session");
  const both = f.schoolsBeside([{ school_id: 1, name: "A", students: 10, marked: 10, present: 9, billed: 100, collected: 60 }, { school_id: 2, name: "B", students: 5, marked: 0, present: 0, billed: 0, collected: 0 }]);
  assert.equal(says(both), "15: students in 2 schools");
  assert.deepEqual(lines(both), ["A|90% in · 60% fees", "B|5"]);
});
