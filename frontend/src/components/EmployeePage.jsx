import { useCallback, useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { aiEmployeeJobs, hireAi, letGoAi, nameAi, runAiJob } from "../data/api.js";
import { AI_JOBS, AI_ROLES, approveWords, cleanName, goodName, monthly } from "../data/aiEmployee.js";
import { picUrl } from "../data/icons.js";
import { BASE, ClipStage, useClips } from "./GoddessStage.jsx";
import EmployeeFace from "./EmployeeFace.jsx";
import Icon from "./Icon.jsx";
import "./employee.css";

const still = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
const when = (at) => {
  const d = new Date(at);
  const time = d.toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
  return d.toDateString() === new Date().toDateString() ? time : d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
};

function useEscape(onClose, busy) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose, busy]);
}

// The receptionist in her room. hello: she greets first.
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

// The receptionist's moving portrait; the others' work as a picture until
// they have portraits of their own.
function Face({ role }) {
  if (role === "receptionist") return <EmployeeFace />;
  return (
    <span className="aie-face">
      <img src={picUrl(AI_ROLES[role].pic)} alt="" decoding="async" />
    </span>
  );
}

// Owners: what to call the receptionist, asked on Home the first time (App.jsx).
export function NameEmployee({ school, onNamed, onClose }) {
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEscape(onClose, busy);
  async function save(e) {
    e.preventDefault();
    if (!goodName(name) || busy) return;
    setBusy(true);
    setError("");
    try {
      onNamed(await nameAi(school.id, "receptionist", cleanName(name)));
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
          <h2 id="aie-name-title">Name your AI receptionist</h2>
          <p>The first of your AI staff. They get the work ready, you approve it.</p>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} placeholder="Tara, Asha, Mira…" aria-label="Her name" maxLength={20} autoComplete="off" autoCapitalize="words" autoFocus={!("ontouchstart" in window)} />
          {error && <p className="field-error" role="alert">{error}</p>}
          <button className="btn btn-primary" disabled={!goodName(name) || busy}>
            {busy ? "Saving…" : goodName(name) ? `Meet ${cleanName(name)}` : "Meet her"}
          </button>
          <button type="button" className="link-btn" onClick={onClose}>
            Later
          </button>
        </form>
      </section>
    </div>,
    document.body
  );
}

function Sheet({ title, busy, onClose, onBack, children, foot }) {
  useEscape(onClose, busy);
  return createPortal(
    <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && !busy && onClose()}>
      <section className="filter-sheet aie-sheet" role="dialog" aria-modal="true" aria-label={title}>
        <header className="filter-head">
          {onBack && (
            <button type="button" className="btn-icon" onClick={onBack} disabled={busy} aria-label="Back" title="Back">
              <Icon name="arrowLeft" size={18} />
            </button>
          )}
          <h2>{title}</h2>
          <button type="button" className="btn-icon" onClick={onClose} disabled={busy} aria-label="Close" title="Close">
            <Icon name="x" size={18} />
          </button>
        </header>
        <div className="filter-body">{children}</div>
        {foot && <footer className="aie-foot">{foot}</footer>}
      </section>
    </div>,
    document.body
  );
}

// The seven, each with their price. Those already here say so.
function Roles({ staff, onPick }) {
  return (
    <ul className="aie-roles">
      {staff.map((p) => (
        <li key={p.role}>
          <button type="button" disabled={Boolean(p.status)} onClick={() => onPick(p)}>
            <Face role={p.role} />
            <span>
              <b>{AI_ROLES[p.role].title}</b>
              <small>{monthly(p.price)}</small>
            </span>
            {p.status ? <em>{p.status === "working" ? "Hired" : "Asked"}</em> : <em className="is-hire">Hire</em>}
          </button>
        </li>
      ))}
    </ul>
  );
}

