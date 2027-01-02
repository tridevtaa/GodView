import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { addChatFile, chatDone, chatPapers, moveChat, readChat, replyChat, waNews } from "../data/api.js";
import { AI_ROLES } from "../data/aiEmployee.js";
import { offered, papersOf } from "../data/waPapers.js";
import { fire, onFresh } from "../pwa/fresh.js";
import { haptic } from "../pwa/haptics.js";
import { faceOf } from "./AiStory.jsx";
import { useBackToClose } from "./Chat.jsx";
import Empty from "./Empty.jsx";
import Icon, { WhatsAppLogo } from "./Icon.jsx";
import Loader from "./Loader.jsx";
import { Photo } from "./PersonCard.jsx";
import "./wa.css";

const draw = () => import("./waDraw.js"); // only once something is attached

const clock = (at) => new Date(at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" });
function dayOf(at) {
  const d = new Date(at);
  const ago = (n) => new Date(Date.now() - n * 864e5).toDateString();
  return d.toDateString() === ago(0) ? "Today" : d.toDateString() === ago(1) ? "Yesterday" : d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
}
const when = (at) => (dayOf(at) === "Today" ? clock(at) : dayOf(at));

// Who wrote, with the AI employee they wrote to in the corner
export function WaFace({ chat, size = 46, to = true }) {
  const known = !/^[+\d]/.test(chat.name);
  return (
    <span className="wa-face" style={{ "--wa-face": `${size}px` }}>
      {known ? <Photo person={{ id: chat.id, name: chat.name }} className="inbox-photo" /> : <span className="inbox-photo is-new"><Icon name="user" size={size * 0.45} /></span>}
      {to && chat.role && <img src={faceOf(chat.role)} alt="" width="20" height="20" />}
    </span>
  );
}

// Sent, delivered, read, as WhatsApp shows them
const SAID = { queued: "Sending", sending: "Sending", sent: "Sent", delivered: "Delivered", read: "Read" };
function Ticks({ state }) {
  if (!SAID[state]) return null;
  return (
    <svg className={`wa-ticks${state === "read" ? " is-read" : ""}`} width="18" height="12" viewBox="0 0 18 12" role="img" aria-label={SAID[state]}>
      {state === "queued" || state === "sending" ? (
        <path d="M9 1.2a4.8 4.8 0 1 0 0 9.6 4.8 4.8 0 0 0 0-9.6M9 3.4V6l1.8 1.1" />
      ) : (
        <path d={state === "sent" ? "M4 6.4 7.2 9.6 14 2.4" : "M1.2 6.4 4.4 9.6 11.2 2.4M7.6 8.4l1.2 1.2 7-7.2"} />
      )}
    </svg>
  );
}

function Bubble({ m, same, onSize }) {
  return (
    <div className={`bubble-row${m.out ? " is-mine" : ""}${same ? " is-same" : ""}`}>
      <div className="bubble">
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
        {m.body ? <p>{m.body}</p> : !m.url && <p className="wa-quiet">Something that only opens in WhatsApp</p>}
        <time dateTime={m.at}>
          {clock(m.at)}
          {m.out && <Ticks state={m.state} />}
        </time>
        {m.state === "failed" && <em>{m.problem}</em>}
      </div>
    </div>
  );
}

// Who in the AI staff has it. The owner and admins can give it to another.
function GivenTo({ chat, staff, admin, busy, onGive }) {
  const [open, setOpen] = useState(false);
  const box = useRef(null);
  useEffect(() => {
    if (!open) return;
    const away = (e) => !box.current?.contains(e.target) && setOpen(false);
    const esc = (e) => e.key === "Escape" && setOpen(false);
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => {
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", esc);
    };
  }, [open]);
  const now = staff.find((p) => p.role === chat.role);
  const others = staff.filter((p) => p.role !== chat.role);
  const face = now ? <img src={faceOf(now.role)} alt="" width="28" height="28" /> : null;
  if (!admin || !others.length) return now ? <span className="wa-to" title={AI_ROLES[now.role].title}>{face}<b>{now.name}</b></span> : null;
  return (
    <span className="wa-give" ref={box}>
      <button type="button" className="wa-to" aria-haspopup="menu" aria-expanded={open} aria-label={now ? `With ${now.name}. Give it to someone else` : "Give it to someone"} disabled={busy} onClick={() => setOpen(!open)}>
        {face}
        <b>{now?.name ?? "Give to"}</b>
        <Icon name="chevronDown" size={14} />
      </button>
      {open && (
        <span className="wa-menu" role="menu">
          {others.map((p) => (
            <button key={p.role} type="button" role="menuitem" onClick={() => (setOpen(false), onGive(p.role))}>
              <img src={faceOf(p.role)} alt="" width="34" height="34" />
              <span>
                <b>{p.name}</b>
                <small>{AI_ROLES[p.role].title}</small>
              </span>
            </button>
          ))}
        </span>
      )}
    </span>
  );
}

// Something to go with the answer: a QR to pay with, a receipt, or a file
function Attach({ chat, busy, onPaper, onFile }) {
  const [open, setOpen] = useState(false);
  const [list, setList] = useState(null);
  const box = useRef(null);
  const input = useRef(null);
  useEffect(() => {
    if (!open) return;
    let gone = false;
    setList(null);
    chatPapers(chat.id).then((kit) => !gone && setList(papersOf(kit).map((p) => ({ ...p, kit }))), () => !gone && setList([]));
    const away = (e) => !box.current?.contains(e.target) && setOpen(false);
    const esc = (e) => e.key === "Escape" && setOpen(false);
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => {
      gone = true;
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", esc);
    };
  }, [open, chat.id]);
  return (
    <span className="wa-attach" ref={box}>
      <button type="button" className="wa-plus" aria-haspopup="menu" aria-expanded={open} aria-label="Attach" title="Attach" disabled={busy} onClick={() => setOpen(!open)}>
        <Icon name="plus" size={20} />
      </button>
      <input ref={input} type="file" accept="image/*,application/pdf" hidden onChange={(e) => { const f = e.target.files[0]; e.target.value = ""; if (f) onFile(f); }} />
      {open && (
        <span className="wa-menu" role="menu">
          {!list && <Loader />}
          {list?.map((p) => (
            <button key={`${p.what}${p.child.id}${p.payment?.id ?? ""}`} type="button" role="menuitem" onClick={() => (setOpen(false), onPaper(p))}>
              <i><Icon name={p.what} size={20} /></i>
              <span>
                <b>{p.title}</b>
                <small>{p.sub}</small>
              </span>
            </button>
          ))}
          {list && (
            <button type="button" role="menuitem" onClick={() => (setOpen(false), input.current.click())}>
              <i><Icon name="image" size={20} /></i>
              <b>Photo or PDF</b>
            </button>
          )}
        </span>
      )}
    </span>
  );
}

// One chat. The answer that is ready sits in the box, to change and send.
function Talk({ school, chat, staff, admin, onBack, onChanged }) {
  const [got, setGot] = useState(null);
  const [failed, setFailed] = useState(false);
  const [text, setText] = useState(null); // null: not touched, the ready answer shows
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [file, setFile] = useState(null); // goes with the answer: { blob, name, url, path once it's up }
  const offer = useRef(null); // the message whose offer was looked at
  const scroller = useRef(null);
  const box = useRef(null);
  const atEnd = useRef(true);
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
    const timer = setInterval(() => document.visibilityState === "visible" && load(), 5000);
    const stop = onFresh(load);
    return () => {
      clearInterval(timer);
      stop();
    };
  }, [load]);
  const toEnd = useCallback(() => {
    const el = scroller.current;
    if (el && atEnd.current) el.scrollTop = el.scrollHeight;
  }, []);
  useLayoutEffect(toEnd, [toEnd, got]);
  useEffect(() => {
    const ro = new ResizeObserver(toEnd);
    ro.observe(scroller.current);
    return () => ro.disconnect();
  }, [toEnd]);
  const words = text ?? got?.draft ?? "";
  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    el.style.height = "auto";
    el.style.height = `${Math.min(el.scrollHeight, 180)}px`;
  }, [words, got]);
  // What is attached is made here, and shown as it will go out
  const attach = async (make, quiet) => {
    if (!quiet) setBusy(true);
    setError("");
    try {
      const it = await make(await draw());
      if (it) setFile((f) => (quiet && f ? f : { ...it, url: URL.createObjectURL(it.blob) }));
    } catch (e) {
      if (!quiet) setError(/^(Pick|That PDF)/.test(e?.message) ? e.message : "Couldn’t make that. Try again.");
    }
    if (!quiet) setBusy(false);
  };
  const url = file?.url;
  useEffect(() => () => url && URL.revokeObjectURL(url), [url]);
  const paper = async (p, draws) => ({ name: p.name, blob: await (p.what === "qr" ? draws.drawQr(p.kit, p.child) : draws.drawReceipt(p.kit, p.child, p.payment)) });
  const ready = got?.waiting && got.offer ? got.last : null;
  useEffect(() => {
    if (!ready || offer.current === ready || text !== null) return;
    offer.current = ready;
    attach(async (draws) => {
      const kit = await chatPapers(chat.id);
      const p = offered(papersOf(kit), got.offer);
      return p && paper({ ...p, kit }, draws);
    }, true);
  }, [ready]); // eslint-disable-line react-hooks/exhaustive-deps
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      await load();
      onChanged();
      fire(); // the badges
    } catch (e) {
      const why = e?.message ?? "";
      if (/something new/.test(why)) {
        setText(words); // what was written stays
        await load();
        setError("They just wrote again. Read it, then send.");
      } else if (/too late/.test(why)) await load();
      else if (/too long/.test(why)) setError("Make the message shorter to send it with a file.");
      else setError(/number off/.test(why) ? "The school’s WhatsApp is switched off." : "That didn’t work. Try again.");
    }
    setBusy(false);
  };
  const send = (e) => {
    e?.preventDefault();
    if (busy || !(words.trim() || file)) return;
    atEnd.current = true;
    run(async () => {
      const path = file && (file.path ?? (await addChatFile(school.id, chat.id, file.blob)));
      if (file) setFile({ ...file, path });
      await replyChat(chat.id, got.last, words.trim(), file && { name: file.name, path });
      haptic("success");
      setText(null);
      setFile(null);
    });
  };
  const open = got && new Date(got.until) > Date.now();
  const person = { ...chat, role: got?.role ?? chat.role };
  const has = staff.find((p) => p.role === person.role);
  // The answer takes a moment; after that there is none to come
  const tried = got?.waiting && got.draft == null && Date.now() - new Date(got.messages.at(-1)?.at) > 45000;
  const note = got?.waiting && text == null && (got.draft != null ? `${has?.name ?? "Godview"} wrote this. Check it, then send.` : tried && has ? `${has.name} doesn’t have this answer. Write it yourself.` : "");
  return (
    <div className="chat is-screen wa-talk">
      <header className="chat-head">
        <button type="button" className="btn-icon chat-back" onClick={onBack} aria-label="Back to all chats">
          <Icon name="arrowLeft" size={20} />
        </button>
        <span className="inbox-who">
          <WaFace chat={person} size={40} to={false} />
          <span className="inbox-main">
            <strong>{chat.name}</strong>
            <span className="row-sub">{chat.sub}{got?.stopped && ". Wants no reminders"}</span>
          </span>
        </span>
        <GivenTo chat={person} staff={staff} admin={admin} busy={busy} onGive={(role) => run(() => moveChat(chat.id, role))} />
        {got?.phone && (
          <a className="btn-icon wa-call" href={`tel:${got.phone}`} aria-label={`Call ${chat.name}`} title="Call">
            <Icon name="phone" size={18} />
          </a>
        )}
      </header>
      <div className="chat-scroll" ref={scroller} onScroll={(e) => (atEnd.current = e.target.scrollHeight - e.target.scrollTop - e.target.clientHeight < 80)}>
        {!got && !failed && <Loader block />}
        {failed && !got && <p className="field-error">Couldn’t open the chat. <button type="button" className="link-btn" onClick={load}>Try again</button></p>}
        <ol className="chat-list">
          {got?.messages.map((m, i, all) => {
            const day = dayOf(m.at), newDay = i === 0 || dayOf(all[i - 1].at) !== day;
            return (
              <li key={m.id} className="chat-item">
                {newDay && <div className="chat-day">{day}</div>}
                <Bubble m={m} same={!newDay && all[i - 1].out === m.out} onSize={toEnd} />
              </li>
            );
          })}
        </ol>
      </div>
      {got && (
        <form className="chat-compose" onSubmit={send}>
          {error && <p className="field-error chat-error" role="alert">{error}</p>}
          {open ? (
            <>
              {(note || got.waiting) && (
                <p className="wa-note">
                  {note && has && <img src={faceOf(has.role)} alt="" width="24" height="24" />}
                  <span>{note}</span>
                  {got.waiting && <button type="button" className="link-btn" disabled={busy} onClick={() => run(() => chatDone(chat.id, got.last))}>No answer needed</button>}
                </p>
              )}
              {file && (
                <div className="wa-file">
                  <a href={file.url} target="_blank" rel="noreferrer" title="Open">
                    {file.blob.type === "application/pdf" ? <Icon name="file" size={26} /> : <img src={file.url} alt="" />}
                  </a>
                  <b>{file.name.replace(/\.[^.]*$/, "")}</b>
                  <button type="button" className="btn-icon" onClick={() => setFile(null)} disabled={busy} aria-label="Take it off" title="Take it off">
                    <Icon name="x" size={16} />
                  </button>
                </div>
              )}
              <div className={`chat-box${got.draft != null && text == null && got.waiting ? " is-ready" : ""}`}>
                <Attach
                  chat={chat}
                  busy={busy}
                  onFile={(f) => attach((draws) => draws.readyFile(f))}
                  onPaper={(p) =>
                    attach(async (draws) => {
                      const it = await paper(p, draws);
                      // Words about another paper don't fit this one
                      if (!words.trim() || (text === null && got.offer)) setText(p.words);
                      return it;
                    })
                  }
                />
                <textarea
                  ref={box}
                  className="chat-input"
                  rows={1}
                  maxLength={2000}
                  placeholder="Message"
                  aria-label="Answer"
                  value={words}
                  onChange={(e) => setText(e.target.value)}
                  onKeyDown={(e) => e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing && !matchMedia("(pointer: coarse)").matches && send(e)}
                />
                <button className="chat-send" disabled={busy || !(words.trim() || file)} aria-label="Send on WhatsApp" title="Send" onPointerDown={(e) => e.preventDefault()}>
                  <Icon name="send" size={18} />
                </button>
              </div>
            </>
          ) : (
            <p className="wa-note is-late">
              <span>WhatsApp only lets you answer for 24 hours.</span>
              {got.waiting && <button type="button" className="link-btn" disabled={busy} onClick={() => run(() => chatDone(chat.id, got.last))}>Done</button>}
              {got.phone && <a className="btn btn-primary btn-sm" href={`tel:${got.phone}`}>Call</a>}
            </p>
          )}
        </form>
      )}
    </div>
  );
}

