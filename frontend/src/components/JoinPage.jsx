import { useState } from "react";
import { LockSimple, UserCircle } from "@phosphor-icons/react";
import { picUrl } from "../data/icons.js";
import { lookOf } from "../data/emptyPics.js";
import { LogoMark } from "./Logo.jsx";
import { useDismiss } from "./useDismiss.js";
import Icon from "./Icon.jsx";

// Every page before the app opens: signing in, joining a school, a parent's
// login. One object, large words, one button (the brand book's sign-up look,
// as access_panel.dart in the app). Black until there's a school, then
// `inside` takes the school's colour.
// art: "login" or "join" (the badge and key), or a picture's name.
// lead: a step of a form, so the title sits left with a smaller picture.
export default function JoinPage({ art, pass, title, text, step, of = 3, lead = false, inside = false, account, children }) {
  return (
    <main data-clarity-mask="True" className={`join${inside ? "" : " is-onyx"}`}>
      <div className="join-card">
        <div className="join-top">
          <span className="join-brand">
            <LogoMark size={24} />
            Godview
          </span>
          {step && (
            <span className="join-dots" role="img" aria-label={`Step ${step} of ${of}`}>
              {Array.from({ length: of }, (_, i) => (
                <i key={i} className={i + 1 === step ? "is-on" : i + 1 < step ? "is-done" : ""} />
              ))}
            </span>
          )}
        </div>
        <header className={`join-head${lead ? " is-lead" : ""}`}>
          {pass ?? (art && !lead && <Art art={art} />)}
          <div>
            <h1>{title}</h1>
            {text && <p>{text}</p>}
          </div>
          {art && lead && <Art art={art} />}
        </header>
        {children}
        {account}
      </div>
    </main>
  );
}

export function maskedPhone(phone) {
  const digits = phone.replace(/\D/g, "");
  return digits.length < 7 ? "+91  ••••• •••••" : "+91  ••••• •" + digits.slice(-4);
}

export function SchoolPass({ name, caption, picture, checking = false }) {
  return (
    <div className="staff-badge school-pass" aria-busy={checking}>
      <span className="wait-slot" aria-hidden="true" />
      <div className="school-pass-row">
        {!picture && <span className="wait-face" aria-hidden="true">{name?.[0]?.toUpperCase() || <UserCircle size={42} />}</span>}
        <div>
          <strong>{name || "School staff"}</strong>
          <span>{caption}</span>
        </div>
        {picture && <img width="70" height="70" src={picUrl(picture)} alt="" />}
      </div>
      {checking && <span className="pass-progress" role="progressbar" aria-label="Checking access" />}
    </div>
  );
}

function Art({ art }) {
  if (art === "login" || art === "join") {
    return (
      <div className="verify-art" aria-hidden="true">
        <div>
          {art === "login" ? (
            <>
              <LockSimple size={28} weight="fill" />
              ••••••
            </>
          ) : (
            <>
              <UserCircle size={36} weight="fill" />
              <i className="join-lines" />
            </>
          )}
        </div>
        <img src={picUrl("key")} alt="" />
      </div>
    );
  }
  const { pic, scene, tint } = lookOf(art);
  return (
    <span className="join-pic" style={{ "--tint": tint, "--scene": `url(/scenes/${scene}.svg)` }} aria-hidden="true">
      <img src={picUrl(pic)} alt="" />
    </span>
  );
}

// A text field with its name inside, which moves up as they type.
export function Field({ label, ...input }) {
  return (
    <label className="join-field">
      <input placeholder=" " data-empty={input.value ? undefined : ""} {...input} />
      <span>{label}</span>
    </label>
  );
}

// Who's signed in, at the foot of the page. actions: [label, what it does].
export function JoinAccount({ email, actions }) {
  const [open, setOpen] = useState(false);
  const ref = useDismiss(open, () => setOpen(false));
  return (
    <div className="join-account" ref={ref}>
      <button type="button" className="join-account-chip" aria-expanded={open} onClick={() => setOpen(!open)}>
        <span className="join-account-face" aria-hidden="true">
          {/^\+/.test(email) ? <Icon name="phone" size={15} /> : (email || "?")[0].toUpperCase()}
        </span>
        <span>{email}</span>
        <Icon name="chevronDown" size={15} />
      </button>
      {open && (
        <div className="join-account-list">
          {actions.map(([label, run]) => (
            <button type="button" key={label} onClick={() => (setOpen(false), run())}>
              {label}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}

export const GoogleG = () => (
  <svg width="19" height="19" viewBox="0 0 48 48" aria-hidden="true">
    <path fill="#EA4335" d="M24 9.5c3.5 0 6.7 1.2 9.2 3.6l6.9-6.9C35.9 2.4 30.5 0 24 0 14.6 0 6.5 5.4 2.6 13.2l8 6.2C12.4 13.7 17.7 9.5 24 9.5z" />
    <path fill="#4285F4" d="M47 24.6c0-1.600-.2-3.100-.4-4.600H24v9h12.900c-.6 3-2.300 5.500-4.800 7.200l7.700 6C44.300 38 47 31.900 47 24.600z" />
    <path fill="#FBBC05" d="M10.500 28.600A14.500 14.500 0 0 1 9.800 24c0-1.600.3-3.100.8-4.600l-8-6.200A24 24 0 0 0 0 24c0 3.900.9 7.500 2.600 10.800l7.900-6.200z" />
    <path fill="#34A853" d="M24 48c6.500 0 11.900-2.100 15.900-5.800l-7.700-6c-2.200 1.500-4.900 2.300-8.200 2.300-6.300 0-11.600-4.200-13.500-9.900l-8 6.200C6.500 42.600 14.600 48 24 48z" />
  </svg>
);
