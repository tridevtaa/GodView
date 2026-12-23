import { useCallback, useEffect, useRef, useState } from "react";
import { CheckCircle, Copy, PencilSimple, QrCode } from "@phosphor-icons/react";
import qrcode from "qrcode-generator";
import { claimUpiPayment, parentUpiClaims } from "../data/api.js";
import { rupees } from "../data/money.js";
import { localDay, today } from "../data/dates.js";
import { feeNote, upiLink, upiReference } from "../data/upi.js";
import Icon from "./Icon.jsx";

const day = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

// Render locally. Both QR actions use the same PNG, including a white quiet zone.
function qrPng(link) {
  const qr = qrcode(0, "M");
  qr.addData(link);
  qr.make();
  const count = qr.getModuleCount();
  const scale = Math.ceil(900 / (count + 8));
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = (count + 8) * scale;
  const ctx = canvas.getContext("2d");
  ctx.fillStyle = "white";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.fillStyle = "black";
  for (let y = 0; y < count; y++) {
    for (let x = 0; x < count; x++) {
      if (qr.isDark(y, x)) ctx.fillRect((x + 4) * scale, (y + 4) * scale, scale, scale);
    }
  }
  return canvas.toDataURL("image/png");
}

function PayDetails({ child, amount, startAtUtr, onDismiss, onSent }) {
  const [entering, setEntering] = useState(startAtUtr);
  const [utr, setUtr] = useState("");
  const [paidText, setPaidText] = useState(String(amount)); // what they really paid, if not all of it
  const [typing, setTyping] = useState(false);
  const paid = Number(paidText);
  const [paidOn, setPaidOn] = useState(today);
  const [busy, setBusy] = useState(false);
  const earliest = new Date();
  earliest.setDate(earliest.getDate() - 30);
  const minDay = localDay(earliest);
  const ready = paid > 0 && paid <= 1000000 && utr.length === 12 && paidOn >= minDay && paidOn <= today() && !busy;
  const dialog = useRef(null);
  const [copied, setCopied] = useState("");
  const [error, setError] = useState("");
  const [png, setPng] = useState("");
  const [visible, setVisible] = useState(false);
  const [reference] = useState(upiReference);
  const { school } = child;
  const address = school.upi_id.trim();
  const name = school.upi_name || school.name;

  useEffect(() => {
    const sheet = dialog.current;
    sheet.showModal();
    return () => sheet.close();
  }, []);

  useEffect(() => {
    if (!copied) return;
    const timer = setTimeout(() => setCopied(""), 1800);
    return () => clearTimeout(timer);
  }, [copied]);

  async function copy(label, value) {
    setError("");
    try {
      await navigator.clipboard.writeText(value);
      setCopied(label);
    } catch {
      setCopied("");
      setError("Select the " + label + " above and copy it manually.");
    }
  }

  function openQr(download) {
    setError("");
    try {
      const image = png || qrPng(upiLink({ upiId: address, name, amount, note: feeNote(child), merchantCode: school.upi_mcc, reference }));
      setPng(image);
      if (download) {
        const a = document.createElement("a");
        a.href = image;
        a.download = "school-fees-qr.png";
        a.click();
      } else {
        setVisible(!visible);
      }
    } catch {
      setError("Couldn’t create the QR. Copy the amount and UPI ID above.");
    }
  }

  function field(label, display, value) {
    const done = copied === label;
    return <div className="upi-detail">
      <strong dir="ltr">{display}</strong>
      <button type="button" aria-live="polite" onClick={() => copy(label, value)}>
        {done ? <Icon name="check" size={21} /> : <Copy size={21} />}
        {done ? (label === "amount" ? "Amount copied" : "UPI ID copied") : "Copy " + label}
      </button>
    </div>;
  }

  async function send(e) {
    e.preventDefault();
    if (!ready) return;
    setBusy(true);
    setError("");
    try {
      await claimUpiPayment(child.id, paid, utr, paidOn);
      onSent();
    } catch (err) {
      const m = err?.message ?? "";
      setError(
        m === "utr"
          ? "The UTR is the 12-digit number on the payment in your UPI app."
          : m === "amount"
            ? "Check the amount you paid."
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

  function switchStep(next) {
    setEntering(next);
    setError("");
    setVisible(false);
    dialog.current.scrollTop = 0;
  }

  return <dialog className="upi-sheet" ref={dialog} aria-label={entering ? "Payment details" : "Pay by UPI"}
    onCancel={e => { e.preventDefault(); if (!busy) onDismiss(); }}
    onClick={e => { if (!busy && e.target === e.currentTarget) onDismiss(); }}>
    <div className="upi-sheet-body">
      <div className="upi-payee">
        {entering && !startAtUtr && <button type="button" disabled={busy} aria-label="Back" onClick={() => switchStep(false)}><Icon name="arrowLeft" size={20} /></button>}
        <strong>{entering ? "Payment details" : name}</strong>
        <button type="button" disabled={busy} aria-label="Close" onClick={onDismiss}><Icon name="x" size={19} /></button>
      </div>
      {entering ? <form className="upi-reference" onSubmit={send}>
        <div className="upi-detail upi-summary">
          <label className="upi-paid">
            <input inputMode="decimal" autoComplete="off" required disabled={busy} aria-label="Amount you paid, in rupees"
              value={typing ? paidText : paidText && rupees(paid)} placeholder="₹0"
              onFocus={() => setTyping(true)} onBlur={() => setTyping(false)}
              onChange={e => { const v = e.target.value.replace(/[₹,\s]/g, ""); if (/^\d{0,7}(\.\d{0,2})?$/.test(v)) setPaidText(v); setError(""); }} />
            <PencilSimple size={20} aria-hidden="true" />
          </label>
          <span>{child.name}</span>
          {paid > 0 && paid !== amount && <small>{paid < amount ? `${rupees(amount - paid)} will still be due` : `${rupees(paid - amount)} more than what’s due`}</small>}
        </div>
        <label className="upi-detail upi-entry">
          <span>UPI reference (UTR)</span>
          <small>Find the 12-digit number on your UPI receipt.</small>
          <input className="input" inputMode="numeric" autoComplete="off" required pattern="[0-9]{12}"
            value={utr} disabled={busy} onChange={e => { setUtr(e.target.value.replace(/[^0-9]/g, "").slice(0, 12)); setError(""); }}
            placeholder="0000 0000 0000" aria-label="12-digit UTR" />
        </label>
        <label className="upi-date">
          <Icon name="calendar" size={18} /> Paid on
          <input type="date" required disabled={busy} value={paidOn} min={minDay} max={today()}
            onChange={e => { setPaidOn(e.target.value); setError(""); }} />
        </label>
        {error && <span role="alert" className="field-error">{error}</span>}
        <button className="upi-action" type="submit" disabled={!ready}>
          <Icon name="send" size={20} /> {busy ? "Sending…" : "Send to school"}
        </button>
      </form> : <>
      {field("amount", rupees(amount), amount.toFixed(2).replace(/\.00$/, ""))}
      {field("UPI ID", address, address)}
      <div className="upi-qr-actions">
        <button type="button" onClick={() => openQr(true)}><Icon name="download" size={18} /> Download QR</button>
        <button type="button" aria-expanded={visible} onClick={() => openQr(false)}><QrCode size={18} /> {visible ? "Hide QR" : "Show QR"}</button>
      </div>
      {visible && <img className="upi-qr" alt={"UPI QR for " + name + " · " + rupees(amount)} src={png} />}
      {error && <span role="alert" className="field-error">{error}</span>}
      <button type="button" className="upi-action is-paid" onClick={() => switchStep(true)}>
        <CheckCircle size={21} /> I’ve paid
      </button>
      </>}
    </div>
  </dialog>;
}

export function UpiPay({ child, due: balance, onRefresh }) {
  const [checking,setChecking]=useState(true);
  const [unavailable,setUnavailable]=useState(false);
  const [claims, setClaims] = useState([]);
  const pending = claims.filter((c)=>c.status==="pending").reduce((s,c)=>s+Number(c.amount),0);
  const due = Math.max(0, balance - pending);
  const school = child.school;
  const [step, setStep] = useState("idle"); // idle | pay | utr | sent
  const load = useCallback(() => {
    setChecking(true);
    return parentUpiClaims(child.id).then((rows)=>{setClaims(rows);setUnavailable(false);},()=>setUnavailable(true)).finally(()=>setChecking(false));
  },[child.id]);
  useEffect(() => {
    load();
  }, [load]);
  const n = Number(due.toFixed(2));
  const recent = claims.filter((c) => c.status === "pending" || Date.now() - new Date(c.created_at) < 14 * 864e5);

  if(checking) return <p role="status">Checking UPI payments…</p>;
  if(unavailable) return <p role="alert">Couldn’t check pending payments. <button className="link-btn" onClick={load}>Retry</button></p>;
  if (n <= 0 && !recent.length) return null;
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

      {n > 0 && (
        <div className="upi-pay-row">
          {step === "sent" && <span className="row-sub">Sent. The school will confirm it and your receipt will appear here.</span>}
          <button type="button" className="link-btn" onClick={() => setStep("utr")}>I’ve already paid · Enter UTR</button>
          <button type="button" className="btn btn-primary" onClick={() => setStep("pay")}>
            Pay {rupees(n)} by UPI
          </button>
          {(step === "pay" || step === "utr") && <PayDetails key={[child.id, school.upi_id, school.upi_name, school.upi_mcc, n].join(":")}
            child={child} amount={n} startAtUtr={step === "utr"}
            onDismiss={() => setStep("idle")} onSent={() => { setStep("sent"); load(); }} />}
        </div>
      )}
    </section>
  );
}
