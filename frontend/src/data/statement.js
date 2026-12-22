import { feeNote } from "./upi.js";

const text = value => String(value ?? "").trim();
const heading = value => text(value).toLowerCase().replace(/[^a-z0-9]/g, "");
const labels = {
  date: /^(?:transaction|txn|tran|trans|posting|post|value)?date(?:time|ddmmyyyy)?$/,
  credit: /^(credit|deposit|cr)(amount|amt|s)?(cr)?(inr|rs)?$|^amountcr$/,
  debit: /^(debit|withdrawal|withdraw|dr)(amount|amt|s)?(dr)?(inr|rs)?$|^amountdr$/,
  amount: /^(amount|amt|transactionamount|txnamount)(inr|rs)?$/,
  side: /^(drcr|crdr|debitcredit|creditdebit|type|txntype|transactiontype|drcrflag|indicator)$/,
  detail: /narration|description|particular|remark|detail|utr|rrn|reference|refno|refnum|cheque|chq|^ref$|^note$|^remarks$|transactionid|txnid|paymentnote|^upi/,
};

function dateOf(value) {
  if (value instanceof Date && Number.isFinite(+value))
    return [value.getFullYear(), String(value.getMonth()+1).padStart(2,"0"), String(value.getDate()).padStart(2,"0")].join("-");
  const match = text(value).match(/^(\d{1,4})[-/. ]([a-z]{3,9}|\d{1,2})[-/. ](\d{2,4})(?:[ T].*)?$/i);
  if (!match) return "";
  let [, d, m, y] = match;
  if (d.length === 4) [y, d] = [d, y];
  if (y.length === 2) y = "20" + y;
  if (isNaN(Number(m))) m = "jan feb mar apr may jun jul aug sep oct nov dec".split(" ").indexOf(m.slice(0,3).toLowerCase()) + 1;
  const iso = [y, String(m).padStart(2,"0"), d.padStart(2,"0")].join("-");
  const date = new Date(iso + "T00:00:00Z");
  return Number.isFinite(+date) && date.toISOString().startsWith(iso) ? iso : "";
}

function paise(value) {
  const s = text(value).replace(/^(₹|INR|Rs\.?)\s*/i, "").replace(/\s*(cr|dr)\.?$/i, "");
  if (!s || s === "-") return 0;
  if (!/^-?(?:\d+|\d{1,3}(?:,\d{2})*,\d{3}|\d{1,3}(?:,\d{3})+)(?:\.\d{1,2})?$/.test(s)) return null;
  const n = Math.round(Number(s.replaceAll(",","")) * 100);
  return Number.isSafeInteger(n) ? n : null;
}

export async function readStatement(file) {
  if (!/\.(xlsx?|csv)$/i.test(file.name) || file.size > 10 * 1024 * 1024)
    throw new Error("Choose a CSV, XLS or XLSX file up to 10 MB.");
  let rows;
  try {
    const x = await import("xlsx");
    const book = x.read(await file.arrayBuffer(), { raw: true, cellDates: true, dateNF: "dd/mm/yyyy", sheetRows: 25001 });
    const sheets = book.SheetNames.filter(name => book.Sheets[name]["!ref"]);
    if (sheets.length !== 1) throw new Error();
    const sheet = book.Sheets[sheets[0]];
    if (sheet["!fullref"] || x.utils.decode_range(sheet["!ref"]).e.c > 150) throw new Error();
    rows = x.utils.sheet_to_json(sheet, { header: 1, raw: true, defval: "", dateNF: "dd/mm/yyyy" });
    if (rows.length > 25000) throw new Error();
  } catch {
    throw new Error("Export a single unlocked statement sheet with up to 25,000 rows, or save it as CSV.");
  }
  return parseStatement(rows);
}

