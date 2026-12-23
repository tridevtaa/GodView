import { Suspense, createContext, lazy, useContext, useEffect, useRef, useState } from "react";
import { SESSION_KEY, supabase } from "../supabase.js";
import { forgetAccount, listAccounts, noteAccount, sessionUser, swapSession } from "../data/accounts.js";
import { forgetDevices, isGodviewAdmin, listMemberships, logoUrl, lookupJoinCode, myAccessRequests, requestAccess, twoStepState } from "../data/api.js";
import { saveJoinPhoto } from "../data/photos.js";
import { gradeLabel } from "./PersonCard.jsx";
import { LogoMark } from "./Logo.jsx";
import ParentSignIn from "./ParentSignIn.jsx";
import TwoStep from "./TwoStep.jsx";
import ChooseAccount from "./ChooseAccount.jsx";
import FinishRequest from "./FinishRequest.jsx";
import WaitingScreen from "./WaitingScreen.jsx";
import { requestComplete } from "../data/joinRequest.js";
import { StepBar } from "./Steps.jsx";
import Icon from "./Icon.jsx";
import { isStandalone, parentLoginLive } from "../pwa/install.js";
import DesignationField from "./Designation.jsx";

// Parents get their own, separate screens (loaded only for them).
const ParentApp = lazy(() => import("./ParentApp.jsx"));
// The landing page only loads for visitors who aren't signed in.
const Landing = lazy(() => import("./Landing.jsx"));
const AdminSchools = lazy(() => import("./AdminSchools.jsx"));

// { user: { email, displayName, photoURL }, school, role, setSchool }
// One context for the life of the page: a hot reload in development would
// otherwise make a new one, and screens reading it get null ("Cannot
// destructure property 'school' of useAuth()").
const AuthContext = import.meta.hot ? (globalThis.__godviewAuthContext ??= createContext(null)) : createContext(null);
export const useAuth = () => useContext(AuthContext);
// The Firebase version of the app cached student records in IndexedDB
// ("firestore/…" databases) and kept sync markers ("godview.sync.…",
// "firebase:…"). Remove those on every start so no copy lingers on shared
// computers. Only those: today's settings also start with "godview." (a
// dismissed prompt, saved photo links…) and must survive a restart.
// all: on sign-out, clear every "godview." setting too, except the key that
// lets a remembered device skip the two-step code next time.
async function clearLegacyCaches(all = false) {
  try {
    const dbs = (await indexedDB.databases?.()) ?? [];
    dbs.filter((d) => d.name?.startsWith("firestore/")).forEach((d) => indexedDB.deleteDatabase(d.name));
    Object.keys(localStorage)
      .filter((k) => k.startsWith("godview.sync.") || k.startsWith("firebase:") || (all && k.startsWith("godview.") && !k.startsWith("godview.device.")))
      .forEach((k) => localStorage.removeItem(k));
  } catch {
    // Storage blocked; nothing to clear.
  }
}

// For staff in more than one school: which one to open (this device only).
const SCHOOL_KEY = "gv-school";
const chosenSchool = () => {
  try {
    return localStorage.getItem(SCHOOL_KEY);
  } catch {
    return null;
  }
};

// Opens another of this person's schools: remembered, then a fresh start,
// so nothing from the first school stays on screen.
export function switchSchool(id) {
  try {
    localStorage.setItem(SCHOOL_KEY, id);
  } catch {
    // can't remember it: the reload still opens the first school
  }
  window.location.reload();
}

// This device only: signing out here leaves their other devices signed in.
export const logOut = () => leave("local");

// Owners: every device signs out and asks for the two-step code again.
export async function logOutEverywhere() {
  await forgetDevices();
  await leave("global");
}

async function leave(scope) {
  // This device stops getting the person's notifications (while still
  // signed in, so the database lets us remove it).
  await import("../pwa/push.js").then((p) => p.disablePush()).catch(() => {});
  forgetAccount(sessionUser(localStorage.getItem(SESSION_KEY)));
  await supabase.auth.signOut({ scope });
  await startFresh();
}

// Nothing of the last person's stays on this device (shared computers).
async function startFresh() {
  await globalThis.caches?.delete("godview-photos-v2").catch(() => {});
  // So is everything remembered for speed (lists, photo links).
  await import("../data/cache.js").then((c) => c.clearCache()).catch(() => {});
  try {
    sessionStorage.removeItem("godview.page"); // the page they were on
  } catch {
    // nothing stored
  }
  await clearLegacyCaches(true);
  window.location.assign("/");
}

