import test from "node:test";
import assert from "node:assert/strict";
import { leftOnReceipt } from "../src/data/feeDues.js";

const dues = [
  { id: "a", amount: 5000, balance: 3000 },
  { id: "b", amount: 1000, balance: 0 },
  { id: "c", amount: 900, balance: 900 },
];
const pay = (ids, status = "success") => ({ status, allocations: ids.map((invoice_id) => ({ invoice_id, amount: 1 })) });

test("a receipt says what is left on its own fees only", () => {
  assert.equal(leftOnReceipt(pay(["a", "b"]), dues), 3000);
  assert.equal(leftOnReceipt(pay(["b"]), dues), 0);
  assert.equal(leftOnReceipt(pay(["a"], "cancelled"), dues), 0);
  assert.equal(leftOnReceipt({ status: "success" }, dues), 0);
  assert.equal(leftOnReceipt(pay(["registration"]), [{ id: "registration" }]), 0);
});
