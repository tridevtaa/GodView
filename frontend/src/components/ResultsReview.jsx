import { useEffect, useMemo, useState } from "react";
import { listMembers, sessionResultsAll } from "../data/api.js";
import { gradeRank } from "./GradeFilter.jsx";
import { gradeLabel } from "./PersonCard.jsx";
import Icon from "./Icon.jsx";

// Results, read-only, for the people who check them (an academic head, the
// principal): every test entered this session, grouped by exam, one row per
// class and subject with how many have marks, the class average and who
// entered them. Tap a row for its marks.

const classText = (c, s) => `${gradeLabel(c)}${s ? ` · ${s}` : ""}`;
const pct = (m, max) => (max ? Math.round((m / max) * 100) : null);
const day = (iso) => new Date(iso).toLocaleDateString("en-IN", { day: "numeric", month: "short" });
const tone = (p) => (p === null ? "" : p >= 75 ? "is-good" : p >= 50 ? "is-mid" : "is-low");

export default function ResultsReview({ school, session, students, onOpenStudent }) {
  const [rows, setRows] = useState(null);
  const [names, setNames] = useState({});
  const [error, setError] = useState("");
  const [exam, setExam] = useState("");
  const [open, setOpen] = useState("");

  useEffect(() => {
    if (!session) return;
    setRows(null);
    setError("");
    sessionResultsAll(session.id).then(setRows, () => setError("Couldn’t load results. Check your connection and try again."));
    // Staff names for "entered by" (an email until they load)
    listMembers(school.id).then(
      (ms) => setNames(Object.fromEntries(ms.filter((m) => m.full_name).map((m) => [m.email, m.full_name]))),
      () => {}
    );
  }, [school.id, session]);

  const byId = useMemo(() => new Map(students.map((s) => [s.id, s])), [students]);
  // Class size: the students on roll in each class and section
  const size = useMemo(() => {
    const m = new Map();
    for (const s of students) {
      if (!s.class || s.status === "left" || s.status === "inactive") continue;
      const k = `${s.class}|${s.section ?? ""}`;
      m.set(k, (m.get(k) ?? 0) + 1);
    }
    return m;
  }, [students]);

  // exam -> tests (class, section, subject) with their marks
  const exams = useMemo(() => {
    const tests = new Map();
    for (const r of rows ?? []) {
      const s = byId.get(r.student_id);
      if (!s) continue;
      const key = `${r.exam}|${s.class}|${s.section ?? ""}|${r.subject}`;
      if (!tests.has(key)) tests.set(key, { key, exam: r.exam, klass: s.class, section: s.section ?? "", subject: r.subject, marks: [], by: new Set(), at: "" });
      const t = tests.get(key);
      t.marks.push({ student: s, marks: r.marks === null ? null : Number(r.marks), max: Number(r.max_marks) || null });
      t.by.add(r.updated_by || r.entered_by);
      if (r.updated_at > t.at) t.at = r.updated_at;
    }
    const groups = new Map();
    for (const t of tests.values()) {
      const got = t.marks.filter((m) => m.marks !== null && m.max);
      t.entered = got.length;
      t.avg = got.length ? pct(got.reduce((a, m) => a + m.marks, 0), got.reduce((a, m) => a + m.max, 0)) : null;
      t.marks.sort((a, b) => (Number(a.student.roll_no) || 999) - (Number(b.student.roll_no) || 999) || a.student.name.localeCompare(b.student.name));
      groups.set(t.exam, [...(groups.get(t.exam) ?? []), t]);
    }
    // Latest exam first; classes in order, then subjects
    return [...groups]
      .map(([name, list]) => ({
        name,
        at: list.reduce((a, t) => (t.at > a ? t.at : a), ""),
        tests: list.sort((a, b) => gradeRank(a.klass) - gradeRank(b.klass) || a.section.localeCompare(b.section) || a.subject.localeCompare(b.subject)),
      }))
      .sort((a, b) => b.at.localeCompare(a.at));
  }, [rows, byId]);

  const who = (emails) =>
    [...emails]
      .filter(Boolean)
      .map((e) => names[e] ?? e.split("@")[0])
      .join(", ");

  if (error) return <p className="field-error">{error}</p>;
  if (rows === null) return <div className="card card-skeleton" aria-busy="true" />;
  if (!exams.length)
    return (
      <div className="empty">
        <p>No results entered yet this session.</p>
      </div>
    );

  const shown = exam ? exams.filter((x) => x.name === exam) : exams;
  return (
    <div className="rr">
      {exams.length > 1 && (
        <select className="select rr-exam" value={exam} onChange={(e) => setExam(e.target.value)} aria-label="Exam">
          <option value="">All exams</option>
          {exams.map((x) => (
            <option key={x.name} value={x.name}>
              {x.name}
            </option>
          ))}
        </select>
      )}
      {shown.map((x) => (
        <section key={x.name} className="panel rr-exam-panel">
          <h2 className="panel-title">{x.name}</h2>
          {x.tests.map((t) => {
            const on = open === t.key;
            const of = size.get(`${t.klass}|${t.section}`) ?? t.marks.length;
            return (
              <div key={t.key} className={`rr-test${on ? " is-open" : ""}`}>
                <button type="button" className="row rr-row" onClick={() => setOpen(on ? "" : t.key)} aria-expanded={on}>
                  <span className="row-main">
                    <span className="row-title">
                      {classText(t.klass, t.section)} · {t.subject}
                    </span>
                    <span className="row-sub">
                      {t.entered} of {of} · {who(t.by)} · {day(t.at)}
                    </span>
                  </span>
                  {t.avg !== null && <span className={`rr-avg ${tone(t.avg)}`}>{t.avg}%</span>}
                  <Icon name="chevronDown" size={16} className="rr-chev" />
                </button>
                {on && (
                  <ol className="rr-marks">
                    {t.marks.map(({ student, marks, max }) => (
                      <li key={student.id}>
                        <button type="button" className="link-btn rr-name" onClick={() => onOpenStudent?.(student.id)}>
                          {student.roll_no ? <span className="rr-roll">{student.roll_no}</span> : null}
                          {student.name}
                        </button>
                        <span className={`rr-mark ${marks === null ? "is-absent" : tone(pct(marks, max))}`}>{marks === null ? "Absent" : `${marks} / ${max}`}</span>
                      </li>
                    ))}
                  </ol>
                )}
              </div>
            );
          })}
        </section>
      ))}
    </div>
  );
}
