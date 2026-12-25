import { useCallback, useState } from "react";
import { addCanvassList, callDone, removeSchoolPaper, saveSchoolPaper } from "../data/api.js";
import { AI_JOBS, AI_REPORT, CALL_RESULTS, canvassRows, figureText } from "../data/aiEmployee.js";
import { Sheet } from "./AiSheet.jsx";
import Icon from "./Icon.jsx";

const ten = (phone) => phone.replace(/\D/g, "").slice(-10);
const date = (d) => new Date(`${d}T00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
const Call = ({ phone, name }) => (
  <a className="btn btn-secondary btn-sm" href={`tel:+91${ten(phone)}`} aria-label={`Call ${name}`}>
    <Icon name="phone" size={16} /> {ten(phone)}
  </a>
);

// Who to phone, what to say, and one tap for how each call went. A tap can be
// corrected until the list is closed.
export function CallList({ school, job, onClose }) {
  const words = AI_JOBS[job.job];
  const [went, setWent] = useState({}); // id -> result
  const [error, setError] = useState("");
  const close = useCallback(() => onClose(Object.keys(went).length > 0), [onClose, went]);
  async function mark(id, result) {
    const before = went[id];
    if (before === result) return;
    setError("");
    setWent((w) => ({ ...w, [id]: result }));
    try {
      await callDone(school.id, job.job, id, result);
    } catch (e) {
      if (/done already/.test(e?.message ?? "")) return; // someone else called
      setWent(({ [id]: _, ...w }) => (before ? { ...w, [id]: before } : w));
      setError("Couldn’t save that. Try again.");
    }
  }
  return (
    <Sheet
      title={words.title}
      onClose={close}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" onClick={close}>Done</button>
        </>
      }
    >
      <p className="aiw-say">“{words.say(school.name)}”</p>
      <ul className="aiw-calls">
        {job.people.map((p) => (
          <li key={p.id} className={went[p.id] ? "is-done" : ""}>
            <div>
              <span>
                <b>{p.name}</b>
                <small>{[p.sub, p.rupees > 0 && `₹${Number(p.rupees).toLocaleString("en-IN")}`].filter(Boolean).join(" · ")}</small>
              </span>
              {p.phone ? <Call phone={p.phone} name={p.name} /> : <small>No number</small>}
            </div>
            <div className="aiw-went" role="group" aria-label={`How the call to ${p.name} went`}>
              {words.results.map((r) => (
                <button key={r} type="button" aria-pressed={went[p.id] === r} onClick={() => mark(p.id, r)}>
                  {words.good && r === "good" ? words.good : CALL_RESULTS[r]}
                </button>
              ))}
            </div>
          </li>
        ))}
      </ul>
    </Sheet>
  );
}

// Names and numbers, pasted or from a sheet: they become enquiries.
export function CanvassList({ school, onClose, onDone }) {
  const [text, setText] = useState("");
  const [file, setFile] = useState(null); // { name, rows }
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [done, setDone] = useState(null); // { added, skipped }
  const { rows, bad } = canvassRows(file?.rows ?? text);
  async function choose(e) {
    const f = e.target.files[0];
    e.target.value = "";
    if (!f) return;
    setError("");
    try {
      const XLSX = await import("xlsx"); // loaded only when needed
      const book = XLSX.read(await f.arrayBuffer());
      setFile({ name: f.name, rows: book.SheetNames.flatMap((n) => XLSX.utils.sheet_to_json(book.Sheets[n], { header: 1, raw: false })) });
    } catch {
      setError("Couldn’t read that file. Use Excel or CSV.");
    }
  }
  async function add() {
    setBusy(true);
    setError("");
    try {
      setDone(await addCanvassList(school.id, rows.slice(0, 2000)));
      onDone();
    } catch {
      setError("Couldn’t add the list. Try again.");
    }
    setBusy(false);
  }
  const many = (n, one, more) => `${n.toLocaleString("en-IN")} ${n === 1 ? one : more}`;
  return (
    <Sheet
      title="Canvassing list"
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          {done ? (
            <button type="button" className="btn btn-primary" onClick={onClose}>Done</button>
          ) : (
            <button type="button" className="btn btn-primary" disabled={busy || !rows.length} onClick={add}>
              {busy ? "Adding…" : rows.length ? `Add ${many(Math.min(rows.length, 2000), "family", "families")}` : "Add"}
            </button>
          )}
        </>
      }
    >
      {done ? (
        <p className="aiw-added">
          <b>{many(done.added, "family", "families")} added</b>
          {done.skipped > 0 && <span>{many(done.skipped, "was", "were")} left out: already in Admissions, or studying here.</span>}
        </p>
      ) : (
        <>
          {file ? (
            <p className="aiw-file">
              <span>{file.name}</span>
              <button type="button" className="link-btn" onClick={() => setFile(null)}>Remove</button>
            </p>
          ) : (
            <textarea className="textarea" rows={8} value={text} onChange={(e) => setText(e.target.value)} placeholder={"Sunita Rani, 98765 43210, Nursery\nRakesh Kumar, 98123 45678"} aria-label="Names and numbers, one family on each line" />
          )}
          <p className="aiw-file">
            <span>{rows.length || bad ? `${many(rows.length, "number", "numbers")} found${bad ? `, ${many(bad, "line", "lines")} without one` : ""}${rows.length > 2000 ? ". The first 2,000 are added" : ""}` : "One family on each line"}</span>
            {!file && (
              <label className="link-btn">
                Use Excel or CSV
                <input type="file" accept=".xlsx,.xls,.csv" onChange={choose} hidden />
              </label>
            )}
          </p>
        </>
      )}
    </Sheet>
  );
}

// One paper the school must keep valid: a new one, a new date, or gone.
const COMMON = ["Affiliation", "Fire safety", "Building safety", "Water testing", "Health and sanitation", "Society registration"];
function Paper({ school, paper, taken, onClose, onDone }) {
  const [name, setName] = useState(paper.name ?? "");
  const [until, setUntil] = useState(paper.until ?? "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const run = async (fn) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      onDone();
    } catch {
      setError("Couldn’t save that. Try again.");
      setBusy(false);
    }
  };
  const ideas = paper.id ? [] : COMMON.filter((c) => !taken.includes(c) && c !== name);
  return (
    <Sheet
      title={paper.id ? paper.name : "Add a paper"}
      busy={busy}
      onClose={onClose}
      foot={
        <>
          {error && <p className="field-error" role="alert">{error}</p>}
          <button type="button" className="btn btn-primary" disabled={busy || !name.trim() || !until} onClick={() => run(() => saveSchoolPaper(school.id, { id: paper.id, name: name.trim(), until }))}>
            {busy ? "Saving…" : "Save"}
          </button>
          {paper.id && (
            <button type="button" className="link-btn aie-go" disabled={busy} onClick={() => run(() => removeSchoolPaper(paper.id))}>
              Remove
            </button>
          )}
        </>
      }
    >
      <div className="aiw-paper">
        <label>
          <span>Paper</span>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} maxLength={60} autoComplete="off" />
        </label>
        {ideas.length > 0 && (
          <div className="aiw-went">
            {ideas.map((c) => (
              <button key={c} type="button" onClick={() => setName(c)}>{c}</button>
            ))}
          </div>
        )}
        <label>
          <span>Valid until</span>
          <input className="input" type="date" value={until} onChange={(e) => setUntil(e.target.value)} />
        </label>
      </div>
    </Sheet>
  );
}

// Their report: a few figures, and what goes with them (positive leads for
// Sales; school papers and CBSE's circulars for the Admin head).
export function Report({ school, role, report, onChanged }) {
  const [paper, setPaper] = useState(null);
  const [all, setAll] = useState(false);
  const figures = report.figures.filter((f) => f && f.n != null && f.of !== 0 && AI_REPORT[f.k]);
  const { leads, papers, circulars } = report;
  const soon = (d) => Math.ceil((new Date(`${d}T00:00`) - Date.now()) / 864e5);
  if (!figures.length && !leads?.length && !papers && !circulars?.length) return null;
  return (
    <>
      {(figures.length > 0 || leads?.length > 0) && (
        <section className="aip-past aiw-report">
          <h2>{role === "sales" ? "Admissions funnel" : "Report"}</h2>
          <dl className={role === "sales" ? "is-funnel" : ""}>
            {figures.map((f) => (
              <div key={f.k}>
                <dt>{AI_REPORT[f.k].label}</dt>
                <dd>{figureText(f)}</dd>
                {f.of > 0 && <i style={{ "--part": Math.min(1, f.n / f.of) }} className={f.k === "riders" && f.n > f.of ? "is-over" : ""} />}
              </div>
            ))}
          </dl>
          {leads?.length > 0 && (
            <>
              <h3>Positive leads</h3>
              <ul className="aiw-list">
                {leads.map((l) => (
                  <li key={l.id}>
                    <span>
                      <b>{l.name}</b>
                      <small>{[l.sub, `interested on ${date(l.on)}`].filter(Boolean).join(" · ")}</small>
                    </span>
                    {l.phone && <Call phone={l.phone} name={l.name} />}
                  </li>
                ))}
              </ul>
            </>
          )}
        </section>
      )}
      {papers && (
        <section className="aip-past aiw-report">
          <header>
            <h2>School papers</h2>
            <button type="button" className="btn btn-secondary btn-sm" onClick={() => setPaper({})}>
              <Icon name="plus" size={16} /> Add
            </button>
          </header>
          {papers.length ? (
            <ul className="aiw-list">
              {papers.map((p) => (
                <li key={p.id}>
                  <button type="button" onClick={() => setPaper(p)}>
                    <b>{p.name}</b>
                    <small className={soon(p.until) < 0 ? "is-bad" : soon(p.until) <= 30 ? "is-soon" : ""}>
                      {soon(p.until) < 0 ? "Ended" : "Valid until"} {date(p.until)}
                    </small>
                  </button>
                </li>
              ))}
            </ul>
          ) : (
            <p className="aie-quiet">Add affiliation, fire safety and the others with their dates.</p>
          )}
        </section>
      )}
      {circulars?.length > 0 && (
        <section className="aip-past aiw-report">
          <h2>New from CBSE</h2>
          <ul className="aiw-list">
            {(all ? circulars : circulars.slice(0, 4)).map((c) => (
              <li key={c.url}>
                <a href={c.url} target="_blank" rel="noreferrer">
                  <b>{c.title}</b>
                  <small>{date(c.on)}</small>
                </a>
              </li>
            ))}
          </ul>
          {circulars.length > 4 && !all && (
            <button type="button" className="link-btn" onClick={() => setAll(true)}>Show all {circulars.length}</button>
          )}
        </section>
      )}
      {paper && <Paper school={school} paper={paper} taken={papers.map((p) => p.name)} onClose={() => setPaper(null)} onDone={() => (setPaper(null), onChanged())} />}
    </>
  );
}