// Hiring one: what they do, their name, and the price agreed to.
function Hire({ school, staff, first, premium, onDone, onClose }) {
  const [pick, setPick] = useState(first);
  const [name, setName] = useState(first?.name ?? "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const choose = (p) => (setPick(p), setName(p.name), setError(""));
  if (!pick)
    return (
      <Sheet title="Hire AI staff" onClose={onClose}>
        <Roles staff={staff} onPick={choose} />
      </Sheet>
    );
  const role = AI_ROLES[pick.role];
  async function hire() {
    setBusy(true);
    setError("");
    try {
      await hireAi(school.id, pick.role, cleanName(name), pick.price);
      onDone(pick.role, cleanName(name));
    } catch (e) {
      setError(/price changed/.test(e?.message ?? "") ? "The price has changed. Close this and look again." : "Couldn’t send that. Try again.");
      setBusy(false);
    }
  }
  return (
    <Sheet
      title={`AI ${role.title}`}
      busy={busy}
      onClose={onClose}
      onBack={first ? null : () => setPick(null)}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !goodName(name)} onClick={hire}>
            {busy ? "Asking…" : `Hire ${role.title} at ${monthly(pick.price)}`}
          </button>
          <p className="aie-small">
            {premium ? "Billed every month, on top of Premium." : "Needs the Premium plan too."} We’ll contact you for the payment, then {cleanName(name) || pick.name} starts.
          </p>
        </>
      }
    >
      <div className="aie-meet">
        <Face role={pick.role} />
        <label>
          <span>Name</span>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} maxLength={20} autoComplete="off" autoCapitalize="words" />
        </label>
      </div>
      <ul className="aie-does">
        {role.does.map((d) => (
          <li key={d}>
            <Icon name="check" size={16} /> {d}
          </li>
        ))}
        <li>
          <Icon name="check" size={16} /> Nothing goes out until you approve it
        </li>
      </ul>
    </Sheet>
  );
}

// One of the staff, for the owner: a new name, or goodbye.
function Manage({ school, person, onDone, onClose }) {
  const [name, setName] = useState(person.name);
  const [sure, setSure] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const asked = person.status === "asked";
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      onDone(person.role, cleanName(name));
    } catch {
      setError("Couldn’t save that. Try again.");
      setBusy(false);
    }
  };
  return (
    <Sheet
      title={`AI ${AI_ROLES[person.role].title}`}
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !goodName(name) || cleanName(name) === person.name} onClick={() => run(() => nameAi(school.id, person.role, cleanName(name)))}>
            {busy ? "Saving…" : "Save"}
          </button>
          <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => (sure || asked ? run(() => letGoAi(school.id, person.role)) : setSure(true))}>
            {asked ? "Take back the request" : sure ? `Yes, ${person.name} stops today` : `Let ${person.name} go`}
          </button>
        </>
      }
    >
      <div className="aie-meet">
        <Face role={person.role} />
        <label>
          <span>Name</span>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} maxLength={20} autoComplete="off" autoCapitalize="words" />
        </label>
      </div>
    </Sheet>
  );
}

// One job, before it goes out: who it's for and the words, both changeable.
function Review({ school, job, onDone, onClose }) {
  const words = AI_JOBS[job.job];
  const [off, setOff] = useState(() => new Set());
  const [body, setBody] = useState(words.body?.(school.name) ?? "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const chosen = job.people.filter((p) => !off.has(p.id));
  const flip = (id) => setOff((s) => (s = new Set(s), s.delete(id) || s.add(id), s));
  async function approve() {
    setBusy(true);
    setError("");
    try {
      await runAiJob(school.id, job.job, chosen.map((p) => p.id), job.kind === "parents" ? body.trim() : null);
      onDone();
    } catch (e) {
      if (/done already/.test(e?.message ?? "")) return onDone();
      setError("That didn’t go out. Try again.");
      setBusy(false);
    }
  }
  return (
    <Sheet
      title={words.title}
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !chosen.length || (words.body && !body.trim())} onClick={approve}>
            {busy ? "Working…" : approveWords(job.kind, chosen.length)}
          </button>
        </>
      }
    >
      {words.body && <textarea className="textarea" rows={7} maxLength={2000} value={body} onChange={(e) => setBody(e.target.value)} aria-label="Message" />}
      <ul className="aie-who">
        {job.people.map((p) => (
          <li key={p.id}>
            <label>
              <input type="checkbox" checked={!off.has(p.id)} onChange={() => flip(p.id)} />
              <span>
                <b>{p.name}</b>
                {p.sub && <small>{p.sub}</small>}
              </span>
              {p.rupees > 0 && <em>₹{Number(p.rupees).toLocaleString("en-IN")}</em>}
            </label>
            {p.phone && (
              <a className="btn btn-secondary btn-sm" href={`https://wa.me/91${p.phone.replace(/\D/g, "").slice(-10)}?text=${encodeURIComponent(body)}`} target="_blank" rel="noreferrer" aria-label={`WhatsApp ${p.name}’s family`}>
                <Icon name="whatsapp" size={16} /> WhatsApp
              </a>
            )}
          </li>
        ))}
      </ul>
    </Sheet>
  );
}

