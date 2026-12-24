import assert from "node:assert/strict";
import test from "node:test";
import { upiNews } from "../src/data/upiNews.js";

const now = new Date("2026-12-24T12:00:00").getTime();
const ago = (days) => new Date(now - days * 864e5).toISOString();
const claim = (id, status, amount, days, decided) => ({ id, status, amount, created_at: ago(days), decided_at: decided === undefined ? null : ago(decided) });

test("what to say about payments sent in", () => {
  const news = upiNews(
    [
      claim("a", "pending", 2000, 0),
      claim("b", "rejected", 2000, 1), // sent again since
      claim("c", "rejected", 500, 2),
      claim("d", "confirmed", 700, 9, 1),
      claim("e", "rejected", 900, 20), // long ago
      claim("f", "pending", 100, 40),
    ],
    now
  );
  assert.deepEqual(news.checking.map((c) => c.id), ["a", "f"]);
  assert.deepEqual(news.notFound.map((c) => c.id), ["c"]);
  assert.equal(news.received.id, "d");
  assert.equal(upiNews([claim("d", "confirmed", 700, 9, 4)], now).received, null);
});
