import Empty from "./Empty.jsx";
import { useEffect, useMemo, useState } from "react";
import { sessionConcessions, sessionFeeLines } from "../data/api.js";
import { downloadCsv } from "../data/exportCsv.js";
import { rupees } from "../data/money.js";
import { gradeRank } from "./GradeFilter.jsx";
import { gradeLabel } from "./PersonCard.jsx";
import StatCards from "./StatCards.jsx";
import Icon from "./Icon.jsx";

// Fees > Class-wise: this session's fees for each grade, and its
// sections on a tap. Fees less concessions is what's collected plus what's
// still due, now or later. Students no longer in a class keep a row of their
// own, so the totals match the Overview.
const NO_CLASS = "No class";
const blank = () => ({ students: new Set(), fees: 0, concession: 0, collected: 0, dueNow: 0, dueLater: 0 });
function add(t, line) {
  t.students.add(line.student_id);
  t.fees += line.fees;
  t.concession += line.concession;
  t.collected += line.collected;
  t.dueNow += line.dueNow;
  t.dueLater += line.dueLater;
}

export default function FeeClassReport({ school, session, students, header, onOpenStudent }) {
  const [lines, setLines] = useState(null);
  const [error, setError] = useState(false);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    let stale = false;
    setLines(null);
    setError(false);
    sessionFeeLines(session.id).then(
      (r) => !stale && setLines(r),
      () => !stale && setError(true)
    );
    return () => {
      stale = true;
    };
  }, [session.id, attempt]);

  const { grades, total } = useMemo(() => {
    const byId = new Map(students.map((s) => [s.id, s]));
    const map = new Map();
    const sum = blank();
    for (const line of lines ?? []) {
      const s = byId.get(line.student_id);
      const klass = s?.class || NO_CLASS;
      if (!map.has(klass)) map.set(klass, { klass, ...blank(), sections: new Map() });
      const g = map.get(klass);
      const sec = s?.section || "";
      if (!g.sections.has(sec)) g.sections.set(sec, { section: sec, ...blank() });
      add(g, line);
      add(g.sections.get(sec), line);
      add(sum, line);
    }
    const order = [...map.values()].sort((a, b) => (a.klass === NO_CLASS) - (b.klass === NO_CLASS) || gradeRank(a.klass) - gradeRank(b.klass) || a.klass.localeCompare(b.klass));
    return { grades: order, total: sum };
  }, [lines, students]);

  const [open, setOpen] = useState(() => new Set());
  const flip = (k) =>
    setOpen((o) => {
      const next = new Set(o);
      if (!next.delete(k)) next.add(k);
      return next;
    });
  const name = (g) => (g.klass === NO_CLASS ? NO_CLASS : gradeLabel(g.klass));
  const cells = (t) => [t.students.size, t.fees, t.concession, t.collected, t.dueNow, t.dueLater];

  function download() {
    const rows = [];
    for (const g of grades) {
      rows.push([name(g), "", ...cells(g)]);
      const parts = [...g.sections.values()];
      if (parts.length > 1 || parts[0]?.section) parts.forEach((s) => rows.push([name(g), s.section || "No section", ...cells(s)]));
    }
    rows.push(["Total", "", ...cells(total)]);
    downloadCsv(["Class", "Section", "Students", "Fees", "Concession", "Collected", "Due now", "Due later"], rows, `${school.slug}-fees-by-class-${session.name}.csv`);
  }

  const row = (label, t, extra = {}) => (
    <>
      <span className="cf-name">{label}</span>
      <span className="cf-num" data-label="Students">
        {t.students.size.toLocaleString("en-IN")}
      </span>
      <span className="cf-num" data-label="Fees">
        {rupees(t.fees)}
      </span>
      <span className="cf-num" data-label="Concession">
        {rupees(t.concession)}
      </span>
      <span className="cf-num" data-label="Collected">
        {rupees(t.collected)}
      </span>
      <span className="cf-num cf-due" data-label="Due now">
        {rupees(t.dueNow)}
      </span>
      <span className="cf-num" data-label="Due later">
        {rupees(t.dueLater)}
      </span>
      <span className="cf-more">{extra.chevron}</span>
    </>
  );

  // Not zeroes or "no fees": we just don't know yet
  if (error)
    return (
      <>
        {header()}
        <div className="notice notice-error report-retry">
          <span>Couldn’t load the report.</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={() => setAttempt((n) => n + 1)}>
            Try again
          </button>
        </div>
      </>
    );

  return (
    <>
      <StatCards
        items={[
          {
            tone: "due",
            label: `Due now: ${session.name}`,
            value: lines === null ? undefined : rupees(total.dueNow),
            note: lines !== null && (
              <span className="sw-facts">
                <span>{rupees(total.collected)} collected</span>
                <span>{rupees(total.concession)} concessions</span>
                <span>{rupees(total.dueLater)} due later</span>
              </span>
            ),
          },
        ]}
      />
      {header()}

      {lines === null ? (
        <div className="card card-skeleton att-skeleton" aria-busy="true" />
      ) : !grades.length ? (
        <Empty about="class fees" title="No fees set up yet" text="Set them in Fee structure." />
      ) : (
        <section className="panel report-panel">
          <div className="panel-title panel-title-row">
            <h2>By class</h2>
            <button type="button" className="btn btn-secondary btn-sm" onClick={download}>
              <Icon name="download" /> Download
            </button>
          </div>
          <div className="cf-table">
            <div className="cf-row cf-head" aria-hidden="true">
              <span>Class</span>
              <span>Students</span>
              <span>Fees</span>
              <span>Concession</span>
              <span>Collected</span>
              <span>Due now</span>
              <span>Due later</span>
              <span />
            </div>
            {grades.map((g) => {
              const parts = [...g.sections.values()].sort((a, b) => a.section.localeCompare(b.section));
              const can = parts.length > 1 || Boolean(parts[0]?.section);
              const isOpen = open.has(g.klass);
              const body = row(name(g), g, { chevron: can && <Icon name="chevronDown" size={16} /> });
              return (
                <div key={g.klass} className={`cf-group${isOpen ? " is-open" : ""}`}>
                  {can ? (
                    <button type="button" className="cf-row" onClick={() => flip(g.klass)} aria-expanded={isOpen}>
                      {body}
                    </button>
                  ) : (
                    <div className="cf-row">{body}</div>
                  )}
                  {isOpen &&
                    parts.map((s) => (
                      <div key={s.section} className="cf-row cf-sub">
                        {row(s.section || "No section", s)}
                      </div>
                    ))}
                </div>
              );
            })}
            <div className="cf-row cf-total">{row("Total", total)}</div>
          </div>
        </section>
      )}
      {lines !== null && <Concessions school={school} session={session} students={students} onOpenStudent={onOpenStudent} />}
    </>
  );
}

