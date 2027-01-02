import { useEffect, useRef, useState } from "react";
import { readChat, replyChat } from "../data/api.js";
import { fire } from "../pwa/fresh.js";
import { AI_JOBS, AI_ROLES } from "../data/aiEmployee.js";
import { decisions, activityFor } from "../data/aiDesk.js";
import { ruleOf } from "../data/autos.js";
import { picUrl } from "../data/icons.js";
import { faceOf } from "./AiStory.jsx";
import { Sheet } from "./AiSheet.jsx";
import Icon from "./Icon.jsx";
import "./aiDesk.css";

const wide = ["receptionist", "accountant", "transport"];
const num = (n) => Number(n).toLocaleString("en-IN");
const stamp = (s) => new Date(s).toLocaleString("en-IN", { day: "numeric", month: "short", hour: "numeric", minute: "2-digit" });
const money = (v) => `₹${num(v)}`;

function Scene({ role, children, className = "" }) {
  const office = !role || AI_ROLES[role]?.pic;
  const src = wide.includes(role) ? `/staff/${role}-desk.webp` : office ? picUrl(AI_ROLES[role]?.pic ?? "email") : `/staff/${role}.jpg`;
  return <div className={`aid-photo ${office ? "aid-symbol" : wide.includes(role) ? "aid-landscape" : "aid-portrait"} ${className}`} data-role={role}>
    <img src={src} alt="" />{children}
  </div>;
}

function Buttons({ skip, next, children }) {
  return <div className="aid-buttons">
    {next && <button className="btn btn-secondary" onClick={skip}>Skip</button>}
    {children}
  </div>;
}

// Only plain text can be approved here. Files and suggested attachments need
// the conversation. Pass the exact last message reviewed to wa_reply.
function Reply({ chat, person, onChat, onSent, skip, next }) {
  const [thread, setThread] = useState(null);
  const [text, setText] = useState(null);
  const [edit, setEdit] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    let active = true;
    readChat(chat.id).then((t) => active && setThread(t), () => active && setError("Couldn’t load the reply. Open the chat to retry."));
    return () => { active = false; };
  }, [chat.id]);
  const message = thread?.messages?.at(-1);
  const canSend = thread?.waiting && thread.last && message && !message.out && !message.file && message.body && !thread.offer && !chat.failed
    && new Date(thread.until) > Date.now() && thread.role === chat.role;
  const draft = text ?? thread?.draft ?? "";
  async function send() {
    if (busy || !canSend || !draft.trim()) return;
    setBusy(true);
    try {
      await replyChat(chat.id, thread.last, draft.trim());
      fire();
      onSent(chat);
    } catch (e) {
      setError(/something new/.test(e?.message) ? "A new message arrived. Check the chat before replying." : "Couldn’t send this reply. Check the chat before retrying.");
      setBusy(false);
    }
  }
  return <>
    <div>
      <div className="aid-between">
        <button className="aid-link" onClick={() => onChat(chat.id)}><Icon name="whatsapp" size={19} />WhatsApp</button>
        {chat.at && <small>{stamp(chat.at)}</small>}
      </div>
      <p>{canSend ? message.body : chat.says}</p>
    </div>
    {canSend && <div className="aid-draft">
      <div className="aid-between"><b>{thread.draft ? `${person?.name ?? "School"}’s reply` : "Your reply"}</b>
        <button className="aid-link" disabled={busy} onClick={() => setEdit(!edit)}><Icon name={edit ? "check" : "edit"} size={16} />{edit ? "Done" : "Edit"}</button>
      </div>
      {edit || !draft ? <textarea className="textarea" aria-label="WhatsApp reply" maxLength={2000} value={draft} disabled={busy} onChange={(e) => { setEdit(true); setText(e.target.value); }} /> : <p>{draft}</p>}
    </div>}
    {error && <p role="alert" className="field-error">{error}</p>}
    <Buttons skip={skip} next={next && !busy}>
      {canSend && !error ? <button className="btn btn-primary" disabled={!draft.trim() || busy} onClick={send}>{busy ? "Sending…" : "Approve & send"} <Icon name="plane" size={17} /></button>
        : <button className="btn btn-primary" onClick={() => onChat(chat.id)}>Open chat <Icon name="arrowRight" size={17} /></button>}
    </Buttons>
  </>;
}

