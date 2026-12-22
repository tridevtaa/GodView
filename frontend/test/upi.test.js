import test from "node:test";
import assert from "node:assert/strict";
import { apps, upiLink, providerLink } from "../src/data/upi.js";

const data = { upiId: " demo@bank ", name: " A & B ", amount: 7360.25 };
test("UPI fields survive all four Android and iOS routes", () => {
  const link = upiLink({ ...data, merchantCode: "1234" });
  const params = new URL(link).searchParams;
  assert.equal(params.get("pa"), "demo@bank");
  assert.equal(params.get("pn"), "A & B");
  assert.equal(params.get("am"), "7360.25");
  assert.equal(params.get("mc"), "1234");
  assert.equal(params.get("cu"), "INR");
  assert.match(params.get("tr"), /^GV[a-f0-9]{20}$/);
  for (const android of [true, false]) {
    for (const app of [...apps, null]) {
      const uri = new URL(providerLink(link, android, app));
      assert.equal(uri.search, new URL(link).search);
      if (android && app) assert.equal(uri.hash, "#Intent;scheme=upi;package=" + app[1] + ";end");
      if (!app) assert.equal(uri.protocol, "upi:");
    }
  }
  assert.ok(providerLink(link, false, apps[0]).startsWith("gpay://upi/pay?"));
});
test("Each request has a fresh reference and no invented merchant code", () => {
  const a = new URL(upiLink(data)).searchParams;
  const b = new URL(upiLink({ ...data, merchantCode: "0000" })).searchParams;
  assert.notEqual(a.get("tr"), b.get("tr"));
  assert.ok(!a.has("mc") && !b.has("mc"));
});
