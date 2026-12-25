import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { aiEmployeeJobs, aiHistory, hireAi, letGoAi, nameAi, runAiJob } from "../data/api.js";
import { AI_JOBS, AI_ROLES, approveWords, cameOf, cleanName, goodName, monthFigures, monthly, nextClip } from "../data/aiEmployee.js";
import { picUrl } from "../data/icons.js";
import { BASE, ClipStage, useClips } from "./GoddessStage.jsx";
import EmployeeFace from "./EmployeeFace.jsx";
import Icon from "./Icon.jsx";
import "./employee.css";

const still = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
const timeOf = (at) => new Date(at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
const dayOf = (at) => {
  const d = new Date(at);
  const ago = (n) => new Date(Date.now() - n * 864e5).toDateString();
  return d.toDateString() === ago(0) ? "Today" : d.toDateString() === ago(1) ? "Yesterday" : d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
};

function useEscape(onClose, busy) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose, busy]);
}

// One of them in their room, moving. The receptionist has her clips (hello:
// she greets first), the others their film; card: the small one.
function Portrait({ role = "receptionist", hello = false, card = false, children }) {
  return (
    <div className={`aie-portrait${role === "receptionist" ? " is-her" : ""}`}>
      {role === "receptionist" ? <HerClips hello={hello} /> : <Film role={role} card={card} />}
      {children}
    </div>
  );
}

// Their clips in a changing order (/staff/clips.json says how many each has),
// loaded and playing only while they can be seen. Every clip starts and ends on
// the still, which lies underneath, so one follows another without a jump. The
// first starts at another moment for each, so nobody moves in unison. Each is
// fetched whole: our host never sends part of a file, which starting midway needs.
function Film({ role, card }) {
  const video = useRef(null);
  const count = useClips("/staff/")?.[role];
  useEffect(() => {
    if (!count || still()) return;
    const v = video.current;
    const stop = new AbortController();
    let n = 0;
    let seen = false;
    let url = null;
    const play = () => v.play().catch(() => {});
    const next = async () => {
      const first = !n;
      n = nextClip(n, count);
      try {
        const r = await fetch(`/staff/${role}${n > 1 ? `-${n}` : ""}${card ? "-card" : ""}.mp4`, { signal: stop.signal });
        if (!r.ok) return;
        const film = await r.blob();
        if (stop.signal.aborted) return;
        if (url) URL.revokeObjectURL(url);
        v.src = url = URL.createObjectURL(film);
        if (first) v.addEventListener("loadedmetadata", () => (v.currentTime = (Object.keys(AI_ROLES).indexOf(role) * 2.9) % v.duration), { once: true });
        if (seen) play();
      } catch {
        // Offline, or the page closed: the still stays
      }
    };
    v.addEventListener("ended", next);
    const io = new IntersectionObserver(([e]) => {
      seen = e.isIntersecting;
      if (!seen) v.pause();
      else if (!n) next();
      else if (url && !v.ended) play();
    });
    io.observe(v);
    return () => {
      stop.abort();
      io.disconnect();
      v.removeEventListener("ended", next);
      v.pause();
      if (url) URL.revokeObjectURL(url);
    };
  }, [role, card, count]);
  return (
    <>
      <img src={`/staff/${role}.jpg`} alt="" decoding="async" />
      <video ref={video} data-role={role} muted playsInline aria-hidden="true" />
    </>
  );
}

function HerClips({ hello }) {
  const m = useClips();
  const [greeting, setGreeting] = useState(hello);
  return (
    <>
      <img src={`${BASE}still.jpg`} alt="" />
      {m?.clips && !still() && <ClipStage clips={m.clips} want={greeting ? "greet" : "idle"} after="idle" onShotEnd={() => setGreeting(false)} />}
    </>
  );
}

