import { useEffect, useMemo, useState } from "react";
import { createPortal } from "react-dom";
import { gradeLabel } from "./PersonCard.jsx";
import { gradeOptions } from "./GradeFilter.jsx";
import Icon from "./Icon.jsx";

// Fees overview: one Filter button for the lists on both tabs (Monthly fee
// and Transport). Grades, sections, active or inactive and how old the dues
// are; changes apply straight away and the button counts what's on. Uses the
// Students page's filter sheet styles.
// value: { grades: [], sections: [], dues, status }.
// status: "all", "active" or "inactive" (students who've left aren't listed).
// dues: "all" (anything pending), "late" (the school's late rule), or "1",
// "3", "6": the oldest unpaid due is at least that many months old.
export const NO_FEE_FILTER = { grades: [], sections: [], dues: "all", status: "all" };

export const DUES_OPTIONS = [
  ["all", "All pending"],
  ["late", "Late only"],
  ["1", "1+ month"],
  ["3", "3+ months"],
  ["6", "6+ months"],
];

export function feeFilterOn(f) {
  return (f.grades.length ? 1 : 0) + (f.sections.length ? 1 : 0) + (f.dues !== "all" ? 1 : 0) + (f.status !== "all" ? 1 : 0);
}

const localDay = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;

// "YYYY-MM-DD" n months before today (same day of month, clamped to the
// month's last day).
export function monthsAgo(n, today = new Date()) {
  const d = new Date(today.getFullYear(), today.getMonth() - n, 1);
  const last = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
  d.setDate(Math.min(today.getDate(), last));
  return localDay(d);
}

// Whole months since a "YYYY-MM-DD" due date (0 when not yet a month, or none).
export function monthsSince(date, today = new Date()) {
  if (!date) return 0;
  let n = 0;
  while (n < 120 && monthsAgo(n + 1, today) >= String(date).slice(0, 10)) n++;
  return n;
}

// Do a student's dues pass the Dues filter? late: past the late rule;
// oldest: the oldest unpaid due date ("YYYY-MM-DD").
export function feeDuesMatch(f, { late, oldest }) {
  if (f.dues === "all") return true;
  if (f.dues === "late") return !!late;
  return !!oldest && String(oldest).slice(0, 10) <= monthsAgo(Number(f.dues));
}

// Does a student pass the grade, section and status filters?
export function feeFilterMatch(f, s) {
  return (
    (!f.grades.length || f.grades.includes(s.class)) &&
    (!f.sections.length || f.sections.includes(s.section ?? "")) &&
    (f.status === "all" || (f.status === "inactive") === (s.status === "inactive"))
  );
}

export default function FeesFilter({ students, value, onChange, shown }) {
  const [open, setOpen] = useState(false);
  useEffect(() => {
    if (!open) return;
    const onKey = (e) => e.key === "Escape" && setOpen(false);
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [open]);

  const grades = useMemo(() => gradeOptions(students), [students]);
  // Sections of the picked grades (all grades when none picked)
  const sections = useMemo(() => {
    const set = new Set();
    for (const s of students) if (s.section && (!value.grades.length || value.grades.includes(s.class))) set.add(s.section);
    return [...set].sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));
  }, [students, value.grades]);

  const on = feeFilterOn(value);
  const flip = (list, v) => (list.includes(v) ? list.filter((x) => x !== v) : [...list, v]);
  const set = (patch) => onChange({ ...value, ...patch });
  const pickGrade = (g) => {
    const next = flip(value.grades, g);
    // Drop sections no longer in the picked grades
    const keep = new Set(students.filter((s) => !next.length || next.includes(s.class)).map((s) => s.section));
    set({ grades: next, sections: value.sections.filter((x) => keep.has(x)) });
  };

  return (
    <>
      <button type="button" className={`btn btn-secondary${on ? " is-active" : ""}`} onClick={() => setOpen(true)} aria-haspopup="dialog">
        <Icon name="filter" />
        Filter
        {on > 0 && <span className="filter-count">{on}</span>}
      </button>
      {open &&
        createPortal(
          <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && setOpen(false)}>
            <section className="filter-sheet" role="dialog" aria-modal="true" aria-label="Filter">
              <header className="filter-head">
                <h2>Filter</h2>
                <button type="button" className="btn-icon" onClick={() => setOpen(false)} aria-label="Close" title="Close">
                  <Icon name="x" size={18} />
                </button>
              </header>
              <div className="filter-body">
                <h3>Grade</h3>
                <div className="filter-chips">
                  <button type="button" className={`chip-btn${value.grades.length ? "" : " is-on"}`} onClick={() => set({ grades: [], sections: [] })}>
                    All
                  </button>
                  {grades.map((o) => (
                    <button key={o.value} type="button" className={`chip-btn${value.grades.includes(o.value) ? " is-on" : ""}`} onClick={() => pickGrade(o.value)}>
                      {gradeLabel(o.value)}
                    </button>
                  ))}
                </div>
                {sections.length > 1 && (
                  <>
                    <h3>Section</h3>
                    <div className="filter-chips">
                      <button type="button" className={`chip-btn${value.sections.length ? "" : " is-on"}`} onClick={() => set({ sections: [] })}>
                        All
                      </button>
                      {sections.map((x) => (
                        <button key={x} type="button" className={`chip-btn${value.sections.includes(x) ? " is-on" : ""}`} onClick={() => set({ sections: flip(value.sections, x) })}>
                          {x}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                <h3>Status</h3>
                <div className="filter-chips">
                  {[
                    ["all", "All"],
                    ["active", "Active"],
                    ["inactive", "Inactive"],
                  ].map(([v, label]) => (
                    <button key={v} type="button" className={`chip-btn${value.status === v ? " is-on" : ""}`} onClick={() => set({ status: v })}>
                      {label}
                    </button>
                  ))}
                </div>
                <h3>Dues</h3>
                <p className="row-sub filter-hint">Months: the oldest unpaid due is at least that old.</p>
                <div className="filter-chips">
                  {DUES_OPTIONS.map(([v, label]) => (
                    <button key={v} type="button" className={`chip-btn${value.dues === v ? " is-on" : ""}`} onClick={() => set({ dues: v })}>
                      {label}
                    </button>
                  ))}
                </div>
              </div>
              <footer className="filter-foot">
                <button type="button" className="link-btn" onClick={() => onChange(NO_FEE_FILTER)} disabled={!on}>
                  Clear all
                </button>
                <button type="button" className="btn btn-primary" onClick={() => setOpen(false)}>
                  Show {shown.toLocaleString("en-IN")} {shown === 1 ? "student" : "students"}
                </button>
              </footer>
            </section>
          </div>,
          document.body
        )}
    </>
  );
}
