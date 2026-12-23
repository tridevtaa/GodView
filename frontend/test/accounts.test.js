import test, { beforeEach } from "node:test";
import assert from "node:assert/strict";

const store = new Map();
globalThis.localStorage = {
  getItem: (k) => store.get(k) ?? null,
  setItem: (k, v) => void store.set(k, String(v)),
  removeItem: (k) => void store.delete(k),
};
const { forgetAccount, listAccounts, noteAccount, otherAccounts, swapSession } = await import("../src/data/accounts.js");

const K = "sb-x-auth-token";
const priya = { id: "p", email: "priya@x.in", user_metadata: { full_name: "Priya" } };
const parent = { id: "q", phone: "919876543210" };
const open = (user, token) => {
  store.set(K, JSON.stringify({ refresh_token: token, user }));
  noteAccount(user);
};
const token = () => JSON.parse(store.get(K) ?? "null")?.refresh_token;
beforeEach(() => store.clear());

test("add an account, then switch back and forth with the newest session", () => {
  open(priya, "p1");
  assert.equal(swapSession(K), true);
  assert.equal(store.has(K), false);
  open(parent, "q1");
  assert.deepEqual(otherAccounts("q").map((a) => a.name), ["Priya"]);
  assert.equal(listAccounts()[0].name, "98765 43210");
  store.set(K, JSON.stringify({ refresh_token: "q2", user: parent })); // renewed while open
  assert.equal(swapSession(K, "p"), true);
  assert.equal(token(), "p1");
  assert.equal(swapSession(K, "q"), true);
  assert.equal(token(), "q2");
  assert.equal(listAccounts().find((a) => a.id === "q").session, null);
});

test("an account without a session isn't opened, and nothing is lost", () => {
  open(priya, "p1");
  assert.equal(swapSession(K, "missing"), false);
  assert.equal(token(), "p1");
});

test("no room to save: the open session stays", () => {
  open(priya, "p1");
  const set = localStorage.setItem;
  localStorage.setItem = () => {
    throw new Error("full");
  };
  assert.equal(swapSession(K), false);
  localStorage.setItem = set;
  assert.equal(token(), "p1");
});

test("signing out forgets only that account", () => {
  open(priya, "p1");
  swapSession(K);
  open(parent, "q1");
  forgetAccount("q");
  assert.deepEqual(listAccounts().map((a) => a.id), ["p"]);
  forgetAccount("p");
  assert.equal(store.has("gv-accounts"), false);
});
