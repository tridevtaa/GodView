import { useState } from "react";
import { parentPasswordLogin } from "../data/api.js";
import JoinPage, { SchoolPass, maskedPhone } from "./JoinPage.jsx";
import Icon from "./Icon.jsx";

const MESSAGES = {
  wrong: "That number and password didn’t match. First time? Use the login code the school sent you, like K7M2-Q9XP. Codes work once, for 14 days.",
  locked: "Too many tries for this number. Please wait 15 minutes and try again.",
  custom: "You’ve set your own password for this number. Use that one, or ask the school office for help.",
  error: "Couldn’t log in right now. Check your connection and try again.",
};

// Parents log in with the mobile number the school has on record and a
// password. The first time, that's a one-time login code the school sends
// them (like K7M2-Q9XP); they then choose their own password in the app.
export default function ParentSignIn({ onBack }) {
  const [phone, setPhone] = useState("");
  const [password, setPassword] = useState("");
  const [show, setShow] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const digits = phone.replace(/\D/g, "").slice(-10);
  const valid = /^[6-9]\d{9}$/.test(digits) && password.trim().length >= 5;

  async function submit(e) {
    e.preventDefault();
    if (!valid) return;
    setBusy(true);
    setError("");
    try {
      await parentPasswordLogin(digits, password);
      // AuthGate picks up the new session and opens the parent home.
    } catch (err) {
      setError(MESSAGES[err.message] ?? MESSAGES.error);
      setBusy(false);
    }
  }

  return (
    <JoinPage
      pass={<SchoolPass name="Family access" caption={maskedPhone(phone)} picture="backpack" />}
      title="Parent login"
      text="Use the mobile number on file at school."
    >
      <form className="join-form" onSubmit={submit}>
        <label className="join-field has-prefix">
          <b aria-hidden="true">+91</b>
          <input
            inputMode="numeric"
            autoComplete="username"
            placeholder=" "
            value={phone}
            onChange={(e) => (setPhone(e.target.value.replace(/[^\d ]/g, "").slice(0, 11)), setError(""))}
            autoFocus
          />
          <span>Mobile number</span>
        </label>
        <div className="join-field has-action">
          <input
            id="join-password"
            type={show ? "text" : "password"}
            autoComplete="current-password"
            autoCapitalize="none"
            autoCorrect="off"
            spellCheck={false}
            placeholder=" "
            value={password}
            onChange={(e) => (setPassword(e.target.value), setError(""))}
          />
          <label htmlFor="join-password">Password or code</label>
          <button type="button" onClick={() => setShow((s) => !s)}>
            {show ? "Hide" : "Show"}
          </button>
        </div>
        {error ? <p className="field-error" role="alert">{error}</p> : <p className="join-note">First time? Enter the code from your school.</p>}
        <button className="btn btn-primary btn-block" disabled={busy || !valid}>
          {busy ? "Logging in…" : "Log in"} <Icon name="arrowRight" size={19} />
        </button>
      </form>
      <button type="button" className="join-text-btn" onClick={onBack}>
        Back
      </button>
    </JoinPage>
  );
}