// Opens another account saved on this device, or with no id puts this one
// aside and shows the accounts to choose from (Add account). Nobody is
// signed out. False if that account has to log in again.
export async function switchAccount(id = null) {
  if (id && !listAccounts().some((a) => a.id === id && a.session)) id = null;
  await withTimeout(import("../pwa/push.js").then((p) => p.releasePush()), 4000).catch(() => {});
  // Let a renewal that's under way finish, so it can't land on top.
  await supabase.auth.stopAutoRefresh();
  await withTimeout(supabase.auth.getSession(), 4000).catch(() => {});
  if (!swapSession(SESSION_KEY, id)) {
    supabase.auth.startAutoRefresh();
    throw new Error("not-switched");
  }
  await startFresh();
}

// An iPhone can stall a request when the home-screen app wakes up: it never
// answers and never fails. Give up after a while so the screen can recover.
const withTimeout = (promise, ms) =>
  Promise.race([promise, new Promise((_, fail) => setTimeout(() => fail(new Error("timed out")), ms))]);

const toUser = (u) => ({
  email: u.email,
  displayName: u.user_metadata?.full_name || u.user_metadata?.name || "",
  photoURL: u.user_metadata?.avatar_url || u.user_metadata?.picture || "",
});

// Shown to someone signed in who isn't a member of any school yet:
// 1) the school's join code, 2) their details, then the request is sent and
// they finish it while they wait (FinishRequest).
function RequestAccess({ user, onSchool, onSent }) {
  const [step, setStep] = useState("code");
  const [code, setCode] = useState("");
  const [school, setSchool] = useState(null); // { school_name, session_name, classes }
  const [form, setForm] = useState({
    fullName: user.displayName || "",
    designation: "",
    phone: "",
    subjects: "",
    note: "",
    photoPath: "",
    policyAgreed: false,
  });
  const [photo, setPhoto] = useState({ preview: "", busy: false, error: "" });
  // The details come in three short screens: photo, about you, then the
  // school's policy (if it has one). Documents come next, while they wait,
  // and classes from the dashboard once the owner has approved access.
  const [part, setPart] = useState(0);

  async function pickPhoto(e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setPhoto({ preview: URL.createObjectURL(file), busy: true, error: "" });
    try {
      const photoPath = await saveJoinPhoto(file);
      setForm((f) => ({ ...f, photoPath }));
      setPhoto((p) => ({ ...p, busy: false }));
    } catch (err) {
      console.error("[join-photo]", err);
      setForm((f) => ({ ...f, photoPath: "" }));
      setPhoto({ preview: "", busy: false, error: "Couldn’t save that photo. Try another one." });
    }
  }
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });

  async function findSchool(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      const found = await lookupJoinCode(code);
      if (!found) setError("That code didn’t match a school. Check it with your school office.");
      else {
        setSchool(found);
        onSchool(found);
        setStep("details");
      }
    } catch {
      setError("Couldn’t check the code. Please try again.");
    } finally {
      setBusy(false);
    }
  }

  const hasPolicy = Boolean(school?.staff_policy?.trim());
  const partOk = [
    Boolean(form.photoPath) && !photo.busy,
    Boolean(form.fullName.trim() && form.designation.trim()),
    !hasPolicy || form.policyAgreed,
  ];
  const last = partOk.length - 1;

  async function submit(e) {
    e.preventDefault();
    if (part < last) {
      if (partOk[part]) (setPart(part + 1), setError(""));
      return;
    }
    setBusy(true);
    setError("");
    if (!form.photoPath) {
      setBusy(false);
      return setError("Add a photo of yourself so the school can recognise you.");
    }
    try {
      await requestAccess(code, form);
      await onSent();
    } catch (err) {
      const msg = err?.message ?? "";
      setError(
        /photo/i.test(msg)
          ? "Add a photo of yourself so the school can recognise you."
          : /policy/i.test(msg)
          ? "Agree to the school policy first."
          : "Couldn’t send the request. Please try again."
      );
    } finally {
      setBusy(false);
    }
  }

  if (step === "code") {
    return (
      <form className="request-form" onSubmit={findSchool}>
        <h1>Join your school</h1>
        <p className="muted">
          {user.email} isn’t part of a school on Godview yet. Enter the join code from your school office.
        </p>
        <label>
          <span>School join code</span>
          <input
            className="code-input"
            value={code}
            onChange={(e) => setCode(e.target.value.toUpperCase())}
            placeholder="e.g. MAV-7K2Q-9XPD"
            autoComplete="off"
            spellCheck={false}
            required
          />
        </label>
        {error && <p className="field-error">{error}</p>}
        <button className="btn btn-primary btn-block" disabled={busy || code.replace(/[^a-z0-9]/gi, "").length < 8}>
          {busy ? "Checking…" : "Continue"}
        </button>
        <button type="button" className="btn btn-secondary btn-block" onClick={logOut}>
          Use a different account
        </button>
      </form>
    );
  }

  return (
    <form className="request-form request-form-wide" onSubmit={submit}>
      <h1>{school.school_name}</h1>
      <StepBar steps={["Photo", "About you", "Policy"]} step={part} onPick={setPart} canPick={(i) => partOk.slice(0, i).every(Boolean)} />

      {part === 0 && (
        <div className="join-photo join-photo-big">
          <label className={`join-photo-pick${form.photoPath ? " is-set" : ""}`}>
            {photo.preview ? <img src={photo.preview} alt="Your photo" /> : <Icon name="camera" size={30} />}
            <input type="file" accept="image/*" onChange={pickPhoto} hidden />
          </label>
          <span className="row-sub">
            {photo.busy ? "Saving…" : form.photoPath ? "Looks good. Tap it to change." : "A clear photo of your face, so staff and parents recognise you."}
          </span>
          {photo.error && <span className="field-error">{photo.error}</span>}
        </div>
      )}

      {part === 1 && (
        <>
          <label>
            <span>Full name *</span>
            <input value={form.fullName} onChange={set("fullName")} required maxLength={120} autoComplete="name" autoFocus />
          </label>
          <DesignationField value={form.designation} onChange={(designation) => setForm((f) => ({ ...f, designation }))} />
          <label>
            <span>Phone</span>
            <input type="tel" value={form.phone} onChange={set("phone")} maxLength={20} autoComplete="tel" />
          </label>
          <label>
            <span>Subjects you teach</span>
            <input value={form.subjects} onChange={set("subjects")} maxLength={200} placeholder="e.g. Maths, EVS" />
          </label>
        </>
      )}

      {part === 2 && (
        <div className="field-block">
          {hasPolicy ? (
            <>
              <span className="field-label">{school.school_name}’s staff policy</span>
              <p className="policy-text">{school.staff_policy}</p>
              <label className="checkbox checkbox-inline">
                <input type="checkbox" checked={form.policyAgreed} onChange={(e) => setForm({ ...form, policyAgreed: e.target.checked })} />
                <span>I’ve read and agree to this policy.</span>
              </label>
            </>
          ) : (
            <p className="row-sub">{school.school_name} hasn’t set a staff policy yet. Nothing to agree to here, tap Next.</p>
          )}
          <label>
            <span>Note for the owner</span>
            <input value={form.note} onChange={set("note")} maxLength={500} placeholder="Optional" />
          </label>
        </div>
      )}

      {error && <p className="field-error">{error}</p>}
      <button className="btn btn-primary btn-block" disabled={busy || !partOk[part]}>
        {part < last ? "Next" : busy ? "Sending…" : "Send request"}
      </button>
      <button type="button" className="btn btn-secondary btn-block" onClick={() => (part > 0 ? setPart(part - 1) : setStep("code"))}>
        Back
      </button>
    </form>
  );
}

