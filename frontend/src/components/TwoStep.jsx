import { useEffect, useState } from "react";
import { supabase } from "../supabase.js";
import { rememberDevice } from "../data/api.js";
import { LogoMark } from "./Logo.jsx";

// Two-step login, after Google sign-in. "code": they've set it up, so a
// 6-digit code from their authenticator app. "setup": owners and Godview
// admins who haven't yet: scan the QR code (or open the app on this phone),
// then type a code to finish. Either way the session then counts as
// two-step (aal2), which the database needs once it's set up. The device is
// remembered, so it isn't asked for the code again.
export default function TwoStep({ mode, onDone, onSignOut }) {
  const [factor, setFactor] = useState(null); // { id, qr, secret, uri } while setting up
  const [code, setCode] = useState("");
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
  }, [mode]);

  async function verify(e) {
    e.preventDefault();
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
      setBusy(false);
    }
  }

  const setup = mode === "setup";
  return (
    <main data-clarity-mask="True" className="auth-screen">
      <div className="auth-card two-step">
        <div className="auth-brand">
          <LogoMark size={44} />
        </div>
        <h1>{setup ? "Protect your account" : "Two-step login"}</h1>
        <p className="muted">
          {setup
            ? "Owners sign in with a second step: a code from an authenticator app, like Google Authenticator. Add Godview to the app, then type the code it shows."
            : "Type the 6-digit code from your authenticator app."}
        </p>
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
            !error && <p className="muted">Getting ready…</p>
          ))}
        <form onSubmit={verify} className="two-step-form">
          <input
            className="input two-step-code"
            inputMode="numeric"
            autoComplete="one-time-code"
            placeholder="123456"
            maxLength={6}
            value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, "").slice(0, 6))}
            autoFocus={!setup}
            aria-label="6-digit code"
          />
          <label className="two-step-remember">
            <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} />
            Remember this device
          </label>
          {error && <p className="field-error">{error}</p>}
          <button className="btn btn-primary btn-block" disabled={busy || code.length !== 6 || (setup && !factor)}>
            {busy ? "Checking…" : setup ? "Finish setup" : "Continue"}
          </button>
        </form>
        <button type="button" className="link-btn" onClick={onSignOut}>
          Sign out
        </button>
      </div>
    </main>
  );
}
