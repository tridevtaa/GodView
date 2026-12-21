import { useCallback, useEffect, useState } from "react";
import { confirmUpiClaim, listUpiClaims, rejectUpiClaim } from "../data/api.js";
import { rupees } from "../data/money.js";
import { useAuth } from "./AuthGate.jsx";
import Icon from "./Icon.jsx";

const day = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

// UPI payments parents say they made to the school's UPI ID: check the UTR
// against the bank, then confirm (records the payment and its receipt) or
// say why not. Fees page, for those who can collect fees.
export default function UpiClaims({ school, students, onChanged }) {
  const { user } = useAuth();
  const [claims, setClaims] = useState(null);
  const [busy, setBusy] = useState(null);
  const [turning, setTurning] = useState(null); // the claim being turned down
  const [reason, setReason] = useState("");
  const [error, setError] = useState("");

  const load = useCallback(() => listUpiClaims(school.id).then(setClaims, () => setClaims([])), [school.id]);
  useEffect(() => {
    load();
  }, [load]);

  if (!claims?.length) return null;
  const byId = new Map(students.map((p) => [p.id, p]));
  const who = (user?.displayName || user?.email || "").split(" ")[0];

  const act = async (c, fn) => {
    setBusy(c.id);
    setError("");
    try {
      await fn();
      setTurning(null);
      setReason("");
      await load();
      onChanged?.();
    } catch (err) {
      setError(
        err?.message === "not allowed"
          ? "You can't collect fees. The owner can change this in App access."
          : err?.message === "already-decided"
            ? "Someone else already dealt with this one."
            : "Couldn't save that. Check your internet and try again."
      );
      load();
    }
    setBusy(null);
  };

  return (
    <section className="upi-claims" aria-label="UPI payments to confirm">
      <h2>
        UPI payments to confirm <span className="upi-count">{claims.length}</span>
      </h2>
      <p className="upi-hint">Find each UTR in the school's bank account first.</p>
      {error && <p className="notice notice-error">{error}</p>}
      <ul>
        {claims.map((c) => {
          const p = byId.get(c.student_id);
          return (
            <li key={c.id} className="upi-claim">
              <span className="upi-claim-main">
                <strong>{c.student?.name ?? p?.name ?? "A student"}</strong>
                <span>
                  {[p?.class && `${p.class}${p.section ? ` · ${p.section}` : ""}`, `UTR ${c.utr}`, `paid ${day(c.paid_on)}`].filter(Boolean).join(" · ")}
                </span>
              </span>
              <strong className="upi-claim-amount">{rupees(c.amount)}</strong>
              {turning === c.id ? (
                <form
                  className="upi-claim-why"
                  onSubmit={(e) => {
                    e.preventDefault();
                    if (reason.trim()) act(c, () => rejectUpiClaim(c.id, reason.trim()));
                  }}
                >
                  <input className="input" autoFocus value={reason} onChange={(e) => setReason(e.target.value)} maxLength={200} placeholder="Why, e.g. Not in the bank" aria-label="Why it wasn't confirmed" />
                  <button type="submit" className="btn btn-danger btn-sm" disabled={!reason.trim() || busy === c.id}>
                    Turn down
                  </button>
                  <button type="button" className="btn btn-secondary btn-sm" onClick={() => setTurning(null)}>
                    Back
                  </button>
                </form>
              ) : (
                <span className="upi-claim-actions">
                  <button type="button" className="btn btn-secondary btn-sm" disabled={busy === c.id} onClick={() => (setTurning(c.id), setReason(""))}>
                    Not received
                  </button>
                  <button type="button" className="btn btn-primary btn-sm" disabled={busy === c.id} onClick={() => act(c, () => confirmUpiClaim(c.id, who))}>
                    <Icon name="check" size={14} />
                    {busy === c.id ? "Saving…" : "Confirm"}
                  </button>
                </span>
              )}
            </li>
          );
        })}
      </ul>
    </section>
  );
}