const when = (iso) => new Date(iso).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });

// For someone signed in without access: their latest request's status, or
// the join form if they haven't asked (or want to ask again / update it).
function JoinStatus({ requests: loaded = [], user, onSchool }) {
  const [requests, setRequests] = useState(loaded);
  const latest = requests[0];
  const [joining, setJoining] = useState(!latest || latest.status === "approved");
  const [editing, setEditing] = useState(false); // back from the waiting screen

  useEffect(() => {
    if (!joining && latest) onSchool(latest);
  }, [joining, latest, onSchool]);

  // Just sent: on to the waiting screen. If the request isn't there (the
  // code was changed, or they're already in), look again from the start.
  async function sent() {
    const rows = await myAccessRequests();
    if (rows[0]?.status !== "pending") return window.location.reload();
    setRequests(rows);
    setJoining(false);
  }

  if (joining) return <RequestAccess user={user} onSchool={onSchool} onSent={sent} />;

  const again = () => {
    onSchool(null);
    setJoining(true);
  };
  if (latest.status === "pending" && requestComplete(latest) && !editing) {
    return <WaitingScreen request={latest} user={user} onAnswer={(rows) => (rows.length ? setRequests(rows) : window.location.reload())} onEdit={() => setEditing(true)} onSwitch={() => switchAccount()} onSignOut={logOut} />;
  }
  if (latest.status === "pending") {
    return <FinishRequest request={latest} onChange={(d) => setRequests((all) => [{ ...all[0], ...d }, ...all.slice(1)])} onDone={() => setEditing(false)} onEdit={again} onSwitch={() => switchAccount()} onSignOut={logOut} />;
  }
  return (
    <div className="request-form">
      <h1>Request not approved</h1>
      <p className="muted">
        {latest.school_name} didn’t approve your request{latest.decided_at ? ` on ${when(latest.decided_at)}` : ""}. Check with the school office, then you can ask again.
      </p>
      <button className="btn btn-primary btn-block" onClick={again}>
        Request again
      </button>
      <button className="btn btn-secondary btn-block" onClick={logOut}>
        Sign out
      </button>
    </div>
  );
}

