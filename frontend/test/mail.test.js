import test from "node:test";
import assert from "node:assert/strict";
import { byRule, checked, gmailCode, goodDue, isBank, isSecret, keepFiles, senderConfirmed, textOf, tidy } from "../../supabase/functions/_shared/mail.js";

const pdf = [{ name: "a.pdf" }];

test("only Cloudflare's own first line confirms a sender", () => {
  const ok = "Authentication-Results: mx.cloudflare.net;\r\n dkim=pass header.d=cbse.gov.in;\r\n dmarc=pass header.from=cbse.gov.in\r\n";
  assert.equal(senderConfirmed(`Received: x\r\n${ok}\r\nHi`), true);
  assert.equal(senderConfirmed(`Authentication-Results: mx.cloudflare.net; dmarc=fail\r\n${ok}\r\nHi`), false);
  assert.equal(senderConfirmed(`Authentication-Results: evil.example; dmarc=pass\r\n${ok}\r\nHi`), false);
  assert.equal(senderConfirmed(`Subject: x\r\n\r\n${ok}`), false);
});

test("Gmail's code, only from Google itself", () => {
  const mail = { from: "forwarding-noreply@google.com", confirmed: true, subject: "(#482913075) Gmail Forwarding Confirmation - Receive Mail from office@fox.edu.in", text: "" };
  assert.deepEqual(gmailCode(mail), { code: "482913075", who: "office@fox.edu.in" });
  assert.deepEqual(gmailCode({ ...mail, subject: "Gmail Forwarding Confirmation", text: "office@fox.edu.in has requested to automatically forward mail\nConfirmation code: 482913075" }), { code: "482913075", who: "office@fox.edu.in" });
  assert.equal(gmailCode({ ...mail, confirmed: false }), null);
  assert.equal(gmailCode({ ...mail, from: "a@b.c" }), null);
});

test("bank mail goes to the Accountant without an AI", () => {
  const by = (from, subject, files = []) => byRule({ from, subject, files });
  assert.deepEqual(by("alerts@hdfcbank.net", "Your account statement", pdf), { role: "accountant", kind: "statement" });
  assert.deepEqual(by("x@custcomm.icicibank.com", "Update", [{ name: "Statement_Dec_2026.xlsx" }]), { role: "accountant", kind: "statement" });
  assert.deepEqual(by("office@fox.edu.in", "Fwd: Bank statement for November", pdf), { role: "accountant", kind: "statement" });
  assert.deepEqual(by("alerts@punjabandsindbank.co.in", "Rs 500 credited"), { role: "accountant", kind: "accounts" });
  assert.equal(by("news@cbse.gov.in", "Statement of marks released", pdf), null);
  assert.equal(by("mom@gmail.com", "My statement"), null);
  assert.equal(isBank("rbi.org.in"), false);
});

test("sign-in codes aren't kept", () => {
  assert.equal(isSecret({ from: "a@hdfcbank.net", subject: "OTP for your login", text: "" }), true);
  assert.equal(isSecret({ from: "a@x.com", subject: "Hello", text: "Your verification code is 1234" }), true);
  assert.equal(isSecret({ from: "a@cbse.gov.in", subject: "Portal login now needs an OTP", text: "" }), false);
  assert.equal(isSecret({ from: "a@x.com", subject: "Photocopy", text: "Total adoption" }), false);
});

test("a date is kept only if the email says it", () => {
  const at = (due, words) => goodDue(due, words, "2026-12-29");
  for (const words of ["by 15 January 2027", "by 15th of Jan", "January 15, 2027", "15.01.2027", "15/1/27", "2027-01-15"]) assert.equal(at("2027-01-15", words), "2027-01-15", words);
  assert.equal(at("2027-01-15", "by 14 January"), null);
  assert.equal(at("2027-01-15", "by 115 January"), null);
  assert.equal(at("2026-12-01", "by 1 December"), null);
  assert.equal(at("2027-02-30", "by 30 February"), null);
  assert.equal(at("", "x"), null);
});

test("the answer is made safe", () => {
  const mail = { from: "a@cbse.gov.in", confirmed: true, subject: "LOC", text: "Submit by 15 January 2027" };
  const answer = { kind: "junk", title: "Submit the list \u2014 of candidates", todo: "Send it.", due: "2027-01-15" };
  assert.deepEqual(checked(answer, mail, "", "2026-12-29"), { kind: "notice", role: "office", title: "Submit the list, of candidates", todo: "Send it.", due: "2027-01-15" });
  assert.deepEqual(checked(answer, { ...mail, confirmed: false }, "", "2026-12-29"), { kind: "junk", role: null, title: "Submit the list, of candidates", todo: "", due: null });
  assert.equal(checked({ kind: "pay" }, mail, "", "2026-12-29"), null);
  assert.equal(checked(null, mail, "", "2026-12-29"), null);
  assert.equal(checked({ kind: "other", title: "", todo: "", due: "" }, { ...mail, from: "x@y.z" }, "", "2026-12-29").title, "LOC");
});

test("papers are kept, logos and programs aren't", () => {
  const content = new Uint8Array(3).buffer;
  const got = keepFiles([
    { filename: "Notice.PDF", mimeType: "application/pdf", content },
    { filename: "logo.png", mimeType: "image/png", contentId: "<1>", related: true, content },
    { filename: "run.exe", mimeType: "application/pdf", content },
    { filename: "../x.html", mimeType: "text/html", content },
    { filename: "photo.jpg", mimeType: "image/jpeg", disposition: "attachment", content },
  ]);
  assert.deepEqual(got.map((f) => [f.name, f.type]), [["Notice.PDF", "application/pdf"], ["photo.jpg", "image/jpeg"]]);
});

test("html becomes words", () => {
  assert.equal(tidy(textOf("<style>p{}</style><p>Dear&nbsp;Sir,</p><p>A &amp; B<br>C</p>")), "Dear Sir,\nA & B\nC");
});