// The school's WhatsApp: who waits first, then those answered lately. Side by
// side on computers; on phones a chat is a screen of its own.
// start: { id, at }, the chat to open first.
export default function WaInbox({ school, talk, staff, start, onBack, onChanged }) {
  const wide = matchMedia("(min-width: 761px)").matches;
  const all = [...(talk.chats ?? []).map((c) => ({ ...c, waiting: true })), ...(talk.recent ?? [])];
  const [open, setOpen] = useState(() => start?.id ?? (wide ? all[0]?.id : null) ?? null);
  useEffect(() => {
    if (start?.id) setOpen(start.id);
  }, [start]);
  const close = useBackToClose(open !== null, () => setOpen(null));
  const now = all.find((c) => c.id === open);
  return (
    <div className={`inbox wa-inbox${now ? " has-open" : ""}`}>
      <section className="inbox-list">
        <div className="inbox-head">
          <button type="button" className="btn-icon" onClick={onBack} aria-label="Back to AI staff" title="AI staff">
            <Icon name="arrowLeft" size={20} />
          </button>
          <h1 className="page-title">WhatsApp</h1>
          <WhatsAppLogo size={34} />
        </div>
        {!all.length && <Empty about="conversation" title="No messages yet" text={talk.number} />}
        <ul className="inbox-threads">
          {all.map((c) => (
            <li key={c.id}>
              <button type="button" className={`inbox-row${c.id === open ? " is-on" : ""}${c.waiting ? " is-unread" : ""}`} onClick={() => setOpen(c.id)}>
                <WaFace chat={c} />
                <span className="inbox-main">
                  <span className="inbox-top">
                    <strong>{c.name}</strong>
                    <time>{when(c.at)}</time>
                  </span>
                  <span className="inbox-bottom">
                    <span className="inbox-last">
                      {c.ours && <Ticks state={c.state} />}
                      {c.failed || c.state === "failed" ? <em className="is-bad">Not sent</em> : c.says}
                    </span>
                    {c.waiting && <i className="wa-dot" title={c.ready ? "Answer ready" : "Waiting for an answer"} />}
                  </span>
                </span>
              </button>
            </li>
          ))}
        </ul>
      </section>
      <section className="inbox-chat">{now ? <Talk key={now.id} school={school} chat={now} staff={staff} admin={talk.admin} onBack={close} onChanged={onChanged} /> : <p className="row-sub inbox-pick-hint">Pick a chat.</p>}</section>
    </div>
  );
}

