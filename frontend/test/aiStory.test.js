import test from "node:test";
import assert from "node:assert/strict";
import { figureOf, slidesOf, whenOf } from "../src/data/aiStory.js";

const row = (role, figures, rest = {}) => ({ role, figures: Object.entries(figures).map(([k, v]) => (Array.isArray(v) ? { k, n: v[0], of: v[1] } : { k, n: v })), ...rest });
const said = (r) => slidesOf(r).map((s) => s.say.replace("{n}", figureOf(s, s.n)));

test("nothing to see, nothing told", () => {
  assert.deepEqual(slidesOf(undefined), []);
  assert.deepEqual(slidesOf({ role: "hr", figures: [] }), []);
  assert.deepEqual(slidesOf(row("someone-new", { a: 1 })), []);
  assert.deepEqual(slidesOf(row("accountant", { collected: 0, overdue: 0, clear: [0, 0] }, { week: [] })), []);
});

test("yesterday's money, else the week's", () => {
  const week = (...n) => ({ week: n.map((x, i) => ({ day: `2027-01-0${i + 1}`, n: x })) });
  assert.equal(said(row("accountant", { clear: [1, 1] }, week(0, 0, 0, 0, 0, 42000, 500)))[0], "₹42,000 came in yesterday");
  assert.equal(said(row("accountant", { clear: [1, 1] }, week(1000, 0, 0, 0, 0, 0, 500)))[0], "₹1,500 came in this week");
});

test("one and many", () => {
  const ends = [{ bus: "1", paper: "Permit", until: "2027-01-09" }];
  assert.equal(said(row("transport", { riders: [41, 40], buses: [1, 1] }, { ends, ending: 1 }))[0], "1 bus paper needs renewing");
  assert.equal(said(row("transport", { riders: [41, 40] }, { ends: [], ending: 0 }))[0], "41 children for 40 bus seats");
  assert.equal(said(row("receptionist", { answered: [9, 10] }, { waiting: 1 }))[0], "1 parent is waiting for an answer");
  assert.equal(said(row("receptionist", { answered: [999, 1000] }, { waiting: 0 }))[0], "99% of parents hear back within a day");
});

test("a figure wins over a count of the same name", () => {
  const sales = slidesOf(row("sales", { families: [248, 248], keen: [96, 248], registered: [41, 248], admitted: [28, 248] }, { keen: 9, called: 24 }));
  assert.deepEqual(sales[0].data.steps.map((s) => s[1]), [248, 96, 41, 28]);
  const office = slidesOf(row("office", { documents: [3, 4], papers: [1, 2] }, { papers: [{ id: 1, name: "Affiliation", until: "2027-02-01" }], circulars: [] }));
  assert.equal(office[0].data.ends[0].name, "Affiliation");
});

test("when", () => {
  const now = new Date("2027-01-01T08:00");
  assert.equal(whenOf("2027-01-01", now), "today");
  assert.equal(whenOf("2026-12-31", now), "yesterday");
  assert.equal(whenOf("2026-12-28", now), "on Monday");
});
