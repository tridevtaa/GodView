import { useCallback, useEffect, useMemo, useState, useRef } from "react";
import { createPortal } from "react-dom";
import { downloadCsv } from "../data/exportCsv.js";
import { monthlyAttendance, attendanceOverview, leaveOn, listAssignments, loadAttendance, saveAttendance } from "../data/api.js";
import { peek, swr } from "../data/cache.js";
import { gradeRank } from "./GradeFilter.jsx";
import { Photo, classText } from "./PersonCard.jsx";
import Icon from "./Icon.jsx";
import { picUrl } from "../data/icons.js";
import StatCards from "./StatCards.jsx";
import { EmptyPic } from "./FactCard.jsx";
import ClassSwitcher from "./ClassSwitcher.jsx";
import { haptic } from "../pwa/haptics.js";
import { localDay as iso, today as todayIso } from "../data/dates.js";

// Late is tracked separately and counts as present in attendance rates.
export const MARKS = [
  ["present", "P", "Present"],
  ["absent", "A", "Absent"],
  ["late", "T", "Late"],
  ["leave", "L", "Leave"],
];
const shift = (day, n) => iso(new Date(new Date(`${day}T12:00:00`).getTime() + n * 864e5));
const dayText = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { weekday: "long", day: "numeric", month: "short" });
const timeText = (t) => new Date(t).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });

// The morning register. Teachers open their class, everyone starts Present
// (or Leave, if a leave request was approved), they tap the exceptions and
// save. Owners and admins also get an overview of every class for the day.
// tilesAt: where the overview's tiles go, above the page's switch.
export default function AttendancePage({ school, session, students, isAdmin, me, readOnly = false, onOpenStudent, tilesAt = null }) {
  const [day, setDay] = useState(todayIso());
  // Classes this person is class teacher of (only they mark attendance;
  // owners and admins can mark any class).
  const [mine, setMine] = useState(null);
  useEffect(() => {
    if (isAdmin || !session) return setMine([]);
    listAssignments(school.id).then(
      (rows) => setMine(rows.filter((a) => a.session_id === session.id && a.email === me && a.is_class_teacher)),
      () => setMine([])
    );
  }, [school.id, session, me, isAdmin]);
  // readOnly: the principal sees every class but marks none.
  const canMark = (g) => !readOnly && (isAdmin || (mine ?? []).some((a) => a.class === g.klass && (!a.section || a.section === g.section)));
  const allGroups = useMemo(() => {
    const m = new Map();
    // Inactive students aren't in the register (or its counts).
    for (const s of students.filter((x) => x.status !== "inactive")) {
      if (!s.class || s.status === "left") continue;
      const key = `${s.class}|${s.section ?? ""}`;
      m.set(key, [...(m.get(key) ?? []), s]);
    }
    return [...m]
      .sort(([a], [b]) => {
        const [ca, sa] = a.split("|");
        const [cb, sb] = b.split("|");
        return gradeRank(ca) - gradeRank(cb) || sa.localeCompare(sb);
      })
      .map(([key, kids]) => ({
        key,
        klass: key.split("|")[0],
        section: key.split("|")[1],
        kids: kids.sort((x, y) => (Number(x.roll_no) || 999) - (Number(y.roll_no) || 999) || x.name.localeCompare(y.name)),
      }));
  }, [students]);
  // A class in-charge sees only the class (or classes) they're in charge of.
  const groups = useMemo(() => (isAdmin ? allGroups : allGroups.filter(canMark)), [allGroups, isAdmin, mine]); // eslint-disable-line react-hooks/exhaustive-deps
  // Teachers land on their class; admins on the overview.
  const [open, setOpen] = useState(isAdmin ? "" : null);
  useEffect(() => {
    if (isAdmin || open !== null || mine === null || !groups.length) return;
    setOpen(groups[0].key);
  }, [groups, isAdmin, open, mine]);

  if (!session) return <p className="notice">Import your students first; attendance is kept per session.</p>;
  const group = groups.find((g) => g.key === open);

  return (
    <>
      {/* One row: the class switch on the left, the day on the right */}
      <div className="att-bar">
        {mine === null ? (
          <span />
        ) : !groups.length ? (
          <p className="notice">
            {isAdmin ? "No classes this session yet." : "You’re not a class in-charge this session. The owner sets class in-charges in Staff, App access."}
          </p>
        ) : isAdmin ? (
          <ClassSwitcher groups={groups} value={open ?? ""} onChange={setOpen} allLabel="All classes" />
        ) : groups.length === 1 ? (
          // One class in charge: just its name.
          <p className="att-class-row">
            <span className="att-class-name">{classText(groups[0].klass, groups[0].section)}</span>
          </p>
        ) : (
          // In charge of more than one class: switch between them.
          <nav className="hw-filter att-mine" aria-label="Your classes">
            {groups.map((g) => (
              <button type="button" key={g.key} className={open === g.key ? "is-on" : ""} onClick={() => setOpen(g.key)}>
                {classText(g.klass, g.section)}
              </button>
            ))}
          </nav>
        )}
        <div className="att-day">
          <button className="btn-icon" onClick={() => setDay((d) => shift(d, -1))} aria-label="Previous day">
            <Icon name="arrowLeft" size={18} />
          </button>
          <label className="att-day-pick">
            <strong>{day === todayIso() ? "Today" : dayText(day)}</strong>
            {day === todayIso() && (
              <span className="row-sub">{new Date(`${day}T12:00:00`).toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short" })}</span>
            )}
            <input type="date" value={day} max={todayIso()} onChange={(e) => e.target.value && setDay(e.target.value)} aria-label="Pick a day" />
          </label>
          <button className="btn-icon" onClick={() => setDay((d) => shift(d, 1))} disabled={day >= todayIso()} aria-label="Next day">
            <Icon name="arrowRight" size={18} />
          </button>
        </div>
      </div>

      {groups.length > 0 && <MonthReport key={`${session.id}|${day.slice(0,7)}`} session={session.id} month={day.slice(0,7)} groups={groups} onOpenStudent={onOpenStudent} />}
      {group ? (
        <Register me={me} key={`${school.id}|${session.id}|${me}|${group.key}|${day}`} school={school} session={session} day={day} group={group} canMark={canMark(group)} viewer={readOnly} onOpenStudent={onOpenStudent} />
      ) : isAdmin && groups.length > 0 ? (
        <Overview session={session} day={day} onOpen={setOpen} tilesAt={tilesAt} />
      ) : null}
    </>
  );
}

function Register({ me, school, session, day, group, canMark, viewer, onOpenStudent }) {
  const key = `gv.att.${me}.${school.id}.${session.id}.${day}.${group.key}`;
  const initial = useRef({});
  const recorded = useRef(new Set());
  const [draft, setDraft] = useState("");
  const [attempt, setAttempt] = useState(0);
  const [marks, setMarks] = useState(null); // student id -> status
  const [saved, setSaved] = useState(null); // { by, at } when already marked
  const [dirty, setDirty] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [done, setDone] = useState(false);

  useEffect(() => {
    if (!dirty && !busy) return;
    const warn = (e) => {e.preventDefault();e.returnValue = "";};
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [dirty, busy]);

  function change(next) {
    const changes = Object.keys(next).filter((id) => next[id] !== initial.current[id]).map((id) => [id, initial.current[id], next[id]]);
    setMarks(next);
    setDone(false);
    setDirty(changes.length > 0);
    try {
      if (changes.length) sessionStorage.setItem(key, JSON.stringify({ at: Date.now(), changes }));
      else sessionStorage.removeItem(key);
      setDraft("Draft kept in this tab · not submitted");
    } catch {setDraft("Not submitted. Leave this page open until saved.");}
  }

  useEffect(() => {
    let cancelled = false;
    setError("");
    Promise.all([loadAttendance(session.id, day), leaveOn(session.id, day)]).then(
      ([rows, onLeave]) => {
        if (cancelled) return;
        const got = new Map(rows.map((r) => [r.student_id, r]));
        const leave = new Set(onLeave);
        const m = {};
        let last = null;
        for (const k of group.kids) {
          const r = got.get(k.id);
          m[k.id] = r?.status ?? (leave.has(k.id) ? "leave" : canMark ? "present" : "");
          if (r && (!last || r.marked_at > last.marked_at)) last = r;
        }
        initial.current = { ...m };
        recorded.current = new Set(got.keys());
        let restored = false;
        try {
          const data = canMark && JSON.parse(sessionStorage.getItem(key));
          if (data && Date.now() - data.at < 86400000) {
            for (const [id, old, value] of data.changes) {
              if (m[id] === old && MARKS.some(([v]) => v === value)) {
                m[id] = value;
                restored = true;
              } else if (m[id] !== value) setError("Some marks changed. Review the current register before saving.");
            }
          } else if (data) sessionStorage.removeItem(key);
        } catch { /* Storage is optional. */ }
        setDirty(restored);
        if (restored) setDraft("Restored draft · not submitted");
        setMarks(m);
        setSaved(last ? { by: last.marked_by, at: last.marked_at } : null);
      },
      () => !cancelled && setError("Couldn’t load the register. Check your connection and try again.")
    );
    return () => {
      cancelled = true;
    };
  }, [session.id, day, group, canMark, key, attempt]);

  const counts = useMemo(() => {
    const c = { present: 0, absent: 0, late: 0, leave: 0 };
    for (const v of Object.values(marks ?? {})) if (v) c[v] += 1;
    return c;
  }, [marks]);

  const set = (id, status) => change({ ...marks, [id]: status });

  async function save() {
    setBusy(true);
    setError("");
    try {
      await saveAttendance(school.id, session.id, day, Object.entries(marks)
        .filter(([id, value]) => !recorded.current.has(id) || value !== initial.current[id])
        .map(([student_id, status]) => ({ student_id, status })));
      initial.current = { ...marks };
      recorded.current = new Set(Object.keys(marks));
      try {sessionStorage.removeItem(key);} catch { /* optional */ }
      haptic("success");
      setSaved({ by: "you", at: new Date().toISOString() });
      setDirty(false);
      setDone(true);
    } catch {
      setError("Couldn’t save attendance. Check your connection and try again.");
    } finally {
      setBusy(false);
    }
  }

  if (error && !marks) return <p className="notice notice-error">{error} <button className="link-btn" onClick={() => setAttempt((v) => v + 1)}>Retry</button></p>;
  if (!marks) return <div className="card card-skeleton att-skeleton" />;
  const complete = group.kids.every((k) => recorded.current.has(k.id));

  return (
    <section className="att-register">
      <div className="att-register-head">
        <div>
          {/* The class is named above the card already. */}
          <h2 className="sr-only">{classText(group.klass, group.section)}</h2>
          <p className="row-sub">
            {saved
              ? `Marked by ${saved.by} at ${timeText(saved.at)}`
              : canMark
                ? "Not marked yet: everyone starts as present. Tap anyone who isn’t."
                : "Not marked yet."}
          </p>
          {!canMark && <p className="att-readonly">{viewer ? "View only." : "Only this class’s class teacher marks attendance. You can see it here."}</p>}
        </div>
        {canMark && (
        <button
          className="btn btn-secondary btn-sm"
          disabled={busy}
          onClick={() => change(Object.fromEntries(Object.entries(marks).map(([id, v]) => [id, v === "leave" ? "leave" : "present"])))}
        >
          All present
        </button>
        )}
      </div>

      <p className="row-sub">P Present · A Absent · T Late · L Leave</p>
      {dirty && <p role="status">{draft} <button className="link-btn" disabled={busy} onClick={() => change(initial.current)}>Discard draft</button></p>}
      <ul className="att-list">
        {group.kids.map((k) => (
          <li key={k.id} className={`att-row is-${marks[k.id]}`}>
            <button type="button" className="att-who" onClick={() => onOpenStudent(k.id)}>
              <Photo person={k} className="att-photo" />
              <span className="att-name">
                <strong>{k.name}</strong>
                {k.roll_no && <span className="row-sub">Roll {k.roll_no}</span>}
              </span>
            </button>
            <span className="att-marks" role="radiogroup" aria-label={`${k.name} attendance`}>
              {MARKS.map(([v, short, label]) => (
                <button key={v} role="radio" aria-checked={marks[k.id] === v} aria-label={label} title={label} disabled={!canMark || busy} className={`att-mark att-${v}${marks[k.id] === v ? " is-on" : ""}`} onClick={() => set(k.id, v)}>
                  {short}
                </button>
              ))}
            </span>
          </li>
        ))}
      </ul>

      {canMark && (
      <div className="att-save">
        <span className="att-tally">
          <b className="t-present">{counts.present}</b> present · <b className="t-absent">{counts.absent}</b> absent
          {counts.late > 0 && (
            <>
              {" "}
              · <b className="t-late">{counts.late}</b> late
            </>
          )}
          {counts.leave > 0 && (
            <>
              {" "}
              · <b className="t-leave">{counts.leave}</b> leave
            </>
          )}
        </span>
        {error && <span className="field-error">{error}</span>}
        <button className="btn btn-primary" onClick={save} disabled={busy || (!dirty && complete)}>
          <Icon name="check" />
          {busy ? "Saving…" : done ? "Saved" : complete && !dirty ? "Saved" : "Save attendance"}
        </button>
      </div>
      )}
    </section>
  );
}

function Overview({ session, day, onOpen, tilesAt }) {
  const [rows, setRows] = useState(null);
  const [error, setError] = useState("");
  useEffect(() => {
    const key = `att-overview:${session.id}:${day}`;
    if (!peek(key)) setRows(null);
    swr(
      key,
      () => attendanceOverview(session.id, day).then((r) => r.sort((a, b) => gradeRank(a.class) - gradeRank(b.class) || a.section.localeCompare(b.section))),
      setRows
    ).catch(() => setError("Couldn’t load the overview."));
  }, [session.id, day]);

  if (error) return <p className="notice notice-error">{error}</p>;

  const list = rows ?? [];
  const present = list.reduce((t, r) => t + Number(r.present) + Number(r.late), 0);
  const marked = list.reduce((t, r) => t + Number(r.students) - Number(r.unmarked), 0);
  const absent = list.reduce((t, r) => t + Number(r.absent), 0);
  const notMarked = list.filter((r) => Number(r.unmarked) > 0);
  const noTeacher = list.filter((r) => !r.class_teacher).length;
  const tiles =
    tilesAt &&
    createPortal(
      <StatCards
        items={[
          {
            color: "green",
            label: "Present",
            value: !rows ? undefined : marked ? present : "–",
            note: rows && (
              <span className="sw-facts">
                {marked > 0 && <span>{Math.round((present / marked) * 100)}% attendance</span>}
                {marked > 0 && <span>{absent} absent</span>}
                <span>{notMarked.length ? `${notMarked.length} class${notMarked.length === 1 ? "" : "es"} incomplete` : "All classes marked"}</span>
              </span>
            ),
          },
        ]}
      />,
      tilesAt
    );
  if (!rows)
    return (
      <>
        {tiles}
        <div className="card card-skeleton att-skeleton" />
      </>
    );

  return (
    <>
      {tiles}
      <section className="panel">
        <h2 className="panel-title">Classes</h2>
        {noTeacher > 0 && <p className="row-sub att-ov-hint">{noTeacher} without a class teacher. Star one in Staff, App access.</p>}
        <ul className="att-overview">
          {rows.map((r) => {
            const m = Number(r.students) - Number(r.unmarked);
            const pct = m ? Math.round(((Number(r.present) + Number(r.late)) / m) * 100) : 0;
            return (
              <li key={`${r.class}|${r.section}`}>
                <button onClick={() => onOpen(`${r.class}|${r.section}`)}>
                  <span className="att-ov-name">{Number(r.unmarked)>0 && m>0 && <strong>{r.unmarked} left · </strong>}
                    {classText(r.class, r.section)}
                    {r.class_teacher && <span className="row-sub">{r.class_teacher}</span>}
                  </span>
                  {m === 0 ? (
                    <span className="badge badge-danger">Not marked</span>
                  ) : (
                    <span className="att-ov-bar" title={`${pct}% present`}>
                      <span style={{ width: `${pct}%` }} />
                    </span>
                  )}
                  <span className="att-ov-nums">
                    {m === 0 ? `${r.students} student${Number(r.students) === 1 ? "" : "s"}` : `${Number(r.present) + Number(r.late)}/${m}${Number(r.absent) ? ` · ${r.absent} absent` : ""}`}
                  </span>
                </button>
              </li>
            );
          })}
        </ul>
      </section>
    </>
  );
}

const VIEWS = [["absent", "Missed a day"], ["often", "3 or more"], ["all", "Everyone"]];
const PAGE = 40;

// The month, a square a day for each student: whoever missed most comes first.
function MonthReport({ session, month, groups, onOpenStudent }) {
  const [open, setOpen] = useState(false);
  const [rows, setRows] = useState(null); // false: couldn't load
  const [view, setView] = useState("absent");
  const [shown, setShown] = useState(PAGE);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    if (!open) return;
    let live = true;
    setRows(null);
    monthlyAttendance(session, month).then((r) => live && setRows(r), () => live && setRows(false));
    return () => {
      live = false;
    };
  }, [open, session, month, attempt]);

  const [year, number] = month.split("-").map(Number);
  const first = new Date(year, number - 1, 1);
  const name = first.toLocaleDateString("en-IN", { month: "long" });
  const short = first.toLocaleDateString("en-IN", { month: "short" });
  const days = Array.from({ length: new Date(year, number, 0).getDate() }, (_, i) => i + 1);
  const all = useMemo(() => {
    const by = new Map();
    for (const r of rows || []) by.set(r.student_id, { ...by.get(r.student_id), [Number(r.day.slice(-2))]: r.status });
    return groups
      .flatMap((g) => g.kids.map((kid) => ({ kid, marks: by.get(kid.id) ?? {} })))
      .map((r) => ({ ...r, missed: Object.keys(r.marks).filter((d) => r.marks[d] === "absent") }))
      .sort((a, b) => b.missed.length - a.missed.length);
  }, [rows, groups]);
  const pick = (v) => all.filter((r) => v === "all" || r.missed.length >= (v === "often" ? 3 : 1));
  const list = pick(view);

  const download = () =>
    downloadCsv(
      ["Student", "Admission no.", "Class", "Section", ...MARKS.map((m) => m[2]), ...days],
      (view === "often" ? list : all).map(({ kid, marks }) => [
        kid.name, kid.admission_no, kid.class, kid.section,
        ...MARKS.map(([s]) => Object.values(marks).filter((v) => v === s).length),
        ...days.map((d) => marks[d] || ""),
      ]),
      `attendance-${month}.csv`
    );

  return (
    <section className={`panel mr${open ? " is-open" : ""}`}>
      <button type="button" className="mr-head" aria-expanded={open} onClick={() => setOpen((v) => !v)}>
        <img src={picUrl("calendar")} alt="" width={40} height={40} />
        <span>
          <strong>{name}</strong>
          <span className="row-sub">Who missed school, day by day</span>
        </span>
        <Icon name="chevronDown" size={18} />
      </button>
      {open && rows === false && <p className="mr-note">Couldn’t load the month. <button className="link-btn" onClick={() => setAttempt((n) => n + 1)}>Retry</button></p>}
      {open && rows === null && <div className="card-skeleton mr-skeleton" />}
      {open && rows && (
        <>
          <div className="mr-bar">
            <div className="hw-filter" role="group" aria-label="Show">
              {VIEWS.map(([v, label]) => (
                <button type="button" key={v} className={view === v ? "is-on" : ""} aria-pressed={view === v} onClick={() => { setView(v); setShown(PAGE); }}>
                  {label} <span>{pick(v).length}</span>
                </button>
              ))}
            </div>
            <button type="button" className="btn btn-secondary btn-sm" disabled={!all.length} onClick={download}>Download CSV</button>
          </div>
          {list.length ? (
            <ul className="mr-list">
              {list.slice(0, shown).map(({ kid, marks, missed }) => (
                <li key={kid.id}>
                  <button type="button" onClick={() => onOpenStudent(kid.id)}>
                    <Photo person={kid} className="att-photo" />
                    <span className="mr-who">
                      <strong>{kid.name}</strong>
                      <span className="row-sub">{classText(kid.class, kid.section)}</span>
                    </span>
                    <span className="mr-days" aria-hidden="true" style={{ "--days": days.length }}>
                      {days.map((d) => (
                        <i key={d} className={marks[d] ? `att-${marks[d]}` : ""} title={`${d} ${short}: ${MARKS.find(([v]) => v === marks[d])?.[2] ?? "Not marked"}`} />
                      ))}
                    </span>
                    <span className={`mr-count${missed.length ? " is-on" : ""}`}>
                      <b>{missed.length}</b> absent
                      {missed.length > 0 && <span className="sr-only">, on {missed.join(", ")} {short}</span>}
                    </span>
                  </button>
                </li>
              ))}
            </ul>
          ) : (
            <div className="mr-none">
              <EmptyPic name="attendance" done={rows.length > 0} />
              <strong>{!rows.length ? `Nothing marked in ${name} yet` : view === "often" ? "No one missed 3 days" : "No one missed a day"}</strong>
            </div>
          )}
          <div className="mr-foot">
            <span className="mr-key">
              {MARKS.map(([v, , label]) => <span key={v}><i className={`att-${v}`} />{label}</span>)}
            </span>
            {list.length > shown && <button type="button" className="link-btn" onClick={() => setShown((n) => n + PAGE)}>Show {Math.min(PAGE, list.length - shown)} more</button>}
          </div>
        </>
      )}
    </section>
  );
}