// The small round one
function Face({ role }) {
  if (role === "receptionist") return <EmployeeFace />;
  return (
    <span className="aie-face">
      <img src={`/staff/${role}-face.jpg`} alt="" decoding="async" />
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

function Sheet({ title, busy, onClose, children, foot }) {
  useEscape(onClose, busy);
  return createPortal(
    <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && !busy && onClose()}>
      <section className="filter-sheet aie-sheet" role="dialog" aria-modal="true" aria-label={title}>
        <header className="filter-head">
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

// Hiring them, on their page: their name, and the price agreed to.
function Hire({ school, person, premium, onDone }) {
  const [name, setName] = useState(person.name);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  async function hire(e) {
    e.preventDefault();
    if (busy || !goodName(name)) return;
    setBusy(true);
    setError("");
    try {
      await hireAi(school.id, person.role, cleanName(name), person.price);
      onDone(person.role, cleanName(name));
    } catch (e) {
      setError(/price changed/.test(e?.message ?? "") ? "The price has changed. Go back and look again." : "Couldn’t send that. Try again.");
      setBusy(false);
    }
  }
  return (
    <form className="aip-hire" onSubmit={hire}>
      <label>
        <span>Name</span>
        <input className="input" value={name} onChange={(e) => setName(e.target.value)} maxLength={20} autoComplete="off" autoCapitalize="words" />
      </label>
      {error && <p className="field-error" role="alert">{error}</p>}
      <button className="btn btn-primary" disabled={busy || !goodName(name)}>
        {busy ? "Asking…" : `Hire at ${monthly(person.price)}`}
      </button>
      <p className="aie-small">
        {premium ? "Billed every month, on top of Premium." : "Needs the Premium plan too."} We’ll contact you for the payment, then {cleanName(name) || person.name} starts.
      </p>
    </form>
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
              <a className="btn btn-secondary btn-sm" href={`https://wa.me/91${p.phone.replace(/\D/g, "").slice(-10)}?text=${encodeURIComponent(body)}`} target="_blank" rel="noreferrer" aria-label={job.job === "papers" ? `WhatsApp the driver of ${p.name}` : `WhatsApp ${p.name}’s family`}>
                <Icon name="whatsapp" size={16} /> WhatsApp
              </a>
            )}
          </li>
        ))}
      </ul>
    </Sheet>
  );
}

// Everyone as a card: those who work here, then who there is to hire
function Cards({ staff, jobs, onOpen }) {
  return (
    <ul className="ais-grid">
      {staff.map((p) => {
        const { title, about } = AI_ROLES[p.role];
        const ready = jobs.filter((j) => j.role === p.role).length;
        return (
          <li key={p.role}>
            <button type="button" className="ais-card" onClick={() => onOpen(p.role)}>
              <Portrait role={p.role} card>
                {p.status === "asked" ? <em className="ais-tag">Waiting for payment</em> : ready > 0 && <em className="ais-tag is-live">{ready} to approve</em>}
                <span className="ais-words">
                  <b>{p.status ? p.name : title}</b>
                  <small>{p.status ? title : about}</small>
                  {!p.status && <span className="ais-price">{monthly(p.price)}</span>}
                </span>
                {!p.status && <i className="ais-hire">Hire</i>}
              </Portrait>
            </button>
          </li>
        );
      })}
    </ul>
  );
}

// What was done, newest first, with what came of it
function History({ past, person }) {
  const days = [];
  for (const d of past.done.filter((d) => AI_JOBS[d.job])) {
    const day = dayOf(d.at);
    if (days.at(-1)?.day !== day) days.push({ day, list: [] });
    days.at(-1).list.push(d);
  }
  const month = monthFigures(past.month);
  return (
    <section className="aip-past">
      <h2>History</h2>
      {month.length > 0 && (
        <dl className="aip-month" aria-label="This month">
          {month.map(([figure, words]) => (
            <div key={words}>
              <dd>{figure}</dd>
              <dt>{words}</dt>
            </div>
          ))}
          <p>This month</p>
        </dl>
      )}
      <ol className="aip-line">
        {days.map(({ day, list }) => (
          <li key={day}>
            <h3>{day}</h3>
            <ol>
              {list.map((d) => {
                const good = cameOf(d);
                const more = d.count - d.names.length;
                return (
                  <li key={d.id}>
                    <img src={picUrl(AI_JOBS[d.job].pic)} alt="" width="26" height="26" decoding="async" />
                    <div>
                      <b>{AI_JOBS[d.job].done(d.count)}</b>
                      {d.names.length > 0 && <span>{d.names.join(", ") + (more > 0 ? ` and ${more} more` : "")}</span>}
                      {good && (
                        <em>
                          <Icon name="check" size={14} /> {good}
                        </em>
                      )}
                      <small>
                        {timeOf(d.at)}, approved by {d.by}
                      </small>
                    </div>
                  </li>
                );
              })}
            </ol>
          </li>
        ))}
        {past.since && (
          <li className="is-start">
            <h3>{dayOf(past.since)}</h3>
            <ol>
              <li>
                <Face role={person.role} />
                <div>
                  <b>{person.name} started work</b>
                </div>
              </li>
            </ol>
          </li>
        )}
      </ol>
    </section>
  );
}

