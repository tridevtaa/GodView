import { useCallback, useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { aiEmployeeJobs, nameAiEmployee, runAiJob } from "../data/api.js";
import { AI_JOBS, aiName, cleanName, goodName } from "../data/aiEmployee.js";
import { picUrl } from "../data/icons.js";
import { BASE, ClipStage, useClips } from "./GoddessStage.jsx";
import Icon from "./Icon.jsx";
import "./employee.css";

const still = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
const when = (at) => {
  const d = new Date(at);
  const time = d.toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
  return d.toDateString() === new Date().toDateString() ? time : d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
};

// Her in her room. hello: she greets first.
function Portrait({ hello = false, children }) {
  const m = useClips();
  const [greeting, setGreeting] = useState(hello);
  return (
    <div className="aie-portrait">
      <img src={`${BASE}still.jpg`} alt="" />
      {m?.clips && !still() && <ClipStage clips={m.clips} want={greeting ? "greet" : "idle"} after="idle" onShotEnd={() => setGreeting(false)} />}
      {children}
    </div>
  );
}

// Owners: what to call her. Asked on Home the first time (App.jsx), and here
// again to change it.
export function NameEmployee({ school, onNamed, onClose }) {
  const [name, setName] = useState(school.ai_name ?? "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose]);
  async function save(e) {
    e.preventDefault();
    if (!goodName(name) || busy) return;
    setBusy(true);
    setError("");
    try {
      onNamed(await nameAiEmployee(school.id, cleanName(name)));
    } catch {
      setError("Couldn’t save the name. Try again.");
      setBusy(false);
    }
  }
  return createPortal(
    <div className="filter-back aie-back">
      <section className="aie-name" role="dialog" aria-modal="true" aria-labelledby="aie-name-title">
        <Portrait hello />
        <form onSubmit={save}>
          <h2 id="aie-name-title">{school.ai_name ? "Change her name" : "Name your AI employee"}</h2>
          {!school.ai_name && <p>She gets the school’s everyday work ready. You approve it.</p>}
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} placeholder="Tara, Asha, Mira…" aria-label="Her name" maxLength={20} autoComplete="off" autoCapitalize="words" autoFocus={!("ontouchstart" in window)} />
          {error && <p className="field-error" role="alert">{error}</p>}
          <button className="btn btn-primary" disabled={!goodName(name) || busy}>
            {busy ? "Saving…" : school.ai_name ? "Save" : goodName(name) ? `Welcome ${cleanName(name)}` : "Welcome her"}
          </button>
          <button type="button" className="link-btn" onClick={onClose}>
            {school.ai_name ? "Cancel" : "Later"}
          </button>
        </form>
      </section>
    </div>,
    document.body
  );
}

// One job, before it goes out: who it's for and the words, both changeable.
function Review({ school, job, onDone, onClose }) {
  const kind = AI_JOBS[job.job];
  const people = job.students;
  const [off, setOff] = useState(() => new Set());
  const [body, setBody] = useState(kind.body?.(school.name) ?? "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose, busy]);
  const count = people ? people.length - off.size : job.count;
  const flip = (id) => setOff((s) => (s = new Set(s), s.delete(id) || s.add(id), s));
  async function approve() {
    setBusy(true);
    setError("");
    try {
      await runAiJob(school.id, job.job, people?.filter((p) => !off.has(p.id)).map((p) => p.id), body.trim());
      onDone();
    } catch (e) {
      if (/done already/.test(e?.message ?? "")) return onDone();
      setError("That didn’t go out. Try again.");
      setBusy(false);
    }
  }
  return createPortal(
    <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && !busy && onClose()}>
      <section className="filter-sheet aie-review" role="dialog" aria-modal="true" aria-label={kind.title}>
        <header className="filter-head">
          <h2>{kind.title}</h2>
          <button type="button" className="btn-icon" onClick={onClose} disabled={busy} aria-label="Close" title="Close">
            <Icon name="x" size={18} />
          </button>
        </header>
        <div className="filter-body">
          {people && <textarea className="textarea" rows={7} maxLength={2000} value={body} onChange={(e) => setBody(e.target.value)} aria-label="Message" />}
          <ul className="aie-who">
            {people?.map((p) => (
              <li key={p.id}>
                <label>
                  <input type="checkbox" checked={!off.has(p.id)} onChange={() => flip(p.id)} />
                  <span>
                    <b>{p.name}</b>
                    <small>{p.class}</small>
                  </span>
                  {p.rupees > 0 && <em>₹{Number(p.rupees).toLocaleString("en-IN")}</em>}
                </label>
              </li>
            ))}
            {job.classes?.map((c) => (
              <li key={c.class + c.teacher}>
                <span>
                  <b>{c.teacher}</b>
                  <small>{c.class}</small>
                </span>
              </li>
            ))}
          </ul>
        </div>
        <footer className="aie-foot">
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !count || (people && !body.trim())} onClick={approve}>
            {busy ? "Sending…" : people ? `Approve and send to ${count.toLocaleString("en-IN")}` : "Approve and remind"}
          </button>
        </footer>
      </section>
    </div>,
    document.body
  );
}

