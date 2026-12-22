import { createPortal } from "react-dom";
import { useEffect, useState } from "react";
import Icon from "./Icon.jsx";

const SIZES = [["small", "Small"], ["wide", "Medium"], ["full", "Full width"]];

// Which cards Home shows, their order and size, and the ones pinned to the top. Changes show behind the sheet as
// they're made and save to the person's account (useHomeLayout).
// Lists what's on Home now and what they've hidden, not cards with nothing
// to show today.
// sizes: key -> the size it has now. noSmall: cards that need the room.
export default function CustomiseHome({ layout, labels, showing, sizes, noSmall, onClose }) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);
  const on = new Set(layout.visible);
  // As it was on opening, so a card doesn't leave the list as it's switched
  const [listed] = useState(() => new Set([...showing, ...layout.off]));
  const rows = layout.all.filter((k) => listed.has(k));
  const move = (i, by) => {
    const list = [...rows];
    [list[i], list[i + by]] = [list[i + by], list[i]];
    layout.arrange(list);
  };
  // Phones have two widths: half, or the whole line
  const phone = window.matchMedia("(max-width: 960px)").matches;
  const sizeOf = (key) => (!phone ? sizes[key] : layout.sizes[key] === "small" ? "small" : "full");
  const sizeText = (key) => (phone && sizeOf(key) === "small" ? "Half width" : SIZES.find(([k]) => k === sizeOf(key))?.[1]);
  const nextSize = (key) => {
    if (phone) return sizeOf(key) === "small" ? "wide" : "small";
    const list = SIZES.filter(([k]) => k !== "small" || !noSmall.has(key)).map(([k]) => k);
    return list[(list.indexOf(sizeOf(key)) + 1) % list.length];
  };
  return createPortal(
    <div className="modal-backdrop" onClick={onClose}>
      <section className="modal hw-sheet" role="dialog" aria-modal="true" aria-label="Customise Home" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <h2>Customise Home</h2>
          <button type="button" className="btn-icon" onClick={onClose} aria-label="Close" autoFocus>
            <Icon name="x" size={18} />
          </button>
        </div>
        <div className="modal-body">
          <ul className="hc-custom">
            {rows.map((key, i) => (
              <li key={key} className={on.has(key) ? "" : "is-off"}>
                <span className="hc-custom-name">
                  <strong>{labels[key]}</strong>
                  {!(phone && noSmall.has(key)) && <button type="button" className="hc-custom-size" onClick={() => layout.resize(key, nextSize(key))} aria-label={`${labels[key]}: ${sizeText(key)}. Change size`}>
                    {sizeText(key)}
                  </button>}
                </span>
                <button type="button" className={`btn-icon${layout.pinned.has(key) ? " is-pinned" : ""}`} aria-pressed={layout.pinned.has(key)} onClick={() => layout.pin(key)} aria-label={`Pin ${labels[key]} to the top`} title="Pin to the top">
                  <Icon name="pushpin" size={16} />
                </button>
                <button type="button" className="btn-icon hc-custom-up" disabled={i === 0 || layout.pinned.has(key) !== layout.pinned.has(rows[i - 1])} onClick={() => move(i, -1)} aria-label={`Move ${labels[key]} up`}>
                  <Icon name="chevronDown" size={16} />
                </button>
                <button type="button" className="btn-icon" disabled={i === rows.length - 1 || layout.pinned.has(key) !== layout.pinned.has(rows[i + 1])} onClick={() => move(i, 1)} aria-label={`Move ${labels[key]} down`}>
                  <Icon name="chevronDown" size={16} />
                </button>
                <button type="button" role="switch" aria-checked={on.has(key)} aria-label={`Show ${labels[key]}`} className={`ig-switch${on.has(key) ? " on" : ""}`} onClick={() => layout.toggle(key)}>
                  <span className="ig-switch-knob" />
                </button>
              </li>
            ))}
          </ul>
          {layout.custom && (
            <button type="button" className="link-btn hw-reset" onClick={() => layout.reset()}>
              Reset to recommended
            </button>
          )}
        </div>
      </section>
    </div>,
    document.body
  );
}
