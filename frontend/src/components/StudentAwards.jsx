import Empty from "./Empty.jsx";
import { useEffect, useState } from "react";
import { addAward, deleteAward, listAwards } from "../data/api.js";
import { localDay } from "../data/dates.js";
import Icon from "./Icon.jsx";

const KINDS = [["sports", "Sports"], ["academic", "Academic"], ["cultural", "Cultural"], ["environment", "Environment"], ["other", "Other"]];

// One student's awards. Parents see them on their Home too.
export default function StudentAwards({ schoolId, studentId, me, canAdd = false, canRemoveAny = false, className = "profile-group" }) {
  const [rows, setRows] = useState(null);
  const [form, setForm] = useState(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    let live = true;
    listAwards({ studentId }).then((r) => live && setRows(r), () => {});
    return () => {
      live = false;
    };
  }, [studentId]);
  if (!rows || (!rows.length && !canAdd)) return null;

  async function save(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      const saved = await addAward(schoolId, studentId, form);
      setRows((xs) => [saved, ...xs].sort((a, b) => b.won_on.localeCompare(a.won_on)));
      setForm(null);
    } catch {
      setError("Couldn’t save it. Try again.");
    }
    setBusy(false);
  }
  async function remove(r) {
    if (!window.confirm(`Remove “${r.title}”?`)) return;
    try {
      await deleteAward(r.id);
      setRows((xs) => xs.filter((x) => x.id !== r.id));
    } catch {
      setError("Couldn’t remove it. Try again.");
    }
  }

  return (
    <section className={`${className} awards`}>
      <h3 className="facts-title">
        Awards
        {canAdd && !form && (
          <button type="button" className="link-btn" onClick={() => setForm({ title: "", category: "sports", won_on: localDay(new Date()) })}>Add</button>
        )}
      </h3>
      {form && (
        <form className="awards-form" onSubmit={save}>
          <input className="input" value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} placeholder="e.g. Gold in the district relay" aria-label="Award" maxLength={120} required autoFocus />
          <div className="hw-due" role="radiogroup" aria-label="Kind">
            {KINDS.map(([k, l]) => (
              <button type="button" key={k} role="radio" aria-checked={form.category === k} className={`chip-btn${form.category === k ? " is-on" : ""}`} onClick={() => setForm({ ...form, category: k })}>{l}</button>
            ))}
          </div>
          <input className="input" type="date" value={form.won_on} max={localDay(new Date())} onChange={(e) => setForm({ ...form, won_on: e.target.value })} aria-label="Date" required />
          <div className="hw-form-foot">
            <button type="button" className="btn btn-secondary" onClick={() => setForm(null)}>Cancel</button>
            <button className="btn btn-primary" disabled={busy || !form.title.trim()}>{busy ? "Saving…" : "Save"}</button>
          </div>
        </form>
      )}
      {error && <p className="field-error">{error}</p>}
      {rows.length > 0 ? (
        <ul className="vis-list">
          {rows.map((r) => (
            <li key={r.id}>
              <Icon name="trophy" size={18} />
              <span className="vis-main">
                <strong>{r.title}</strong>
                <span className="row-sub">{KINDS.find(([k]) => k === r.category)?.[1]} · {new Date(`${r.won_on}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" })}</span>
              </span>
              {(canRemoveAny || (canAdd && r.created_by === me?.toLowerCase())) && (
                <button type="button" className="icon-btn-sm" onClick={() => remove(r)} aria-label={`Remove ${r.title}`} title="Remove"><Icon name="trash" size={15} /></button>
              )}
            </li>
          ))}
        </ul>
      ) : (
        !form && <Empty small title="No awards yet" />
      )}
    </section>
  );
}
