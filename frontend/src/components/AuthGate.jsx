import { Suspense, createContext, lazy, useContext, useEffect, useRef, useState } from "react";
import { SESSION_KEY, supabase } from "../supabase.js";
import { forgetAccount, listAccounts, noteAccount, sessionUser, swapSession } from "../data/accounts.js";
import { forgetDevices, isGodviewAdmin, listMemberships, myAccessRequests, twoStepState } from "../data/api.js";
import ParentSignIn from "./ParentSignIn.jsx";
import TwoStep from "./TwoStep.jsx";
import ChooseAccount from "./ChooseAccount.jsx";
import JoinSchool from "./JoinSchool.jsx";
import JoinPage, { GoogleG, JoinAccount, SchoolPass } from "./JoinPage.jsx";
import FinishRequest from "./FinishRequest.jsx";
import WaitingScreen from "./WaitingScreen.jsx";
import { requestComplete } from "../data/joinRequest.js";
import Icon from "./Icon.jsx";
import { isStandalone, parentLoginLive } from "../pwa/install.js";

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
export function AccountExit() {
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  async function exit(action) {
    setBusy(true);
    setFailed(false);
    try {
      await action();
    } catch {
      setFailed(true);
      setBusy(false);
    }
  }
  return (
    <div className="account-exit">
      {failed && <p role="alert">Couldn’t change accounts. Try again.</p>}
      <button type="button" className="btn btn-secondary btn-block" disabled={busy} onClick={() => exit(switchAccount)}>Switch account</button>
      <button type="button" className="join-text-btn" disabled={busy} onClick={() => exit(logOut)}>Sign out and go back</button>
    </div>
  );
}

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
  await withTimeout(import("../pwa/push.js").then((p) => p.disablePush()), 4000).catch(() => {});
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

const when = (iso) => new Date(iso).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });

// For someone signed in without access: their latest request's status, or
// the join form if they haven't asked (or want to ask again / update it).
function JoinStatus({ requests: loaded = [], user }) {
  const [requests, setRequests] = useState(loaded);
  const latest = requests[0];
  const [joining, setJoining] = useState(!latest || latest.status === "approved");
  const [editing, setEditing] = useState(false); // back from the waiting screen

  // Just sent: on to the waiting screen. If the request isn't there (the
  // code was changed, or they're already in), look again from the start.
  async function sent() {
    const rows = await myAccessRequests();
    if (rows[0]?.status !== "pending") return window.location.reload();
    setRequests(rows);
    setJoining(false);
  }

  if (joining) return <JoinSchool user={user} onSent={sent} onSwitch={() => switchAccount()} onSignOut={logOut} />;

  const again = () => setJoining(true);
  const answered = (rows) => (rows.length ? setRequests(rows) : window.location.reload());
  if (latest.status === "pending" && requestComplete(latest) && !editing) {
    return <WaitingScreen request={latest} user={user} onAnswer={answered} onEdit={() => setEditing(true)} onSwitch={() => switchAccount()} onSignOut={logOut} />;
  }
  if (latest.status === "pending") {
    return <FinishRequest request={latest} user={user} onAnswer={answered} onChange={(d) => setRequests((all) => [{ ...all[0], ...d }, ...all.slice(1)])} onDone={() => setEditing(false)} onEdit={again} onSwitch={() => switchAccount()} onSignOut={logOut} />;
  }
  return (
    <JoinPage
      pass={<SchoolPass name={latest.school_name} caption={user.email} picture="paper-plane" />}
      title="Request not approved"
      text={`Check with the school office before asking again.${latest.decided_at ? ` Reviewed on ${when(latest.decided_at)}.` : ""}`}
      account={<JoinAccount email={user.email} actions={[["Switch account", () => switchAccount().catch(() => {})], ["Sign out", logOut]]} />}
    >
      <button className="btn btn-primary btn-block" onClick={again}>
        Ask again <Icon name="arrowRight" size={19} />
      </button>
    </JoinPage>
  );
}

export default function AuthGate({ children }) {
  const [state, setState] = useState({ status: "loading" });
  const [error, setError] = useState("");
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
      setState({ status: "checking", user: toUser(u) });
      try {
        // Two-step login: their code, or (owners, Godview admins) set it up.
        const step = await withTimeout(twoStepState(), 10000);
        if (current !== u.id) return;
        if (step !== "ok") return setState({ status: "two-step", mode: step });
        // One quiet retry before asking the person to try again
        const load = () => withTimeout(listMemberships(u.email), 10000);
        const [memberships, admin] = await Promise.all([load().catch(load), isGodviewAdmin().catch(() => false)]);
        if (current !== u.id) return;
        // Godview admins: /admin, or straight there if they're in no school.
        if (admin && (window.location.pathname.startsWith("/admin") || !memberships.length)) {
          return setState({ status: "admin", user: toUser(u), schools: memberships });
        }
        if (window.location.pathname.startsWith("/admin")) window.history.replaceState(null, "", "/");
        if (!memberships.length) {
          const requests = await myAccessRequests().catch(() => []);
          if (current !== u.id) return;
          return setState({ status: "denied", user: toUser(u), requests });
        }
        // Someone in more than one school opens the one they last chose.
        const { school, role } = memberships.find((m) => m.school.id === chosenSchool()) ?? memberships[0];
        setState({ status: "member", user: toUser(u), school, role, schools: memberships, admin });
      } catch {
        if (current !== u.id) return;
        current = null;
        setState({ status: "stuck", user: toUser(u) });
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

  if (state.status === "checking") return (
    <JoinPage
      pass={<SchoolPass name={state.user.displayName} caption={state.user.email} checking />}
      title="Checking access"
      text="Finding your school and permissions…"
    >
      <AccountExit />
    </JoinPage>
  );
  if (state.status === "stuck") {
    return (
      <JoinPage pass={<SchoolPass name={state.user.displayName} caption={state.user.email} picture="telephone" />} title="Couldn’t reach Godview" text="Check your internet and try again.">
        <button className="btn btn-primary btn-block" onClick={() => window.location.reload()}>
          Try again
        </button>
        <AccountExit />
      </JoinPage>
    );
  }
  return <JoinStatus requests={state.requests} user={state.user} />;
}

// First screen of the installed app for someone signed out.
function AppWelcome({ onStaff, onParent, error }) {
  return (
    <JoinPage art="school" title="Your school, in one place">
      {parentLoginLive && (
        <button className="btn btn-primary btn-block" onClick={onParent}>
          I’m a parent <Icon name="arrowRight" size={19} />
        </button>
      )}
      <button className={`btn btn-block ${parentLoginLive ? "btn-secondary" : "btn-primary"}`} onClick={() => onStaff()}>
        <GoogleG /> Staff sign in or sign up
      </button>
      {error && <p className="field-error">{error}</p>}
    </JoinPage>
  );
}
