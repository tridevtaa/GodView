import Empty from "./Empty.jsx";
import { useEffect, useMemo, useState } from "react";
import { duesUpTo } from "../data/api.js";
import { downloadCsv } from "../data/exportCsv.js";
import { rupees } from "../data/money.js";
import { gradeOptions, gradeRank } from "./GradeFilter.jsx";
import { gradeLabel } from "./PersonCard.jsx";
import StatCards from "./StatCards.jsx";
import Icon from "./Icon.jsx";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const round = (v) => Math.round(v * 100) / 100;

// The session's months, April to March: { key: "YYYY-MM", label: "Aug 2026" }
function sessionMonths(session) {
  const start = Number((session.starts_on ?? session.name).slice(0, 4));
  return Array.from({ length: 12 }, (_, i) => {
    const m = ((3 + i) % 12) + 1;
    const y = start + (m < 4 ? 1 : 0);
    return { key: `${y}-${String(m).padStart(2, "0")}`, label: `${MONTHS[m - 1]} ${y}` };
  });
}

// Fees > Month-wise dues: everyone who still owes on dues due by the end of
// the picked month (earlier months and old balances included), tuition and
// transport apart. Owners and admins download it with Sr. no., name, father's name,
// contact and admission no.
export default function FeeDuesReport({ school, role, session, students, header, onOpenStudent }) {
  const months = useMemo(() => sessionMonths(session), [session]);
  const thisMonth = new Date().toISOString().slice(0, 7);
  const [month, setMonth] = useState(() => (months.some((m) => m.key === thisMonth) ? thisMonth : months.at(-1).key));
  const [grade, setGrade] = useState("");
  const [rows, setRows] = useState(null);
  const [error, setError] = useState(false);
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let stale = false;
    setRows(null);
    setError(false);
    duesUpTo(school.id, session.id, month).then(
      (r) => !stale && setRows(r),
      () => !stale && setError(true)
    );
    return () => {
      stale = true;
    };
  }, [school.id, session.id, month, attempt]);

  const grades = useMemo(() => gradeOptions(students), [students]);
  const list = useMemo(() => {
    const byId = new Map(students.map((s) => [s.id, s]));
    return (rows ?? [])
      .map((r) => ({ ...r, s: byId.get(r.student_id), total: r.tuition + r.transport }))
      .filter((r) => r.s && r.total > 0.009 && (!grade || r.s.class === grade))
      .sort(
        (a, b) =>
          gradeRank(a.s.class ?? "") - gradeRank(b.s.class ?? "") ||
          (a.s.class ?? "").localeCompare(b.s.class ?? "") ||
          (a.s.section ?? "").localeCompare(b.s.section ?? "") ||
          a.s.name.localeCompare(b.s.name)
      );
  }, [rows, students, grade]);
  const sum = list.reduce((t, r) => ({ tuition: t.tuition + r.tuition, transport: t.transport + r.transport }), { tuition: 0, transport: 0 });
  const label = months.find((m) => m.key === month)?.label ?? month;
  const klass = (s) => (s.class ? gradeLabel(s.class) + (s.section ? ` ${s.section}` : "") : "");
  const contact = (s) => s.parent_phone || s.father_phone || s.mother_phone || "";

  function download() {
    downloadCsv(
      ["Sr. No.", "Name", "Father's name", "Contact", "Adm. No.", "Class", "Tuition fee due", "Transport fee due", "Total due"],
      [
        ...list.map((r, i) => [i + 1, r.s.name, r.s.parent_name, contact(r.s), r.s.admission_no, klass(r.s), round(r.tuition), round(r.transport), round(r.total)]),
        ["", "Total", "", "", "", "", round(sum.tuition), round(sum.transport), round(sum.tuition + sum.transport)],
      ],
      `${school.slug}-dues-up-to-${month}${grade ? `-class-${grade}` : ""}.csv`
    );
  }

  return (
    <>
      <StatCards
        items={[
          {
            tone: "due",
            label: `Due up to ${label}`,
            value: rows === null ? undefined : rupees(sum.tuition + sum.transport),
            note: rows !== null && (
              <span className="sw-facts">
                <span>
                  {list.length} {list.length === 1 ? "student" : "students"}
                </span>
                <span>{rupees(sum.tuition)} tuition</span>
                <span>{rupees(sum.transport)} transport</span>
              </span>
            ),
          },
        ]}
      />
      {header()}

      <section className="panel report-panel md-panel">
        <div className="panel-title panel-title-row md-controls">
          <label className="md-field">
            <span className="row-sub">Dues up to</span>
            <select className="select" value={month} onChange={(e) => setMonth(e.target.value)}>
              {months.map((m) => (
                <option key={m.key} value={m.key}>
                  {m.label}
                </option>
              ))}
            </select>
          </label>
          <label className="md-field">
            <span className="row-sub">Class</span>
            <select className="select" value={grade} onChange={(e) => setGrade(e.target.value)}>
              <option value="">All classes</option>
              {grades.map((g) => (
                <option key={g.value} value={g.value}>
                  {gradeLabel(g.value)}
                </option>
              ))}
            </select>
          </label>
          {(role === "owner" || role === "admin" || role === "accountant") && (
            <button type="button" className="btn btn-secondary btn-sm md-download" onClick={download} disabled={!list.length}>
              <Icon name="download" /> Download
            </button>
          )}
        </div>

        {error ? (
          <div className="notice notice-error report-retry">
            <span>Couldn’t load the dues.</span>
            <button type="button" className="btn btn-secondary btn-sm" onClick={() => setAttempt((n) => n + 1)}>
              Try again
            </button>
          </div>
        ) : rows === null ? (
          <div className="card card-skeleton att-skeleton" aria-busy="true" />
        ) : !list.length ? (
          <Empty small done about="payment" title={`Nobody owes anything up to ${label}`} />
        ) : (
          <div className="md-scroll">
            <table className="ci-table md-table">
              <thead>
                <tr>
                  <th>Sr.</th>
                  <th>Name</th>
                  <th>Father’s name</th>
                  <th>Contact</th>
                  <th>Adm. no.</th>
                  <th>Class</th>
                  <th className="md-num">Tuition</th>
                  <th className="md-num">Transport</th>
                  <th className="md-num">Total</th>
                </tr>
              </thead>
              <tbody>
                {list.map((r, i) => (
                  <tr key={r.student_id} className="ci-row" onClick={() => onOpenStudent?.(r.student_id, "fees")}>
                    <td>{i + 1}</td>
                    <td>
                      <strong>{r.s.name}</strong>
                    </td>
                    <td>{r.s.parent_name}</td>
                    <td>{contact(r.s)}</td>
                    <td>{r.s.admission_no}</td>
                    <td>{klass(r.s)}</td>
                    <td className="md-num">{r.tuition > 0 ? rupees(r.tuition) : "–"}</td>
                    <td className="md-num">{r.transport > 0 ? rupees(r.transport) : "–"}</td>
                    <td className="md-num md-total">{rupees(r.total)}</td>
                  </tr>
                ))}
              </tbody>
              <tfoot>
                <tr>
                  <td />
                  <td colSpan={5}>
                    <strong>Total</strong>
                  </td>
                  <td className="md-num">{rupees(sum.tuition)}</td>
                  <td className="md-num">{rupees(sum.transport)}</td>
                  <td className="md-num md-total">{rupees(sum.tuition + sum.transport)}</td>
                </tr>
              </tfoot>
            </table>
          </div>
        )}
      </section>
    </>
  );
}