export default function AuthGate({ children }) {
  const [state, setState] = useState({ status: "loading" });
  const [error, setError] = useState("");
  const [joinSchool, setJoinSchool] = useState(null); // school found by join code
  const [parentLogin, setParentLogin] = useState(() => window.location.pathname.startsWith("/parent"));
  const showParentLogin = (on) => {
    setParentLogin(on);
    window.history.replaceState(null, "", on ? "/parent" : "/");
  };

  // After the two-step code: look again (the same person, now at aal2).
  const recheck = useRef(() => {});

  useEffect(() => {
    clearLegacyCaches();
    let current = null;

    async function resolve(session) {
      const u = session?.user;
      if (!u) return setState({ status: "signed-out" });
      if (current === u.id) return; // token refreshes re-fire this
      // Someone else signed in over them: start clean.
      if (current) return window.location.assign("/");
      current = u.id;
      noteAccount(u);
      // Parents sign in with a phone number and no email.
      if (u.phone && !u.email) return setState({ status: "parent", phone: u.phone });
      setState({ status: "checking" });
      try {
        // Two-step login: their code, or (owners, Godview admins) set it up.
        const step = await withTimeout(twoStepState(), 10000);
        if (step !== "ok") return setState({ status: "two-step", mode: step });
        // One quiet retry before asking the person to try again
        const load = () => withTimeout(listMemberships(u.email), 10000);
        const [memberships, admin] = await Promise.all([load().catch(load), isGodviewAdmin().catch(() => false)]);
        // Godview admins: /admin, or straight there if they're in no school.
        if (admin && (window.location.pathname.startsWith("/admin") || !memberships.length)) {
          return setState({ status: "admin", user: toUser(u), schools: memberships });
        }
        if (window.location.pathname.startsWith("/admin")) window.history.replaceState(null, "", "/");
        if (!memberships.length) {
          const requests = await myAccessRequests().catch(() => []);
          return setState({ status: "denied", user: toUser(u), requests });
        }
        // Someone in more than one school opens the one they last chose.
        const { school, role } = memberships.find((m) => m.school.id === chosenSchool()) ?? memberships[0];
        setState({ status: "member", user: toUser(u), school, role, schools: memberships, admin });
      } catch {
        current = null;
        setState({ status: "stuck" });
      }
    }

    recheck.current = async () => {
      current = null;
      const { data } = await supabase.auth.getSession();
      resolve(data.session);
    };

    const { data } = supabase.auth.onAuthStateChange((_event, session) => {
      if (!session) current = null;
      // Defer: Supabase must not be called from inside this callback.
      setTimeout(() => resolve(session), 0);
    });
    // Another tab switched account: this one follows, so it never shows one
    // person's page with another's sign-in.
    const follow = (e) => {
      if (e.key === SESSION_KEY && current && sessionUser(e.newValue) !== current) window.location.assign("/");
    };
    window.addEventListener("storage", follow);
    return () => {
      data.subscription.unsubscribe();
      window.removeEventListener("storage", follow);
    };
  }, []);

  // hint: the Google account to start with (logging in again)
  async function signIn(hint) {
    setError("");
    const { error: err } = await supabase.auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: window.location.origin, queryParams: typeof hint === "string" ? { login_hint: hint } : { prompt: "select_account" } },
    });
    if (err) setError("Sign-in failed. Please try again.");
  }

  if (state.status === "member") {
    const setSchool = (school) => setState((s) => ({ ...s, school }));
    return (
      <AuthContext.Provider key={state.school.id} value={{ user: state.user, school: state.school, role: state.role, schools: state.schools, godviewAdmin: state.admin, setSchool }}>
        {children}
      </AuthContext.Provider>
    );
  }

  if (state.status === "two-step") {
    return <TwoStep mode={state.mode} onDone={() => recheck.current()} onSignOut={logOut} />;
  }

  if (state.status === "admin") {
    return (
      <Suspense fallback={<main className="auth-screen" aria-busy="true" />}>
        <AdminSchools user={state.user} inSchool={state.schools.length > 0} />
      </Suspense>
    );
  }

  if (state.status === "parent") {
    return (
      <Suspense fallback={<main data-clarity-mask="True" className="auth-screen" aria-busy="true" />}>
        <ParentApp phone={state.phone} />
      </Suspense>
    );
  }

  // Visitors (and anyone signed out) get the public landing page, or the
  // parent sign-in (godview.in/parent or the landing page's Parent login).
  if (state.status === "signed-out") {
    if (parentLogin) return <ParentSignIn onBack={() => showParentLogin(false)} />;
    if (listAccounts().length > 0) return <ChooseAccount onOpen={switchAccount} onStaff={signIn} onParent={() => showParentLogin(true)} error={error} />;
    // Opened from the home screen: an app sign-in, not the marketing page.
    if (isStandalone()) return <AppWelcome onStaff={signIn} onParent={() => showParentLogin(true)} error={error} />;
    return (
      <Suspense fallback={<main className="auth-screen" aria-busy="true" />}>
        <Landing onLogin={signIn} onParentLogin={() => showParentLogin(true)} error={error} />
      </Suspense>
    );
  }

  // Signed-in session still resolving: a quiet screen rather than a flash of
  // the landing page.
  if (state.status === "loading") {
    return <main data-clarity-mask="True" className="auth-screen" aria-busy="true" />;
  }

  return (
    <main data-clarity-mask="True" className="auth-screen">
      <div className="auth-card">
        <div className="auth-brand">
          <LogoMark size={44} />
          {joinSchool?.logo_path && (
            <>
              <span className="logo-x" aria-hidden="true">×</span>
              <img className="auth-brand-school" src={logoUrl(joinSchool.logo_path)} alt={joinSchool.school_name} />
            </>
          )}
        </div>
        {state.status === "checking" ? (
          <p className="muted">Checking access…</p>
        ) : state.status === "stuck" ? (
          <>
            <p className="muted">Couldn’t reach Godview. Check your internet and try again.</p>
            <button className="btn btn-primary btn-block" onClick={() => window.location.reload()}>
              Try again
            </button>
            <button className="btn btn-secondary btn-block" onClick={logOut}>
              Sign out
            </button>
          </>
        ) : (
          <JoinStatus requests={state.requests} user={state.user} onSchool={setJoinSchool} />
        )}
      </div>
    </main>
  );
}

// First screen of the installed app for someone signed out.
function AppWelcome({ onStaff, onParent, error }) {
  return (
    <main data-clarity-mask="True" className="auth-screen app-welcome">
      <div className="auth-card">
        <span className="app-welcome-mark">
          <LogoMark size={44} />
        </span>
        <h1>Welcome to Godview</h1>
        <p className="muted">Your school, in your pocket.</p>
        {parentLoginLive && (
          <button className="btn btn-primary btn-block app-welcome-btn" onClick={onParent}>
            <Icon name="phone" />
            I’m a parent
          </button>
        )}
        <button className={`btn btn-block app-welcome-btn ${parentLoginLive ? "btn-secondary" : "btn-primary"}`} onClick={onStaff}>
          {parentLoginLive ? "School staff: log in with Google" : "Log in with Google"}
        </button>
        {error && <p className="field-error">{error}</p>}
      </div>
    </main>
  );
}
