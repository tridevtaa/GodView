import test from "node:test";
import assert from "node:assert/strict";
import { SIZE, cellOf, frameAt, leaveAt, newPeek } from "../src/data/demiPeek.js";

const hello = { x: -5, last: 67, stay: 1000, top: 300 };

test("Demi comes in from off the screen, never shows the cut side, and goes", () => {
  assert.equal(Math.round(frameAt(hello, 0).x), -SIZE.width);
  for (let ms = 0; ms < 6000; ms += 8) {
    const p = frameAt(hello, ms);
    if (!p) return assert.ok(ms > 4200 && ms < 4500);
    assert.ok(p.x <= 0 && p.x >= -SIZE.width - 0.01, `x ${p.x} at ${ms}`);
    assert.ok(p.frame >= 0 && p.frame < 80);
  }
  assert.fail("never left");
});

test("a touch sends Demi off at once", () => {
  const left = leaveAt(hello, 900);
  assert.equal(left, 900);
  assert.equal(frameAt(hello, 910, { left }).frame, 68);
  assert.equal(frameAt(hello, 1401, { left }), null);
  assert.equal(leaveAt(hello, 99999), (67 / 24) * 1000 + 1000);
});

test("with reduced motion Demi doesn't move", () => {
  assert.deepEqual(frameAt(hello, 10, { still: true }), { frame: 67, x: -5 });
  assert.equal(frameAt(hello, 5000, { still: true }), null);
});

test("where: within the page, clear of the bars", () => {
  for (const c of [0, 0.2, 0.5, 0.999]) {
    const p = newPeek(844, () => c);
    assert.ok(p.top >= 253 && p.top + SIZE.height <= 844 - 190 + 1);
    assert.equal(p.last, c < 1 / 3 ? 22 : 67);
  }
  assert.ok(newPeek(300, () => 1).top >= 90); // a tiny window
  assert.deepEqual(cellOf(67), [7, 6]);
});
