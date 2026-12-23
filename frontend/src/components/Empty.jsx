import { emptyLook } from "../data/emptyPics.js";
import { picUrl } from "../data/icons.js";
import { EmptyPic } from "./FactCard.jsx";

// Nothing to show. A whole page or list: a picture over a few words, and what
// to do next (children). small: a line inside a panel, with its picture beside
// it. about: words to choose the picture by (data/emptyPics.json), when the
// title doesn't say. done: nothing left to do, so it wears a green tick.
export default function Empty({ title, text, about, done = false, small = false, children }) {
  const words = about ?? title;
  if (small) {
    return (
      <div className="empty-small">
        <span>
          <strong>{title}</strong>
          {text && <span className="row-sub">{text}</span>}
          {children}
        </span>
        <EmptyPic text={words} done={done} />
      </div>
    );
  }
  const { pic, scene, tint } = emptyLook(words);
  return (
    <section className="empty-page">
      <span className="join-pic" style={{ "--tint": tint, "--scene": `url(/scenes/${scene}.svg)` }} aria-hidden="true">
        <img src={picUrl(pic)} alt="" />
        {done && <img className="empty-done" src={picUrl("check-mark")} alt="" />}
      </span>
      <strong>{title}</strong>
      {text && <p>{text}</p>}
      {children}
    </section>
  );
}