function Preview({ item, school, onReview, next, skip }) {
  const { job, mail, auto } = item;
  const words = AI_JOBS[job?.job];
  const preview = job?.kind === "parents" && words.body?.(school.name);
  const label = auto ? "Check automation" : mail ? "Read email" : !job ? "Review email" :
    ({ upi: "Check payments", calls: "Open call list", cover: "Find cover", parents: "Review & send", visitors: "Review sign-outs" })[job.kind] ?? "Review list";
  return <>
    {job && <div>
      <div className="aid-between"><b>{item.title === words.title ? `${job.count} to review` : words.title}</b>{job.count > 2 && <button className="aid-link" onClick={onReview}>View all <Icon name="chevronRight" size={15} /></button>}</div>
      {job.people.slice(0, preview ? 2 : 4).map((p) => <div className="aid-recipient" key={p.id}><span>{p.name} {p.sub && <small>{p.sub}</small>}</span>{p.rupees > 0 && <b>{money(p.rupees)}</b>}</div>)}
    </div>}
    {(preview || !job) && <div className="aid-draft">
      <b>{preview ? "Message in the app" : auto ? "Last run failed" : "School email"}</b>
      <p>{preview || (auto ? ruleOf(auto) : mail ? mail.todo || mail.title : "Choose the right person for each message.")}</p>
    </div>}
    <Buttons next={next} skip={skip}><button className="btn btn-primary" onClick={onReview}>{label} <Icon name="arrowRight" size={17} /></button></Buttons>
  </>;
}

function Activity({ row, expanded, onClick }) {
  const { person, title, status, caption, unit } = row;
  const metric = title === caption ? row.metric : null;
  const pct = metric && Math.round(100 * metric.n / metric.of);
  const numbers = metric && `${num(metric.n)} / ${num(metric.of)}`;
  const subtitle = status || AI_ROLES[person.role].title;
  if (expanded) return <button className="aid-film" onClick={onClick}>
    <Scene role={person.role}>
      <span className="aid-live">{AI_ROLES[person.role].title}</span>
      <strong>{person.name}</strong>
      <span>{title}</span>
      {status && status !== "On staff" && <span>{status}</span>}
      {metric && <><progress value={metric.n} max={metric.of} aria-label={caption} /><span className="aid-between"><span>{numbers} {unit}</span>{pct}%</span></>}
    </Scene>
  </button>;
  return <button className="aid-doing" onClick={onClick}>
    <span className="aid-ring" style={{ "--fill": `${pct ?? 0}%` }}><img src={faceOf(person.role)} alt="" /></span>
    <span className="aid-grow"><b>{title}</b><small>{person.name}{subtitle !== "On staff" && ` · ${subtitle}`}</small></span>
    <span className="aid-tally">{metric ? <>{numbers}<small>{unit}</small></> : row.scheduled && !row.sending ? <Icon name="lightning" size={18} /> : ""}</span>
    <Icon name="chevronRight" size={16} />
  </button>;
}

function ActivityDetail({ row, show, onReview, onClose }) {
  const { person, metric, caption, rules, sending } = row;
  return <Sheet title={`${person.name} · ${AI_ROLES[person.role].title}`} onClose={onClose}
    foot={<button className="btn btn-primary" onClick={() => show(person.role)}>View work & history</button>}>
    <div className="aid-detail">
      <Scene role={person.role} />
      {!!sending && <p>{sending} pending on WhatsApp</p>}
      {metric && <div className="aid-draft">
        <div className="aid-between"><b>{caption}</b><span>{num(metric.n)} / {num(metric.of)}</span></div>
        <progress value={metric.n} max={metric.of} aria-label={caption} />
      </div>}
      {!metric && !sending && !rules.length && <p>{AI_ROLES[person.role].about}</p>}
      {rules.map((auto) => <button className="aid-doing" key={auto.job} onClick={() => { onClose(); onReview({ auto }); }}>
        <Icon name="lightning" size={20} /><span className="aid-grow"><b>{AI_JOBS[auto.job].title}</b>
        <small>{auto.problem ? "Last run failed" : ruleOf(auto)}</small>
        {auto.ran_at && <small>Last sent · {stamp(auto.ran_at)} · {num(auto.ran_count)}</small>}</span><Icon name="chevronRight" size={17} />
      </button>)}
    </div>
  </Sheet>;
}

