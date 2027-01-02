import { useState } from "react";
import Icon, { WhatsAppLogo } from "./Icon.jsx";
import { Sheet } from "./AiSheet.jsx";
import { faceOf } from "./AiStory.jsx";
import { setAuto } from "../data/api.js";
import { AI_JOBS, AI_ROLES, waWords } from "../data/aiEmployee.js";
import { clock, nowOf, ruleOf, times } from "../data/autos.js";

// What the AI staff do by themselves, each with its switch. On asks when and
// with which words first; off is at once.
export default function Automations({ school, autos, staff, onEdit, onBack, onChanged }) {
  const [busy, setBusy] = useState(null); // the job being turned off
  const [error, setError] = useState("");
  async function off(a) {
    setBusy(a.job);
    setError("");
    try {
      await setAuto(school.id, { job: a.job, on: false });
      await onChanged();
    } catch {
      setError("Couldn’t turn that off. Try again.");
    }
    setBusy(null);
  }
  return (
    <div className="aut">
      <header>
        <button type="button" className="btn-icon" onClick={onBack} aria-label="All AI staff" title="All AI staff">
          <Icon name="arrowLeft" size={20} />
        </button>
        <h1>Automations</h1>
      </header>
      {error && <p className="notice notice-error" role="alert">{error}</p>}
      <div className="aut-people">
        {staff
          .map((p) => ({ p, mine: autos.filter((a) => a.role === p.role && AI_JOBS[a.job]) }))
          .filter(({ mine }) => mine.length)
          .map(({ p, mine }) => (
            <section key={p.role} className="aut-card" aria-label={p.name}>
              <h2>
                <img src={faceOf(p.role)} alt="" width="40" height="40" />
                {p.name}
                <small>{AI_ROLES[p.role].title}</small>
              </h2>
              <ul>
                {mine.map((a) => (
                  <li key={a.job}>
                    <button type="button" className="aut-job" onClick={() => onEdit(a)}>
                      <b>{AI_ROLES[p.role].does[a.job]}</b>
                      {a.problem ? <small className="is-bad">The last one didn’t go out</small> : a.on && <small>{ruleOf(a)}</small>}
                    </button>
                    <button type="button" role="switch" aria-checked={a.on} aria-label={AI_ROLES[p.role].does[a.job]} disabled={busy === a.job} className={`ig-switch${a.on ? " on" : ""}`} onClick={() => (a.on ? off(a) : onEdit(a))}>
                      <span className="ig-switch-knob" />
                    </button>
                  </li>
                ))}
              </ul>
            </section>
          ))}
      </div>
    </div>
  );
}

const EXAMPLE = { name: "Aarav Sharma", sub: "Class 5 A", rupees: 4500 };

function Pick({ label, unit, list, value, onChange }) {
  return (
    <fieldset className="aut-pick">
      <legend>{label}</legend>
      {list.map((n) => (
        <label key={n}>
          <input type="radio" name={label} checked={n === value} onChange={() => onChange(n)} />
          <span>{n}</span>
        </label>
      ))}
      <em>{unit}</em>
    </fieldset>
  );
}

// One of them: when, who hears about it now, and the words.
// wa: its words on WhatsApp, once Meta has approved them
export function AutoSheet({ school, auto, wa, onDone, onClose }) {
  const job = AI_JOBS[auto.job];
  const families = auto.kind === "families"; // they aren't in the app
  const [a, setA] = useState({ ...auto, whatsapp: auto.whatsapp || families, body: auto.body ?? (auto.kind === "parents" ? job.body(school.name) : null) });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const put = (x) => setA((was) => ({ ...was, ...x }));
  const now = nowOf(a);
  const save = async (on) => {
    setBusy(true);
    setError("");
    try {
      await setAuto(school.id, { ...a, on, body: a.body?.trim() ?? null });
      onDone();
    } catch {
      setError("Couldn’t save that. Try again.");
      setBusy(false);
    }
  };
  return (
    <Sheet
      title={job.title}
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || a.body?.trim() === ""} onClick={() => save(true)}>
            {busy ? "Saving…" : auto.on ? "Save" : "Turn on"}
          </button>
          {auto.on && (
            <button type="button" className="link-btn" disabled={busy} onClick={() => save(false)}>
              Turn off
            </button>
          )}
        </>
      }
    >
      <div className="aut-set">
        {a.afters && <Pick label={a.everys ? "First reminder" : "Remind them"} unit={a.everys ? "days late" : "days before"} list={a.afters} value={a.after} onChange={(after) => put({ after })} />}
        {a.everys && <Pick label="Then every" unit="days" list={a.everys} value={a.every} onChange={(every) => put({ every })} />}
        <label className="aut-at">
          <span>Time</span>
          <select className="input" value={a.at} onChange={(e) => put({ at: e.target.value })}>
            {times(a.early, a.late).map((t) => (
              <option key={t} value={t}>{clock(t)}</option>
            ))}
          </select>
        </label>
        <p className="aut-now">
          <span>If sent now</span>
          <b>{now.count ? job.line(now) : "Nobody"}</b>
        </p>
        {a.wa && !families && (
          <label className="aic-also">
            <WhatsAppLogo size={26} />
            <span>On WhatsApp too</span>
            <input type="checkbox" role="switch" checked={a.whatsapp} onChange={(e) => put({ whatsapp: e.target.checked })} />
          </label>
        )}
        {a.whatsapp && (a.wa === "waiting" ? <p className="aut-wait">{families ? "Starts" : "WhatsApp starts"} once Meta approves the words.</p> : wa && <p className="aiw-say aic-words">{waWords(wa, EXAMPLE)}</p>)}
        {a.kind === "parents" && (
          <label className="aut-words">
            <span>Message{a.whatsapp ? " in the app" : ""}</span>
            <textarea className="textarea" rows={6} maxLength={2000} value={a.body} onChange={(e) => put({ body: e.target.value })} />
          </label>
        )}
      </div>
    </Sheet>
  );
}
