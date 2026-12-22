import { useCallback, useEffect, useState } from "react";
import qrcode from "qrcode-generator";
import { claimUpiPayment, parentUpiClaims } from "../data/api.js";
import { rupees } from "../data/money.js";
import { today } from "../data/dates.js";
import { apps, providerLink, takesLinks, upiLink, upiReference } from "../data/upi.js";
import Icon from "./Icon.jsx";

function UpiApps({ link }) {
  const android = /Android/i.test(navigator.userAgent);
  const ios = /iPhone|iPad|iPod/i.test(navigator.userAgent) ||
    (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  if (!android && !ios) return <>
    <Qr text={link} />
    <p className="row-sub">Scan with any UPI app on your phone.</p>
  </>;

  const launch = (app) => (event) => {
    const request = link.replace(/([?&]tr=)[^&]+/, (_, prefix) => prefix + upiReference());
    event.currentTarget.href = providerLink(request, android, app);
  };
  return (
    <div className="upi-apps" role="group" aria-label="Choose a UPI app">
      <strong>Choose a UPI app</strong>
      <div className="upi-app-grid">
        {[...apps, null].map((app) => (
          <a key={app?.[0] ?? "other"} className="btn btn-secondary" href={providerLink(link, android, app)} onClick={launch(app)}>
            {app?.[0] ?? "Other UPI app"}
          </a>
        ))}
      </div>
      <p className="row-sub">Choose an app installed on your phone. After payment, return here and tap “I’ve paid”.</p>
      <details>
        <summary>Show QR code</summary>
        <Qr text={link} />
      </details>
    </div>
  );
}

const day = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

// A parent pays the school's UPI ID from their UPI app (on a phone it opens
// with everything filled in; on a computer, a QR to scan), then gives the
// 12-digit UTR so the school can find it and send the receipt.
function CopyUpi({ address }) {
  const [message, setMessage] = useState("");
  async function copy() {
    try {
      await navigator.clipboard.writeText(address.trim());
      setMessage("UPI ID copied");
    } catch { setMessage("Select the UPI ID above to copy it."); }
  }
  return <>
    <button type="button" className="link-btn" onClick={copy}>Copy UPI ID</button>
    <span role="status">{message}</span>
    <p className="row-sub">If an app declines, check your bank first. If no money was debited, pay manually using the UPI ID above. Verify the recipient before paying.</p>
  </>;
}

// The school's UPI ID to copy into any UPI app.
function PayById({ school, amount }) {
  const [copied, setCopied] = useState(null); // true, or false when it couldn't
  const copy = () => navigator.clipboard.writeText(school.upi_id.trim()).then(() => setCopied(true), () => setCopied(false));
  return (
    <div className="upi-id">
      <span>
        <strong>{school.upi_id}</strong>
        <span>{school.upi_name || school.name}</span>
      </span>
      <button type="button" className="btn btn-primary" onClick={copy}>
        <Icon name={copied ? "check" : "copy"} /> {copied ? "Copied" : "Copy UPI ID"}
      </button>
      <p className="row-sub" role="status">
        {copied === false ? "Couldn’t copy it. Type the UPI ID above into your UPI app" : "In your UPI app, choose to pay a UPI ID, paste it"} and pay {amount > 0 ? rupees(amount) : "the amount"}.
      </p>
    </div>
  );
}

export function UpiPay({ child, due: balance, onRefresh }) {
  const [checking,setChecking]=useState(true);
  const [unavailable,setUnavailable]=useState(false);
  const [claims, setClaims] = useState([]);
  const pending = claims.filter((c)=>c.status==="pending").reduce((s,c)=>s+Number(c.amount),0);
  const due = Math.max(0, balance - pending);
  const school = child.school;
  const [step, setStep] = useState("idle"); // idle | pay | utr | sent
  const [reference, setReference] = useState(upiReference);
  const [amount, setAmount] = useState(() => String(Number(due.toFixed(2))));
  const [utr, setUtr] = useState("");
  const [paidOn, setPaidOn] = useState(today());
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const load = useCallback(() => {
    setChecking(true);
    return parentUpiClaims(child.id).then((rows)=>{setClaims(rows);setUnavailable(false);},()=>setUnavailable(true)).finally(()=>setChecking(false));
  },[child.id]);
  useEffect(() => {
    load();
  }, [load]);
  useEffect(() => setAmount(String(Number(due.toFixed(2)))), [due]);

  const n = Number(amount);
  const link = n > 0 ? upiLink({ upiId: school.upi_id, name: school.upi_name || school.name, amount: n, merchantCode: school.upi_mcc, reference }) : "";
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

  if(checking) return <p role="status">Checking UPI payments…</p>;
  if(unavailable) return <p role="alert">Couldn’t check pending payments. <button className="link-btn" onClick={load}>Retry</button></p>;
  if (due <= 0 && !recent.length) return null;
  return (
    <section className="pa-card">
      {pending > 0 && <div role="status">
        <strong>{rupees(pending)} awaiting school verification</strong>
        <p>Do not pay this amount again. The receipt appears after confirmation.</p>
        <button type="button" className="link-btn" onClick={onRefresh ?? load}>Refresh payment status</button>
      </div>}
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
          <button type="button" className="btn btn-primary" onClick={() => { setReference(upiReference()); setStep("pay"); }}>
            Pay {rupees(due)} by UPI
          </button>
        </div>
      ) : (
        <form className="upi-pay" onSubmit={step === "utr" ? send : (e) => e.preventDefault()}>
          {step === "pay" ? (
            <>
              <label className="upi-amount">
                <span>Amount</span>
                <span className="upi-amount-box">
                  ₹<input inputMode="decimal" value={amount} onChange={(e) => {
                    if (/^\d{0,9}(?:\.\d{0,2})?$/.test(e.target.value)) {
                      setAmount(e.target.value);
                      setReference(upiReference());
                    }
                  }} aria-label="Amount in rupees" />
                </span>
              </label>
              {takesLinks(school) ? (
                <>
                  <p className="row-sub">To {school.upi_name || school.name} · {school.upi_id}</p>
                  {n > 0 && <UpiApps link={link} />}
                  <CopyUpi address={school.upi_id} />
                </>
              ) : (
                <PayById school={school} amount={n} />
              )}
              <div className="upi-foot">
                <button type="button" className="btn btn-secondary btn-sm" onClick={() => setStep("idle")}>
                  Cancel
                </button>
                <button type="button" className="btn btn-secondary btn-sm" disabled={!(n > 0)} onClick={() => setStep("utr")}>
                  I’ve paid <Icon name="arrowRight" />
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
                <button type="button" className="btn btn-secondary btn-sm" onClick={() => { setReference(upiReference()); setStep("pay"); }}>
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
