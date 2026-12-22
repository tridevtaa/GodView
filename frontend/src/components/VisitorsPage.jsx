import { useEffect, useState } from "react";
import { addVisitor, deleteVisitor, listVisitors, signOutVisitor } from "../data/api.js";
import { localDay } from "../data/dates.js";
import Icon from "./Icon.jsx";

const PURPOSES = ["Meet a teacher", "Admission", "Fees", "Pick up a child", "Delivery", "Other"];
const time = (at) => new Date(at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
const dayName = (day, today) => (day === today ? "Today" : new Date(`${day}T12:00:00`).toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short" }));
const EMPTY = { name: "", phone: "", purpose: PURPOSES[0], meeting: "" };

// The front desk's register: who's here now, and the last seven days.
export default function VisitorsPage({ school, readOnly = false }) {
  const [rows, setRows] = useState(null);
  const [error, setError] = useState("");
  const [form, setForm] = useState(null);
  const [busy, setBusy] = useState(false);
  const today = localDay(new Date());

  useEffect(() => {
    const from = new Date();
    from.setDate(from.getDate() - 6);
    from.setHours(0, 0, 0, 0);
    let live = true;
    listVisitors(school.id, from.toISOString()).then((r) => live && setRows(r), () => live && setError("Couldn’t load the register. Check your connection and try again."));
    return () => {
      live = false;
    };
  }, [school.id]);

  const act = async (change, failed) => {
    setBusy(true);
    setError("");
    try {
      await change();
    } catch {
      setError(failed);
    }
    setBusy(false);
  };
  const save = (e) => {
    e.preventDefault();
    act(async () => {
      const saved = await addVisitor(school.id, form);
      setRows((xs) => [saved, ...(xs ?? [])]);
      setForm(null);
    }, "Couldn’t sign them in. Try again.");
  };
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  const here = (rows ?? []).filter((v) => !v.out_at);
  const gone = Map.groupBy ? Map.groupBy((rows ?? []).filter((v) => v.out_at), (v) => localDay(new Date(v.in_at))) : new Map([["", (rows ?? []).filter((v) => v.out_at)]]);
  const line = (v) => (
    <li key={v.id}>
      <span className="vis-main">
        <strong>{v.name}</strong>
        <span className="row-sub">{[v.purpose, v.meeting && `to see ${v.meeting}`, v.phone].filter(Boolean).join(" · ")}</span>
      </span>
      <span className="row-sub">{v.out_at ? `${time(v.in_at)} to ${time(v.out_at)}` : `In ${localDay(new Date(v.in_at)) === today ? "" : `${dayName(localDay(new Date(v.in_at)), today)}, `}${time(v.in_at)}`}</span>
      {!readOnly && !v.out_at && (
        <button type="button" className="btn btn-secondary" disabled={busy} onClick={() => act(async () => { const saved = await signOutVisitor(v.id); setRows((xs) => xs.map((x) => (x.id === v.id ? saved : x))); }, "Couldn’t sign them out. Try again.")}>
          Sign out
        </button>
      )}
      {!readOnly && v.out_at && (
        <button type="button" className="icon-btn-sm" disabled={busy} aria-label={`Remove ${v.name}`} title="Remove" onClick={() => window.confirm(`Remove ${v.name} from the register?`) && act(async () => { await deleteVisitor(v.id); setRows((xs) => xs.filter((x) => x.id !== v.id)); }, "Couldn’t remove them. Try again.")}>
          <Icon name="trash" size={15} />
        </button>
      )}
    </li>
  );

  return (
    <>
      <div className="page-header">
        <div className="page-meta">
          <h1 className="page-title">Visitors</h1>
        </div>
        {!readOnly && !form && (
          <div className="page-actions">
            <button type="button" className="btn btn-primary" onClick={() => setForm(EMPTY)}>
              <Icon name="plus" /> Sign in a visitor
            </button>
          </div>
        )}
      </div>
      {error && <p className="notice notice-error">{error}</p>}
      {form && (
        <form className="hw-form" onSubmit={save}>
          <input className="input" value={form.name} onChange={set("name")} placeholder="Name" aria-label="Name" maxLength={80} required autoFocus />
          <input className="input" type="tel" value={form.phone} onChange={set("phone")} placeholder="Phone" aria-label="Phone" maxLength={20} />
          <div className="hw-due" role="radiogroup" aria-label="Purpose">
            {PURPOSES.map((p) => (
              <button type="button" key={p} role="radio" aria-checked={form.purpose === p} className={`chip-btn${form.purpose === p ? " is-on" : ""}`} onClick={() => setForm({ ...form, purpose: p })}>
                {p}
              </button>
            ))}
          </div>
          <input className="input" value={form.meeting} onChange={set("meeting")} placeholder="Who they’re here to see" aria-label="Who they’re here to see" maxLength={80} />
          <div className="hw-form-foot">
            <button type="button" className="btn btn-secondary" onClick={() => setForm(null)}>Cancel</button>
            <button className="btn btn-primary" disabled={busy || !form.name.trim()}>{busy ? "Saving…" : "Sign in"}</button>
          </div>
        </form>
      )}
      {rows === null ? (
        !error && <div className="card card-skeleton hw-skeleton" />
      ) : !rows.length ? (
        <section className="hw-empty">
          <span className="hw-empty-icon"><Icon name="users" size={22} /></span>
          <strong>No visitors this week</strong>
        </section>
      ) : (
        <>
          {here.length > 0 && (
            <section className="hw-day">
              <h2 className="hw-day-title">On campus · {here.length}</h2>
              <ul className="vis-list">{here.map(line)}</ul>
            </section>
          )}
          {[...gone].map(([day, list]) => (
            <section key={day} className="hw-day">
              <h2 className="hw-day-title">{day ? dayName(day, today) : "Left"}</h2>
              <ul className="vis-list">{list.map(line)}</ul>
            </section>
          ))}
        </>
      )}
    </>
  );
}
