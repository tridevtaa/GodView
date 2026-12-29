import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { CallList, CanvassList, Report } from "./AiWork.jsx";
import { MailList, MailSetup, OneMail, SortMail } from "./AiMail.jsx";
import { Sheet, useEscape } from "./AiSheet.jsx";
import { aiEmployeeJobs, aiHistory, aiReport, hireAi, letGoAi, nameAi, runAiJob, schoolMail } from "../data/api.js";
import { AI_JOBS, AI_ROLES, AI_WATCH, approveWords, cameOf, cleanName, goodName, monthFigures, monthly, nextClip } from "../data/aiEmployee.js";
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

// One of them in their room, moving. The receptionist has her clips (hello:
// she greets first), the others their film; card: the small one.
function Portrait({ role = "receptionist", hello = false, card = false, children }) {
  return (
    <div className={`aie-portrait${role === "receptionist" ? " is-her" : ""}`}>
      {role === "receptionist" ? <HerClips hello={hello} /> : AI_ROLES[role].pic ? <img className="aie-soon" src={picUrl(AI_ROLES[role].pic)} alt="" /> : <Film role={role} card={card} />}
      {children}
    </div>
  );
}

// Their clips in a changing order (/staff/clips.json says how many each has),
// loaded and playing only while they can be seen. The first starts at another
// moment for each, so nobody moves in unison. Each is fetched whole: our host
// never sends part of a file, which starting midway needs.
// Two videos take turns: the next clip waits in the back one, starts as the
// front one ends, and fades in over its last picture. So nothing blank, and not
// the still either, shows in between.
const FADE_MS = 320;
function Film({ role, card }) {
  const box = useRef(null);
  const clips = useClips("/staff/");
  const count = clips?.[role];
  const version = clips?.v?.[role]; // new when their films are
  useEffect(() => {
    if (!count || still()) return;
    const [a, b] = box.current.children;
    const stop = new AbortController();
    const { signal } = stop;
    let front = null;
    let n = 0;
    let seen = false;
    let timer;
    const urls = new Map();
    const play = (v) => v.play().catch(() => {});
    const drop = (v) => {
      if (urls.has(v)) URL.revokeObjectURL(urls.get(v));
      urls.delete(v);
    };
    // Resolves once the clip's first picture is ready
    const fill = async (v) => {
      n = nextClip(n, count);
      const r = await fetch(`/staff/${role}${n > 1 ? `-${n}` : ""}${card ? "-card" : ""}.mp4${version ? `?v=${version}` : ""}`, { signal });
      if (!r.ok) throw new Error("no clip");
      const film = await r.blob();
      if (signal.aborted) return;
      drop(v);
      urls.set(v, URL.createObjectURL(film));
      const ready = new Promise((done, bad) => {
        v.addEventListener("loadeddata", done, { once: true, signal });
        v.addEventListener("error", bad, { once: true, signal });
      });
      v.src = urls.get(v);
      await ready;
    };
    const quiet = () => {}; // offline: what was there stays
    let waiting = Promise.resolve();
    const show = (v) => {
      const old = front;
      front = v;
      v.style.zIndex = 1;
      if (old) old.style.zIndex = 0;
      v.classList.add("is-on");
      timer = setTimeout(() => {
        const back = v === a ? b : a;
        back.classList.remove("is-on");
        waiting = fill(back);
        waiting.catch(quiet);
      }, FADE_MS + 80);
    };
    const start = async () => {
      n = 0;
      try {
        await fill(a);
        a.currentTime = (Object.keys(AI_ROLES).indexOf(role) * 2.9) % a.duration;
        await new Promise((done) => a.addEventListener("seeked", done, { once: true, signal }));
        show(a);
        if (seen) play(a);
      } catch {
        n = 0;
      }
    };
    const over = async (e) => {
      if (e.target !== front) return;
      const v = front === a ? b : a;
      try {
        await waiting;
      } catch {
        return void (seen && play(front)); // the same one again
      }
      if (signal.aborted) return;
      await v.play().catch(quiet);
      if (!signal.aborted) show(v);
      if (!seen) v.pause();
    };
    a.addEventListener("ended", over, { signal });
    b.addEventListener("ended", over, { signal });
    const io = new IntersectionObserver(([e]) => {
      seen = e.isIntersecting;
      if (!seen) front?.pause();
      else if (!n) start();
      else if (front && !front.ended) play(front);
    });
    io.observe(box.current);
    return () => {
      stop.abort();
      clearTimeout(timer);
      io.disconnect();
      for (const v of [a, b]) {
        v.pause();
        v.classList.remove("is-on");
        drop(v);
      }
    };
  }, [role, card, count, version]);
  return (
    <>
      <img src={`/staff/${role}.jpg`} alt="" decoding="async" />
      <div ref={box} className="aie-film" data-role={role} aria-hidden="true">
        <video muted playsInline />
        <video muted playsInline />
      </div>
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
      <img src={AI_ROLES[role].pic ? picUrl(AI_ROLES[role].pic) : `/staff/${role}-face.jpg`} alt="" decoding="async" />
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
function Cards({ staff, jobs, mails, onOpen }) {
  return (
    <ul className="ais-grid">
      {staff.map((p) => {
        const { title, about } = AI_ROLES[p.role];
        const mine = jobs.filter((j) => j.role === p.role);
        const ready = mine.filter((j) => j.kind !== "calls").length;
        const calls = mine.reduce((a, j) => a + (j.kind === "calls" ? j.count : 0), 0);
        const post = mails.filter((m) => m.role === p.role).length;
        const waits = ready ? `${ready} to approve` : calls ? `${calls} to call` : post ? `${post} new ${post === 1 ? "email" : "emails"}` : "";
        return (
          <li key={p.role}>
            <button type="button" className="ais-card" onClick={() => onOpen(p.role)}>
              <Portrait role={p.role} card>
                {p.status === "asked" ? <em className="ais-tag">Waiting for payment</em> : waits && <em className="ais-tag is-live">{waits}</em>}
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
                        {timeOf(d.at)}, {AI_JOBS[d.job].by ?? (AI_JOBS[d.job].results ? "called" : "approved")} by {d.by}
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
function Person({ school, person, jobs, premium, isOwner, past, report, mails, onMail, onJob, onList, onChanged, onManage, onHired, onBack }) {
  const { title, about, does } = AI_ROLES[person.role];
  const ready = (job) => jobs.find((j) => j.job === job);
  const working = person.status === "working" && premium;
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
                    <em>{j.kind === "calls" ? "Call" : "Review"}</em>
                  </button>
                ) : (
                  <span className="aip-task">
                    <img src={picUrl((AI_JOBS[job] ?? AI_WATCH[job]).pic)} alt="" width="28" height="28" decoding="async" />
                    {does[job]}
                  </span>
                )}
              </li>
            );
          })}
        </ul>
        {working && person.role === "sales" && (
          <button type="button" className="btn btn-secondary aip-add" onClick={onList}>
            <Icon name="plus" size={16} /> Canvassing list
          </button>
        )}
        {person.status ? (
          <footer>
            <b>{monthly(person.price)}</b>
            <span>{person.status === "asked" ? "Starts once the payment is confirmed" : !premium ? "Needs the Premium plan" : jobs.some((j) => j.kind !== "calls") ? "Waiting for your approval" : jobs.length ? "Calls to make" : mails.length ? "Emails to look at" : "All caught up"}</span>
          </footer>
        ) : (
          <Hire school={school} person={person} premium={premium} onDone={onHired} />
        )}
      </section>
      {working && mails.length > 0 && <MailList mails={mails} onOpen={onMail} />}
      {working && report && <Report school={school} role={person.role} report={report} onChanged={onChanged} />}
      {person.status === "working" && past && <History past={past} person={person} />}
    </div>
  );
}

// The emails they dealt with, among the rest of what was done
const withMail = (past, box) => {
  const done = (box?.done ?? []).filter((m) => m.role === past.role).map((m) => ({ ...m, count: 1, names: [m.title] }));
  return done.length ? { ...past, done: [...past.done, ...done].sort((a, b) => new Date(b.at) - new Date(a.at)) } : past;
};

// The AI staff. Owners, admins and the principal; hiring is the owner's. Each
// opens as their own page, with Back to everyone.
export default function EmployeePage({ school, isOwner, onNamed }) {
  const [got, setGot] = useState(null); // { premium, staff, jobs }
  const [failed, setFailed] = useState(false);
  const [role, setRole] = useState(() => window.history.state?.ai ?? null);
  const [past, setPast] = useState(null); // { role, since, month, done }
  const [report, setReport] = useState(null); // { role, figures, … }
  const [box, setBox] = useState(null); // the school's email: { admin, address, mails, done }
  const [open, setOpen] = useState(null); // { job } | { list } | { person } | { mail } | { sort } | { setup }
  const seq = useRef(0);
  const load = useCallback(() => {
    const at = ++seq.current;
    setFailed(false);
    aiEmployeeJobs(school.id).then(
      (r) => at === seq.current && setGot(r),
      () => at === seq.current && setFailed(true)
    );
    // The page stands without these if they can't be loaded
    schoolMail(school.id).then(
      (r) => at === seq.current && setBox(r),
      () => {}
    );
    if (role) {
      aiReport(school.id, role).then(
        (r) => at === seq.current && setReport({ role, ...r }),
        () => {}
      );
      aiHistory(school.id, role).then(
        (r) => at === seq.current && setPast({ role, ...r }),
        () => {}
      );
    }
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
  const mails = box?.mails ?? [];
  const sorting = mails.filter((m) => !m.role);
  const loose = sorting.filter((m) => m.kind !== "junk").length;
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
          past={past?.role === role ? withMail(past, box) : null}
          report={report?.role === role ? report : null}
          mails={mails.filter((m) => m.role === role)}
          onMail={(mail) => setOpen({ mail })}
          onJob={(job) => setOpen({ job })}
          onList={() => setOpen({ list: true })}
          onChanged={load}
          onManage={() => setOpen({ person })}
          onHired={changed}
          onBack={back}
        />
      ) : (
        <div className="ais">
          <header className="ais-head">
            <h1>AI staff</h1>
            {box?.admin && here.length > 0 && (
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => setOpen({ setup: true })}>
                <Icon name="mail" size={16} /> School email
              </button>
            )}
          </header>
          {(loose > 0 || (sorting.length > 0 && box.admin)) && (
            <button type="button" className="ais-sort" onClick={() => setOpen({ sort: true })}>
              <img src={picUrl("email")} alt="" width="36" height="36" />
              <b>{loose ? `${loose} ${loose === 1 ? "email" : "emails"} to sort` : "Only junk to look through"}</b>
              <Icon name="chevronRight" size={18} />
            </button>
          )}
          {!got && !failed && (
            <div className="ais-grid" aria-busy="true">
              {[1, 2, 3, 4].map((n) => (
                <div key={n} className="card-skeleton ais-skeleton" />
              ))}
            </div>
          )}
          {got && !staff.length && <p className="aie-quiet">The school’s owner can hire them here.</p>}
          {got && staff.length > 0 && <Cards staff={staff} jobs={jobs} mails={mails} onOpen={show} />}
        </div>
      )}
      {open?.job?.kind === "calls" && <CallList school={school} job={open.job} onClose={(changed) => (close(), changed && load())} />}
      {open?.sort && <SortMail mails={sorting} onOpen={(mail) => setOpen({ mail })} onClose={close} />}
      {open?.setup && <MailSetup school={school} box={box} onClose={close} onChanged={load} />}
      {open?.mail && <OneMail school={school} mail={open.mail} admin={box?.admin} staff={here.filter((p) => p.status === "working")} onClose={() => setOpen(open.mail.role ? null : { sort: true })} onDone={() => (setOpen(null), load())} />}
      {open?.list && <CanvassList school={school} onClose={close} onDone={load} />}
      {open?.job && open.job.kind !== "calls" && <Review school={school} job={open.job} onClose={close} onDone={() => (close(), load())} />}
      {open?.person && <Manage school={school} person={open.person} onClose={close} onDone={changed} />}
    </>
  );
}
