import test from "node:test";
import assert from "node:assert/strict";
import { upiLink, feeNote } from "../src/data/upi.js";

const data = { upiId: " demo@bank ", name: " A & B ", amount: 7360.25 };
test("UPI QR carries the payable amount, payee and student note", () => {
  const link = upiLink({ ...data, note: feeNote({ admission_no: "A/102" }), merchantCode: "1234" });
  const params = new URL(link).searchParams;
  assert.equal(params.get("pa"), "demo@bank");
  assert.equal(params.get("pn"), "A & B");
  assert.equal(params.get("am"), "7360.25");
  assert.equal(params.get("mc"), "1234");
  assert.equal(params.get("cu"), "INR");
  assert.match(params.get("tr"), /^GV[a-f0-9]{20}$/);
  assert.equal(params.get("tn"), "GVFA102");
  assert.equal(new URL(link).protocol, "upi:");
});
test("Each request has a fresh reference and no invented merchant code", () => {
  const a = new URL(upiLink(data)).searchParams;
  const b = new URL(upiLink({ ...data, merchantCode: "0000" })).searchParams;
  assert.notEqual(a.get("tr"), b.get("tr"));
  assert.ok(!a.has("mc") && !b.has("mc"));
});
