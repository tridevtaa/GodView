import Empty from "./Empty.jsx";
import { useCallback, useEffect, useMemo, useState } from "react";
import { linkSibling, listSiblings, unlinkSibling } from "../data/api.js";
import { classOf } from "./StudentPicker.jsx";
import Icon from "./Icon.jsx";

// Brothers and sisters in the school, on the student's Details. Linking is
// both ways: A's sibling B shows A as a sibling too, and so do the rest of
// their siblings. Students with the same parent phone are suggested.
// students: the session's students (names and classes come from there).
export default function StudentSiblings({ person, students, canEdit, onOpenStudent }) {
  const [ids, setIds] = useState(null);
  const [adding, setAdding] = useState(false);
  const [query, setQuery] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [confirm, setConfirm] = useState(false);

  const load = useCallback(async () => {
    try {
      setIds(await listSiblings(person.id));
      setError("");
    } catch (err) {
      setIds([]);
      setError(err?.code === "PGRST202" ? "Siblings need the latest database update." : "Couldn’t load siblings.");
    }
  }, [person.id]);

  useEffect(() => {
    load();
  }, [load]);

  const byId = useMemo(() => new Map(students.map((s) => [s.id, s])), [students]);
  const siblings = (ids ?? []).map((id) => byId.get(id) ?? { id, name: "Student not in this session" });
  const linked = new Set([person.id, ...(ids ?? [])]);

  const phone = (s) => s.parent_phone || s.father_phone || "";
  const suggested = useMemo(
    () => (phone(person) ? students.filter((s) => !linked.has(s.id) && phone(s) === phone(person)).slice(0, 3) : []),
    [students, person, ids] // eslint-disable-line react-hooks/exhaustive-deps
  );
  const q = query.trim().toLowerCase();
  const results = q.length < 2 ? [] : students.filter((s) => !linked.has(s.id) && (s.name.toLowerCase().includes(q) || String(s.admission_no ?? "").toLowerCase() === q)).slice(0, 6);

  async function run(fn) {
    setBusy(true);
    setError("");
    try {
      await fn();
      await load();
      return true;
    } catch {
      setError("That didn’t go through. Try again.");
      return false;
    } finally {
      setBusy(false);
    }
  }

  const add = async (s) => {
    if (await run(() => linkSibling(person.id, s.id))) {
      setQuery("");
      setAdding(false);
    }
  };

  if (ids === null) return null;
  if (!siblings.length && !canEdit) return null;

  const option = (s, hint) => (
    <li key={s.id}>
      <button type="button" disabled={busy} onClick={() => add(s)}>
        <span>
          <strong>{s.name}</strong> <span className="row-sub">{[classOf(s), s.admission_no, hint].filter(Boolean).join(" · ")}</span>
        </span>
        <Icon name="plus" size={15} />
      </button>
    </li>
  );

  return (
    <section className="profile-group profile-facts g-siblings">
      <div className="parents-view">
        <div className="parents-head">
          <h4>Siblings</h4>
          {canEdit && !adding && (
            <button type="button" className="icon-btn-sm" onClick={() => setAdding(true)} aria-label="Add a sibling" title="Add a sibling">
              <Icon name="plus" size={16} />
            </button>
          )}
        </div>
        {siblings.length === 0 ? (
          <Empty small about="family" title="No siblings linked" />
        ) : (
          <ul className="sib-list">
            {siblings.map((s) => (
              <li key={s.id}>
                <button type="button" className="sib-open" onClick={() => byId.has(s.id) && onOpenStudent?.(s.id)}>
                  <strong>{s.name}</strong>
                  {byId.has(s.id) && <span className="row-sub">{[classOf(s), s.admission_no].filter(Boolean).join(" · ")}</span>}
                </button>
              </li>
            ))}
          </ul>
        )}
        {canEdit && siblings.length > 0 && !adding && (
          <div className="tc-actions">
            {confirm ? (
              <span className="cancel-confirm">
                <span className="row-sub">Unlink {person.name} from these siblings?</span>
                <button className="link-btn link-danger" disabled={busy} onClick={() => run(unlinkSibling.bind(null, person.id)).then(() => setConfirm(false))}>
                  Unlink
                </button>
                <button className="link-btn" onClick={() => setConfirm(false)}>
                  Keep
                </button>
              </span>
            ) : (
              <button type="button" className="link-btn" onClick={() => setConfirm(true)}>
                Unlink from siblings
              </button>
            )}
          </div>
        )}
        {canEdit && adding && (
          <div className="sib-add">
            <input className="input" placeholder="Search a student by name or adm. no." value={query} onChange={(e) => setQuery(e.target.value)} autoFocus />
            {results.length > 0 && <ul className="sib-results">{results.map((s) => option(s))}</ul>}
            {q.length >= 2 && !results.length && <Empty small title="No matches" />}
            {!q && suggested.length > 0 && (
              <>
                <span className="row-sub">Same parent phone</span>
                <ul className="sib-results">{suggested.map((s) => option(s))}</ul>
              </>
            )}
            <div>
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => (setAdding(false), setQuery(""))}>
                Cancel
              </button>
            </div>
          </div>
        )}
        {error && <p className="field-error">{error}</p>}
      </div>
    </section>
  );
}
