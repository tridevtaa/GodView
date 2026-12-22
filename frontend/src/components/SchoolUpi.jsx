import { useState } from "react";
import { setSchoolUpi } from "../data/api.js";
import Icon from "./Icon.jsx";

const VALID = /^[A-Za-z0-9._-]{2,128}@[A-Za-z][A-Za-z0-9.-]{1,64}$/;

// Owner only: the school's UPI ID, so parents can pay fees from their UPI
// app straight to the school's bank (no gateway, no fee). Empty: parents
// see "Pay at the school office".
export default function SchoolUpi({ school, onSaved }) {
  const [editing, setEditing] = useState(false);
  const [upi, setUpi] = useState(school.upi_id ?? "");
  const [name, setName] = useState(school.upi_name ?? school.name ?? "");
  const [code, setCode] = useState(school.upi_mcc ?? "");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const ok = !upi.trim() || VALID.test(upi.trim());

  async function save(e) {
    e.preventDefault();
    if (!ok) return setError("That doesn't look like a UPI ID. It looks like schoolname@okhdfcbank.");
    if (upi.trim() && code && (!/^[0-9]{4}$/.test(code) || code === "0000")) return setError("Use the four-digit merchant category code issued by the bank.");
    setSaving(true);
    setError("");
    try {
      const saved = await setSchoolUpi(school.id, upi, upi.trim() ? name : "", code || "upi_mcc" in school ? code : undefined);
      onSaved({ ...school, ...saved });
      setEditing(false);
    } catch {
      setError("Couldn't save. Check your connection and try again.");
    }
    setSaving(false);
  }

  return (
    <section className={`panel school-panel${editing ? " is-editing" : ""}`}>
      <div className="school-summary">
        <span className="school-logo">
          <Icon name="rupee" size={20} />
        </span>
        <div className="school-id">
          <h2 className="school-name">UPI for fees</h2>
          <p className="row-sub">{school.upi_id ? `Parents pay ${school.upi_id} from their UPI app` : "Let parents pay fees from their UPI app, straight to the school's bank. No fee."}</p>
        </div>
        <button type="button" className="btn btn-secondary btn-sm" onClick={() => (setEditing(!editing), setError(""))}>
          {editing ? "Close" : <><Icon name="edit" /> {school.upi_id ? "Edit" : "Set up"}</>}
        </button>
      </div>
      {editing && (
        <form className="school-body" onSubmit={save}>
          <div className="form-grid">
            <label>
              <span>School's UPI ID</span>
              <input value={upi} onChange={(e) => { setUpi(e.target.value); setCode(""); }} placeholder="e.g. tejasschool@icici" autoComplete="off" spellCheck={false} maxLength={120} />
            </label>
            <label>
              <span>Name on the account</span>
              <input value={name} onChange={(e) => setName(e.target.value)} maxLength={60} />
            </label>
            <label>
              <span>Merchant category code (optional)</span>
              <input value={code} onChange={(e) => setCode(e.target.value.trim())} inputMode="numeric" maxLength={4} />
              <small>Only enter the MCC issued by the bank for this UPI ID.</small>
            </label>
          </div>
          <p className="row-sub">Use the school's business UPI ID, from its bank or a business UPI app. Each payment then waits on Fees until someone finds its UTR in the bank and confirms it.</p>
          {error && <p className="field-error">{error}</p>}
          <div className="school-actions edit-foot">
            <span />
            <span className="edit-foot-right">
              <button className="btn btn-primary btn-sm" disabled={saving || !ok}>
                {saving ? "Saving…" : "Save"}
              </button>
            </span>
          </div>
        </form>
      )}
    </section>
  );
}
