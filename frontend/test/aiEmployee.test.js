import test from "node:test";
import assert from "node:assert/strict";
import { AI_JOBS, AI_ROLES, AI_WATCH, canvassRows, nextClip } from "../src/data/aiEmployee.js";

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

test("a canvassing list is read however it is written", () => {
  const { rows, bad } = canvassRows("Name, Phone, Class\nSunita Rani, 98765 43210, Nursery\nRakesh Kumar 9812345678\n+91-90000 11111\nNo Number Here\n\nLKG;Asha;09876501234");
  assert.deepEqual(rows, [
    { name: "Sunita Rani", phone: "9876543210", class: "Nursery" },
    { name: "Rakesh Kumar", phone: "9812345678", class: "" },
    { name: "", phone: "9000011111", class: "" },
    { name: "Asha", phone: "9876501234", class: "LKG" },
  ]);
  assert.equal(bad, 1);
  assert.deepEqual(canvassRows([["S.No", "Name", "Mobile"], [1, "Preeti Devi", 9876512345, null, 4], []]).rows, [{ name: "Preeti Devi", phone: "9876512345", class: "4" }]);
});

test("every duty has its words and picture", () => {
  for (const { does } of Object.values(AI_ROLES)) for (const job of Object.keys(does)) assert.ok((AI_JOBS[job] ?? AI_WATCH[job])?.pic, job);
});
