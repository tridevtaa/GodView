import { useEffect } from "react";
import { createPortal } from "react-dom";
import Icon from "./Icon.jsx";

export function useEscape(onClose, busy) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose, busy]);
}

// A sheet over an AI staff page: title, what's in it, and its buttons
export function Sheet({ title, busy, onClose, children, foot }) {
  useEscape(onClose, busy);
  return createPortal(
    <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && !busy && onClose()}>
      <section className="filter-sheet aie-sheet" role="dialog" aria-modal="true" aria-label={title}>
        <header className="filter-head">
          <h2>{title}</h2>
          <button type="button" className="btn-icon" onClick={onClose} disabled={busy} aria-label="Close" title="Close">
            <Icon name="x" size={18} />
          </button>
        </header>
        <div className="filter-body">{children}</div>
        {foot && <footer className="aie-foot">{foot}</footer>}
      </section>
    </div>,
    document.body
  );
}
