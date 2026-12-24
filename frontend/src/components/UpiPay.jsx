import { useCallback, useEffect, useRef, useState } from "react";
import { Check, CheckCircle, Copy, MagnifyingGlass, PencilSimple, QrCode, Receipt } from "@phosphor-icons/react";
import qrcode from "qrcode-generator";
import { claimUpiPayment, parentUpiClaims } from "../data/api.js";
import { rupees } from "../data/money.js";
import { localDay, today } from "../data/dates.js";
import { feeNote, upiLink, upiReference } from "../data/upi.js";
import { upiNews } from "../data/upiNews.js";
import { CardFrame, CardName } from "./FactCard.jsx";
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

// The top of Fees: the coloured card (hero) with Pay by UPI on it while
// something is due, and a card under it for each payment the school is
// checking, couldn't find or has just received. While one is being checked,
// it looks for the school's answer by itself.
export function UpiPay({ child, due: balance, onRefresh, hero }) {
  const [checking, setChecking] = useState(true);
  const [unavailable, setUnavailable] = useState(false);
  const [claims, setClaims] = useState([]);
  const [step, setStep] = useState("idle"); // idle | pay | utr
  const school = child.school;

  const load = useCallback(() => {
    setChecking(true);
    return parentUpiClaims(child.id)
      .then((rows) => { setClaims(rows); setUnavailable(false); }, () => setUnavailable(true))
      .finally(() => setChecking(false));
  }, [child.id]);
  useEffect(() => { load(); }, [load]);

  const news = upiNews(claims);
  const pending = news.checking.reduce((s, c) => s + Number(c.amount), 0);
  const n = Number(Math.max(0, balance - pending).toFixed(2));

  // Has the school answered? Then the balance and receipts have changed too.
  const waiting = news.checking.map((c) => c.id).join();
  const answered = useRef(onRefresh);
  answered.current = onRefresh;
  useEffect(() => {
    if (!waiting) return;
    let live = true;
    const look = async () => {
      if (document.hidden) return;
      try {
        const rows = await parentUpiClaims(child.id);
        const still = new Set(rows.filter((c) => c.status === "pending").map((c) => c.id));
        if (live && !waiting.split(",").every((id) => still.has(id))) answered.current();
      } catch {
        // No internet for a moment: the next look will do
      }
    };
    const t = setInterval(look, 20000);
    document.addEventListener("visibilitychange", look);
    return () => {
      live = false;
      clearInterval(t);
      document.removeEventListener("visibilitychange", look);
    };
  }, [waiting, child.id]);

  const paid = (c) => `paid ${day(c.paid_on)}`;
  return (
    <>
      {hero(
        n > 0 && !unavailable && (
          <div className="upi-pay">
            <button type="button" className="btn btn-primary" disabled={checking} onClick={() => setStep("pay")}>
              {checking ? "Checking payments…" : <><QrCode size={19} aria-hidden="true" /> Pay {rupees(n)} by UPI</>}
            </button>
            <button type="button" className="upi-already" disabled={checking} onClick={() => setStep("utr")}>I’ve already paid</button>
          </div>
        )
      )}
      {unavailable && <p role="alert" className="pa-card">Couldn’t check your UPI payments. <button type="button" className="link-btn" onClick={load}>Retry</button></p>}
      {!unavailable && news.checking.length > 0 && (
        <CardName.Provider value={{ id: "upi-checking", label: "With the school" }}>
          <CardFrame value={rupees(pending)} text={news.checking.length === 1 ? paid(news.checking[0]) : `in ${news.checking.length} payments`} note="Don’t pay this again.">
            <Steps />
          </CardFrame>
        </CardName.Provider>
      )}
      {!unavailable && news.notFound.map((c) => (
        <CardName.Provider key={c.id} value={{ id: "upi-notfound", label: "Not confirmed" }}>
          <CardFrame value={rupees(c.amount)} text={paid(c)} note={c.reason?.trim() || "The school couldn’t find it."}>
            {n > 0 && <button type="button" className="upi-again" disabled={checking} onClick={() => setStep("utr")}>Enter the UTR again</button>}
          </CardFrame>
        </CardName.Provider>
      ))}
      {!unavailable && news.received && (
        <CardName.Provider value={{ id: "upi-received", label: "Payment received" }}>
          <CardFrame value={rupees(news.received.amount)} text={paid(news.received)} note="Your receipt is below." />
        </CardName.Provider>
      )}
      {step !== "idle" && n > 0 && (
        <PayDetails key={[child.id, school.upi_id, school.upi_name, school.upi_mcc, n].join(":")}
          child={child} amount={n} startAtUtr={step === "utr"}
          onDismiss={() => setStep("idle")} onSent={() => { setStep("idle"); load(); }} />
      )}
    </>
  );
}

// Where a sent payment has got to: paid, the school checks it, the receipt.
const Steps = () => (
  <span className="upi-steps" role="img" aria-label="Paid. The school is checking it. The receipt comes next.">
    <span className="is-done"><i><Check size={16} weight="bold" /></i>Paid</span>
    <span className="is-now"><i><MagnifyingGlass size={16} weight="bold" /></i>School checks</span>
    <span><i><Receipt size={15} /></i>Receipt</span>
  </span>
);
