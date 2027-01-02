import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { askBrief, chatDone, endBrief, moveChat, readChat, replyChat, schoolChats } from "../data/api.js";
import { AI_ROLES, chatState, sinceText, waWords } from "../data/aiEmployee.js";
import { Sheet } from "./AiSheet.jsx";
import Icon, { WhatsAppLogo } from "./Icon.jsx";

// Who waits for an answer on WhatsApp
export function ChatRows({ chats, onOpen }) {
  return (
    <ul className="aiw-list">
      {chats.map((c) => (
        <li key={c.id}>
          <button type="button" className="aic-row" onClick={() => onOpen(c)}>
            <b>{c.name}</b>
            <span className="aic-says">{c.says}</span>
            <small>
              {sinceText(c.at)}
              {c.failed ? <em className="is-bad">Your answer didn’t go out</em> : c.ready && <em>Answer ready</em>}
            </small>
          </button>
        </li>
      ))}
    </ul>
  );
}

export function ChatList({ chats, onOpen }) {
  return (
    <section className="aip-past aiw-report">
      <h2>Waiting on WhatsApp</h2>
      <ChatRows chats={chats} onOpen={onOpen} />
    </section>
  );
}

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

// The ones nobody could be given
export function SortChats({ chats, onOpen, onClose }) {
  return (
    <Sheet title="WhatsApp messages" onClose={onClose}>
      <ChatRows chats={chats} onOpen={onOpen} />
    </Sheet>
  );
}

const clock = (at) => new Date(at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
const dayOf = (at) => new Date(at).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

function Bubble({ m, onSize }) {
  return (
    <li className={m.out ? "is-ours" : ""}>
      {m.url && m.kind === "image" && (
        <a href={m.url} target="_blank" rel="noreferrer">
          <img src={m.url} alt={m.body || "Photo"} onLoad={onSize} onError={onSize} />
        </a>
      )}
      {m.url && m.kind === "audio" && <audio controls preload="none" src={m.url} />}
      {m.url && !["image", "audio"].includes(m.kind) && (
        <a className="aim-file" href={m.url} target="_blank" rel="noreferrer">
          <Icon name="file" size={20} />
          <span>{m.file.name}</span>
        </a>
      )}
      {m.body ? <p>{m.body}</p> : !m.url && <p className="aie-quiet">Something that only opens in WhatsApp</p>}
      <small className={m.state === "failed" ? "is-bad" : ""}>{m.state === "failed" ? m.problem : [clock(m.at), m.out && chatState(m.state)].filter(Boolean).join(", ")}</small>
    </li>
  );
}

// One chat: what they wrote, and the answer that is ready, to change and send
export function OneChat({ chat, admin, staff, onClose, onDone }) {
  const [got, setGot] = useState(null);
  const [failed, setFailed] = useState(false);
  const [text, setText] = useState(null); // null: not touched, the ready answer shows
  const [give, setGive] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const list = useRef(null);
  const seq = useRef(0);
  const load = useCallback(() => {
    const at = ++seq.current;
    return readChat(chat.id).then(
      (r) => at === seq.current && (setGot(r), setFailed(false)),
      () => at === seq.current && setFailed(true)
    );
  }, [chat.id]);
  useEffect(() => {
    load();
    const timer = setInterval(() => document.visibilityState === "visible" && load(), 8000);
    return () => clearInterval(timer);
  }, [load]);
  // The newest message is what matters
  const toEnd = useCallback(() => {
    const box = list.current?.closest(".filter-body");
    if (box) box.scrollTop = box.scrollHeight;
  }, []);
  useLayoutEffect(toEnd, [toEnd, got?.last]);
  const words = text ?? got?.draft ?? "";
  const open = got && new Date(got.until) > Date.now();
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      return onDone();
    } catch (e) {
      const why = e?.message ?? "";
      if (/something new/.test(why)) {
        await load();
        setError("Something new came in. Look again before you send.");
      } else if (/too late/.test(why)) await load();
      else setError(/number off/.test(why) ? "The school’s WhatsApp is switched off." : "That didn’t work. Try again.");
    }
    setBusy(false);
  };
  const others = staff.filter((p) => p.role !== chat.role);
  return (
    <Sheet
      title={chat.name}
      busy={busy}
      onClose={onClose}
      foot={
        got &&
        (give ? (
          <>
            {error && <p className="field-error" role="alert">{error}</p>}
            {others.map((p) => (
              <button key={p.role} type="button" className="btn btn-secondary" disabled={busy} onClick={() => run(() => moveChat(chat.id, p.role))}>
                {p.name}, {AI_ROLES[p.role].title}
              </button>
            ))}
            <button type="button" className="link-btn aic-link" disabled={busy} onClick={() => setGive(false)}>Back</button>
          </>
        ) : (
          <>
            {error && <p className="field-error" role="alert">{error}</p>}
            {open ? (
              <>
                <textarea className="textarea" rows={Math.min(7, Math.max(3, Math.ceil(words.length / 44)))} maxLength={2000} value={words} onChange={(e) => setText(e.target.value)} placeholder="Write an answer" aria-label="Answer" />
                <p className="aie-small aic-sign">
                  {got.draft != null && text == null && "Check it before you send. "}Signed {got.sign}
                </p>
                <button type="button" className="btn btn-primary" disabled={busy || !words.trim()} onClick={() => run(() => replyChat(chat.id, got.last, words.trim()))}>
                  {busy ? "Sending…" : "Send on WhatsApp"}
                </button>
              </>
            ) : (
              <>
                <p className="aim-warn">WhatsApp only lets you answer for 24 hours.</p>
                {got.phone && <a className="btn btn-primary" href={`tel:${got.phone}`}><Icon name="phone" size={17} /> Call {chat.name.split(" ")[0]}</a>}
              </>
            )}
            <div className="aic-links">
              <button type="button" className="link-btn aic-link" disabled={busy} onClick={() => run(() => chatDone(chat.id, got.last))}>No answer needed</button>
              {admin && others.length > 0 && <button type="button" className="link-btn aic-link" disabled={busy} onClick={() => setGive(true)}>Give to someone else</button>}
            </div>
          </>
        ))
      }
    >
      <p className="aic-who">{chat.sub}{got?.stopped && ". Asked for no more reminders"}</p>
      {failed && !got && <p className="field-error">Couldn’t open the chat. Close it and try again.</p>}
      {!got && !failed && <div className="card-skeleton aim-wait" aria-busy="true" />}
      {got && (
        <ol className="aic-talk" ref={list}>
          {got.messages.map((m, i) => [
            (i === 0 || dayOf(m.at) !== dayOf(got.messages[i - 1].at)) && <li key={`d${m.id}`} className="is-day">{dayOf(m.at)}</li>,
            <Bubble key={m.id} m={m} onSize={toEnd} />,
          ])}
        </ol>
      )}
    </Sheet>
  );
}
