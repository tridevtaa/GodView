import Empty from "./Empty.jsx";
import { useEffect, useMemo, useRef, useState } from "react";
import { deleteResult, listResults, saveResult } from "../data/api.js";
import Icon from "./Icon.jsx";
import ReportCard from "./ReportCard.jsx";
import Loader from "./Loader.jsx";

const EMPTY = { exam: "", subject: "", marks: "", max_marks: "100" };
const pct = (r) => (r.marks !== null && r.max_marks ? Math.round((r.marks / r.max_marks) * 100) : null);

// Marks per exam and subject for the session being viewed.
export default function StudentResults({ school, person, sessionId, me, isAdmin, canWrite, autoFocus }) {
  const first = useRef(null);
  useEffect(() => {
    if (autoFocus) first.current?.focus();
  }, [autoFocus]);
  const [results, setResults] = useState(null);
  const [form, setForm] = useState(EMPTY);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [card, setCard] = useState(false);

  useEffect(() => {
    let cancelled = false;
    listResults(person.id, sessionId).then(
      (rows) => !cancelled && setResults(rows),
      () => !cancelled && setError("Couldn’t load results.")
    );
    return () => {
      cancelled = true;
    };
  }, [person.id, sessionId]);

  const byExam = useMemo(() => {
    const groups = new Map();
    (results ?? []).forEach((r) => groups.set(r.exam, [...(groups.get(r.exam) ?? []), r]));
    return [...groups];
  }, [results]);
  const exams = byExam.map(([exam]) => exam);

  const invalid =
    !form.exam.trim() ||
    !form.subject.trim() ||
    form.marks === "" ||
    Number(form.marks) < 0 ||
    (form.max_marks !== "" && Number(form.marks) > Number(form.max_marks));

  async function submit(e) {
    e.preventDefault();
    if (invalid) return;
    setBusy(true);
    setError("");
    try {
      const saved = await saveResult(person.school_id, sessionId, person.id, form);
      setResults((rs) => [...(rs ?? []).filter((r) => r.id !== saved.id), saved]);
      setForm((f) => ({ ...EMPTY, exam: f.exam, max_marks: f.max_marks }));
    } catch {
      setError("Couldn’t save the result. Try again.");
    } finally {
      setBusy(false);
    }
  }

  async function remove(id) {
    try {
      await deleteResult(id);
      setResults((rs) => rs.filter((r) => r.id !== id));
    } catch {
      setError("Couldn’t delete that result.");
    }
  }

  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  return (
    <div className="results">
      {school && byExam.length > 0 && (
        <div className="results-tools">
          <button className="btn btn-secondary btn-sm" onClick={() => setCard(true)}>
            <Icon name="file" /> Report card
          </button>
        </div>
      )}
      {card && <ReportCard school={school} person={person} sessionId={sessionId} results={results} onClose={() => setCard(false)} />}
      {results === null ? (
        <Loader block />
      ) : byExam.length === 0 ? (
        <Empty title="No results yet" />
      ) : (
        byExam.map(([exam, rows]) => {
          const scored = rows.filter((r) => r.marks !== null && r.max_marks);
          const total = scored.reduce((s, r) => s + Number(r.marks), 0);
          const max = scored.reduce((s, r) => s + Number(r.max_marks), 0);
          return (
            <table key={exam} className="result-table">
              <caption>
                {exam}
                {max > 0 && (
                  <span>
                    {total} / {max} · {Math.round((total / max) * 100)}%
                  </span>
                )}
              </caption>
              <tbody>
                {rows
                  .sort((a, b) => a.subject.localeCompare(b.subject))
                  .map((r) => (
                    <tr key={r.id}>
                      <th scope="row">{r.subject}</th>
                      <td>
                        {r.marks ?? "Not entered"}
                        {r.max_marks ? ` / ${r.max_marks}` : ""}
                      </td>
                      <td className="result-pct">{pct(r) !== null ? `${pct(r)}%` : ""}</td>
                      <td className="result-actions">
                        {canWrite && (r.entered_by === me || isAdmin) && (
                          <button className="icon-btn-sm" onClick={() => remove(r.id)} aria-label={`Delete ${r.subject}`} title="Delete">
                            <Icon name="trash" size={15} />
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
              </tbody>
            </table>
          );
        })
      )}

      {canWrite && (
        <form className="result-form" onSubmit={submit}>
          {/* The exam is set once; it stays filled for the next subject. */}
          <label className="result-exam">
            <span className="sr-only">Exam</span>
            <input ref={first} className="input" list="exam-names" placeholder="Exam, e.g. Term 1" value={form.exam} onChange={set("exam")} />
          </label>
          <datalist id="exam-names">
            {exams.map((x) => (
              <option key={x} value={x} />
            ))}
          </datalist>
          <div className="result-line">
            <input className="input" placeholder="Subject" value={form.subject} onChange={set("subject")} aria-label="Subject" />
            <input className="input input-num" type="number" inputMode="decimal" min="0" step="0.5" placeholder="Marks" value={form.marks} onChange={set("marks")} aria-label="Marks" />
            <span className="row-sub">/</span>
            <input className="input input-num" type="number" inputMode="decimal" min="1" step="0.5" placeholder="Max" value={form.max_marks} onChange={set("max_marks")} aria-label="Out of" />
            <button className="btn btn-primary btn-sm result-save" disabled={busy || invalid} aria-label="Save result">
              {busy ? "…" : <Icon name="check" />}
            </button>
          </div>
        </form>
      )}
      {error && <p className="field-error">{error}</p>}
    </div>
  );
}