export function parseStatement(rows) {
  let columns;
  const start = rows.findIndex(row => {
    const headers = row.map(heading);
    columns = Object.fromEntries(Object.entries(labels).map(([key, re]) => [key, headers.findIndex(h => re.test(h))]));
    columns.notes = headers.flatMap((h,i) => labels.detail.test(h) ? [i] : []);
    return columns.date >= 0 && columns.notes.length && (columns.credit >= 0 || columns.amount >= 0);
  });
  if (start < 0) throw new Error("Include Date, Narration or UTR, and Credit (or Amount with Dr/Cr) columns.");
  const c = columns;
  if (c.credit < 0 && c.side < 0 && !rows.slice(start + 1).some(row => /(?:cr|dr)\.?$/i.test(text(row[c.amount]))))
    throw new Error("Use a Credit column or include Dr/Cr beside Amount so deposits can be distinguished from withdrawals.");
  const entries = [];
  const dates = [];
  for (let i = start + 1; i < rows.length; i++) {
    const row = rows[i];
    if (heading(row[c.date]) === heading(rows[start][c.date])) continue;
    const date = dateOf(row[c.date]);
    if (date) dates.push(date);
    const details = c.notes.map(j => text(row[j])).join(" ").toUpperCase();
    // A long numeric admission number in the payment note is never a bank UTR.
    const bankText = details.replace(/\bGVF[A-Z0-9]+/g, " ");
    const utrs = [...new Set((bankText.match(/\d+/g) ?? []).filter(digits => digits.length === 12))];
    const notes = [...new Set(details.match(/\bGVF[A-Z0-9]+/g) ?? [])];
    const raw = text(row[c.credit >= 0 ? c.credit : c.amount]);
    const amount = paise(raw);
    const debit = paise(row[c.debit]);
    const suffix = heading(raw.match(/(cr|dr)\.?$/i)?.[1]);
    const side = heading(row[c.side]) || suffix;
    const ambiguous = c.credit < 0 && !/^(cr|credit|deposit)$/.test(side);
    const outgoing = suffix === "dr" || /\bDR\b/.test(details) || /^(dr|debit|withdrawal)$/.test(side) || amount < 0 || (amount === 0 && debit > 0);
    if (!utrs.length && !notes.length && !/UPI/.test(details)) continue;
    const problems = [];
    if (outgoing || /\bREV\b|REVERS|REFUND|CHARGEBACK|RETURNED/.test(details)) problems.push("Debit or possible reversal");
    else if (!amount || debit !== 0 || ambiguous) problems.push("Credit amount or direction unclear");
    if (!date) problems.push("Check transaction date");
    if (utrs.length !== 1) problems.push(utrs.length ? "Multiple possible UTRs" : "No 12-digit UTR");
    entries.push({ row: i + 1, date, amount: outgoing && debit > 0 ? -debit : amount, utrs, notes, problems, outgoing });
  }
  if (!dates.length) throw new Error("No readable transaction dates. Use DD/MM/YYYY or YYYY-MM-DD.");
  dates.sort();
  return { entries, from: dates[0], to: dates.at(-1), references: [...new Set(entries.flatMap(e => e.utrs))] };
}

function group(rows, key) {
  const groups = new Map();
  for (const row of rows) {
    const k = key(row);
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(row);
  }
  return groups;
}

export function reconcile(statement, records, students, from, to) {
  const claims = new Map(records.claims.map(c => [c.utr, c]));
  const receipts = group(records.payments, p => p.reference);
  const roster = group(students, feeNote);
  const counts = new Map();
  for (const e of statement.entries) for (const u of e.utrs) counts.set(u, (counts.get(u) ?? 0) + 1);
  const results = [];
  for (const e of statement.entries) {
    if (e.date && (e.date < from || e.date > to)) continue;
    const utr = e.utrs.length === 1 ? e.utrs[0] : null;
    const claim = claims.get(utr);
    const paid = receipts.get(utr) ?? [];
    if (e.outgoing && !e.notes.length && !e.utrs.some(u => claims.has(u) || receipts.has(u) || counts.get(u) > 1)) continue;
    const record = claim ?? paid[0];
    const issues = [...e.problems];
    if (e.utrs.some(u => counts.get(u) > 1)) issues.push("Repeated UTR");
    if (record && !record.student) issues.push("Student details unavailable");
    if (!record) issues.push("No matching claim or receipt");
    if (claim?.status === "rejected") issues.push("Claim previously rejected");
    if (paid.length > 1 || paid.some(p => p.status !== "success") || (claim?.status === "confirmed" && !paid.length))
      issues.push("Check receipt history");
    if (paid.length && claim?.status === "pending") issues.push("UTR already recorded");
    const expected = [claim, ...paid].filter(Boolean);
    if (expected.some(r => r.student_id !== record.student_id)) issues.push("Different student on receipt");
    if (expected.some(r => paise(r.amount) !== e.amount)) issues.push("Amount mismatch");
    if (expected.some(r => r.paid_on !== e.date)) issues.push("Date mismatch");
    const code = e.notes[0];
    const candidates = roster.get(code) ?? [];
    if (code && (e.notes.length > 1 || candidates.length > 1 || (record && code !== feeNote({ ...record.student, id: record.student_id }))))
      issues.push("Check student reference");
    const suggestion = candidates.length === 1 ? candidates[0] : null;
    results.push({ ...e, claim, record, suggestion, issues, kind: issues.length ? "review" : paid.length ? "recorded" : "matched" });
  }
  const seen = new Set(results.filter(r => r.utrs.length === 1).map(r => r.utrs[0]));
  for (const claim of records.claims) {
    if (claim.status === "pending" && claim.paid_on >= from && claim.paid_on <= to && !seen.has(claim.utr))
      results.push({ claim, record: claim, utrs: [claim.utr], notes: [], kind: "review", issues: [counts.has(claim.utr) ? "UTR outside period or ambiguous" : "Claim missing from statement"] });
  }
  return results;
}
