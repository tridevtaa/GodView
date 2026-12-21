import { useEffect, useState } from "react";
import { NEEDS } from "../data/needs.js";
import { createPortal } from "react-dom";
import { gradeLabel } from "./PersonCard.jsx";
import Icon from "./Icon.jsx";

// Students page: one button in place of the row of filters. It opens a panel
// with the grades, the sort, active or inactive and "show only"; changes apply straight away, and
// the button counts what's on (the direction is SortArrow, beside it). grades: gradeOptions(); sort is
// always one of grade, fee or results; withSort, withFee and onNeed depend on what this person can use.
const SORT_START = { name: "asc", roll: "asc", admitted: "desc", grade: "asc", fee: "desc", perf: "asc" };
const SORT_FIRST = {
  name: { asc: "A to Z", desc: "Z to A" },
  roll: { asc: "Lowest roll first", desc: "Highest roll first" },
  admitted: { asc: "Earliest admission", desc: "Newest admission" },
  grade: { asc: "Junior first", desc: "Senior first" },
  fee: { asc: "Least due", desc: "Most due" },
  perf: { asc: "Lowest first", desc: "Highest first" },
};

// The sort's direction, in the toolbar.
export function SortArrow({ sort, onSort }) {
  const nextDir = sort.dir === "asc" ? "desc" : "asc";
  return (
    <button
      type="button"
      className="btn btn-secondary sort-arrow is-active"
      onClick={() => onSort({ by: sort.by, dir: nextDir })}
      aria-label={`${SORT_FIRST[sort.by][sort.dir]}. Switch to ${SORT_FIRST[sort.by][nextDir].toLowerCase()}`}
      title={SORT_FIRST[sort.by][sort.dir]}
    >
      <Icon name={sort.dir === "desc" ? "arrowDown" : "arrowUp"} />
    </button>
  );
}

