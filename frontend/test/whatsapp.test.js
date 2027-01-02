import { waWords } from "../src/data/aiEmployee.js";
import { offered, papersOf } from "../src/data/waPapers.js";
import test from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import { ANSWER, answerShape, answerSystem, offersOf, again, byRule, checked, fallback, fileOf, jobOf, read, saysStop, sendBody, signedBy, templateAsk, templateState, turns, wantsAnswer } from "../../supabase/functions/_shared/whatsapp.js";

const from = (messages, more = {}) => ({ object: "whatsapp_business_account", entry: [{ id: "200", changes: [{ field: "messages", value: { metadata: { phone_number_id: "106" }, contacts: [{ profile: { name: "Rohit" }, wa_id: "919876543210", user_id: "IN.1" }], messages, ...more } }] }] });
const text = (body) => ({ kind: "text", body });

test("only what Meta signed is read", async () => {
  const raw = new TextEncoder().encode('{"a":"फीस"}');
  const sign = `sha256=${createHmac("sha256", "secret").update(raw).digest("hex")}`;
  assert.equal(await signedBy(raw, sign, "secret"), true);
  assert.equal(await signedBy(raw, sign, "other"), false);
  assert.equal(await signedBy(new TextEncoder().encode('{"a":"x"}'), sign, "secret"), false);
  for (const bad of [null, "", "sha256=", sign.slice(7), sign.toUpperCase()]) assert.equal(await signedBy(raw, bad, "secret"), false);
  assert.equal(await signedBy(raw, sign, undefined), false);
});

test("messages of each kind", () => {
  const base = { from: "919876543210", from_user_id: "IN.1", timestamp: "1798700000" };
  const got = read(from([
    { ...base, id: "w1", type: "text", text: { body: "Hello" } },
    { ...base, id: "w2", type: "image", image: { id: "55", mime_type: "image/jpeg", caption: "Certificate" } },
    { ...base, id: "w3", type: "reaction", reaction: { emoji: "👍" } },
    { ...base, id: "w4", type: "unsupported" },
    { from_user_id: "IN.2", timestamp: "1798700000", id: "w5", type: "audio", audio: { id: "56", mime_type: "audio/ogg; codecs=opus" } },
    { ...base, id: "w6", type: "text", text: { body: "in a group" }, group_id: "g" },
  ])).messages;
  assert.deepEqual(got.map((m) => [m.id, m.kind, m.body]), [["w1", "text", "Hello"], ["w2", "image", "Certificate"], ["w4", "other", ""], ["w5", "audio", ""]]);
  assert.equal(got[0].phone, "+919876543210");
  assert.equal(got[0].name, "Rohit");
  assert.deepEqual([got[3].phone, got[3].user, got[3].media.type], [null, "IN.2", "audio/ogg"]);
  assert.deepEqual(read({ object: "page", entry: [{}] }).messages, []);
  assert.deepEqual(read(null).messages, []);
});

test("what became of ours, and approvals", () => {
  const got = read(from(undefined, { statuses: [{ id: "a", status: "read" }, { id: "b", status: "failed", errors: [{ code: 131026 }] }, { id: "c", status: "played" }] }));
  assert.deepEqual(got.states, [{ id: "a", state: "read", problem: null }, { id: "b", state: "failed", problem: "This number can’t get WhatsApp messages" }]);
  const t = read({ object: "whatsapp_business_account", entry: [{ id: "200", changes: [{ field: "message_template_status_update", value: { event: "APPROVED", message_template_name: "godview_fees_v1", reason: "NONE" } }] }] }).templates;
  assert.equal(t[0].account, "200");
  assert.deepEqual(jobOf(t[0].name), { job: "fees", version: 1 });
  assert.equal(jobOf("other"), null);
  assert.equal(templateState("APPROVED", "UTILITY"), "approved");
  assert.equal(templateState("APPROVED", "MARKETING"), "refused");
  assert.equal(templateState("PENDING_DELETION"), "waiting");
  assert.equal(templateState("REJECTED"), "refused");
});