// brief: { seen, play }, everyone's day as a story; null while there is none
export default function AiDesk({ school, people, jobs, talk, box, autos, reports, brief, onReview, onChat, onSent, show, picked, choose, expanded, back }) {
  const [detail, setDetail] = useState(null);
  const tabs = useRef(null);
  const touch = useRef(null);
  const queue = decisions(jobs, talk?.chats ?? [], box?.mails ?? [], autos, box?.admin);
  const at = Math.max(0, queue.findIndex((r) => r.id === picked));
  const item = queue[at];
  useEffect(() => {
    const tab = tabs.current?.querySelector('[aria-pressed="true"]');
    if (tab) tabs.current.scrollLeft = tab.offsetLeft - tabs.current.offsetLeft - 12;
  }, [item?.id, expanded, at]);
  const rest = [...queue.slice(at + 1), ...queue.slice(0, at)];
  const select = (q) => { choose(q.id); window.scrollTo(0, 0); };
  const skip = () => select(rest[0]);
  const owner = (r) => people.find((p) => p.role === r.role);
  const person = item && owner(item);
  const rows = people.map((p) => activityFor(p, reports, autos, talk?.recent ?? []));
  const active = rows.find((r) => r.person.role === detail);
  const full = expanded || !item;
  const onEnd = (e) => {
    const start = touch.current, end = e.changedTouches[0];
    touch.current = null;
    if (!start || !rest.length || !end || e.target.closest("textarea,button")) return;
    const dx = end.clientX - start.clientX;
    if (Math.abs(dx) > 55 && Math.abs(dx) > 1.6 * Math.abs(end.clientY - start.clientY)) select(dx < 0 ? rest[0] : rest.at(-1));
  };
  const fee = item?.job?.job === "fees" && item.job.rupees > 0;
  return <div className={`aid ${full ? "aid-full" : ""}`}>
    {full ? <div className="aid-clear aid-between">
      <b><Icon name={item ? "register" : "check"} size={21} />{item ? `${queue.length} to review` : "All caught up"}</b>
      {item ? <button className="btn btn-primary" onClick={back}>Review <Icon name="arrowRight" size={17} /></button> :
        <button className="aid-link" onClick={() => show("team")}>My team <Icon name="chevronRight" size={16} /></button>}
    </div> : <div className="aid-focus">
      <div className="aid-tabs" ref={tabs}>
        {queue.map((r) => <button key={r.id} aria-pressed={r === item} onClick={() => select(r)}>
          <Icon name={r.chat ? "message" : r.job?.job === "fees" ? "rupee" : r.role === "transport" ? "bus" : r.auto ? "lightning" : r.job ? "register" : "mail"} size={16} />
          {r.chat && talk.chats.length === 1 ? "1 reply" : r.tab}
        </button>)}
      </div>
      <section className="aid-card" key={item.id} onTouchStart={(e) => { touch.current = e.touches[0]; }} onTouchEnd={onEnd}>
        <Scene role={person?.role}>
          <div className="aid-by">{person ? <><img src={faceOf(person.role)} alt="" /><span><b>{person.name}</b> · {AI_ROLES[person.role].title}</span></> : "School inbox"}</div>
          <h2>{item.chat ? <>Reply to<br />{item.chat.name}</> : fee ? <>{money(item.job.rupees)}<br />in overdue fees</> : item.title}</h2>
          <span>{fee ? item.tab : item.sub}</span>
        </Scene>
        <div className="aid-copy">
          {item.chat ? <Reply key={item.chat.at} chat={item.chat} person={person} onChat={onChat} onSent={onSent} skip={skip} next={rest.length > 0} />
            : <Preview item={item} school={school} onReview={() => onReview(item)} skip={skip} next={rest.length > 0} />}
        </div>
      </section>
    </div>}
    <div className="aid-rail">
      {!full && rest.length > 0 && <section className="aid-panel aid-next">
        <h2>Up next <span>{rest.length}</span></h2>
        <div>{rest.map((r) => <button className="aid-doing" key={r.id} onClick={() => select(r)}>
          <img width="58" height="58" src={picUrl(r.pic)} alt="" />
          <span className="aid-grow"><b>{r.title}</b><small>{owner(r)?.name ?? "School"} · {r.sub}</small></span>
          <span className="aid-round"><Icon name="chevronRight" size={16} /></span>
        </button>)}</div>
      </section>}
      {rows.length > 0 && <section className="aid-panel aid-activity">
        <div className="aid-between">
          {full ? <h2>Team activity</h2> : <button className="aid-expand" onClick={() => show("activity")}>Team activity ↗</button>}
          {brief && <button className={`aid-play${brief.seen ? "" : " is-new"}`} onClick={brief.play}>
            <svg viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path fill="currentColor" d="M8 5.6v12.8a1 1 0 0 0 1.5.86l10.4-6.4a1 1 0 0 0 0-1.72L9.5 4.74A1 1 0 0 0 8 5.6Z" /></svg>Today’s brief
          </button>}
        </div>
        <div className="aid-rows">{rows.map((row) => <Activity key={row.person.role} row={row} expanded={full} onClick={() => setDetail(row.person.role)} />)}</div>
      </section>}
    </div>
    {active && <ActivityDetail row={active} show={show} onReview={onReview} onClose={() => setDetail(null)} />}
  </div>;
}