// bus/onBus: Transport, "bus" (on the bus) or "none" (not); for those who see transport.
// gender/onGender: "F" (girls), "M" (boys) or "none" (not recorded); null is everyone.
// fee/onFee: "month" shows only those with a fee due this month (monthName) still unpaid; for fee readers.
export default function FilterSheet({ grades, sections = [], section, onSection, recent = [], openRecent, picked, onPick, sort, onSort, withSort, withFee, need, onNeed, bus = null, onBus, gender = null, onGender, fee = null, onFee, monthName, status, onStatus, shown }) {
  const [open, setOpen] = useState(false);
  useEffect(() => {
    if (!open) return;
    const onKey = (e) => e.key === "Escape" && setOpen(false);
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [open]);

  const on = (section ? 1 : 0) + (picked.length ? 1 : 0) + (need ? 1 : 0) + (bus ? 1 : 0) + (gender ? 1 : 0) + (fee ? 1 : 0) + (status !== "active" ? 1 : 0);
  const toggle = (g) => onPick(grades.map((o) => o.value).filter((v) => (v === g ? !picked.includes(v) : picked.includes(v))));
  const clear = () => {
    onSection?.("");
    onPick([]);
    onNeed?.(null);
    onBus?.(null);
    onGender?.(null);
    onFee?.(null);
    onStatus("active");
  };
  const sorts = [["grade", "Grade"], ["name", "Name"], ["roll", "Roll no."], ["admitted", "Admission date"], ...(withFee ? [["fee", "Fee due"]] : []), ["perf", "Results"]];
  const sortChip = ([by, label]) => (
    <button
      key={by}
      type="button"
      className={`chip-btn${sort.by === by ? " is-on" : ""}`}
      // The direction carries over from one sort to the next
      onClick={() => onSort({ by, dir: sort.by === by ? sort.dir : SORT_START[by] })}
    >
      {label}
    </button>
  );

  return (
    <>
      <button type="button" className={`btn btn-secondary${on ? " is-active" : ""}`} onClick={() => setOpen(true)} aria-haspopup="dialog">
        <Icon name="filter" />
        Filter &amp; sort
        {on > 0 && <span className="filter-count">{on}</span>}
      </button>
      {open &&
        createPortal(
          <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && setOpen(false)}>
            <section className="filter-sheet" role="dialog" aria-modal="true" aria-label="Filter and sort">
              <header className="filter-head">
                <h2>Filter &amp; sort</h2>
                <button type="button" className="btn-icon" onClick={() => setOpen(false)} aria-label="Close" title="Close">
                  <Icon name="x" size={18} />
                </button>
              </header>
              <div className="filter-body">
                {recent.length > 0 && (
                  <>
                    <h3>Recently viewed</h3>
                    <div className="filter-chips">
                      {recent.map((s) => (
                        <button key={s.id} type="button" className="chip-btn" onClick={() => { setOpen(false); openRecent(s.id); }}>
                          {s.name} · {[s.class, s.section].filter(Boolean).join(" ")}{s.admission_no ? " #" + s.admission_no : ""}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                <h3>Grade</h3>
                <div className="filter-chips">
                  <button type="button" className={`chip-btn${picked.length ? "" : " is-on"}`} onClick={() => onPick([])}>
                    All
                  </button>
                  {grades.map((o) => (
                    <button key={o.value} type="button" className={`chip-btn${picked.includes(o.value) ? " is-on" : ""}`} onClick={() => toggle(o.value)}>
                      {gradeLabel(o.value)}
                    </button>
                  ))}
                </div>
                {sections.length > 0 && (
                  <>
                    <h3>Section</h3>
                    <div className="filter-chips">
                      {["", ...sections].map((value) => (
                        <button type="button" key={value} className={`chip-btn${section === value ? " is-on" : ""}`} aria-pressed={section === value} onClick={() => onSection(value)}>
                          {value || "All"}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                {withSort && (
                  <>
                    <h3>Sort by</h3>
                    <div className="filter-chips">
                      {sorts.map(sortChip)}
                    </div>
                  </>
                )}
                <h3>Status</h3>
                <div className="filter-chips">
                  {[["active", "Active"], ["inactive", "Inactive"]].map(([v, label]) => (
                    <button key={v} type="button" className={`chip-btn${status === v ? " is-on" : ""}`} onClick={() => onStatus(v)}>
                      {label}
                    </button>
                  ))}
                </div>
                {onFee && (
                  <>
                    <h3>Fees</h3>
                    <div className="filter-chips">
                      {[[null, "All"], ["month", `Due in ${monthName}`]].map(([v, label]) => (
                        <button key={label} type="button" className={`chip-btn${fee === v ? " is-on" : ""}`} onClick={() => onFee(v)}>
                          {label}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                {onGender && (
                  <>
                    <h3>Gender</h3>
                    <div className="filter-chips">
                      {[[null, "All"], ["F", "Girls"], ["M", "Boys"], ["none", "Not set"]].map(([v, label]) => (
                        <button key={label} type="button" className={`chip-btn${gender === v ? " is-on" : ""}`} onClick={() => onGender(v)}>
                          {label}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                {onBus && (
                  <>
                    <h3>Transport</h3>
                    <div className="filter-chips">
                      {[[null, "All"], ["bus", "Takes the bus"], ["none", "No transport"]].map(([v, label]) => (
                        <button key={label} type="button" className={`chip-btn${bus === v ? " is-on" : ""}`} onClick={() => onBus(v)}>
                          {label}
                        </button>
                      ))}
                    </div>
                  </>
                )}
                {onNeed && (
                  <>
                    <h3>Show only</h3>
                    <div className="filter-chips">
                      {Object.entries(NEEDS).map(([key, n]) => (
                        <button key={key} type="button" className={`chip-btn${need === key ? " is-on" : ""}`} onClick={() => onNeed(need === key ? null : key)}>
                          {n.label}
                        </button>
                      ))}
                    </div>
                  </>
                )}
              </div>
              <footer className="filter-foot">
                <button type="button" className="link-btn" onClick={clear} disabled={!on}>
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
