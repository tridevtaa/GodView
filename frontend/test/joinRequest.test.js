import assert from "node:assert/strict";
import test from "node:test";
import { documentsLeft, requestComplete } from "../src/data/joinRequest.js";

const details = { dob: "1990-01-01", joining_date: "2026-04-01", qualification: "B.Ed.", emergency_name: "Sunita", emergency_phone: "98111" };
const docs = { id_proof_path: "a", address_proof_path: "b", address_proof_type: "dl", education_cert_path: "c" };

test("a request is complete with its documents and every detail", () => {
  assert.equal(requestComplete({ needs_kyc: true, ...docs, ...details }), true);
  assert.equal(requestComplete({ needs_kyc: true, ...details }), false);
  assert.equal(requestComplete({ needs_kyc: true, ...docs, ...details, qualification: " " }), false);
  assert.equal(requestComplete({ needs_kyc: false, ...details }), true); // documents are optional
  const school_classes = [{ code: "1", label: "Grade 1", sections: ["A"] }];
  assert.equal(requestComplete({ needs_kyc: true, ...docs, ...details, school_classes }), false); // no classes picked
  assert.equal(requestComplete({ needs_kyc: true, ...docs, ...details, school_classes, no_classes: true }), true);
  assert.equal(requestComplete({ needs_kyc: true, ...docs, ...details, school_classes, requested_classes: [{ class: "1", section: "" }] }), true);
  assert.equal(documentsLeft({ ...docs, address_proof_type: null }), 1);
});
