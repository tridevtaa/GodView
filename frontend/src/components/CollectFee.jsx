import Empty from "./Empty.jsx";
import { useEffect, useMemo, useState } from "react";
import { listFeeHeads, recordPayment, studentLedger } from "../data/api.js";
import { rupees } from "../data/money.js";
import CollectForm from "./CollectForm.jsx";
import { payOrder } from "../data/feeDues.js";
import { Photo, gradeLabel } from "./PersonCard.jsx";
import Receipt from "./Receipt.jsx";
import Icon from "./Icon.jsx";
import { haptic } from "../pwa/haptics.js";
import { today as todayStr } from "../data/dates.js";
import Loader from "./Loader.jsx";


// Collect a fee without leaving the page: pick the student (skipped when
// one is given), take the payment, then the receipt. Owners and admins.
export default function CollectFee({ school, students, student: given = null, onClose, onPaid, onOpenStudent }) {
  const [saving, setSaving] = useState(false);
  const [confirmed, setConfirmed] = useState(null);
  const [fetching, setFetching] = useState(false);
  const [student, setStudent] = useState(given);
  const [ledger, setLedger] = useState(null);
  const [error, setError] = useState("");
  const [receipt, setReceipt] = useState(null); // { payment, dues }

  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !saving && !receipt && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, receipt, saving]);

  // The picked student's dues, to suggest the amount and name what's paid.
  useEffect(() => {
    if (!student) return;
    let live = true;
    setLedger(null);
    setError("");
    Promise.all([studentLedger(student.id), listFeeHeads(school.id)]).then(
      ([{ dues, payments }, heads]) => {
        if (!live) return;
        const name = new Map(heads.map((h) => [h.id, h.name]));
        setLedger({ dues: dues.map((d) => ({ ...d, head_name: name.get(d.head_id) })), payments });
      },
      () => live && setError("Couldn’t load this student’s fees. Check your connection.")
    );
    return () => {
      live = false;
    };
  }, [student, school.id]);

  const open = (ledger?.dues ?? []).filter((d) => Number(d.balance) > 0);
  const now = todayStr();
  const dueNow = open.filter((d) => !d.due_date || d.due_date <= now).reduce((t, d) => t + Number(d.balance), 0);
  const later = open.reduce((t, d) => t + Number(d.balance), 0) - dueNow;

  async function loadReceipt(saved) {
    setFetching(true);
    try {
      const [{ dues, payments }, feeHeads] = await Promise.all([studentLedger(student.id), listFeeHeads(school.id)]);
      const payment = payments.find((p) => p.id === saved.payment_id);
      if (!payment) throw new Error("Receipt not loaded");
      const heads = new Map(feeHeads.map((h) => [h.id, h.name]));
      setReceipt({ payment, dues: dues.map((d) => ({ ...d, head_name: heads.get(d.head_id) })) });
    } catch {
      setError("Receipt unavailable. Retry opening the receipt.");
      // Keep the confirmation visible. Only the receipt lookup can be retried.
    } finally {
      setFetching(false);
    }
  }

  async function save(form) {
    setSaving(true);
    let saved;
    try {
      saved = await recordPayment(student.id, form);
      if (!saved?.payment_id) throw new Error("Missing confirmation");
      setConfirmed(saved);
    } finally {
      setSaving(false);
    }
    Promise.resolve().then(() => onPaid?.()).catch(() => {});
    haptic("success");
    if (!form.second) await loadReceipt(saved);
  }

  if (receipt) return <Receipt school={school} person={student} payment={receipt.payment} dues={receipt.dues} onClose={confirmed?.receipts?.length > 1 ? () => setReceipt(null) : onClose} />;

  return (
    <div className="modal-backdrop" onClick={saving ? undefined : onClose}>
      <section className="modal collect" role="dialog" aria-modal="true" aria-label="Collect fee" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          {student && !given && !confirmed && !saving ? (
            <button className="back-btn" onClick={() => setStudent(null)} aria-label="Pick another student" title="Back">
              <Icon name="chevronLeft" size={20} />
            </button>
          ) : null}
          <h2>
            <Icon name="rupee" /> Collect fee
          </h2>
          <button className="btn-icon" disabled={saving} onClick={onClose} aria-label="Close">
            <Icon name="x" size={18} />
          </button>
        </div>
        <div className="modal-body">
          {confirmed ? (
            <div role="status">
              <p>Payment recorded for {student.name}.</p>
              {confirmed.receipts?.length > 1 ? <div className="phase3-stack">
                {confirmed.receipts.map((row) => <button className="btn btn-secondary" key={row.payment_id} disabled={fetching} onClick={() => loadReceipt(row)}>Open receipt {row.receipt_no}</button>)}
                {error && <p className="field-error">{error}</p>}
              </div> : <>
              <p>Receipt {confirmed.receipt_no}</p>
              {fetching ? <Loader block /> : (
                <>
                  <p>Couldn’t load the receipt. You can retry without collecting again.</p>
                  <button className="btn btn-primary" onClick={() => loadReceipt(confirmed)}>Retry receipt</button>
                </>
              )}
              </>}
            </div>
          ) : !student ? (
            <StudentPicker students={students} onPick={setStudent} />
          ) : (
            <>
              <div className="collect-who navy-card">
                <button type="button" className="collect-open" disabled={saving} onClick={() => onOpenStudent?.(student.id)} title="Open student">
                  <Photo person={student} className="inbox-photo" />
                  <span className="collect-name">
                    <strong>{student.name}</strong>
                    <span className="row-sub">
                      {[gradeLabel(student.class), student.section, student.admission_no].filter(Boolean).join(" · ")}
                    </span>
                  </span>
                </button>
                {ledger && (
                  <span className="collect-due">
                    <strong className={dueNow > 0 ? "is-due" : "is-paid"}>{dueNow > 0 ? rupees(dueNow) : "Nothing due"}</strong>
                    <span className="row-sub">{dueNow > 0 ? `due now${later > 0 ? ` · ${rupees(later)} later` : ""}` : later > 0 ? `${rupees(later)} later` : "all clear"}</span>
                  </span>
                )}
              </div>
              {error && <p className="field-error">{error}</p>}
              {!ledger && !error && <Loader block />}
              {ledger && <CollectForm key={student.id} dues={ledger.dues} sid={[...ledger.dues].sort(payOrder).at(-1)?.session_id} onCancel={onClose} onSave={save} />}
            </>
          )}
        </div>
      </section>
    </div>
  );
}

