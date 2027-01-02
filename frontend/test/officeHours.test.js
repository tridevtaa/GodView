import assert from "node:assert/strict";
import test from "node:test";
import { hoursText, readHours } from "../src/data/officeHours.js";

const again = (t) => {
  const r = readHours(t);
  return r && hoursText(r);
};

test("what schools typed before is understood", () => {
  for (const t of ["Mon to Sat, 8.30am till 2pm", "Mon\u2013Sat, 8:30 am \u2013 2:00 pm", "Monday - Saturday 8:30 AM to 2 PM", "Mon to Sat: 8.30 a.m. to 2 p.m."]) assert.equal(again(t), "Mon to Sat, 8:30 am to 2:00 pm", t);
  assert.equal(again("Daily 9am to 12pm"), "Every day, 9:00 am to 12:00 pm");
});

test("every choice of days reads back the same", () => {
  for (let n = 1; n < 128; n++) {
    const h = { days: Array.from({ length: 7 }, (_, i) => Boolean(n & (1 << i))), from: 510, to: 735 };
    assert.deepEqual(readHours(hoursText(h)), h, hoursText(h));
    assert.ok(hoursText(h).length <= 120);
  }
});

test("anything more is left as it was written", () => {
  for (const t of ["", null, "8 to 2", "Mon to Sat", "Mon to Fri 8am to 2pm, Sat 8am to 12pm", "Mon to Sat, 8am to 2pm, closed on second Saturday", "Mon to Sat, 2pm to 8am", "Mon to Sat, 13pm to 14pm", "By appointment"]) assert.equal(readHours(t), null, String(t));
  assert.equal(hoursText({ days: Array(7).fill(false), from: 480, to: 840 }), "");
});
