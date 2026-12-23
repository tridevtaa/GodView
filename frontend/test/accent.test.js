import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { accentFor, currentAccent, followSchoolAccent, setMyAccent } from "../src/data/accent.js";

test("Onyx matches the first paint and yields to school and personal choices", (t) => {
  const css = readFileSync(new URL("../src/App.css", import.meta.url), "utf8");
  const root = css.match(/:root\s*\{([^}]+)\}/)[1];
  const styles = new Map();
  globalThis.document = { documentElement: { style: {
    setProperty: (key, value) => styles.set(key, value),
    getPropertyValue: (key) => styles.get(key),
  } } };
  t.after(() => { delete globalThis.document; });

  assert.equal(currentAccent().key, "onyx");
  assert.equal(accentFor("unknown").key, "onyx");
  followSchoolAccent(null);
  assert.equal(styles.get("--brand"), "#1e293b");
  for (const [key, value] of styles) assert.ok(root.includes(`${key}: ${value};`), key);

  followSchoolAccent("iris");
  assert.equal(styles.get("--brand"), "#4c5af0");
  setMyAccent("berry");
  followSchoolAccent(null);
  assert.equal(currentAccent().key, "berry");
  setMyAccent(null);
  assert.equal(currentAccent().key, "onyx");
});