// Search by name, admission no. or parent's phone; before typing, the
// students who owe the most.
function StudentPicker({ students, onPick }) {
  const [q, setQ] = useState("");
  const matches = useMemo(() => {
    const t = q.trim().toLowerCase();
    const live = students.filter((s) => s.status !== "left");
    if (!t) return live.filter((s) => Number(s.fee_due) > 0).sort((a, b) => Number(b.fee_due) - Number(a.fee_due)).slice(0, 6);
    const digits = t.replace(/\D/g, "");
    return live
      .filter((s) => `${s.name} ${s.admission_no ?? ""} ${s.parent_name ?? ""}`.toLowerCase().includes(t) || (digits.length >= 4 && String(s.parent_phone ?? "").replace(/\D/g, "").includes(digits)))
      .slice(0, 8);
  }, [students, q]);
  return (
    <div className="picker">
      <label className="search">
        <Icon name="search" />
        <input autoFocus placeholder="Student name, admission no. or parent’s phone" value={q} onChange={(e) => setQ(e.target.value)} />
      </label>
      {!q && matches.length > 0 && <p className="row-sub collect-hint">Owe the most</p>}
      <ul className="picker-list">
        {matches.map((s) => (
          <li key={s.id}>
            <button onClick={() => onPick(s)}>
              <Photo person={s} className="inbox-photo collect-photo" />
              <span>
                <strong>{s.name}</strong>
                <span className="row-sub">
                  {[s.admission_no, gradeLabel(s.class), s.section].filter(Boolean).join(" · ")}
                </span>
              </span>
              {Number(s.fee_due) > 0 ? <span className="badge badge-warning">{rupees(s.fee_due)}</span> : <span className="badge badge-success">Nothing due</span>}
            </button>
          </li>
        ))}
        {q && matches.length === 0 && <li><Empty small title="No matches" /></li>}
      </ul>
    </div>
  );
}