// The AI staff: who works here and what they have ready, or who there is to
// hire. Owners, admins and the principal; hiring is the owner's.
export default function EmployeePage({ school, isOwner, onNamed }) {
  const [got, setGot] = useState(null); // { premium, staff, jobs, done }
  const [failed, setFailed] = useState(false);
  const [open, setOpen] = useState(null); // { job } | { person } | { hire: true, first? }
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
  const close = useCallback(() => setOpen(null), []);
  const changed = (role, name) => {
    setOpen(null);
    if (role === "receptionist") onNamed(name);
    load();
  };
  const staff = got?.staff.filter((p) => AI_ROLES[p.role]) ?? [];
  const here = staff.filter((p) => p.status);
  const jobs = got?.jobs.filter((j) => AI_JOBS[j.job]) ?? [];
  return (
    <div className="aie">
      <div className="aie-side">
        <Portrait>
          <div className="aie-id">
            <h1>AI staff</h1>
          </div>
        </Portrait>
        {isOwner && here.length > 0 && here.length < staff.length && (
          <button type="button" className="btn btn-primary aie-hire" onClick={() => setOpen({ hire: true })}>
            <Icon name="plus" size={18} /> Hire AI staff
          </button>
        )}
      </div>
      <div className="aie-work">
        {failed && (
          <p className="notice notice-error">
            Couldn’t load your AI staff.{" "}
            <button type="button" className="link-btn" onClick={load}>
              Try again
            </button>
          </p>
        )}
        {!got && !failed && <div className="card card-skeleton aie-skeleton" aria-busy="true" />}
        {got && !here.length && (
          <>
            <h2>{isOwner ? "Hire AI staff" : "No AI staff yet"}</h2>
            {isOwner ? <Roles staff={staff} onPick={(p) => setOpen({ hire: true, first: p })} /> : <p className="aie-quiet">The school’s owner can hire them here.</p>}
          </>
        )}
        {here.map((p) => {
          const ready = jobs.filter((j) => j.role === p.role);
          return (
            <section key={p.role} className="aie-person">
              <header>
                <Face role={p.role} />
                <span>
                  <b>{p.name}</b>
                  <small>AI {AI_ROLES[p.role].title}</small>
                </span>
                {isOwner && (
                  <button type="button" className="btn-icon" onClick={() => setOpen({ person: p })} aria-label={`Change ${p.name}`} title="Change">
                    <Icon name="edit" size={16} />
                  </button>
                )}
              </header>
              {ready.map((j) => (
                <button key={j.job} type="button" className="aie-job" onClick={() => setOpen({ job: j })}>
                  <img src={picUrl(AI_JOBS[j.job].pic)} alt="" width="40" height="40" decoding="async" />
                  <span>
                    <b>{AI_JOBS[j.job].title}</b>
                    <small>{AI_JOBS[j.job].line(j)}</small>
                  </span>
                  <Icon name="chevronRight" size={18} />
                </button>
              ))}
              {!ready.length && <p className="aie-quiet">{p.status === "asked" ? "Starts once the payment is confirmed" : !got.premium ? "Needs the Premium plan" : "Nothing waiting right now"}</p>}
            </section>
          );
        })}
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
      {open?.job && <Review school={school} job={open.job} onClose={close} onDone={() => (close(), load())} />}
      {open?.person && <Manage school={school} person={open.person} onClose={close} onDone={changed} />}
      {open?.hire && <Hire school={school} staff={staff} first={open.first} premium={got.premium} onClose={close} onDone={changed} />}
    </div>
  );
}
