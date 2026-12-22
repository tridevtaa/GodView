import test from "node:test";
import assert from "node:assert/strict";
import { familyGrades, parentAgenda, parentDestination } from "../src/data/parentHome.js";

test("grades are scoped to the school, including when one request fails", async () => {
  const kids = ["a", "a", "b", "c"].map((school_id) => ({ school_id, class: "1" }));
  const calls = [];
  const result = await familyGrades(kids, async (id) => {
    calls.push(id);
    if (id === "c") throw Error("offline");
    return [{ code: "1", label: id === "a" ? "First" : "Year 1" }];
  });
  assert.deepEqual(calls, ["a", "b", "c"]);
  assert.deepEqual(result.map((k) => k.gradeLabel), ["First", "First", "Year 1", "Grade 1"]);
});

test("notifications only open linked children and known sections", () => {
  const kids = [{ id: "a" }, { id: "b" }];
  assert.deepEqual(parentDestination({ notice: "n", child: "b" }, kids), { id: "b", tab: "notices" });
  assert.deepEqual(parentDestination({ thread: "a" }, kids), { id: "a", tab: "inbox" });
  assert.equal(parentDestination({ thread: "x" }, kids), null);
  assert.equal(parentDestination({ go: "unknown" }, kids), null);
});

test("agenda orders active and upcoming items and excludes staff-only and past entries", () => {
  const items = parentAgenda("2026-12-22",
    [{ due_date: "2026-12-23", subject: "Maths" }, { due_date: "2026-12-18" }, {}],
    [{ exam_date: "2026-12-24", subject: "Science" }],
    [
      { title: "Games", start: "2026-12-20", end: "2026-12-22" },
      { title: "Private", start: "2026-12-24", forParents: false },
      { title: "Break", start: "2026-12-25", source: "notice" },
    ]);
  assert.deepEqual(items.map((i) => i.tab), ["calendar", "homework", "datesheet", "notices"]);
  assert.equal(items[0].date, "2026-12-22");
});

import { attendanceRate, parentMessages } from "../src/data/parentHome.js";

test("attendance distinguishes missing days from a zero attendance rate", () => {
  assert.equal(attendanceRate([]), null);
  assert.equal(attendanceRate(false), null);
  assert.equal(attendanceRate([{ status: "absent" }]), 0);
  assert.equal(attendanceRate(["late", "absent", "leave", "present"].map((status) => ({ status }))), 50);
});

test("message search and request filtering combine without modifying the conversation", () => {
  const items = [{ type: "message", body: "Medical note" }, { type: "request", subject: "Medical leave", status: "approved" }];
  assert.equal(parentMessages(items, " MEDICAL ", false).length, 2);
  assert.deepEqual(parentMessages(items, "medical", true), [items[1]]);
  assert.deepEqual(parentMessages(items, "Approved", true), [items[1]]);
  assert.deepEqual(parentMessages(items, "maths", false), []);
  assert.equal(items.length, 2);
});
