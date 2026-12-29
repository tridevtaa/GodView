import { useEffect, useRef, useState } from "react";
import { addCalendarEvent, mailAddress, moveMail, readMail, schoolMail } from "../data/api.js";
import { AI_ROLES, MAIL_SEARCH } from "../data/aiEmployee.js";
import { picUrl } from "../data/icons.js";
import { Sheet } from "./AiSheet.jsx";
import Icon from "./Icon.jsx";

const day = (d) => new Date(d.length === 10 ? `${d}T00:00` : d).toLocaleDateString("en-IN", { day: "numeric", month: "short" });
const soon = (d) => Math.ceil((new Date(`${d}T00:00`) - Date.now()) / 864e5);

function Rows({ mails, onOpen }) {
  return (
    <ul className="aiw-list">
      {mails.map((m) => (
        <li key={m.id}>
          <button type="button" onClick={() => onOpen(m)}>
            <b>{m.title}</b>
            <small>
              {m.from}, {day(m.at)}
              {m.due && <span className={`aim-due${soon(m.due) <= 7 ? " is-soon" : ""}`}>{soon(m.due) < 0 ? "Was due" : "By"} {day(m.due)}</span>}
            </small>
          </button>
        </li>
      ))}
    </ul>
  );
}

// On the page of the one they're for
export function MailList({ mails, onOpen }) {
  const [all, setAll] = useState(false);
  return (
    <section className="aip-past aiw-report">
      <h2>From the school’s email</h2>
      <Rows mails={all ? mails : mails.slice(0, 5)} onOpen={onOpen} />
      {mails.length > 5 && !all && <button type="button" className="link-btn" onClick={() => setAll(true)}>Show all {mails.length}</button>}
    </section>
  );
}

// The ones nobody could be given
export function SortMail({ mails, onOpen, onClose }) {
  const real = mails.filter((m) => m.kind !== "junk"), junk = mails.filter((m) => m.kind === "junk");
  return (
    <Sheet title="Emails to sort" onClose={onClose}>
      {real.length ? <Rows mails={real} onOpen={onOpen} /> : <p className="aie-quiet">Nothing to sort.</p>}
      {junk.length > 0 && (
        <details className="aim-more">
          <summary>Junk ({junk.length}), deleted after 7 days</summary>
          <Rows mails={junk} onOpen={onOpen} />
        </details>
      )}
    </Sheet>
  );
}

// One email: what it says, what to do, its papers and its own words
export function OneMail({ school, mail, admin, staff, onClose, onDone }) {
  const [got, setGot] = useState(null); // { body, files: [{ name, url }] }
  const [failed, setFailed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const added = useRef(false);
  useEffect(() => {
    let on = true;
    readMail(mail.id).then((r) => on && setGot(r), () => on && setFailed(true));
    return () => (on = false);
  }, [mail.id]);
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
    } catch (e) {
      if (!/done already/.test(e?.message ?? "")) {
        setError("Couldn’t save that. Try again.");
        return setBusy(false);
      }
    }
    onDone();
  };
  const move = (to) => run(() => moveMail(mail.id, to));
  const dated = mail.due && soon(mail.due) >= 0;
  const calendar = () =>
    run(async () => {
      // Trying again after half of it failed doesn't add the day twice
      if (!added.current) await addCalendarEvent(school.id, { title: mail.title.slice(0, 120), kind: "other", starts_on: mail.due, note: mail.todo, for_parents: false });
      added.current = true;
      await moveMail(mail.id, "done");
    });
  const name = (role) => staff.find((p) => p.role === role)?.name;
  return (
    <Sheet
      title={mail.title}
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          {mail.role ? (
            <>
              {dated && admin && (
                <button type="button" className="btn btn-primary" disabled={busy} onClick={calendar}>
                  Add {day(mail.due)} to the calendar
                </button>
              )}
              <button type="button" className={`btn ${dated && admin ? "btn-secondary" : "btn-primary"}`} disabled={busy} onClick={() => move("done")}>
                Done
              </button>
              {admin && (
                <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => move("sort")}>
                  Not for {name(mail.role)}
                </button>
              )}
            </>
          ) : (
            <>
              {["office", "accountant"].filter((r) => name(r)).map((r) => (
                <button key={r} type="button" className="btn btn-secondary" disabled={busy} onClick={() => move(r)}>
                  Give to {name(r)}, {AI_ROLES[r].title}
                </button>
              ))}
              <button type="button" className="btn btn-primary" disabled={busy} onClick={() => move("done")}>
                Done
              </button>
              {mail.kind !== "junk" && (
                <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => move("junk")}>
                  It’s junk
                </button>
              )}
            </>
          )}
        </>
      }
    >
      <div className="aim-one">
        <p className="aim-from">
          {mail.from}
          {mail.from !== mail.email && <span>{mail.email}</span>}
        </p>
        {!mail.confirmed && <p className="aim-warn">We couldn’t confirm who sent this. Check before you act on it.</p>}
        {mail.todo && <p className="aiw-say">{mail.todo}</p>}
        {failed && <p className="field-error">Couldn’t open the email. Close it and try again.</p>}
        {got?.files.map((f) => (
          <a key={f.path} className="aim-file" href={f.url} target="_blank" rel="noreferrer">
            <Icon name="file" size={20} />
            <span>{f.name}</span>
          </a>
        ))}
        {got?.body && (
          <details className="aim-more" open={!mail.role || (!mail.todo && !got.files.length)}>
            <summary>Read the email</summary>
            <p className="aim-body">{got.body}</p>
          </details>
        )}
        {!got && !failed && <div className="card-skeleton aim-wait" aria-busy="true" />}
      </div>
    </Sheet>
  );
}

