import test from "node:test";
import assert from "node:assert/strict";
import { activityFor, decisions } from "../src/data/aiDesk.js";

const person = { role: "transport", name: "Dev" };
const rule = { role: person.role, on: true, job: "stops", at: "10:30", days: "school" };
const report = { role: person.role, figures: [{ k: "stops", n: 27, of: 42 }] };

test("chats, approvals, failed automations and mail have distinct, stable destinations", () => {
  const jobs = [{ job: "fees", count: 3, rupees: 49000 }, { job: "unknown" }];
  const mail = [{ id: "1", role: "accountant" }, { id: "2" }, { id: "3", kind: "junk" }];
  const a = decisions(jobs, [{ id: "1", name: "R" }], mail, [rule, { ...rule, problem: true }], true);
  assert.deepEqual(a.map((r) => r.id), ["chat:1", "auto:stops", "job:fees", "mail:1", "sort"]);
  assert.match(a[2].sub, /49,000/);
  assert.equal(decisions([{ ...jobs[0], count: 1 }], [], [], [], false)[0].id, a[2].id);
  assert.deepEqual(decisions([], [], [{ kind: "junk" }], [], false), []);
});

test("activity distinguishes scheduled rules, pending sends and measured coverage", () => {
  const idle = activityFor(person, [], [], []);
  assert.equal(idle.status, "On staff");
  assert.equal(idle.metric, undefined);
  assert.equal(activityFor(person, [report], [], []).title, "Bus stops assigned");
  assert.equal(activityFor(person, [report], [rule], []).status, "10:30 am on school days");
  const recent = [{ role: person.role, ours: true, state: "queued" }, { role: "hr", ours: true, state: "sending" }];
  const active = activityFor(person, [report], [rule], recent);
  assert.equal(active.sending, 1);
  assert.equal(active.metric.n, 27);
  assert.equal(activityFor(person, [], [{ ...rule, problem: true }], []).scheduled, undefined);
});
