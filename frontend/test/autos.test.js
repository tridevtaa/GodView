import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { AI_JOBS, AI_ROLES } from "../src/data/aiEmployee.js";
import { clock, nowOf, ruleOf, times } from "../src/data/autos.js";

test("times of day", () => {
  assert.deepEqual(["08:00", "09:30", "12:00", "15:30"].map(clock), ["8 am", "9:30 am", "12 pm", "3:30 pm"]);
  assert.deepEqual(times("09:30", "11:00"), ["09:30", "10:00", "10:30", "11:00"]);
});

test("when it goes, in a line", () => {
  assert.equal(ruleOf({ at: "10:00", after: 1, afters: [1], every: 7, everys: [7] }), "10 am, from 1 day late, then every 7 days");
  assert.equal(ruleOf({ at: "10:00", after: 5, afters: [5] }), "10 am, 5 days before");
  assert.equal(ruleOf({ at: "11:30", days: "school" }), "11:30 am on school days");
});

test("who it is about now", () => {
  const a = { after: 15, found: { 3: { count: 2 }, 15: { count: 1 } } };
  assert.equal(nowOf(a).count, 1);
  assert.equal(nowOf(a, 3).count, 2);
  assert.equal(nowOf({ now: { count: 4 } }).count, 4);
});

// The database decides which jobs can go by themselves; each needs its words here
test("every job that can has its words", () => {
  const sql = readFileSync(new URL("../../supabase/migrations/20270102200000_ai_automations.sql", import.meta.url), "utf8");
  const jobs = [...sql.split("function public.ai_auto_jobs()")[1].split("$$;")[0].matchAll(/\('(\w+)', (?:time )?'/g)].map((m) => m[1]);
  assert.ok(jobs.length > 15);
  for (const job of jobs) {
    assert.ok(AI_JOBS[job]?.line({ count: 2, rupees: 10 }), job);
    assert.ok(Object.values(AI_ROLES).some((r) => r.does[job]), job);
  }
});
