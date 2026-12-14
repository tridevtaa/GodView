import { useEffect, useState } from "react";
import { rupees } from "../data/money.js";
import Icon from "./Icon.jsx";

// Raise fees by a percentage, the yearly increase. fees: [{ id, name, lines }]
// from this session's structure, or from last session's when `from` is set
// (copied into this one with the increase). The structure screen saves each
// fee as if its card was edited: straight away for the owner, as a request
// for an admin (approver false).
const STEPS = [1, 10, 50, 100];

export const bumpAmount = (n, pct, step) => {
  const v = Number(n) || 0;
  return v ? Math.round((v * (1 + pct / 100)) / step) * step : 0;
};

const range = (list) => {
  const v = list.filter((n) => n > 0);
  if (!v.length) return "none";
  const lo = Math.min(...v);
  const hi = Math.max(...v);
  return lo === hi ? rupees(lo) : `${rupees(lo)} to ${rupees(hi)}`;
};

export default function FeeIncrease({ fees, from = null, to, approver, onClose, onApply }) {
  const [pct, setPct] = useState("");
  const [picked, setPicked] = useState(() => new Set(fees.map((f) => f.id)));
  const [step, setStep] = useState(10);
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, busy]);

  // A copy may keep the old amounts (0%); an increase needs a number
  const p = Number(pct);
  const valid = pct !== "" && p >= (from ? 0 : 0.1) && p <= 100;
  const chosen = fees.filter((f) => picked.has(f.id));
  const toggle = (id) =>
    setPicked((s) => {
      const next = new Set(s);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });

  async function apply() {
    setBusy(true);
    const ok = await onApply(
      chosen.map((f) => f.id),
      p,
      step
    );
    if (!ok) setBusy(false);
  }

  const action = !approver ? "Send for approval" : from ? `Copy to ${to}` : "Increase fees";
  return (
    <div className="modal-backdrop" onClick={() => !busy && onClose()}>
      <section className="modal fee-inc" role="dialog" aria-modal="true" aria-label={from ? `Start ${to} from ${from}` : "Increase fees"} onClick={(e) => e.stopPropagation()}>
        <div className="del-top">
          <span className="del-icon fee-inc-icon">
            <Icon name="arrowUp" size={22} />
          </span>
          <button className="btn-icon" onClick={onClose} aria-label="Close" disabled={busy}>
            <Icon name="x" size={18} />
          </button>
        </div>
        <h2>{from ? `Start ${to} from ${from}` : "Increase fees"}</h2>

        <label className="fee-inc-field">
          <span>Increase by</span>
          <span className="fee-inc-pct">
            <input
              className="input"
              type="number"
              inputMode="decimal"
              min="0"
              max="100"
              step="0.5"
              value={pct}
              onChange={(e) => setPct(e.target.value)}
              placeholder={from ? "0" : "e.g. 8"}
              autoFocus
            />
            <span>%</span>
          </span>
        </label>

        {fees.length > 1 && (
          <div className="fee-inc-field">
            <span>Fees</span>
            <div className="filter-chips">
              {fees.map((f) => (
                <button key={f.id} type="button" className={`chip-btn${picked.has(f.id) ? " is-on" : ""}`} aria-pressed={picked.has(f.id)} onClick={() => toggle(f.id)}>
                  {f.name}
                </button>
              ))}
            </div>
          </div>
        )}

        <div className="fee-inc-field">
          <span>Round to</span>
          <div className="filter-chips">
            {STEPS.map((s) => (
              <button key={s} type="button" className={`chip-btn${step === s ? " is-on" : ""}`} aria-pressed={step === s} onClick={() => setStep(s)}>
                ₹{s}
              </button>
            ))}
          </div>
        </div>

        {valid && chosen.length > 0 && (
          <ul className="fee-inc-preview">
            {chosen.map((f) => {
              const was = f.lines.map((l) => Number(l.amount) || 0);
              return (
                <li key={f.id}>
                  <strong>{f.name}</strong>
                  <span>
                    {range(was)} <Icon name="arrowRight" size={13} /> {range(was.map((n) => bumpAmount(n, p, step)))}
                  </span>
                </li>
              );
            })}
          </ul>
        )}

        <p className="row-sub">
          {!approver
            ? "The owner approves each fee before it changes."
            : from
              ? `Then create the dues for ${to} below.`
              : "Dues already created keep their amounts. Dues created from now on use the new fees."}
        </p>

        <footer className="del-foot">
          <button className="btn btn-secondary" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button className="btn btn-primary" onClick={apply} disabled={busy || !valid || !chosen.length}>
            {busy ? "Saving…" : action}
          </button>
        </footer>
      </section>
    </div>
  );
}
