import HomeArt, { beside } from "./HomeArt.jsx";
import { emptyLook } from "../data/emptyPics.js";
import { picUrl } from "../data/icons.js";

// A picture in its own little scene, for words that say there's nothing to
// show. done: nothing left to do, so it wears a green tick.
export const EmptyPic = ({ text, done }) => {
  const { pic, scene, tint } = emptyLook(text);
  return (
    <span className="hc-pic" style={{ "--tint": tint, "--scene": `url(/scenes/${scene}.svg)` }} aria-hidden="true">
      <img src={picUrl(pic)} alt="" width={62} height={62} loading="lazy" />
      {done && <img className="hc-pic-done" src={picUrl("check-mark")} alt="" width={21} height={21} />}
    </span>
  );
};

const LOADING = { kind: "split", parts: [] };
const FAILED = { kind: "ring", share: 0, tone: "brand" };

// One of Home's cards: a figure, what it is, a small chart, and up to three
// lines (see data/homeFacts.js). The whole card opens its page, unless its
// lines have somewhere of their own to go: a student, or a number to call.
// fact: undefined while loading, null when it couldn't load. name: what it
// is, to say so. children: a larger chart in place of the small one.
export default function FactCard({ fact, name, onClick, onStudent, children }) {
  // Nothing to show: a picture of what the card is about, not an empty chart
  const pic = fact && fact.value === null && !children;
  if (!fact) {
    const what = name?.startsWith("UPI") ? name : name && name[0].toLowerCase() + name.slice(1);
    fact = fact === null ? { value: null, text: `Couldn't load ${what ?? "this"}`, rows: [], art: FAILED } : { value: null, text: name ?? "Loading", rows: [], art: LOADING };
  }
  const { value, text } = fact;
  const art = pic ? null : fact.art;
  const own = fact.rows.some((r) => r.phone || (r.student && onStudent));
  const head = (
    <span className="hc-fact-top">
      <span className="hc-fact-words">
        {value !== null && <strong className="hc-value">{value}</strong>}
        <span className="hc-fact-text">{text}</span>
      </span>
      {beside(art) && <HomeArt art={art} />}
      {pic && <EmptyPic text={text} done={fact.art?.kind === "done"} />}
    </span>
  );
  const chart = children || (!beside(art) && art && <HomeArt art={art} />);
  const rows = fact.rows.length > 0 && (
    <span className="hc-fact-rows">
      {fact.rows.map((r) => {
        const bar = r.share != null;
        const look = bar ? "has-bar" : undefined;
        const line = (
          <>
            <span className="hc-fact-label">
              {r.tone && !bar && <i className={`ha-dot t-${r.tone}`} />}
              {r.label}
            </span>
            <b>{r.value}</b>
            {bar && (
              <span className={`ha-line t-${r.tone ?? "brand"}`} aria-hidden="true">
                <i style={{ width: `${Math.max(0, Math.min(1, r.share)) * 100}%` }} />
              </span>
            )}
          </>
        );
        if (r.phone) return <a key={r.key} className={look} href={`tel:${r.phone.replace(/[^\d+]/g, "")}`} aria-label={`Call ${r.label}`}>{line}</a>;
        if (r.student && onStudent) return <button type="button" key={r.key} className={look} onClick={() => onStudent(r.student)}>{line}</button>;
        return <span key={r.key} className={look}>{line}</span>;
      })}
    </span>
  );
  const look = `hc-card hc-fact${value === null ? " is-none" : ""}${pic ? " has-pic" : ""}${pic && fact.rows.length ? " has-rows" : ""}`;
  if (!own) return <button type="button" className={look} onClick={onClick}>{head}{chart}{rows}</button>;
  return (
    <section className={look}>
      <button type="button" className="hc-fact-head" onClick={onClick}>{head}{chart}</button>
      {rows}
    </section>
  );
}