function Copy({ text, big }) {
  const [done, setDone] = useState(false);
  const copy = () =>
    navigator.clipboard.writeText(text).then(
      () => {
        setDone(true);
        setTimeout(() => setDone(false), 1600);
      },
      () => {}
    );
  return (
    <p className={`aim-copy${big ? " is-big" : ""}`}>
      <span>{text}</span>
      <button type="button" className="btn btn-secondary btn-sm" onClick={copy}>{done ? "Copied" : "Copy"}</button>
    </p>
  );
}

// The school's own address, and the three steps that make Gmail use it
export function MailSetup({ school, box, onClose, onChanged }) {
  const [now, setNow] = useState(box);
  const [step, setStep] = useState(box.ready ? 0 : 1); // 0: set up already
  const [busy, setBusy] = useState(false);
  const [sure, setSure] = useState("");
  const [error, setError] = useState("");
  const set = async (what) => {
    setBusy(true);
    setError("");
    try {
      const address = await mailAddress(school.id, what);
      setNow((b) => ({ ...b, address, code: null, code_for: null }));
      setSure("");
      if (what === "new") setStep(1);
      onChanged();
      if (what === "stop") onClose();
    } catch {
      setError("That didn’t work. Try again.");
    }
    setBusy(false);
  };
  // Gmail sends its code within a minute or so
  useEffect(() => {
    if (step !== 2 || now.code) return;
    const look = () => schoolMail(school.id).then((b) => b.code && setNow(b), () => {});
    look();
    const timer = setInterval(look, 5000);
    return () => clearInterval(timer);
  }, [step, now.code, school.id]);
  const close = () => {
    onChanged();
    onClose();
  };
  const next = (label, to) => (
    <button type="button" className="btn btn-primary" onClick={() => (to ? setStep(to) : close())}>{label}</button>
  );
  if (!now.address)
    return (
      <Sheet
        title="School email"
        busy={busy}
        onClose={onClose}
        foot={
          <>
            {error && <p className="field-error" role="alert">{error}</p>}
            <button type="button" className="btn btn-primary" disabled={busy} onClick={() => set("open")}>{busy ? "Working…" : "Get the school’s address"}</button>
          </>
        }
      >
        <ul className="aim-who">
          {[["loudspeaker", "CBSE and office notices", "Admin head"], ["rupee", "Statements and bills", "Accountant"]].map(([pic, what, who]) => (
            <li key={who}>
              <img src={picUrl(pic)} alt="" width="40" height="40" />
              <span>
                <b>{what}</b>
                <small>go to your {who}</small>
              </span>
            </li>
          ))}
        </ul>
        <p className="aie-quiet">Forward the emails you choose. Godview never signs in to your Gmail.</p>
      </Sheet>
    );
  const head = { 0: "School email", 1: "Add this address in Gmail", 2: "Enter Gmail’s code", 3: "Choose what to forward" }[step];
  return (
    <Sheet
      title={head}
      busy={busy}
      onClose={close}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          {step === 1 && next("Next", 2)}
          {step === 2 && next(now.code ? "Next" : "Skip, not Gmail", 3)}
          {step === 3 && next("Done")}
          {step === 0 && (
            <>
              <button type="button" className="btn btn-secondary" disabled={busy} onClick={() => setStep(1)}>Show the steps</button>
              <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => (sure === "new" ? set("new") : setSure("new"))}>
                {sure === "new" ? "Yes, the old one stops now" : "Get a new address"}
              </button>
              <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => (sure === "stop" ? set("stop") : setSure("stop"))}>
                {sure === "stop" ? "Yes, stop receiving emails" : "Stop"}
              </button>
            </>
          )}
        </>
      }
    >
      {step > 0 && (
        <div className="aim-steps" role="img" aria-label={`Step ${step} of 3`}>
          {[1, 2, 3].map((n) => <i key={n} className={n <= step ? "is-on" : ""} />)}
        </div>
      )}
      {step === 0 && <Copy text={now.address} />}
      {step === 1 && (
        <>
          <Copy text={now.address} />
          <ol className="aim-how">
            <li>On a computer, open <a href="https://mail.google.com/mail/u/0/#settings/fwdandpop" target="_blank" rel="noreferrer">Gmail’s forwarding settings</a></li>
            <li>Press “Add a forwarding address” and paste it</li>
          </ol>
        </>
      )}
      {step === 2 &&
        (now.code ? (
          <>
            <Copy text={now.code} big />
            <p className="aie-quiet">{now.code_for ? `Asked for by ${now.code_for}. ` : ""}Paste it in Gmail and press Verify.</p>
          </>
        ) : (
          <p className="aim-waiting" role="status"><i /> Waiting for Gmail. It takes about a minute.</p>
        ))}
      {step === 3 && (
        <>
          <Copy text={MAIL_SEARCH} />
          <ol className="aim-how">
            <li>Paste this in Gmail’s search and open the search options</li>
            <li>Press “Create filter”</li>
            <li>Tick “Forward it to” and pick the school’s address</li>
          </ol>
          <p className="aie-quiet">Add your bank’s email address to the search too.</p>
        </>
      )}
    </Sheet>
  );
}
