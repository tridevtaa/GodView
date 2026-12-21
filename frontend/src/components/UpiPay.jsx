import { useCallback, useEffect, useState } from "react";
import qrcode from "qrcode-generator";
import { claimUpiPayment, parentUpiClaims, upiLink } from "../data/api.js";
import { rupees } from "../data/money.js";
import { today } from "../data/dates.js";
import Icon from "./Icon.jsx";

const phone = () => /Android|iPhone|iPad|iPod/i.test(navigator.userAgent);
const day = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

// A parent pays the school's UPI ID from their UPI app (on a phone it opens
// with everything filled in; on a computer, a QR to scan), then gives the
// 12-digit UTR so the school can find it and send the receipt.
export function UpiPay({ child, due }) {
  const school = child.school;
  const [step, setStep] = useState("idle"); // idle | pay | utr | sent
  const [amount, setAmount] = useState(() => String(Math.round(due)));
  const [utr, setUtr] = useState("");
  const [paidOn, setPaidOn] = useState(today());
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [claims, setClaims] = useState([]);

  const load = useCallback(() => parentUpiClaims(child.id).then(setClaims, () => {}), [child.id]);
  useEffect(() => {
    load();
  }, [load]);
  useEffect(() => setAmount(String(Math.round(due))), [due]);

  const n = Number(amount);
  const link = n > 0 ? upiLink({ upiId: school.upi_id, name: school.upi_name || school.name, amount: n, note: `Fees ${child.name} ${child.admission_no ?? ""}`.trim() }) : "";
  const recent = claims.filter((c) => c.status === "pending" || Date.now() - new Date(c.created_at) < 14 * 864e5);

  async function send(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      await claimUpiPayment(child.id, n, utr, paidOn);
      setStep("sent");
      setUtr("");
      load();
    } catch (err) {
      const m = err?.message ?? "";
      setError(
        m === "utr"
          ? "The UTR is the 12-digit number on the payment in your UPI app."
          : m === "utr-used"
            ? "That UTR has already been sent to the school."
            : m === "too-many"
              ? "The school hasn't checked your last few payments yet. Try again once they have."
              : m === "date"
                ? "Pick the day you paid, in the last 30 days."
                : "Couldn't send it. Check your connection and try again."
      );
    }
    setBusy(false);
  }

  if (due <= 0 && !recent.length) return null;
  return (
    <section className="pa-card">
      {recent.length > 0 && (
        <ul className="upi-status">
          {recent.map((c) => (
            <li key={c.id} className={`is-${c.status}`}>
              <Icon name={c.status === "rejected" ? "x" : c.status === "confirmed" ? "check" : "refresh"} size={14} />
              <span>
                <strong>{rupees(c.amount)}</strong> by UPI, {day(c.paid_on)}:{" "}
                {c.status === "pending" ? "the school is checking it" : c.status === "confirmed" ? "received, receipt below" : `not confirmed. ${c.reason ?? ""}`}
              </span>
            </li>
          ))}
        </ul>
      )}

      {due <= 0 ? null : step === "idle" || step === "sent" ? (
        <div className="upi-pay-row">
          {step === "sent" && <span className="row-sub">Sent. The school will confirm it and your receipt will appear here.</span>}
          <button type="button" className="btn btn-primary" onClick={() => setStep("pay")}>
            Pay {rupees(due)} by UPI
          </button>
        </div>
      ) : (
        <form className="upi-pay" onSubmit={send}>
          {step === "pay" ? (
            <>
              <label className="upi-amount">
                <span>Amount</span>
                <span className="upi-amount-box">
                  ₹<input inputMode="numeric" value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^0-9]/g, ""))} aria-label="Amount in rupees" />
                </span>
              </label>
              <p className="row-sub">To {school.upi_name || school.name} · {school.upi_id}</p>
              {phone() ? (
                <a className={`btn btn-primary${n > 0 ? "" : " is-disabled"}`} href={n > 0 ? link : undefined} onClick={() => n > 0 && setTimeout(() => setStep("utr"), 800)}>
                  Open UPI app to pay {n > 0 ? rupees(n) : ""}
                </a>
              ) : (
                n > 0 && <Qr text={link} />
              )}
              {!phone() && <p className="row-sub">Scan with any UPI app on your phone.</p>}
              <div className="upi-foot">
                <button type="button" className="btn btn-secondary btn-sm" onClick={() => setStep("idle")}>
                  Cancel
                </button>
                <button type="button" className="btn btn-secondary btn-sm" disabled={!(n > 0)} onClick={() => setStep("utr")}>
                  I've paid <Icon name="arrowRight" />
                </button>
              </div>
            </>
          ) : (
            <>
              <p className="upi-q">What's the UTR for your {n > 0 ? rupees(n) : ""} payment?</p>
              <p className="row-sub">It's the 12-digit number on the payment in your UPI app (also called UPI reference or transaction ID).</p>
              <input className="input upi-utr" inputMode="numeric" autoFocus value={utr} onChange={(e) => setUtr(e.target.value.replace(/[^0-9]/g, "").slice(0, 12))} placeholder="12 digits" aria-label="UTR" />
              <label className="upi-date">
                <span>Paid on</span>
                <input type="date" className="input" value={paidOn} max={today()} onChange={(e) => setPaidOn(e.target.value)} />
              </label>
              {error && <p className="field-error">{error}</p>}
              <div className="upi-foot">
                <button type="button" className="btn btn-secondary btn-sm" onClick={() => setStep("pay")}>
                  <Icon name="arrowLeft" /> Back
                </button>
                <button className="btn btn-primary btn-sm" disabled={busy || utr.length !== 12 || !(n > 0)}>
                  {busy ? "Sending…" : "Send to school"}
                </button>
              </div>
            </>
          )}
        </form>
      )}
    </section>
  );
}

function Qr({ text }) {
  const q = qrcode(0, "M");
  q.addData(text);
  q.make();
  return <span className="upi-qr" role="img" aria-label="UPI QR code" dangerouslySetInnerHTML={{ __html: q.createSvgTag({ cellSize: 4, margin: 0, scalable: true }) }} />;
}