// One of them: their portrait, what they do with what is waiting now, the
// cost, and below it everything they've done.
function Person({ school, person, jobs, premium, isOwner, past, onJob, onManage, onHired, onBack }) {
  const { title, about, does } = AI_ROLES[person.role];
  const ready = (job) => jobs.find((j) => j.job === job);
  const tasks = Object.keys(does).sort((a, b) => Boolean(ready(b)) - Boolean(ready(a)));
  return (
    <div className="aip">
      <Portrait role={person.role} hello>
        <button type="button" className="aip-round" onClick={onBack} aria-label="All AI staff" title="All AI staff">
          <Icon name="arrowLeft" size={18} />
        </button>
        {isOwner && person.status && (
          <button type="button" className="aip-round is-edit" onClick={onManage} aria-label={`Change ${person.name}`} title="Change">
            <Icon name="edit" size={18} />
          </button>
        )}
        <div className="aie-id">
          <h1>{person.status ? person.name : title}</h1>
          <p>{person.status ? `AI ${title}` : about}</p>
        </div>
      </Portrait>
      <section className="aip-card">
        <ul className="aip-tasks">
          {tasks.map((job) => {
            const j = ready(job);
            return (
              <li key={job}>
                {j ? (
                  <button type="button" className="aie-job" onClick={() => onJob(j)}>
                    <img src={picUrl(AI_JOBS[job].pic)} alt="" width="40" height="40" decoding="async" />
                    <span>
                      <b>{AI_JOBS[job].title}</b>
                      <small>{AI_JOBS[job].line(j)}</small>
                    </span>
                    <em>Review</em>
                  </button>
                ) : (
                  <span className="aip-task">
                    <img src={picUrl(AI_JOBS[job].pic)} alt="" width="28" height="28" decoding="async" />
                    {does[job]}
                  </span>
                )}
              </li>
            );
          })}
        </ul>
        {person.status ? (
          <footer>
            <b>{monthly(person.price)}</b>
            <span>{person.status === "asked" ? "Starts once the payment is confirmed" : !premium ? "Needs the Premium plan" : jobs.length ? "Waiting for your approval" : "All caught up"}</span>
          </footer>
        ) : (
          <Hire school={school} person={person} premium={premium} onDone={onHired} />
        )}
      </section>
      {person.status === "working" && past && <History past={past} person={person} />}
    </div>
  );
}

// The AI staff. Owners, admins and the principal; hiring is the owner's. Each
// opens as their own page, with Back to everyone.
export default function EmployeePage({ school, isOwner, onNamed }) {
  const [got, setGot] = useState(null); // { premium, staff, jobs }
  const [failed, setFailed] = useState(false);
  const [role, setRole] = useState(() => window.history.state?.ai ?? null);
  const [past, setPast] = useState(null); // { role, since, month, done }
  const [open, setOpen] = useState(null); // { job } | { person }
  const seq = useRef(0);
  const load = useCallback(() => {
    const at = ++seq.current;
    setFailed(false);
    aiEmployeeJobs(school.id).then(
      (r) => at === seq.current && setGot(r),
      () => at === seq.current && setFailed(true)
    );
    // Their page stands without its history if that can't be loaded
    if (role)
      aiHistory(school.id, role).then(
        (r) => at === seq.current && setPast({ role, ...r }),
        () => {}
      );
  }, [school.id, role]);
  useEffect(load, [load]);
  useEffect(() => {
    const onPop = (e) => setRole(e.state?.ai ?? null);
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
  }, [role]);
  const show = (next) => {
    window.history.pushState({ ...window.history.state, ai: next }, "");
    setRole(next);
  };
  const back = () => (window.history.state?.ai ? window.history.back() : setRole(null));
  const close = useCallback(() => setOpen(null), []);
  const changed = (who, name) => {
    setOpen(null);
    if (who === "receptionist") onNamed(name);
    load();
  };
  const all = got?.staff.filter((p) => AI_ROLES[p.role]) ?? [];
  const here = all.filter((p) => p.status);
  const staff = isOwner ? [...here, ...all.filter((p) => !p.status)] : here;
  const jobs = got?.jobs.filter((j) => AI_JOBS[j.job]) ?? [];
  const person = staff.find((p) => p.role === role);
  return (
    <>
      {failed && (
        <p className="notice notice-error">
          Couldn’t load your AI staff.{" "}
          <button type="button" className="link-btn" onClick={load}>
            Try again
          </button>
        </p>
      )}
      {person ? (
        <Person
          key={role}
          school={school}
          person={person}
          jobs={jobs.filter((j) => j.role === role)}
          premium={got.premium}
          isOwner={isOwner}
          past={past?.role === role ? past : null}
          onJob={(job) => setOpen({ job })}
          onManage={() => setOpen({ person })}
          onHired={changed}
          onBack={back}
        />
      ) : (
        <div className="ais">
          <h1>AI staff</h1>
          {!got && !failed && (
            <div className="ais-grid" aria-busy="true">
              {[1, 2, 3, 4].map((n) => (
                <div key={n} className="card-skeleton ais-skeleton" />
              ))}
            </div>
          )}
          {got && !staff.length && <p className="aie-quiet">The school’s owner can hire them here.</p>}
          {got && staff.length > 0 && <Cards staff={staff} jobs={jobs} onOpen={show} />}
        </div>
      )}
      {open?.job && <Review school={school} job={open.job} onClose={close} onDone={() => (close(), load())} />}
      {open?.person && <Manage school={school} person={open.person} onClose={close} onDone={changed} />}
    </>
  );
}
