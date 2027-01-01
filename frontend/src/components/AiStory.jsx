import { useCallback, useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { AI_JOBS, AI_ROLES } from "../data/aiEmployee.js";
import { figureOf } from "../data/aiStory.js";
import { picUrl } from "../data/icons.js";
import Icon from "./Icon.jsx";
import Scene from "./AiScenes.jsx";

const SLIDE_MS = 6500;
const HOLD_MS = 250;
const still = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

// The sentence, its figure counting up while live
export function Say({ slide, live }) {
  const [n, setN] = useState(live && !still() ? 0 : slide.n);
  useEffect(() => {
    if (!live || still()) return setN(slide.n);
    let frame;
    const from = performance.now();
    const step = (now) => {
      const t = Math.min(1, (now - from) / 900);
      setN(slide.n * (1 - (1 - t) ** 3));
      if (t < 1) frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => cancelAnimationFrame(frame);
  }, [slide, live]);
  const [before, after] = slide.say.split("{n}");
  return (
    <>
      {before}
      <b>{figureOf(slide, n)}</b>
      {after}
    </>
  );
}

const ready = (job) => (job.kind === "calls" ? "Call" : "Review");

// What is waiting for a person, as rows with its button
function Waiting({ jobs, people, onJob }) {
  return (
    <ul className="ast-jobs">
      {jobs.map((j) => (
        <li key={j.job}>
          <button type="button" onClick={() => onJob(j)}>
            <img src={people.length > 1 ? faceOf(j.role) : picUrl(AI_JOBS[j.job].pic)} className={people.length > 1 ? "is-face" : ""} alt="" width="40" height="40" />
            <span>
              <b>{AI_JOBS[j.job].title}</b>
              <small>{AI_JOBS[j.job].line(j)}</small>
            </span>
            <em>{ready(j)}</em>
          </button>
        </li>
      ))}
    </ul>
  );
}
export const faceOf = (role) => (role === "receptionist" ? "/concierge/face.jpg" : AI_ROLES[role].pic ? picUrl(AI_ROLES[role].pic) : `/staff/${role}-face.jpg`);

// Their day as a story: each on film, one sentence and one drawing at a time,
// and what needs a person at the end. Tap the right for the next, the left for
// the one before, hold to stop. people: [{ person, slides }], one of them or
// everyone (the brief). Film: how to show one of them (EmployeePage). busy:
// something is open over it, so it waits.
export default function AiStory({ people, jobs, start = 0, busy, Film, onJob, onClose }) {
  // Kept as it was when it opened, so an approval doesn't move the slides
  const [list] = useState(() => [...people.flatMap(({ person, slides }) => slides.map((slide) => ({ person, slide }))), { person: people[0].person, end: true }]);
  const [at, setAt] = useState(start);
  const [held, setHeld] = useState(false);
  const [away, setAway] = useState(false);
  const box = useRef(null);
  const press = useRef(null);
  const { person, slide, end } = list[at];
  const mine = end ? [] : jobs.filter((j) => j.role === person.role);
  const next = mine.find((j) => j.job === slide.job) ?? mine[0];
  const everyone = people.length > 1;
  const go = useCallback((by) => setAt((a) => Math.max(0, Math.min(list.length - 1, a + by))), [list]);
  const stop = busy || held || away;
  useEffect(() => {
    const before = document.activeElement;
    box.current.focus();
    const root = document.documentElement;
    const was = root.style.overflow;
    root.style.overflow = "hidden";
    const look = () => setAway(document.hidden);
    document.addEventListener("visibilitychange", look);
    return () => {
      root.style.overflow = was;
      document.removeEventListener("visibilitychange", look);
      before?.focus?.();
    };
  }, []);
  useEffect(() => {
    if (busy) return;
    const onKey = (e) => {
      if (e.key === "Escape") onClose();
      else if (e.key === "ArrowRight") go(1);
      else if (e.key === "ArrowLeft") go(-1);
      else if (e.key === " " && e.target === box.current) setHeld((h) => !h);
      else if (e.key === "Tab") {
        // Stays inside
        const all = [...box.current.querySelectorAll("button")].filter((b) => b.offsetParent);
        const last = e.shiftKey ? all[0] : all.at(-1);
        if (document.activeElement !== last && box.current.contains(document.activeElement)) return;
        (e.shiftKey ? all.at(-1) : all[0])?.focus();
      } else return;
      e.preventDefault();
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [busy, go, onClose]);
  const down = (e) => {
    if (e.button || e.target.closest("button")) return;
    press.current = { x: e.clientX, y: e.clientY, at: performance.now() };
    setHeld(true);
  };
  const up = (e) => {
    const p = press.current;
    press.current = null;
    if (!p) return;
    setHeld(false);
    const [dx, dy] = [e.clientX - p.x, e.clientY - p.y];
    if (e.type !== "pointerup") return;
    if (dy > 90 && dy > Math.abs(dx)) return onClose();
    if (Math.abs(dx) > 45) return go(dx < 0 ? 1 : -1);
    if (performance.now() - p.at > HOLD_MS) return;
    const r = box.current.getBoundingClientRect();
    go(e.clientX - r.left < r.width * 0.32 ? -1 : 1);
  };
  const name = person.name;
  return createPortal(
    <div className="ast-back">
      <button type="button" className="ast-step" onClick={() => go(-1)} disabled={!at} aria-label="Before">
        <Icon name="chevronLeft" size={22} />
      </button>
      <section ref={box} tabIndex={-1} className={`ast${stop ? " is-held" : ""}${end ? " is-end" : ""}`} role="dialog" aria-modal="true" aria-label={everyone ? "Today’s brief" : `${name}’s day`} onPointerDown={down} onPointerUp={up} onPointerCancel={up} onPointerLeave={up}>
        <Film key={person.role} role={person.role} />
        <div className="ast-bars" aria-hidden="true">
          {list.map((_, i) => (
            <i key={i} className={i < at ? "is-done" : i === at && !end ? "is-on" : i === at ? "is-done" : ""}>
              {i === at && !end && !still() && <u key={at} style={{ animationDuration: `${SLIDE_MS}ms` }} onAnimationEnd={() => go(1)} />}
            </i>
          ))}
        </div>
        <header className="ast-who">
          {end && everyone ? (
            <b>Everyone</b>
          ) : (
            <>
              <img src={faceOf(person.role)} alt="" width="38" height="38" />
              <b>
                {name}
                <small>{AI_ROLES[person.role].title}</small>
              </b>
            </>
          )}
          <button type="button" onClick={onClose} aria-label="Close" title="Close">
            <Icon name="x" size={20} />
          </button>
        </header>
        <div className="ast-sheet" key={at}>
          {end ? (
            <>
              <h2>{jobs.length ? `${jobs.length} ${jobs.length === 1 ? "thing needs" : "things need"} you` : "Nothing needs you"}</h2>
              {jobs.length ? <Waiting jobs={jobs} people={people} onJob={onJob} /> : <p>{everyone ? "They’ll tell you when something does." : `${name} will tell you when something does.`}</p>}
            </>
          ) : (
            <>
              <h2 aria-live="polite" aria-label={slide.say.replace("{n}", figureOf(slide, slide.n))}>
                <Say slide={slide} live />
              </h2>
              {slide.sub && <p>{slide.sub}</p>}
              <Scene slide={slide} live />
              {everyone && next && (
                <button type="button" className="ast-do" onClick={() => onJob(next)}>
                  <span>{AI_JOBS[next.job].title}</span>
                  <em>{ready(next)}</em>
                </button>
              )}
            </>
          )}
        </div>
      </section>
      <button type="button" className="ast-step" onClick={() => go(1)} disabled={end} aria-label="Next">
        <Icon name="chevronRight" size={22} />
      </button>
    </div>,
    document.body
  );
}
