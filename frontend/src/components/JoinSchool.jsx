import { useEffect, useState } from "react";
import { UserCircle } from "@phosphor-icons/react";
import { heroUrl, logoUrl, lookupJoinCode, requestAccess } from "../data/api.js";
import { saveJoinPhoto } from "../data/photos.js";
import DesignationField, { roleFor } from "./Designation.jsx";
import JoinPage, { Field, JoinAccount } from "./JoinPage.jsx";
import Icon from "./Icon.jsx";

const WELCOME = 4000;

// Shown to someone signed in who isn't in any school yet: the school's join
// code, a hello from the school, their badge (photo, name, job), then the
// school's policy if it has one. They finish the rest while they wait
// (FinishRequest).
export default function JoinSchool({ user, onSent, onSwitch, onSignOut }) {
  const [step, setStep] = useState("code"); // code | welcome | profile | policy
  const [code, setCode] = useState("");
  const [school, setSchool] = useState(null);
  const [form, setForm] = useState({ fullName: user.displayName || "", designation: "", phone: "", subjects: "", note: "", photoPath: "", policyAgreed: false });
  const [noting, setNoting] = useState(false);
  const [photo, setPhoto] = useState({ preview: "", busy: false });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  useEffect(() => {
    if (step !== "welcome") return;
    const t = setTimeout(() => setStep("profile"), WELCOME);
    return () => clearTimeout(t);
  }, [step]);

  const policy = school?.staff_policy?.trim();
  const of = policy ? 3 : 2;
  const first = (form.fullName || "").trim().split(/\s+/)[0];
  const teaches = Boolean(form.designation) && roleFor(form.designation) === "teacher";
  const ready = Boolean(form.photoPath && !photo.busy && form.fullName.trim() && form.designation.trim());
  const account = (
    <JoinAccount
      email={user.email}
      actions={[
        ["Switch account", () => onSwitch().catch(() => {})],
        ["Sign out", onSignOut],
      ]}
    />
  );
  const go = (next) => {
    setError("");
    setStep(next);
  };

  async function find(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      const found = await lookupJoinCode(code);
      if (!found) setError("That code didn’t match a school. Check it with your school office.");
      else {
        setSchool(found);
        setForm((f) => ({ ...f, policyAgreed: false }));
        setStep("welcome");
      }
    } catch {
      setError("Couldn’t check the code. Try again.");
    }
    setBusy(false);
  }

  async function pickPhoto(e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setPhoto({ preview: URL.createObjectURL(file), busy: true });
    setError("");
    try {
      const photoPath = await saveJoinPhoto(file);
      setForm((f) => ({ ...f, photoPath }));
      setPhoto((p) => ({ ...p, busy: false }));
    } catch (err) {
      console.error("[join-photo]", err);
      setForm((f) => ({ ...f, photoPath: "" }));
      setPhoto({ preview: "", busy: false });
      setError("Couldn’t save that photo. Try another one.");
    }
  }

  async function next(e) {
    e.preventDefault();
    if (!ready) return;
    if (step === "profile" && policy) return go("policy");
    setBusy(true);
    setError("");
    try {
      await requestAccess(code, { ...form, subjects: teaches ? form.subjects : "" });
      await onSent();
    } catch (err) {
      setError(/photo/i.test(err?.message ?? "") ? "Add your photo again." : "Couldn’t send the request. Try again.");
    }
    setBusy(false);
  }

  if (step === "code") {
    return (
      <JoinPage art="join" title="Join your school" text="Use the code from your school office." step={1} account={account}>
        <form className="join-form" onSubmit={find}>
          <input
            className="join-code-input"
            aria-label="School code"
            value={code}
            onChange={(e) => (setCode(e.target.value.toUpperCase()), setError(""))}
            placeholder="School code"
            autoComplete="off"
            autoCapitalize="characters"
            spellCheck={false}
            autoFocus
          />
          {error && <p className="field-error" role="alert">{error}</p>}
          <button className="btn btn-primary btn-block" disabled={busy || code.replace(/[^a-z0-9]/gi, "").length < 8}>
            {busy ? "Checking…" : "Find my school"} <Icon name="arrowRight" size={19} />
          </button>
        </form>
      </JoinPage>
    );
  }

  if (step === "welcome") {
    const poster = heroUrl(school.hero_poster_path);
    return (
      <JoinPage title={first ? `Welcome, ${first}` : "Welcome"} text={school.school_name}>
        <div className={`join-school${poster ? "" : " is-plain"}`}>
          {poster ? <img src={poster} alt="" /> : school.logo_path ? <img src={logoUrl(school.logo_path)} alt="" /> : <img src="/icons/godview/school.webp" alt="" />}
        </div>
        <button type="button" className="join-text-btn" onClick={() => go("profile")}>
          Continue <Icon name="arrowRight" size={16} />
        </button>
      </JoinPage>
    );
  }

  const last = step === "policy" || !policy;
  const send = (
    <>
      {last && (noting ? <Field label="Note for the owner" value={form.note} onChange={set("note")} maxLength={500} autoFocus /> : null)}
      {error && <p className="field-error" role="alert">{error}</p>}
      <button className="btn btn-primary btn-block" disabled={busy || !ready || (step === "policy" && !form.policyAgreed)}>
        {!last ? "Next" : busy ? "Sending…" : "Send request"} <Icon name="arrowRight" size={19} />
      </button>
      {last && !noting && (
        <button type="button" className="join-text-btn" onClick={() => setNoting(true)}>
          Add a note
        </button>
      )}
      <button type="button" className="join-text-btn" onClick={() => go(step === "policy" ? "profile" : "code")}>
        Back
      </button>
    </>
  );

  if (step === "policy") {
    return (
      <JoinPage key="policy" lead art="certificate" title="Staff policy" text={school.school_name} step={3}>
        <form className="join-form" onSubmit={next}>
          <p className="join-policy">{policy}</p>
          <label className="join-agree">
            <input type="checkbox" checked={form.policyAgreed} onChange={(e) => setForm({ ...form, policyAgreed: e.target.checked })} />
            <span>I agree to this policy</span>
          </label>
          {send}
        </form>
      </JoinPage>
    );
  }

  return (
    <JoinPage key="profile" title="Your profile" step={2} of={of}>
      <form className="join-form" onSubmit={next}>
        <label className="staff-badge join-badge">
          <span className="wait-slot" aria-hidden="true" />
          <span className="wait-name">
            {school.logo_path && <img src={logoUrl(school.logo_path)} alt="" />}
            {school.school_name}
          </span>
          <span className="wait-who">
            <span className="join-face">
              {photo.preview ? <img src={photo.preview} alt="" /> : <UserCircle size={70} weight="fill" />}
              <i>
                <Icon name="camera" size={13} />
              </i>
            </span>
            <span>
              <strong>{form.fullName.trim() || "Your name"}</strong>
              <span>{form.designation || "School staff"}</span>
            </span>
          </span>
          <span className="join-badge-act">{photo.busy ? "Saving your photo…" : form.photoPath ? "Change photo" : "Add your photo"}</span>
          <input type="file" accept="image/*" onChange={pickPhoto} aria-label="Your photo" />
        </label>
        <Field label="Full name" value={form.fullName} onChange={set("fullName")} maxLength={120} autoComplete="name" />
        <DesignationField value={form.designation} onChange={(designation) => setForm((f) => ({ ...f, designation }))} />
        {teaches && <Field label="Subjects (optional)" value={form.subjects} onChange={set("subjects")} maxLength={200} />}
        <Field label="Phone (optional)" type="tel" value={form.phone} onChange={set("phone")} maxLength={20} autoComplete="tel" />
        {send}
      </form>
    </JoinPage>
  );
}