const shortDay = (t) => (t ? new Date(t).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" }) : "");

// Every concession this session: who, which fee, how much, and the remark.
// from/to (days): only those given in that period (Fees > Report).
export function Concessions({ school, session, students, onOpenStudent, from, to }) {
  const [rows, setRows] = useState(null);
  useEffect(() => {
    let stale = false;
    setRows(null);
    sessionConcessions(session.id).then(
      (r) => !stale && setRows(r),
      () => !stale && setRows([])
    );
    return () => {
      stale = true;
    };
  }, [session.id]);
  const byId = useMemo(() => new Map(students.map((s) => [s.id, s])), [students]);
  const day = (t) => (t ? new Date(t).toLocaleDateString("en-CA") : "");
  const all = rows ?? [];
  const list = from && to ? all.filter((r) => r.concession_at && day(r.concession_at) >= from && day(r.concession_at) <= to) : all;
  if (!list.length) return null;
  const klass = (s) => (s ? [gradeLabel(s.class), s.section].filter(Boolean).join(" · ") : "");
  const sum = list.reduce((t, r) => t + Number(r.concession), 0);
  const fee = (r) => [r.head?.name ?? "Fee", r.label].filter(Boolean).join(" · ");

  function download() {
    downloadCsv(
      ["Student", "Reg no.", "Class", "Fee", "Concession", "Remark", "Given by", "Given on"],
      [
        ...list.map((r) => {
          const s = byId.get(r.student_id);
          return [s?.name ?? "", s?.admission_no ?? "", klass(s), fee(r), Number(r.concession), r.concession_reason ?? "", r.concession_by ?? "", r.concession_at ? r.concession_at.slice(0, 10) : ""];
        }),
        ["Total", "", "", "", sum, "", "", ""],
      ],
      `${school.slug}-concessions-${from && to ? `${from}-to-${to}` : session.name}.csv`
    );
  }

  return (
    <section className="panel report-panel">
      <div className="panel-title panel-title-row">
        <h2>
          {from && to ? "Concessions given" : "Concessions"} <span className="cc-total">{rupees(sum)}</span>
        </h2>
        <button type="button" className="btn btn-secondary btn-sm" onClick={download}>
          <Icon name="download" /> Download
        </button>
      </div>
      <ul className="cc-list">
        {list.map((r) => {
          const s = byId.get(r.student_id);
          return (
            <li key={r.id}>
              <span className="cc-who">
                {onOpenStudent && s ? (
                  <button type="button" className="link-btn" onClick={() => onOpenStudent(r.student_id, "fees")}>
                    {s.name}
                  </button>
                ) : (
                  <strong>{s?.name ?? "Student"}</strong>
                )}
                <span className="row-sub">{[klass(s), fee(r)].filter(Boolean).join(" · ")}</span>
              </span>
              <span className="cc-reason">
                {r.concession_reason || <span className="row-sub">No remark</span>}
                {(r.concession_by || r.concession_at) && <span className="row-sub">{[r.concession_by, shortDay(r.concession_at)].filter(Boolean).join(" · ")}</span>}
              </span>
              <strong className="cc-amount">{rupees(r.concession)}</strong>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
