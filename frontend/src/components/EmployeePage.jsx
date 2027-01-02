import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { CallList, CanvassList, Lists } from "./AiWork.jsx";
import { Cover, UpiCheck } from "./AiCheck.jsx";
import AiStory, { Say, faceOf } from "./AiStory.jsx";
import Scene from "./AiScenes.jsx";
import { Also, BriefOnWa } from "./AiChat.jsx";
import WaInbox, { WaFace } from "./WaInbox.jsx";
import { MailList, MailSetup, OneMail, SortMail } from "./AiMail.jsx";
import { Sheet, useEscape } from "./AiSheet.jsx";
import Automations, { AutoSheet } from "./Automations.jsx";
import { ruleOf } from "../data/autos.js";
import { aiAutos, aiBrief, aiEmployeeJobs, aiHistory, hireAi, letGoAi, nameAi, runAiJob, schoolChats, schoolMail } from "../data/api.js";
import { AI_JOBS, AI_ROLES, AI_WATCH, approveWords, cameOf, cleanName, goodName, monthFigures, monthly, nextClip, waWords } from "../data/aiEmployee.js";
import { played, setPlayed, slidesOf } from "../data/aiStory.js";
import { picUrl } from "../data/icons.js";
import { BASE, ClipStage, useClips } from "./GoddessStage.jsx";
import EmployeeFace from "./EmployeeFace.jsx";
import AiDesk from "./AiDesk.jsx";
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

const StoryFilm = ({ role }) => <Portrait role={role} hello />;