// The AI employee: what she has ready, and what was approved lately. Owners,
// admins and the principal; her work needs Premium.
export default function EmployeePage({ school, isOwner, onNamed }) {
  const [got, setGot] = useState(null); // { premium, jobs, done }
  const [failed, setFailed] = useState(false);
  const [open, setOpen] = useState(null);
  const [naming, setNaming] = useState(false);
  const seq = useRef(0);
  const load = useCallback(() => {
    const at = ++seq.current;
    setFailed(false);
    aiEmployeeJobs(school.id).then(
      (r) => at === seq.current && setGot(r),
      () => at === seq.current && setFailed(true)
    );
  }, [school.id]);
  useEffect(load, [load]);
  const name = aiName(school);
  const jobs = got?.jobs.filter((j) => AI_JOBS[j.job]) ?? [];
  return (
    <div className="aie">
      <Portrait>
        <div className="aie-id">
          <h1>{name}</h1>
          {school.ai_name && <span>AI employee</span>}
        </div>
        {isOwner && (
          <button type="button" className="aie-rename" onClick={() => setNaming(true)}>
            {school.ai_name ? <Icon name="edit" size={16} /> : "Name her"}
            {school.ai_name && <span className="sr-only">Change her name</span>}
          </button>
        )}
      </Portrait>
      <div className="aie-work">
        <h2>{!got ? "Ready for you" : jobs.length ? "Ready for you" : "All caught up"}</h2>
        {failed && (
          <p className="notice notice-error">
            Couldn’t load her work.{" "}
            <button type="button" className="link-btn" onClick={load}>
              Try again
            </button>
          </p>
        )}
        {!got && !failed && <div className="card card-skeleton aie-skeleton" aria-busy="true" />}
        {got && !jobs.length && <p className="aie-quiet">Overdue fees, absences and unmarked classes show up here.</p>}
        {jobs.map((j) => {
          const kind = AI_JOBS[j.job];
          return (
            <button key={j.job} type="button" className="aie-job" disabled={!got.premium} onClick={() => setOpen(j)}>
              <img src={picUrl(kind.pic)} alt="" width="48" height="48" decoding="async" />
              <span>
                <b>{kind.title}</b>
                <small>{kind.line(j)}</small>
              </span>
              <Icon name={got.premium ? "chevronRight" : "lock"} size={18} weight={got.premium ? undefined : "fill"} />
            </button>
          );
        })}
        {got && !got.premium && <p className="aie-quiet">{school.ai_name ?? "She"} starts work on the Premium plan.</p>}
        {got?.done.length > 0 && (
          <>
            <h2>Done</h2>
            <ul className="aie-done">
              {got.done.map((d) => (
                <li key={d.at}>
                  <Icon name="check" size={16} />
                  <span>{AI_JOBS[d.job]?.done(d.count)}</span>
                  <small>
                    {d.by}, {when(d.at)}
                  </small>
                </li>
              ))}
            </ul>
          </>
        )}
      </div>
      {open && <Review school={school} job={open} onClose={() => setOpen(null)} onDone={() => (setOpen(null), load())} />}
      {naming && <NameEmployee school={school} onClose={() => setNaming(false)} onNamed={(n) => (setNaming(false), onNamed(n))} />}
    </div>
  );
}