test("a thank you needs no answer", () => {
  for (const s of ["ok", "Thank you so much sir 🙏", "Ok, thanks!", "ठीक है धन्यवाद", "👍", "Theek hai ji", "STOP", " stop. "]) assert.equal(wantsAnswer(text(s)), false, s);
  for (const s of ["Yes", "ok but when is the exam?", "Thanks. What are the fees?", "He is unwell", "जी", "क्या कल छुट्टी है", "stop sending the bus early"]) assert.equal(wantsAnswer(text(s)), true, s);
  assert.equal(wantsAnswer({ kind: "audio", body: "" }), true);
  assert.equal(saysStop("Stop!"), true);
  assert.equal(saysStop("please stop at the gate"), false);
});

test("clear words go to the right one", () => {
  const all = ["receptionist", "accountant", "admissions", "academic", "transport", "office", "hr"];
  assert.equal(byRule("Fees kitni baki hai?", all), "accountant");
  assert.equal(byRule("फीस की रसीद भेजें", all), "accountant");
  assert.equal(byRule("The bus came late", all), "transport");
  assert.equal(byRule("Is admission open for class 3?", all), "admissions");
  assert.equal(byRule("bus fees?", all), null); // two of them: asked
  assert.equal(byRule("Aarav is unwell", all), null);
  assert.equal(byRule("fees?", ["receptionist"]), null); // doesn't work here
  assert.equal(fallback(["accountant", "receptionist"], "transport"), "receptionist");
  assert.equal(fallback(["accountant", "receptionist"], "accountant"), "accountant");
  assert.equal(fallback([], null), null);
});

test("an answer is offered only when it can be trusted", () => {
  const facts = '{"rupees":4500,"due":"2027-01-10","phone":"0171 555"}';
  const say = (reply, known = true) => checked({ known, reply }, "Arjun, Accounts", facts);
  assert.equal(say("₹4,500 is due on 10 January."), "₹4,500 is due on 10 January.");
  assert.equal(say("₹5,400 is due."), null); // not in the facts
  assert.equal(say("Nothing is due.", false), null);
  assert.equal(say("Noted \u2014 thank you."), "Noted, thank you.");
  assert.equal(say("It is noted.\n\nRegards,\nArjun, Accounts"), "It is noted.");
  assert.equal(say("Pay at https://pay.example.com/x"), null);
  assert.equal(say("Dear [name], hello"), null);
  assert.equal(checked(null, "A", ""), null);
  assert.equal(say(""), null);
});

test("the talk, in turns that begin with theirs", () => {
  const t = turns([{ out: true, body: "Aarav is absent.", kind: "text" }, { out: false, body: "", kind: "image" }, { out: false, body: "Fever", kind: "text" }, { out: true, body: "Noted", kind: "text" }, { out: false, body: "Thanks. When is the exam?", kind: "text" }]);
  assert.deepEqual(t.map((x) => x.role), ["user", "assistant", "user"]);
  assert.match(t[0].content, /The school had written: Aarav is absent\.\)\n\(a photo\)\nFever/);
});

test("what is sent", () => {
  assert.deepEqual(sendBody({ phone: "+919876543210", body: "Hi" }).text, { preview_url: false, body: "Hi" });
  const hidden = sendBody({ phone: null, user_id: "IN.2", body: "Hi" });
  assert.equal(hidden.recipient, "IN.2");
  assert.equal("to" in hidden, false);
  const t = sendBody({ phone: "+91", job: "fees", version: 1, vars: { child: "Aarav", amount: "4,500" } }).template;
  assert.equal(t.name, "godview_fees_v1");
  assert.deepEqual(t.components[0].parameters[1], { type: "text", parameter_name: "amount", text: "4,500" });
  const asked = templateAsk({ job: "fees", version: 1, body: "Dear parent, ₹{{amount}} for {{child}} at {{school}}. {{name}}, Accounts" });
  assert.deepEqual(asked.components[0].example.body_text_named_params.map((p) => p.param_name), ["amount", "child", "school", "name"]);
  assert.ok(asked.components[0].example.body_text_named_params.every((p) => p.example));
  assert.equal(again(130429), true);
  assert.equal(again(131026), false);
});