// The small round one
function Face({ role }) {
  if (role === "receptionist") return <EmployeeFace />;
  return (
    <span className="aie-face">
      <img src={faceOf(role)} alt="" decoding="async" />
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
// wa: its words on WhatsApp, if they may go out; phones: who works here with a number
function Review({ school, job, wa, phones, onDone, onClose }) {
  const words = AI_JOBS[job.job];
  const [off, setOff] = useState(() => new Set());
  const [body, setBody] = useState(words.body?.(school.name) ?? "");
  const [also, setAlso] = useState(false);
  const families = job.kind === "families"; // they aren't in the app: WhatsApp or nothing
  const whatsapp = wa && (families || also);
  const noPhone = (p) => job.kind === "staff" && !phones?.includes(p.id);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const chosen = job.people.filter((p) => !off.has(p.id));
  const flip = (id) => setOff((s) => (s = new Set(s), s.delete(id) || s.add(id), s));
  async function approve() {
    setBusy(true);
    setError("");
    try {
      await runAiJob(school.id, job.job, chosen.map((p) => p.id), job.kind === "parents" ? body.trim() : null, Boolean(whatsapp));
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
            {busy ? "Working…" : approveWords(whatsapp && families ? "parents" : job.kind, chosen.length)}
          </button>
        </>
      }
    >
      {wa && !families && !job.people.every(noPhone) && <Also on={also} onChange={setAlso} words={wa} person={chosen.find((p) => !noPhone(p)) ?? chosen[0]} />}
      {whatsapp && families && <p className="aiw-say aic-words">{waWords(wa, chosen[0])}</p>}
      {whatsapp && job.kind === "parents" && <p className="aic-label">In the app</p>}
      {words.body && !(whatsapp && families) && <textarea className="textarea" rows={7} maxLength={2000} value={body} onChange={(e) => setBody(e.target.value)} aria-label="Message" />}
      <ul className="aie-who">
        {job.people.map((p) => (
          <li key={p.id}>
            <label>
              <input type="checkbox" checked={!off.has(p.id)} onChange={() => flip(p.id)} />
              <span>
                <b>{p.name}</b>
                {p.sub && <small>{p.sub}</small>}
              </span>
              {whatsapp && noPhone(p) && <em className="aic-none">No phone number</em>}
              {p.rupees > 0 && <em>₹{Number(p.rupees).toLocaleString("en-IN")}</em>}
            </label>
            {p.phone && !whatsapp && (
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
function Cards({ staff, jobs, mails, chats, onOpen }) {
  return (
    <ul className="ais-grid">
      {staff.map((p) => {
        const { title, about } = AI_ROLES[p.role];
        const mine = jobs.filter((j) => j.role === p.role);
        const ready = mine.filter((j) => j.kind !== "calls").length;
        const calls = mine.reduce((a, j) => a + (j.kind === "calls" ? j.count : 0), 0);
        const post = mails.filter((m) => m.role === p.role).length;
        const asks = chats.filter((c) => c.role === p.role).length;
        const waits = asks ? `${asks} to answer` : ready ? `${ready} to approve` : calls ? `${calls} to call` : post ? `${post} new ${post === 1 ? "email" : "emails"}` : "";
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

const Play = () => (
  <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
    <path d="M5 3.2v11.6a1 1 0 0 0 1.5.9l9-5.8a1 1 0 0 0 0-1.7l-9-5.9A1 1 0 0 0 5 3.2Z" fill="currentColor" />
  </svg>
);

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
                        {timeOf(d.at)}, {d.auto ? "by itself" : <>{AI_JOBS[d.job].by ?? (AI_JOBS[d.job].results ? "called" : "approved")} by {d.by}</>}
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
function Person({ school, person, jobs, premium, isOwner, past, report, slides, mails, chats, autos, onAuto, onPlay, onMail, onChat, onJob, onList, onAway, onChanged, onManage, onHired, onBack }) {
  const { title, about, does } = AI_ROLES[person.role];
  const ready = (job) => jobs.find((j) => j.job === job);
  const byItself = (job) => autos.find((a) => a.job === job && a.on);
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
        {slides.length > 0 && (
          <button type="button" className={`aip-play${played(school.id, person.role) ? "" : " is-new"}`} onClick={() => onPlay(0)} aria-label={`Play ${person.name}’s day`} title="Play">
            <Play />
          </button>
        )}
      </Portrait>
      <section className="aip-card">
        <ul className="aip-tasks">
          {chats.slice(0, 3).map((c) => (
            <li key={c.id}>
              <button type="button" className="aie-job is-chat" onClick={() => onChat(c)}>
                <WaFace chat={c} size={40} to={false} />
                <span>
                  <b>{c.name}</b>
                  <small>{c.failed ? "Your answer didn’t go out" : c.says}</small>
                </span>
                <em>{c.ready && !c.failed ? "Check answer" : "Answer"}</em>
              </button>
            </li>
          ))}
          {chats.length > 3 && (
            <li>
              <button type="button" className="link-btn aip-more" onClick={() => onChat(chats[3])}>{chats.length - 3} more on WhatsApp</button>
            </li>
          )}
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
                ) : working && byItself(job) ? (
                  <button type="button" className="aip-task is-auto" onClick={() => onAuto(byItself(job))}>
                    <img src={picUrl(AI_JOBS[job].pic)} alt="" width="28" height="28" decoding="async" />
                    <span>
                      {does[job]}
                      <small>{ruleOf(byItself(job))}</small>
                    </span>
                    <Icon name="lightning" size={18} />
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
        {working && person.role === "hr" && !ready("cover") && (
          <button type="button" className="btn btn-secondary aip-add" onClick={onAway}>
            <Icon name="plus" size={16} /> A teacher is away
          </button>
        )}
        {person.status ? (
          <footer>
            <b>{monthly(person.price)}</b>
            <span>{person.status === "asked" ? "Starts once the payment is confirmed" : !premium ? "Needs the Premium plan" : chats.length ? "Parents waiting for an answer" : jobs.some((j) => j.kind !== "calls") ? "Waiting for your approval" : jobs.length ? "Calls to make" : mails.length ? "Emails to look at" : "All caught up"}</span>
          </footer>
        ) : (
          <Hire school={school} person={person} premium={premium} onDone={onHired} />
        )}
      </section>
      {working && mails.length > 0 && <MailList mails={mails} onOpen={onMail} />}
      {slides.length > 0 && (
        <ul className={`aip-tells is-${slides.length}`}>
          {slides.map((slide, i) => (
            <li key={slide.say}>
              <button type="button" onClick={() => onPlay(i)}>
                <Scene slide={slide} />
                <span>
                  <Say slide={slide} />
                </span>
                {slide.sub && <small>{slide.sub}</small>}
              </button>
            </li>
          ))}
        </ul>
      )}
      {working && report && <Lists school={school} report={report} onChanged={onChanged} />}
      {person.status === "working" && past && <History past={past} person={person} />}
    </div>
  );
}

// The emails and chats they dealt with, among the rest of what was done
const withMail = (past, box, talk) => {
  const done = [...(box?.done ?? []).map((m) => ({ ...m, count: 1, names: [m.title] })), ...(talk?.done ?? [])].filter((m) => m.role === past.role);
  return done.length ? { ...past, done: [...past.done, ...done].sort((a, b) => new Date(b.at) - new Date(a.at)) } : past;
};

// The AI staff. Owners, admins and the principal; hiring is the owner's. Each
// opens as their own page, with Back to everyone.
// brief: changes each time a notification asks for the brief to play.
// chat: { id, at }, a WhatsApp chat to open ("all": just the inbox).
export default function EmployeePage({ school, isOwner, brief, chat, onNamed }) {
  const [picked, choose] = useState(null);
  const [got, setGot] = useState(null); // { premium, staff, jobs }
  const [failed, setFailed] = useState(false);
  const [role, setRole] = useState(() => window.history.state?.ai ?? null);
  const [past, setPast] = useState(null); // { role, since, month, done }
  const [tells, setTells] = useState(null); // ai_brief: [{ role, figures, … }]
  const [story, setStory] = useState(null); // { people, start }: what is playing
  const [box, setBox] = useState(null); // the school's email: { admin, address, mails, done }
  const [autos, setAutos] = useState([]); // what they may do by themselves, for owners and admins
  const [talk, setTalk] = useState(null); // its WhatsApp: { number, chats, done, words }
  const [open, setOpen] = useState(null); // { job } | { list } | { person } | { mail } | { sort } | { setup } | { away } | { auto }
  const [start, setStart] = useState(null); // { id, at }: the WhatsApp chat to open first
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
    aiAutos(school.id).then(
      (r) => at === seq.current && setAutos(r),
      () => {}
    );
    aiBrief(school.id).then(
      (r) => at === seq.current && setTells(r),
      () => {}
    );
    schoolChats(school.id).then(
      (r) => at === seq.current && setTalk(r),
      () => {}
    );
    if (AI_ROLES[role]) {
      aiHistory(school.id, role).then(
        (r) => at === seq.current && setPast({ role, ...r }),
        () => {}
      );
    }
  }, [school.id, role]);
  useEffect(load, [load]);
  // Someone who writes on WhatsApp waits now
  const live = Boolean(talk?.number);
  useEffect(() => {
    if (!live) return;
    let active = true;
    const timer = setInterval(() => {
      if (document.visibilityState !== "visible") return;
      const at = seq.current;
      schoolChats(school.id).then((r) => active && at === seq.current && setTalk(r), () => {});
    }, 30000);
    return () => { active = false; clearInterval(timer); };
  }, [live, school.id]);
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
  const people = got?.premium
    ? here
        .filter((p) => p.status === "working")
        .map((p) => ({ person: p, slides: slidesOf(tells?.find((t) => t.role === p.role)) }))
        .filter((p) => p.slides.length)
    : [];
  const slides = people.find((p) => p.person.role === role)?.slides ?? [];
  const play = (who, start = 0) => {
    setPlayed(school.id, who === "all" ? "all" : who);
    setStory(who === "all" ? { people: people.map((p) => ({ ...p, slides: p.slides.slice(0, 1) })), start } : { people: people.filter((p) => p.person.role === who), start });
  };
  // Opened from the morning notification
  const asked = useRef(0);
  const toPlay = brief && brief !== asked.current && got && tells;
  useEffect(() => {
    if (!toPlay) return;
    asked.current = brief;
    if (people.length) play("all");
  }, [toPlay]); // eslint-disable-line react-hooks/exhaustive-deps
  const closeStory = useCallback(() => setStory(null), []);
  const mails = box?.mails ?? [];
  const sorting = mails.filter((m) => !m.role);
  const working = got?.premium ? here.filter((p) => p.status === "working") : [];
  const team = role === "team";
  const connections = box?.admin || talk?.number || talk?.brief;
  const review = (item) => {
    if (item.job) setOpen({ job: item.job });
    else if (item.mail) setOpen({ mail: item.mail });
    else if (item.auto) setOpen({ auto: item.auto });
    else setOpen({ sort: true });
  };
  const chats = talk?.chats ?? [];
  const toChat = (id) => {
    setStart({ id, at: Date.now() });
    if (role !== "whatsapp") show("whatsapp");
  };
  // Opened from a notification, the note that slides in, or Home
  const opened = useRef(0);
  useEffect(() => {
    if (!chat || chat.at === opened.current) return;
    opened.current = chat.at;
    toChat(chat.id === "all" ? null : chat.id);
  }, [chat]); // eslint-disable-line react-hooks/exhaustive-deps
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
      {role === "whatsapp" ? (
        talk ? <WaInbox school={school} talk={talk} staff={here.filter((p) => p.status === "working")} start={start} onBack={back} onChanged={load} /> : <div className="card-skeleton aim-wait" aria-busy="true" />
      ) : role === "auto" ? (
        <Automations school={school} autos={autos} staff={here} onEdit={(auto) => setOpen({ auto })} onBack={back} onChanged={async () => (setAutos(await aiAutos(school.id)), load())} />
      ) : person ? (
        <Person
          key={role}
          school={school}
          person={person}
          jobs={jobs.filter((j) => j.role === role)}
          premium={got.premium}
          isOwner={isOwner}
          past={past?.role === role ? withMail(past, box, talk) : null}
          report={tells?.find((t) => t.role === role) ?? null}
          slides={slides}
          autos={autos}
          onAuto={(auto) => setOpen({ auto })}
          onPlay={(i) => play(role, i)}
          mails={mails.filter((m) => m.role === role)}
          chats={chats.filter((c) => c.role === role)}
          onMail={(mail) => setOpen({ mail })}
          onChat={(c) => toChat(c.id)}
          onJob={(job) => setOpen({ job })}
          onList={() => setOpen({ list: true })}
          onAway={() => setOpen({ away: true })}
          onChanged={load}
          onManage={() => setOpen({ person })}
          onHired={changed}
          onBack={back}
        />
      ) : (
        <div className="ais">
          <header className={`ais-head aid-head${team ? " is-team" : ""}`}>
            <div>
              {(team || role === "activity") && <button className="btn-icon" aria-label="Back to AI staff" onClick={back}><Icon name="arrowLeft" size={20} /></button>}
              <h1>{team ? "My team" : "AI staff"}</h1>
            </div>
            <span>
              {autos.length > 0 && <button className="btn btn-secondary" onClick={() => show("auto")}><Icon name="lightning" size={17} /> Automations</button>}
              {connections && <button className="btn btn-secondary" onClick={() => setOpen({ connections: true })}><Icon name="filter" size={17} /> Connections</button>}
              {!team && <button className="btn btn-secondary aid-team" onClick={() => show("team")}>
                {working.slice(0, 3).map((p) => <img key={p.role} src={faceOf(p.role)} alt="" />)}
                Team <Icon name="chevronDown" size={13} />
              </button>}
            </span>
          </header>
          {!got && !failed && (
            <div className="ais-grid" aria-busy="true">
              {[1, 2, 3, 4].map((n) => (
                <div key={n} className="card-skeleton ais-skeleton" />
              ))}
            </div>
          )}
          {got && !staff.length && <p className="aie-quiet">The school’s owner can hire them here.</p>}
          {got && !team && (working.length > 0 || chats.length > 0 || mails.length > 0) &&
            <AiDesk school={school} people={working} jobs={jobs} talk={talk} box={box} autos={autos} reports={tells}
              brief={people.length > 1 ? { seen: played(school.id, "all"), play: () => play("all") } : null} picked={picked} choose={choose} expanded={role === "activity"} show={show} back={back}
              onChat={toChat} onReview={review} onSent={(chat) => {
                setTalk((prev) => ({ ...prev, chats: prev.chats.filter((c) => c.id !== chat.id || c.at !== chat.at) }));
                load();
              }} />}
          {got && staff.length > 0 && (team || !working.length) && <Cards staff={staff} jobs={jobs} mails={mails} chats={chats} onOpen={show} />}
        </div>
      )}
      {open?.connections && (
        <Sheet title="Connections" onClose={close}>
          <div className="aid-channels">
            {talk?.number && <button className="aid-doing" onClick={() => { close(); toChat(null); }}>
              <Icon name="whatsapp" size={26} /><span className="aid-grow"><b>WhatsApp inbox</b><small>{talk.number}</small></span><Icon name="chevronRight" size={16} />
            </button>}
            {box?.admin && <button className="aid-doing" onClick={() => setOpen({ setup: true })}>
              <Icon name="mail" size={26} /><span className="aid-grow"><b>School email</b><small>{box.address || "Set up Gmail forwarding"}</small></span><Icon name="chevronRight" size={16} />
            </button>}
            {talk?.brief && <button className="aid-doing" onClick={() => setOpen({ brief: true })}>
              <Icon name="bell" size={24} /><span className="aid-grow"><b>Your brief on WhatsApp</b><small>{talk.brief.on ? "On" : "Off"}</small></span><Icon name="chevronRight" size={16} />
            </button>}
          </div>
        </Sheet>
      )}
      {open?.job?.kind === "calls" && <CallList school={school} job={open.job} onClose={(changed) => (close(), changed && load())} />}
      {open?.sort && <SortMail mails={sorting} onOpen={(mail) => setOpen({ mail })} onClose={close} />}
      {open?.setup && <MailSetup school={school} box={box} onClose={close} onChanged={load} />}
      {open?.mail && <OneMail school={school} mail={open.mail} admin={box?.admin} staff={here.filter((p) => p.status === "working")} onClose={() => setOpen(open.mail.role ? null : { sort: true })} onDone={() => (setOpen(null), load())} />}
      {open?.auto && <AutoSheet school={school} auto={open.auto} wa={talk?.words?.[open.auto.job]} onClose={close} onDone={() => (close(), load())} />}
      {open?.brief && talk?.brief && <BriefOnWa school={school} brief={talk.brief} onChanged={load} onClose={close} />}
      {open?.list && <CanvassList school={school} onClose={close} onDone={load} />}
      {(open?.away || open?.job?.kind === "cover") && <Cover school={school} wa={talk?.words?.cover} phones={talk?.phones} onClose={close} onDone={() => (close(), load())} />}
      {open?.job?.kind === "upi" && <UpiCheck school={school} onClose={close} onDone={() => (close(), load())} />}
      {open?.job && !["calls", "cover", "upi"].includes(open.job.kind) && <Review school={school} job={open.job} wa={talk?.words?.[open.job.job]} phones={talk?.phones} onClose={close} onDone={() => (close(), load())} />}
      {story && <AiStory people={story.people} start={story.start} jobs={jobs.filter((j) => story.people.some((p) => p.person.role === j.role))} busy={Boolean(open)} Film={StoryFilm} onJob={(job) => setOpen({ job })} onClose={closeStory} />}
      {open?.person && <Manage school={school} person={open.person} onClose={close} onDone={changed} />}
    </>
  );
}
