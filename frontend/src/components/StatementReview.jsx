import { useEffect, useMemo, useState } from "react";
import { confirmUpiClaim, statementRecords } from "../data/api.js";
import { readStatement, reconcile } from "../data/statement.js";
import { rupees } from "../data/money.js";
import { picUrl } from "../data/icons.js";
import { useAuth } from "./AuthGate.jsx";
import { EmptyPic } from "./FactCard.jsx";

const filters = { review: "Needs review", matched: "Matched", recorded: "Already recorded" };

export default function StatementReview({ school, students, onChanged, onActive }) {
  const { user } = useAuth();
  const [data, setData] = useState(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [filter, setFilter] = useState("review");
  const [limit, setLimit] = useState(30);
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [search, setSearch] = useState("");
  useEffect(() => {
    if (window.location.hash === "#upi-statement") {
      document.getElementById("upi-statement")?.scrollIntoView({ block: "start" });
      window.history.replaceState(window.history.state, "", window.location.pathname + window.location.search);
    }
    return () => onActive(false);
  }, [onActive]);

  const valid = from && to && from <= to;
  const results = useMemo(() => data && valid ? reconcile(data.statement, data.records, students, from, to) : [],
    [data, valid, students, from, to]);
  const visible = results.filter(r => r.kind === filter && [
    ...r.utrs, ...r.notes, r.record?.student?.name, r.record?.student?.admission_no, r.suggestion?.name,
  ].join(" ").toLowerCase().includes(search.trim().toLowerCase()));

  function clear() {
    setData(null);
    setSearch("");
    setError("");
    setLimit(30);
    onActive(false);
  }

  async function upload(event) {
    const file = event.target.files?.[0];
    event.target.value = "";
    if (!file) return;
    clear();
    setBusy(true);
    onActive(true);
    let statement;
    try {
      statement = await readStatement(file);
      const records = await statementRecords(school.id, statement.references);
      const rows = reconcile(statement, records, students, statement.from, statement.to);
      setFilter(Object.keys(filters).find(key => rows.some(r => r.kind === key)) ?? "review");
      setFrom(statement.from);
      setTo(statement.to);
      setData({ statement, records, name: file.name });
    } catch (err) {
      setError(statement ? "Couldn’t load school payments. Check your connection and choose the file again." : err.message);
      onActive(false);
    } finally {
      setBusy(false);
    }
  }

  async function confirm(claim) {
    setBusy(true);
    setError("");
    try {
      await confirmUpiClaim(claim.id, (user?.displayName || user?.email || "Office").split(" ")[0]);
      onChanged();
    } catch {
      setError("Couldn’t confirm this claim. Check the latest receipt status before trying again.");
    }
    try {
      const updated = await statementRecords(school.id, [claim.utr], false);
      const records = {
        claims: [...data.records.claims.filter(c => c.utr !== claim.utr), ...updated.claims],
        payments: [...data.records.payments.filter(p => p.reference !== claim.utr), ...updated.payments],
      };
      setData({ ...data, records });
    } catch {
      clear();
      setError("Receipt status could not be refreshed. Reopen the statement to check it.");
    } finally {
      setBusy(false);
    }
  }

  return <section className="upi-claims statement-review" id="upi-statement">
    <div className="st-head">
      <img src={picUrl("magnifier")} alt="" width={44} height={44} />
      <span>
        <h2>Match bank statement</h2>
        <span className="upi-hint">{data ? data.name : "Finds parents’ UPI payments in your bank’s CSV or Excel. Only reference numbers leave this computer."}</span>
      </span>
      {data ? (
        <button type="button" className="btn btn-secondary" disabled={busy} onClick={clear}>Close</button>
      ) : (
        <label className="btn btn-secondary st-file">
          {busy ? "Checking…" : "Choose file"}
          <input type="file" accept=".csv,.xlsx,.xls" disabled={busy} onChange={upload} aria-label="Choose a bank statement, CSV or Excel" />
        </label>
      )}
    </div>
    {busy && <p className="sr-only" role="status">Checking payments</p>}
    {error && <p className="notice notice-error" role="alert">{error}</p>}
    {data && <>
      <div className="statement-tools">
        <label>From<input type="date" className="input" value={from} onChange={e => setFrom(e.target.value)} /></label>
        <label>To<input type="date" className="input" value={to} onChange={e => setTo(e.target.value)} /></label>
        <label>Find payment<input className="input" type="search" value={search} placeholder="Student, note or UTR" onChange={e => setSearch(e.target.value)} /></label>
      </div>
      {!valid ? <p role="alert">Select a valid date range.</p> : <>
        <p className="upi-hint">Check that the dates cover the whole statement. A match has the same UTR, amount and date; check the student before issuing a receipt.</p>
        <div className="hw-filter" role="group" aria-label="Show">
          {Object.entries(filters).map(([key, label]) => <button key={key} type="button" aria-pressed={filter === key}
            className={filter === key ? "is-on" : ""}
            onClick={() => { setFilter(key); setLimit(30); }}>
            {label} <span>{results.filter(r => r.kind === key).length}</span>
          </button>)}
        </div>
        {!visible.length && <div className="st-none">{search ? "No payment matches" : { review: "Nothing to review", matched: "No new matches", recorded: "None recorded yet" }[filter]}<EmptyPic text={search ? "matches" : "payment"} done={filter === "review" && !search} /></div>}
        {visible.slice(0, limit).map(r => {
          const student = r.record?.student;
          return <article key={r.row ?? r.claim.id} className="st-row">
            <strong>{student?.name || "Unassigned transaction"} {student?.admission_no && " · " + student.admission_no}</strong>
            <strong>{r.row ? (r.amount == null ? "Check amount" : rupees(r.amount / 100)) : r.record ? rupees(r.record.amount) : ""}</strong>
            {r.issues.length > 0 && <strong className="statement-issue">{r.issues.join(" · ")}</strong>}
            <div>UTR {r.utrs.join(", ") || "unavailable"} · {r.notes.join(", ") || "No student note"}</div>
            {r.row && <div>Bank row {r.row} · {r.date || "Unknown date"}</div>}
            {r.record && <div>{r.claim ? "Claim" : "Receipt"} · {r.record.paid_on} · {rupees(r.record.amount)}</div>}
            {r.suggestion && r.suggestion.id !== r.record?.student_id && <div>Note points to {r.suggestion.name} · {r.suggestion.admission_no}</div>}
            {r.kind === "matched" && <button type="button" disabled={busy} className="btn btn-primary btn-sm" onClick={() => confirm(r.claim)}>Confirm and issue receipt</button>}
          </article>;
        })}
        {visible.length > limit && <button type="button" className="link-btn" onClick={() => setLimit(limit + 30)}>Show more</button>}
      </>}
    </>}
  </section>;
}
