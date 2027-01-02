import { useCallback, useEffect, useState } from "react";
import { aiCover, aiUpi, confirmUpiClaim, rejectUpiClaim, setAway, setCover } from "../data/api.js";
import { rupees } from "../data/money.js";
import { useAuth } from "./AuthGate.jsx";
import { Also } from "./AiChat.jsx";
import { Sheet } from "./AiSheet.jsx";

const day = (d) => new Date(`${d}T00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });
const ODD = {
  used: (c) => `This UTR was used before${c.other ? `, on ${c.other}` : ""}`,
  twice: (c) => `${rupees(c.amount)} came in already: ${c.other}`,
  more: (c) => (Number(c.owed) > 0 ? `Only ${rupees(c.owed)} is due` : "Nothing is due"),
};

// Payments parents say they made by UPI, the odd ones first. Nothing is ticked
// to begin with: a person looks for each UTR in the bank and ticks it.
export function UpiCheck({ school, onClose, onDone }) {
  const { user } = useAuth();
  const [list, setList] = useState(null);
  const [on, setOn] = useState(() => new Set());
  const [not, setNot] = useState(null); // { id, why }: the one being turned down
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [changed, setChanged] = useState(false);
  const load = useCallback(() => aiUpi(school.id).then(setList), [school.id]);
  useEffect(() => {
    load().catch(() => setError("Couldn’t load the payments. Close this and try again."));
  }, [load]);
  const close = () => (changed ? onDone() : onClose());
  const who = (user?.displayName || user?.email || "").split(" ")[0];
  const flip = (id) => setOn((s) => (s = new Set(s), s.delete(id) || s.add(id), s));
  const chosen = list?.filter((c) => on.has(c.id)) ?? [];
  const run = async (claims, fn) => {
    setBusy(true);
    setError("");
    let bad = false;
    // One at a time: each makes a receipt
    for (const c of claims) {
      try {
        await fn(c);
        setChanged(true);
        setOn((s) => (s = new Set(s), s.delete(c.id), s));
      } catch (e) {
        if (e?.message !== "already-decided") bad = true;
      }
    }
    setNot(null);
    try {
      const left = await aiUpi(school.id);
      if (!left.length && !bad) return onDone();
      setList(left);
    } catch {
      bad = true;
    }
    if (bad) setError("Some didn’t save. Check your internet and try again.");
    setBusy(false);
  };
  return (
    <Sheet
      title="UPI payments to check"
      busy={busy}
      onClose={close}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !chosen.length} onClick={() => run(chosen, (c) => confirmUpiClaim(c.id, who))}>
            {busy ? "Saving…" : chosen.length ? `Confirm ${chosen.length} · ${rupees(chosen.reduce((a, c) => a + Number(c.amount), 0))}` : "Confirm"}
          </button>
        </>
      }
    >
      <p className="aic-hint">Tick the ones you see in the bank.</p>
      <ul className="aie-who aic-list">
        {list?.map((c) => (
          <li key={c.id}>
            <label>
              <input type="checkbox" checked={on.has(c.id)} disabled={busy} onChange={() => flip(c.id)} />
              <span>
                <b>{c.name}</b>
                <small>{[c.sub, `paid ${day(c.on)}`].filter(Boolean).join(" · ")}</small>
                <small className="aic-utr">UTR {c.utr.replace(/(.{4})(?=.)/g, "$1 ")}</small>
                {c.flag && <small className="aic-odd">{ODD[c.flag](c)}</small>}
              </span>
              <em>{rupees(c.amount)}</em>
            </label>
            {not?.id === c.id ? (
              <form
                className="aic-not"
                onSubmit={(e) => {
                  e.preventDefault();
                  if (not.why.trim()) run([c], () => rejectUpiClaim(c.id, not.why.trim()));
                }}
              >
                <input className="input" autoFocus value={not.why} onChange={(e) => setNot({ id: c.id, why: e.target.value })} maxLength={200} aria-label="Why, for the parent" />
                <button className="btn btn-danger btn-sm" disabled={busy || !not.why.trim()}>Tell the parent</button>
              </form>
            ) : (
              <button type="button" className="link-btn aic-no" disabled={busy} onClick={() => setNot({ id: c.id, why: c.flag === "used" ? "This UTR was already used" : "Not in the school’s bank account" })}>
                Not received
              </button>
            )}
          </li>
        ))}
      </ul>
      {!list && !error && <div className="card-skeleton aic-wait" />}
    </Sheet>
  );
}

// Why HR would ask this one
const why = (f) => (f.subject ? "Same subject" : f.class ? "Knows the class" : f.lessons ? `${f.lessons} ${f.lessons === 1 ? "lesson" : "lessons"} today` : "No lessons today");

// Who is away today, and someone free for each of their lessons.
// wa: the words on WhatsApp, if they may go out; phones: who has a number
export function Cover({ school, wa, phones, onClose, onDone }) {
  const [also, setAlso] = useState(false);
  const [got, setGot] = useState(null); // { lessons, teachers, timetable }
  const [pick, setPick] = useState({}); // lesson -> email, where changed
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [changed, setChanged] = useState(false);
  const load = useCallback(() => aiCover(school.id).then((r) => (setGot(r), setPick({}))), [school.id]);
  useEffect(() => {
    load().catch(() => setError("Couldn’t load today. Close this and try again."));
  }, [load]);
  const close = () => (changed ? onDone() : onClose());
  const id = (l) => `${l.class}|${l.section}|${l.period}`;
  const lessons = got?.lessons ?? [];
  const who = (l) => pick[id(l)] ?? l.pick ?? "";
  const open = lessons.filter((l) => who(l) && who(l) !== l.cover);
  const away = got?.teachers.filter((t) => t.away && (t.said || lessons.some((l) => l.from === t.email))) ?? [];
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      setChanged(true);
      return true;
    } catch (e) {
      setError(/not free/.test(e?.message ?? "") ? "One of them was just given another lesson. Look again." : "Couldn’t save that. Try again.");
      return false;
    } finally {
      await load().catch(() => {});
      setBusy(false);
    }
  };
  const reach = open.find((l) => phones?.includes(who(l)));
  const first = reach && {
    name: reach.free.find((f) => f.email === who(reach))?.name,
    sub: open.filter((l) => who(l) === who(reach)).map((l) => `${l.title}, period ${l.period} (${l.subject})`).join(" and "),
  };
  const save = async () => (await run(() => setCover(school.id, open.map((l) => ({ class: l.class, section: l.section, period: l.period, email: who(l) })), Boolean(wa && reach && also)))) && onDone();
  return (
    <Sheet
      title="Teachers away today"
      busy={busy}
      onClose={close}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !open.length} onClick={save}>
            {busy ? "Saving…" : open.length ? `Approve and tell ${new Set(open.map(who)).size}` : "Approve"}
          </button>
        </>
      }
    >
      {got && !got.timetable && <p className="aic-hint">Add the timetable first: it says who teaches what, and when.</p>}
      {got?.timetable && (
        <>
          <div className="aic-away">
            {away.map((t) => (
              <span key={t.email}>
                {t.name}
                <button type="button" className="link-btn" disabled={busy} onClick={() => run(() => setAway(school.id, t.email, false))}>
                  Is here
                </button>
              </span>
            ))}
            <select className="select" value="" disabled={busy} onChange={(e) => e.target.value && run(() => setAway(school.id, e.target.value, true))} aria-label="Who is away">
              <option value="">{away.length ? "Someone else" : "Who is away?"}</option>
              {got.teachers.filter((t) => !away.includes(t)).map((t) => (
                <option key={t.email} value={t.email}>{t.name}</option>
              ))}
            </select>
          </div>
          <ul className="aic-lessons">
            {lessons.map((l) => {
              const taken = lessons.filter((x) => x !== l && x.period === l.period).map(who);
              const now = l.free.find((f) => f.email === who(l));
              return (
                <li key={id(l)}>
                  <i>{l.period}</i>
                  <span>
                    <b>{l.title}</b>
                    <small>{l.subject}, for {l.away}</small>
                  </span>
                  {l.free.length ? (
                    <label>
                      <select className="select" value={who(l)} disabled={busy} onChange={(e) => setPick((p) => ({ ...p, [id(l)]: e.target.value }))} aria-label={`Who takes ${l.title}, period ${l.period}`}>
                        {!who(l) && <option value="">Choose</option>}
                        {l.free.map((f) => (
                          <option key={f.email} value={f.email} disabled={taken.includes(f.email)}>{f.name}</option>
                        ))}
                      </select>
                      {now && <small>{l.cover === now.email ? "Told" : why(now)}</small>}
                    </label>
                  ) : (
                    <em>Nobody is free</em>
                  )}
                </li>
              );
            })}
          </ul>
          {wa && reach && <Also on={also} onChange={setAlso} words={wa} person={first} />}
          {away.length > 0 && !lessons.length && <p className="aic-hint">No lessons to cover today.</p>}
        </>
      )}
      {!got && !error && <div className="card-skeleton aic-wait" />}
    </Sheet>
  );
}
