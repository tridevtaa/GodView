import test from "node:test";
import assert from "node:assert/strict";
import { nextClip } from "../src/data/aiEmployee.js";

test("a person's clips never repeat back to back, and all get a turn", () => {
  for (const count of [2, 3, 4]) {
    const seen = new Set();
    let n = 0;
    for (let i = 0; i < 400; i++) {
      const next = nextClip(n, count);
      assert.ok(next >= 1 && next <= count && next !== n);
      seen.add((n = next));
    }
    assert.equal(seen.size, count);
  }
  assert.equal(nextClip(1, 1), 1);
});
