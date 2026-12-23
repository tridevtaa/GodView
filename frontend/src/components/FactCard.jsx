import { createContext, useContext } from "react";
import "./cards.css";
import CardShape from "./CardShapes.jsx";
import LOOKS from "../data/cardLooks.json";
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

// Which of Home's cards this is: { id, label, people }, for its name,
// picture and colours, and the faces of the students on it.
export const CardName = createContext(null);
const PLAIN = ["tasks", "ash", "lines"];
const lookOf = (name) => LOOKS[name?.id] ?? PLAIN;

// The frame every card on Home shares: its name, one figure (or a few words
// when there's nothing to show), its picture, and what's drawn under them.
// The whole card opens its page; anything on it with somewhere of its own to
// go sits above that.
export function CardFrame({ value = null, text, note, onClick, children }) {
  const name = useContext(CardName);
  const [scene, hue] = lookOf(name);
  const Head = onClick ? "button" : "div";
  return (
    <section className={`hc-card hcx h-${hue}${children ? "" : " is-bare"}`}>
      <img className="hcx-pic" src={`/cards/${scene}.webp`} alt="" width={150} height={115} loading="lazy" decoding="async" />
      <Head className="hcx-head" {...(onClick && { type: "button", onClick })}>
        {name && <span className="hcx-name">{name.label}</span>}
        <span className={value === null ? "hcx-words" : "hcx-text"}>{value !== null && <strong>{value}</strong>} {text}</span>
        {note && <span className="hcx-note">{note}</span>}
      </Head>
      {children && <div className="hcx-body">{children}</div>}
    </section>
  );
}

// One of Home's cards: a figure, what it is, and up to a few lines (see
// data/homeFacts.js), drawn in the shape that suits the card.
// fact: undefined while loading, null when it couldn't load. name: what it
// is, to say so. onStudent: opens a student named on it. shape: in place of
// the card's usual one. children: a larger chart in place of the fact's own.
export default function FactCard({ fact, name, onClick, onStudent, shape, children }) {
  const card = useContext(CardName);
  if (!fact) {
    const what = name?.startsWith("UPI") ? name : name && name[0].toLowerCase() + name.slice(1);
    return <CardFrame text={fact === null ? `Couldn't load ${what ?? "this"}` : "Loading"} onClick={onClick} />;
  }
  const open = (r) => {
    if (r.phone) return { href: `tel:${r.phone.replace(/[^\d+]/g, "")}` };
    return r.onClick ? { onClick: r.onClick } : r.student && onStudent ? { onClick: () => onStudent(r.student) } : null;
  };
  // Nothing to show: no empty chart, only its lines if it has any
  const quiet = fact.value === null && !fact.rows.length;
  const drawn = quiet ? null : children || CardShape({ shape: shape ?? lookOf(card)[2], fact, open, people: card?.people });
  return <CardFrame value={fact.value} text={fact.text} note={fact.note} onClick={onClick}>{drawn}</CardFrame>;
}
