import { useEffect, useState } from "react";
import { offboardPreview, offboardStaff, saveExitChecklist, undoLeaving } from "../data/api.js";
import { Photo } from "./PersonCard.jsx";
import Icon from "./Icon.jsx";

// Staff leaving the school (migration 20261214000000): the last working
// day and why, then a handover checklist on their profile. After the last
// day the database ends their app access, frees their classes and marks
// them Left (kept as former staff).

export const REASONS = [
  ["resigned", "Resigned"],
  ["retired", "Retired"],
  ["contract_ended", "Contract ended"],
  ["let_go", "Let go"],
  ["other", "Other"],
];
const CHECKLIST = [
  ["handover", "Work handed over"],
  ["property", "ID card and keys returned"],
  ["salary", "Final salary settled"],
  ["letter", "Relieving letter given"],
];
const todayIso = () => new Date().toLocaleDateString("en-CA");
const longDate = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
const reasonText = (r) => REASONS.find(([v]) => v === r)?.[1];

// Planned to leave, but the last day hasn't passed yet.
export const isLeaving = (p) => Boolean(p.left_on) && p.status !== "left";

// On the profile: a quiet start link, or what's planned / done with the
// checklist. canManage: Staff on Edit.
export function LeavingSection({ person, canManage, onUpdate }) {
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const left = person.status === "left";
  const planned = Boolean(person.left_on) || left;
  const checks = person.exit_checklist ?? {};

  if (!planned) {
    if (!canManage) return null;
    return (
      <>
        <button type="button" className="link-btn leave-start" onClick={() => setOpen(true)}>
          Leaving the school
        </button>
        {open && <LeaveDialog person={person} onClose={() => setOpen(false)} onDone={(changes) => (setOpen(false), onUpdate(person.id, changes))} />}
      </>
    );
  }

  async function tick(key) {
    const next = { ...checks, [key]: !checks[key] };
    onUpdate(person.id, { exit_checklist: next });
    try {
      await saveExitChecklist(person.id, next);
    } catch {
      onUpdate(person.id, { exit_checklist: checks });
      setError("Couldn’t save that. Try again.");
    }
  }
  async function undo() {
    setBusy(true);
    setError("");
    try {
      await undoLeaving(person.id);
      onUpdate(person.id, { status: "active", left_on: null, leaving_reason: null, leaving_note: null, exit_checklist: {} });
    } catch {
      setError("Couldn’t change that. Try again.");
    } finally {
      setBusy(false);
    }
  }

  const done = CHECKLIST.filter(([k]) => checks[k]).length;
  return (
    <section className="profile-group g-leaving">
      <h3 className="facts-title">{left ? "Left the school" : "Leaving"}</h3>
      <p className="leave-when">
        {left ? "Last day" : "Last working day"} <strong>{longDate(person.left_on)}</strong>
        {reasonText(person.leaving_reason) && <> · {reasonText(person.leaving_reason)}</>}
      </p>
      {person.leaving_note && <p className="row-sub">{person.leaving_note}</p>}
      <ul className="leave-checks" aria-label={`Handover, ${done} of ${CHECKLIST.length} done`}>
        {CHECKLIST.map(([key, label]) => (
          <li key={key}>
            <label className={checks[key] ? "is-done" : ""}>
              <input type="checkbox" checked={Boolean(checks[key])} onChange={() => tick(key)} disabled={!canManage} />
              {label}
            </label>
          </li>
        ))}
      </ul>
      {error && <p className="field-error">{error}</p>}
      {canManage && (
        <button type="button" className="link-btn" onClick={undo} disabled={busy}>
          {left ? "They’re back: make active" : "Not leaving after all"}
        </button>
      )}
    </section>
  );
}

// The last working day and why, with what will happen.
function LeaveDialog({ person, onClose, onDone }) {
  const [info, setInfo] = useState(null);
  const [day, setDay] = useState(todayIso());
  const [reason, setReason] = useState("");
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    offboardPreview(person.id).then(
      (p) => (p ? setInfo(p) : setError("You can’t change staff records.")),
      () => setError("Couldn’t check this profile. Check your connection.")
    );
  }, [person.id]);
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, busy]);

  const first = person.name?.split(" ")[0] || "They";
  const now = day <= todayIso();
  const happens = info
    ? [
        info.access ? `${first}’s app access ends` : null,
        info.classes?.length ? `Freed for someone else: ${info.classes.join(", ")}` : null,
        info.reports > 0
          ? `${info.reports} ${info.reports === 1 ? "person who reports" : "people who report"} to ${first} ${info.manager ? `move to ${info.manager}` : "no longer report to anyone"}`
          : null,
        `${first} moves to Former staff; every record stays`,
      ].filter(Boolean)
    : [];

  async function confirm() {
    setBusy(true);
    setError("");
    try {
      const result = await offboardStaff(person.id, day, reason, note);
      onDone({ left_on: day, leaving_reason: reason, leaving_note: note.trim() || null, ...(result === "left" ? { status: "left" } : {}) });
    } catch (e) {
      setError(e?.hint === "is-self" ? "You can’t do this for yourself." : e?.hint === "is-owner" ? "An owner can’t be marked as leaving." : "Couldn’t save. Check your connection and try again.");
      setBusy(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={() => !busy && onClose()}>
      <section className="modal del-person leave-person" role="dialog" aria-modal="true" aria-label="Leaving the school" onClick={(e) => e.stopPropagation()}>
        <div className="del-top">
          <span className="del-icon leave-icon">
            <Icon name="logout" size={22} />
          </span>
          <button className="btn-icon" onClick={onClose} aria-label="Close" disabled={busy}>
            <Icon name="x" size={18} />
          </button>
        </div>
        <h2>Leaving the school</h2>
        <div className="del-who">
          <Photo person={person} className="inbox-photo" />
          <span>
            <strong>{person.name}</strong>
            {person.designation && <span className="row-sub">{person.designation}</span>}
          </span>
        </div>

        {info?.self ? (
          <p className="del-text">You can’t do this for yourself.</p>
        ) : (
          <>
            <label className="leave-field">
              <span>Last working day</span>
              <input className="input" type="date" value={day} onChange={(e) => setDay(e.target.value || todayIso())} />
            </label>
            <div className="leave-field">
              <span>Why</span>
              <div className="filter-chips">
                {REASONS.map(([v, label]) => (
                  <button key={v} type="button" className={`chip-btn${reason === v ? " is-on" : ""}`} aria-pressed={reason === v} onClick={() => setReason(v)}>
                    {label}
                  </button>
                ))}
              </div>
            </div>
            <input className="input" value={note} onChange={(e) => setNote(e.target.value)} maxLength={500} placeholder="Note (optional)" aria-label="Note" />
            {happens.length > 0 && (
              <>
                <p className="del-text">{now ? "Right away:" : `After ${longDate(day)}:`}</p>
                <ul className="del-list">
                  {happens.map((h) => (
                    <li key={h}>{h}</li>
                  ))}
                </ul>
              </>
            )}
          </>
        )}

        {error && <p className="field-error">{error}</p>}

        <footer className="del-foot">
          <button className="btn btn-secondary" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          {info && !info.self && (
            <button className="btn btn-primary" onClick={confirm} disabled={busy || !reason}>
              {busy ? "Saving…" : now ? "Confirm leaving" : "Plan leaving"}
            </button>
          )}
        </footer>
      </section>
    </div>
  );
}