// While Godview is open: who just wrote slides in, on any page, and the count
// goes to the Staff badge. Each message shows once on a device.
const KEY = (school) => `godview.waSeen:${school}`;
export function WaNews({ school, onCount, onOpen }) {
  const [news, setNews] = useState(null);
  const open = useRef(onOpen);
  open.current = onOpen;
  useEffect(() => {
    let gone = false, timer;
    const look = async () => {
      clearTimeout(timer);
      let live = true;
      if (document.visibilityState === "visible") {
        try {
          const r = await waNews(school.id);
          if (gone) return;
          live = Boolean(r);
          onCount(r?.count ?? 0);
          const it = r?.newest;
          if (!it) setNews(null);
          else if (localStorage.getItem(KEY(school.id)) !== it.message) {
            localStorage.setItem(KEY(school.id), it.message);
            if (!document.querySelector(".wa-inbox")) setNews(it);
          }
        } catch {
          // Looked at again in a moment
        }
      }
      if (!gone) timer = setTimeout(look, live ? 20000 : 300000);
    };
    look();
    const stop = onFresh(look);
    return () => {
      gone = true;
      clearTimeout(timer);
      stop();
    };
  }, [school.id, onCount]);
  useEffect(() => {
    if (!news) return;
    const t = setTimeout(() => setNews(null), 15000);
    return () => clearTimeout(t);
  }, [news]);
  if (!news) return null;
  return (
    <aside className="wa-news" role="status" key={news.message}>
      <button type="button" className="wa-news-open" onClick={() => (setNews(null), open.current(news.id))}>
        <span className="wa-face" style={{ "--wa-face": "44px" }}>
          <WaFace chat={news} size={44} to={false} />
          <WhatsAppLogo size={22} />
        </span>
        <span>
          <b>{news.name}</b>
          <small>{news.says}</small>
        </span>
      </button>
      <button type="button" className="btn-icon" onClick={() => setNews(null)} aria-label="Close">
        <Icon name="x" size={16} />
      </button>
    </aside>
  );
}
