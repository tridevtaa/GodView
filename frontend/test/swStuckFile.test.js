import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const code = readFileSync(new URL("../public/sw.js", import.meta.url), "utf8");
const file = (type) => new Response("x", { headers: { "content-type": type } });

// Runs sw.js with a pretend browser cache: `kept` is what a plain fetch gives.
async function load(kept) {
  const on = {}, asked = [], stored = [];
  const caches = { match: async () => undefined, open: async () => ({ put: async (r) => stored.push(r.url) }) };
  const fetch = async (_, opts) => (asked.push(opts?.cache ?? "default"), opts?.cache === "reload" ? file("text/javascript") : file(kept));
  const self = { addEventListener: (n, fn) => (on[n] = fn), location: { origin: "https://godview.in" } };
  vm.runInNewContext(code, { self, caches, fetch, URL, Response, Promise, setTimeout, Date });
  let answer;
  on.fetch({ request: { method: "GET", mode: "cors", url: "https://godview.in/assets/App-1.js" }, respondWith: (p) => (answer = p), waitUntil() {} });
  const res = await answer;
  await new Promise((r) => setTimeout(r));
  return { type: res.headers.get("content-type"), asked, stored: stored.length };
}

test("a page kept under a file's name is fetched again from the server", async () => {
  assert.deepEqual(await load("text/html"), { type: "text/javascript", asked: ["default", "reload"], stored: 1 });
});
test("a good file is fetched once", async () => {
  assert.deepEqual(await load("text/javascript"), { type: "text/javascript", asked: ["default"], stored: 1 });
});
