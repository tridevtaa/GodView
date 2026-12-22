import { useState } from "react";
import { setHandIn } from "../data/api.js";
import Icon from "./Icon.jsx";

const NEXT = { none: "in", in: "late", late: null };
const WORD = { none: "Not yet", in: "Handed in", late: "Late" };

// Who has handed this homework in. A tap goes from not yet, to handed in, to
// late. marks: student id -> "in" or "late"
export default function HandIns({ schoolId, homework, kids, marks, me, readOnly = false, onMark }) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(() => new Set());
  const got = kids.filter((k) => marks.get(k.id)).length;

  async function mark(id, next) {
    const before = marks.get(id) ?? null;
    setError("");
    setSaving((x) => new Set(x).add(id));
    onMark(homework.id, id, next);
    try {
      await setHandIn(schoolId, homework.id, id, next, me);
    } catch {
      onMark(homework.id, id, before);
      setError("That didn’t save. Try again.");
    }
    setSaving((x) => new Set([...x].filter((k) => k !== id)));
  }

  if (!kids.length) return null;
  return (
    <div className="hand">
      <button type="button" className="hand-head" aria-expanded={open} onClick={() => setOpen((v) => !v)}>
        <span className="ha-line t-good" aria-hidden="true"><i style={{ width: `${(got / kids.length) * 100}%` }} /></span>
        <span className="row-sub">{got} of {kids.length} handed in</span>
        <Icon name="chevronDown" size={15} />
      </button>
      {open && (
        <ul className="hand-list">
          {kids.map((k) => {
            const state = marks.get(k.id) ?? "none";
            return (
              <li key={k.id}>
                <span>{k.name}</span>
                <button type="button" className={`hand-mark is-${state}`} disabled={readOnly || saving.has(k.id)} onClick={() => mark(k.id, NEXT[state])} aria-label={`${k.name}: ${WORD[state]}`}>
                  {WORD[state]}
                </button>
              </li>
            );
          })}
        </ul>
      )}
      {error && <p className="field-error">{error}</p>}
    </div>
  );
}
