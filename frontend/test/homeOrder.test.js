import test from "node:test";
import assert from "node:assert/strict";
import { fillRows, keepOthers, placeNew } from "../src/data/homeOrder.js";

test("A card the saved layout doesn't know goes after its usual neighbour", () => {
  assert.deepEqual(placeNew([], ["a", "b", "c"]), ["a", "b", "c"]);
  assert.deepEqual(placeNew(["c", "a"], ["a", "b", "c"]), ["c", "a", "b"]);
  assert.deepEqual(placeNew(["b"], ["new", "b"]), ["new", "b"]);
});

test("Reordering keeps cards this screen doesn't have", () => {
  assert.deepEqual(keepOthers(["a", "app", "b"], ["b", "a"]), ["b", "a", "app"]);
  assert.deepEqual(keepOthers(["app", "app2", "a"], ["a"]), ["app", "app2", "a"]);
  assert.deepEqual(keepOthers([], ["a"]), ["a"]);
});

test("Every row of cards is full", () => {
  assert.deepEqual(fillRows([4, 1, 1, 2], 4), [4, 1, 1, 2]);
  assert.deepEqual(fillRows([1, 1, 4, 1], 4), [2, 2, 4, 4]);
  assert.deepEqual(fillRows([4, 1, 2, 1], 2), [2, 2, 2, 2]);
  assert.deepEqual(fillRows([], 4), []);
  for (const list of [[1, 2, 1, 1, 2], [2, 1, 2, 1], [1, 1, 1]]) {
    assert.equal(fillRows(list, 4).reduce((t, w) => t + w, 0) % 4, 0);
  }
});
