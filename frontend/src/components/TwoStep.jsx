import { useEffect, useRef, useState } from "react";
import { supabase } from "../supabase.js";
import { rememberDevice } from "../data/api.js";
import { LogoMark } from "./Logo.jsx";
import { ArrowRight, LockSimple } from "@phosphor-icons/react";

// Two-step login, after Google sign-in. "code": they've set it up, so a
// 6-digit code from their authenticator app. "setup": owners and Godview
// admins who haven't yet: scan the QR code (or open the app on this phone),
// then type a code to finish. Either way the session then counts as
// two-step (aal2), which the database needs once it's set up. The device is
// remembered, so it isn't asked for the code again.
export default function TwoStep({ mode, onDone, onSignOut }) {
  const input = useRef(null);
  const [attempt, retry] = useState(0);
  const [factor, setFactor] = useState(null); // { id, qr, secret, uri } while setting up
  const [code, setCode] = useState("");
  const [caret, setCaret] = useState(0);
  const [remember, setRemember] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    if (mode !== "setup") return;
    let live = true;
    (async () => {
      try {
        // An earlier setup left unfinished would block a new one.
        const { data: list } = await supabase.auth.mfa.listFactors();
        if (!live) return;
        for (const f of list?.all ?? []) {
          if (f.factor_type === "totp" && f.status !== "verified") await supabase.auth.mfa.unenroll({ factorId: f.id });
        }
        const { data, error: e } = await supabase.auth.mfa.enroll({ factorType: "totp", friendlyName: "Authenticator app", issuer: "Godview" });
        if (e) throw e;
        if (live) setFactor({ id: data.id, qr: data.totp.qr_code, secret: data.totp.secret, uri: data.totp.uri });
      } catch {
        if (live) setError("Couldn’t start the setup. Check your internet and try again.");
      }
    })();
    return () => {
      live = false;
    };
  }, [mode, attempt]);

  async function verify(e) {
    e.preventDefault();
    if (busy || code.length !== 6 || (setup && !factor)) return;
    setBusy(true);
    setError("");
    try {
      let id = factor?.id;
      if (!id) {
        const { data } = await supabase.auth.mfa.listFactors();
        id = data?.totp?.find((f) => f.status === "verified")?.id;
      }
      if (!id) throw new Error("none");
      const { error: e2 } = await supabase.auth.mfa.challengeAndVerify({ factorId: id, code });
      if (e2) throw e2;
      await rememberDevice(remember);
      onDone();
    } catch {
      setError("That code didn’t work. Use the newest code in the app and try again.");
      setCode("");
      setCaret(0);
      setBusy(false);
      input.current?.focus();
    }
  }

  const setup = mode === "setup";
  return (
    <main data-clarity-mask="True" className="auth-screen verify-screen">
      <div className="auth-card two-step">
        <header className="verify-heading">
          <div className="verify-brand"><LogoMark size={24} />Godview</div>
          {!setup && (
            <div className="verify-art" aria-hidden="true">
              <div><LockSimple size={28} weight="fill" />••••••</div>
              <img src="/icons/godview/key.webp" alt="" />
            </div>
          )}
          <h1>{setup ? "Protect your account" : "Two-step login"}</h1>
          <p>{setup ? "Scan this QR code with your authenticator app, then enter the 6-digit code." : "Enter the 6-digit code from your authenticator app."}</p>
        </header>
        {setup &&
          (factor ? (
            <div className="two-step-qr">
              <img src={factor.qr} alt="QR code to add Godview to your authenticator app" width={176} height={176} />
              <a className="link-btn" href={factor.uri}>
                On this phone? Open the authenticator app
              </a>
              <p className="row-sub">
                Or enter this key: <code>{factor.secret.replace(/(.{4})/g, "$1 ").trim()}</code>
              </p>
            </div>
          ) : (
            error ? <button className="link-btn" onClick={() => { setError(""); retry(n => n + 1); }}>Try setup again</button> : <p className="muted">Getting ready…</p>
          ))}
        <form onSubmit={verify} className="two-step-form">
          <label className="verify-code">
            <span className="verify-slots" aria-hidden="true">
              {Array.from({ length: 6 }, (_, i) => (
                <span key={i} className={i === caret ? "is-current" : ""}>{code[i]}</span>
              ))}
            </span>
            <input
              ref={input}
              aria-label="6-digit authenticator code"
              onSelect={(e) => setCaret(e.currentTarget.selectionStart)}
              inputMode="numeric"
              autoComplete="one-time-code"
              value={code}
              disabled={setup && !factor}
              readOnly={busy}
              onChange={(e) => {
                const digits = e.target.value.replace(/\D/g, "").slice(0, 6);
                setCode(digits);
                setCaret(Math.min(digits.length, e.target.selectionStart));
                setError("");
              }}
              autoFocus={!setup}
              aria-invalid={Boolean(error)}
              aria-describedby={error ? "verify-error" : undefined}
            />
          </label>
          {error && <p id="verify-error" role="alert" className="field-error">{error}</p>}
          <label className="two-step-remember">
            <span>Remember this device<small>Only on a device you trust</small></span>
            <input type="checkbox" disabled={busy} checked={remember} onChange={(e) => setRemember(e.target.checked)} />
          </label>
          <button className="btn btn-primary btn-block" disabled={busy || code.length !== 6 || (setup && !factor)}>
            {busy ? "Checking…" : setup ? "Finish setup" : "Verify and sign in"} <ArrowRight size={21} aria-hidden="true" />
          </button>
        </form>
        <button type="button" className="link-btn" disabled={busy} onClick={onSignOut}>
          Sign out
        </button>
      </div>
    </main>
  );
}
