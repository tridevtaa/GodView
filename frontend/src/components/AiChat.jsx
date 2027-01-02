import { useEffect, useState } from "react";
import { askBrief, endBrief, schoolChats } from "../data/api.js";
import { waWords } from "../data/aiEmployee.js";
import { Sheet } from "./AiSheet.jsx";
import Icon, { WhatsAppLogo } from "./Icon.jsx";

// Sends what is being approved on WhatsApp too. words: as the first one gets it.
export function Also({ on, onChange, words, person }) {
  return (
    <>
      <label className="aic-also">
        <WhatsAppLogo size={26} />
        <span>On WhatsApp too</span>
        <input type="checkbox" role="switch" checked={on} onChange={(e) => onChange(e.target.checked)} />
      </label>
      {on && <p className="aiw-say aic-words">{waWords(words, person)}</p>}
    </>
  );
}

// The morning brief on their own WhatsApp. They ask for it from their phone,
// so it goes to nobody else; how it stands is looked up until it's there.
export function BriefOnWa({ school, brief, onChanged, onClose }) {
  const [ask, setAsk] = useState(null); // { number, say }
  const [now, setNow] = useState(brief);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    if (!now.on) askBrief(school.id).then(setAsk, () => setError("Couldn’t load this. Close it and try again."));
  }, [school.id, now.on]);
  useEffect(() => {
    if (now.on) return;
    const timer = setInterval(() => document.visibilityState === "visible" && schoolChats(school.id).then((r) => r.brief?.on && (setNow(r.brief), onChanged()), () => {}), 4000);
    return () => clearInterval(timer);
  }, [school.id, now.on, onChanged]);
  async function end() {
    setBusy(true);
    setError("");
    try {
      await endBrief(school.id);
      onChanged();
      onClose();
    } catch {
      setError("Couldn’t stop it. Try again.");
      setBusy(false);
    }
  }
  return (
    <Sheet
      title="Your brief on WhatsApp"
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          {now.on ? (
            <button type="button" className="btn btn-secondary" disabled={busy} onClick={end}>{busy ? "Stopping…" : "Stop it"}</button>
          ) : (
            <a className={`btn btn-primary${ask ? "" : " is-off"}`} aria-disabled={!ask} href={ask ? `https://wa.me/${ask.number.replace(/\D/g, "")}?text=${encodeURIComponent(ask.say)}` : undefined} target="_blank" rel="noreferrer">
              <Icon name="whatsapp" size={18} /> Open WhatsApp
            </a>
          )}
        </>
      }
    >
      <div className="aic-brief">
        <WhatsAppLogo size={72} />
        <p aria-live="polite">{now.on ? `It comes${now.to ? ` to ${now.to}` : ""} at 8 in the morning on school days.` : "Send the message that is ready there, and your brief comes at 8 in the morning on school days."}</p>
      </div>
    </Sheet>
  );
}