test("files", () => {
  assert.deepEqual(fileOf("image", "image/jpeg", ""), { ext: "jpg", name: "Photo.jpg" });
  assert.deepEqual(fileOf("document", "application/pdf", "../birth/cert.exe.pdf"), { ext: "pdf", name: ".. birth cert.exe.pdf" });
  assert.equal(fileOf("document", "text/html", "a.html"), null);
});

test("reminders for staff: example values for Meta, and no line breaks sent", () => {
  const asked = templateAsk({ job: "cover", version: 1, body: "Hello {{teacher}}, please take an extra class today at {{school}}: {{what}}. Reply here if you cannot.\n\n{{name}}, HR" });
  const params = asked.components[0].example.body_text_named_params;
  assert.deepEqual(params.map((p) => p.param_name), ["teacher", "school", "what", "name"]);
  assert.ok(params.every((p) => p.example));
  assert.match(params[2].example, /period/);
  const sent = sendBody({ phone: "+919876543210", job: "cover", version: 1, vars: { teacher: "Neha", what: "Class 5 A,\n period  1" } });
  assert.equal(sent.template.components[0].parameters[1].text, "Class 5 A, period 1");
});

test("the words as the first teacher gets them", () => {
  assert.equal(waWords("Hello {{teacher}}, marks for {{what}}.", { name: "Neha Rani", sub: "Class 5 A (Half Yearly)" }), "Hello Neha, marks for Class 5 A (Half Yearly).");
});

test("files go out with their words", () => {
  const m = { phone: "+919876543210", body: "Scan this.\n\nArjun, Accounts", kind: "image", file: { name: "QR.png", path: "a/b/c.png" } };
  assert.deepEqual(sendBody(m, "https://x/y").image, { link: "https://x/y", caption: m.body });
  assert.deepEqual(sendBody({ ...m, kind: "document" }, "https://x/y").document, { link: "https://x/y", caption: m.body, filename: "QR.png" });
  assert.equal(sendBody({ phone: "+91", body: "Hi", kind: "text" }).type, "text");
});

const kit = { school: { name: "S", upi_id: "s@bank" }, children: [
  { id: "k1", name: "Aarav Sharma", class: "5 A", due: 4500, by: null, payments: [{ id: "p1", receipt_no: "R-42", amount: 6000, paid_on: "2026-12-24", lines: [], left: 0 }] },
  { id: "k2", name: "Diya Sharma", class: "2 B", due: 0, by: null, payments: [] },
] };
test("only what is there is offered", () => {
  const offers = offersOf(kit);
  assert.deepEqual(offers.map((o) => [o.key, o.offer.what, o.offer.child]), [["qr1", "qr", "k1"], ["receipt2", "receipt", "k1"]]);
  assert.match(offers[0].says, /₹4,500 for Aarav Sharma/);
  assert.deepEqual(answerShape(offers).properties.attach.enum, ["none", "qr1", "receipt2"]);
  assert.equal(answerShape([]), ANSWER);
  assert.match(answerSystem("Arjun, Accounts", {}, offers), /receipt2: the receipt R-42/);
  assert.doesNotMatch(answerSystem("Arjun, Accounts", {}), /attach/);
  assert.deepEqual(offersOf({ ...kit, school: { name: "S", upi_id: null } }).map((o) => o.offer.what), ["receipt"]);
  assert.deepEqual(offersOf(null), []);
});

test("what staff can attach, and what was offered", () => {
  const list = papersOf(kit);
  assert.deepEqual(list.map((p) => [p.what, p.sub]), [["qr", "Aarav, ₹4,500"], ["receipt", "Aarav, ₹6,000, 24 Dec"]]);
  assert.equal(offered(list, { what: "receipt", child: "k1", payment: "p1" }), list[1]);
  assert.equal(offered(list, { what: "receipt", child: "k1", payment: "gone" }), undefined);
  assert.equal(offered(list, null), undefined);
  assert.deepEqual(papersOf(null), []);
});
