import Empty from "./Empty.jsx";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  adminAddOwner,
  adminAiSet,
  adminAiStaff,
  adminWa,
  adminWaSet,
  adminArchiveSchool,
  adminCreateSchool,
  adminDeleteSchool,
  adminRemoveOwner,
  adminSchools,
  adminUpdateSchool,
  adminUploadLogo,
  adminUploadHero,
  adminClearHero,
  heroUrl,
  logoUrl,
} from "../data/api.js";
import { AI_ROLES, monthly } from "../data/aiEmployee.js";
import { logOut } from "./AuthGate.jsx";
import { LogoMark } from "./Logo.jsx";
import Icon from "./Icon.jsx";

// Godview admins (/admin): every school on Godview. Add one with its first
// owner, edit its name, web name, plan, logo and owners, archive it (hidden
// from its staff, data kept), or delete it when it has no students or
// payments.

const PLANS = [
  ["free", "Free"],
  ["pro", "Pro"],
  ["premium", "Premium"],
];
const n = (v) => Number(v ?? 0).toLocaleString("en-IN");
const slugify = (s) =>
  s
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 40);

// The academic year running today: April to March.
function thisSession(today = new Date()) {
  const y = today.getMonth() >= 3 ? today.getFullYear() : today.getFullYear() - 1;
  return { session: `${y}-${String((y + 1) % 100).padStart(2, "0")}`, starts_on: `${y}-04-01`, ends_on: `${y + 1}-03-31` };
}

function why(e, fallback) {
  const m = e?.message ?? "";
  if (e?.code === "23505") return "That web name is taken. Try another.";
  if (e?.code === "23514" && /slug/.test(m)) return "Web name: 2 to 40 lowercase letters, numbers or dashes.";
  if (e?.code === "23514" && /name/.test(m)) return "Name: 2 to 120 characters.";
  if (e?.code === "42501") return "Only Godview admins can do this.";
  if (["22023", "23503", "23514", "P0002"].includes(e?.code) && m) return m;
  return fallback;
}

function Mark({ school, size = 44 }) {
  return school.logo_path ? (
    <span className="gva-mark" style={{ width: size, height: size }}>
      <img src={logoUrl(school.logo_path)} alt="" />
    </span>
  ) : (
    <span className="gva-mark gva-mark-empty" style={{ width: size, height: size }}>
      {(school.short_name || school.name).slice(0, 2).toUpperCase()}
    </span>
  );
}

export default function AdminSchools({ user, inSchool }) {
  const [schools, setSchools] = useState(null);
  const [error, setError] = useState("");
  const [query, setQuery] = useState("");
  const [adding, setAdding] = useState(false);
  const [open, setOpen] = useState(null); // school id being edited
  const [hired, setHired] = useState([]); // AI staff asked for or at work, every school

  const load = useCallback(() => {
    adminAiStaff().then(setHired, () => {});
    return adminSchools().then(
        (rows) => (setSchools(rows), setError("")),
        (e) => setError(why(e, "Couldn’t load schools. Check your connection."))
      );
  }, []);
  useEffect(() => {
    load();
  }, [load]);

  const shown = useMemo(() => {
    const q = query.trim().toLowerCase();
    return (schools ?? []).filter((s) => !q || [s.name, s.short_name, s.slug, s.city, ...(s.owners ?? [])].some((v) => v?.toLowerCase().includes(q)));
  }, [schools, query]);
  const live = (schools ?? []).filter((s) => !s.archived_at);
  const archived = (schools ?? []).length - live.length;
  const editing = schools?.find((s) => s.id === open);

  return (
    <main className="gva" data-clarity-mask="True">
      <header className="gva-top">
        <span className="gva-brand">
          <LogoMark size={30} />
          <span>Godview admin</span>
        </span>
        <span className="gva-top-right">
          {inSchool && (
            <a className="btn btn-secondary btn-sm" href="/" aria-label="My school">
              <Icon name="arrowLeft" /> <span className="gva-btn-text">My school</span>
            </a>
          )}
          <button className="btn btn-secondary btn-sm" onClick={logOut} title={user?.email} aria-label="Sign out">
            <Icon name="logout" /> <span className="gva-btn-text">Sign out</span>
          </button>
        </span>
      </header>

      <section className="gva-body">
        <div className="gva-head">
          <div>
            <h1>Schools</h1>
            {schools && (
              <p className="row-sub">
                {n(live.length)} {live.length === 1 ? "school" : "schools"} · {n(live.reduce((a, s) => a + Number(s.students), 0))} students
                {archived > 0 && ` · ${archived} archived`}
              </p>
            )}
          </div>
          <button className="btn btn-primary" onClick={() => setAdding(true)}>
            <Icon name="plus" /> Add school
          </button>
        </div>

        {(schools?.length ?? 0) > 6 && (
          <label className="search gva-search">
            <Icon name="search" />
            <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search schools or owners" aria-label="Search schools" />
          </label>
        )}

        <HireRequests asked={hired.filter((h) => h.status === "asked")} onChanged={load} />

        {error && <p className="field-error">{error}</p>}
        {!schools && !error && <div className="gva-list gva-skeleton" aria-busy="true" />}

        {schools && (
          <div className="gva-list">
            {shown.map((s) => (
              <button key={s.id} className={`gva-row${s.archived_at ? " is-archived" : ""}`} onClick={() => setOpen(s.id)}>
                <Mark school={s} />
                <span className="gva-row-main">
                  <span className="gva-row-name">
                    {s.name}
                    {s.plan !== "free" && <span className="tag">{PLANS.find(([k]) => k === s.plan)?.[1] ?? s.plan}</span>}
                    {s.archived_at && <span className="tag gva-tag-muted">Archived</span>}
                  </span>
                  <span className="row-sub">{[s.slug, s.city, s.owners?.[0] && `Owner ${s.owners[0]}${s.owners.length > 1 ? ` +${s.owners.length - 1}` : ""}`].filter(Boolean).join(" · ")}</span>
                </span>
                <span className="gva-stat">
                  <strong>{n(s.students)}</strong>
                  <span>students</span>
                </span>
                <span className="gva-stat gva-stat-staff">
                  <strong>{n(s.staff)}</strong>
                  <span>staff</span>
                </span>
                <Icon name="chevronRight" size={16} />
              </button>
            ))}
            {shown.length === 0 && <Empty about={query ? "matches" : "school"} title={query ? "No matches" : "No schools yet"} />}
          </div>
        )}
      </section>

      {adding && (
        <AddSchool
          taken={(schools ?? []).map((s) => s.slug)}
          onClose={() => setAdding(false)}
          onAdded={async (id) => {
            setAdding(false);
            await load();
            setOpen(id);
          }}
        />
      )}
      {editing && <EditSchool school={editing} hired={hired.filter((h) => h.school_id === editing.id)} onClose={() => setOpen(null)} onChanged={load} onDeleted={() => (setOpen(null), load())} />}
    </main>
  );
}

// Owners asking to hire AI staff: once they have paid, switch them on.
function HireRequests({ asked, onChanged }) {
  const [busy, setBusy] = useState("");
  const [error, setError] = useState("");
  if (!asked.length) return null;
  async function set(h, on) {
    setBusy(h.school_id + h.role);
    setError("");
    try {
      await adminAiSet(h.school_id, h.role, on);
      await onChanged();
    } catch (e) {
      setError(why(e, "Couldn’t save. Check your connection and try again."));
    } finally {
      setBusy("");
    }
  }
  return (
    <section className="gva-list gva-asked" aria-label="Hire requests">
      {asked.map((h) => (
        <div key={h.school_id + h.role} className="gva-row">
          <span className="gva-row-main">
            <span className="gva-row-name">
              {h.school}: AI {h.title}, {monthly(h.price)}
            </span>
            <span className="row-sub">
              {[h.asked_by, new Date(h.asked_at).toLocaleDateString("en-IN", { day: "numeric", month: "short" }), h.plan !== "premium" && "Not on Premium"].filter(Boolean).join(" · ")}
            </span>
          </span>
          <button className="btn btn-secondary btn-sm" disabled={!!busy} onClick={() => set(h, false)}>
            Decline
          </button>
          <button className="btn btn-primary btn-sm" disabled={!!busy} onClick={() => set(h, true)}>
            {busy === h.school_id + h.role ? "Starting…" : "Paid, start"}
          </button>
        </div>
      ))}
      {error && <p className="field-error">{error}</p>}
    </section>
  );
}

// The school's WhatsApp number, by the two ids Meta gives it (docs/whatsapp.md)
function WhatsApp({ school, busy, run }) {
  const [now, setNow] = useState(undefined);
  const [form, setForm] = useState({ id: "", account: "", number: "" });
  const load = useCallback(() => adminWa().then((r) => setNow(r.find((n) => n.school_id === school.id) ?? null), () => {}), [school.id]);
  useEffect(() => {
    load();
  }, [load]);
  // Meta takes a few seconds
  useEffect(() => {
    if (now?.state !== "new") return;
    const timer = setInterval(load, 3000);
    return () => clearInterval(timer);
  }, [now?.state, load]);
  if (now === undefined) return null;
  const set = (what, on, said) => run("wa", () => adminWaSet(school.id, what, on).then(load), said);
  const good = /^\d{5,30}$/.test(form.id) && /^\d{5,30}$/.test(form.account) && form.number.replace(/\D/g, "").length >= 10;
  return (
    <>
      <h3>WhatsApp</h3>
      {now ? (
        <ul className="gva-owners">
          <li>
            <span>
              {now.number}
              <span className="row-sub"> {now.state === "new" ? "Connecting…" : now.state === "error" ? now.problem : [`${now.approved} of ${now.templates} reminders approved`, now.problem].filter(Boolean).join(" · ")}</span>
            </span>
            {now.state === "error" && (
              <button type="button" className="btn btn-secondary btn-sm" disabled={!!busy} onClick={() => set(now, true, "Trying again")}>
                Try again
              </button>
            )}
            <button type="button" className="btn btn-secondary btn-sm" disabled={!!busy} onClick={() => set(now, false, "WhatsApp stopped")}>
              Stop
            </button>
          </li>
        </ul>
      ) : (
        <form
          className="form-grid"
          onSubmit={(e) => {
            e.preventDefault();
            set(form, true, "Connecting the number");
          }}
        >
          {[["number", "Number", "tel"], ["id", "Phone number ID", "numeric"], ["account", "WhatsApp account ID", "numeric"]].map(([k, label, mode]) => (
            <label key={k}>
              <span>{label}</span>
              <input value={form[k]} inputMode={mode} onChange={(e) => setForm({ ...form, [k]: e.target.value.trim() })} maxLength={30} autoComplete="off" />
            </label>
          ))}
          <span className="gva-save">
            <button className="btn btn-primary btn-sm" disabled={!!busy || !good}>
              {busy === "wa" ? "Saving…" : "Connect"}
            </button>
          </span>
        </form>
      )}
    </>
  );
}

function useEscape(onClose, busy) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && !busy && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, busy]);
}

function AddSchool({ taken, onClose, onAdded }) {
  const year = thisSession();
  const [form, setForm] = useState({ name: "", short_name: "", slug: "", owner: "", plan: "free" });
  const [slugTouched, setSlugTouched] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEscape(onClose, busy);

  const set = (k) => (e) => {
    const v = e.target.value;
    setForm((f) => {
      const next = { ...f, [k]: v };
      if (!slugTouched && (k === "name" || k === "short_name")) next.slug = slugify(next.short_name || next.name);
      return next;
    });
  };
  const slugTaken = taken.includes(form.slug);
  const ready = form.name.trim().length >= 2 && /^[a-z0-9-]{2,40}$/.test(form.slug) && !slugTaken && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(form.owner.trim());

  async function save(e) {
    e.preventDefault();
    if (!ready || busy) return;
    setBusy(true);
    setError("");
    try {
      onAdded(await adminCreateSchool({ ...form, ...year }));
    } catch (err) {
      setError(why(err, "Couldn’t add the school. Check your connection and try again."));
      setBusy(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={() => !busy && onClose()}>
      <form className="modal gva-modal" role="dialog" aria-modal="true" aria-label="Add school" onClick={(e) => e.stopPropagation()} onSubmit={save}>
        <div className="modal-header">
          <h2>Add a school</h2>
          <button type="button" className="btn-icon" onClick={onClose} aria-label="Close" disabled={busy}>
            <Icon name="x" size={18} />
          </button>
        </div>
        <div className="modal-body">
          <div className="form-grid">
            <label className="span-2">
              <span>School name</span>
              <input value={form.name} onChange={set("name")} placeholder="Tejas Public School" autoFocus maxLength={120} />
            </label>
            <label>
              <span>Short name</span>
              <input value={form.short_name} onChange={set("short_name")} placeholder="Tejas" maxLength={40} />
            </label>
            <label>
              <span>Web name</span>
              <input
                value={form.slug}
                onChange={(e) => (setSlugTouched(true), setForm({ ...form, slug: slugify(e.target.value) }))}
                placeholder="tejas"
                aria-invalid={slugTaken || undefined}
              />
              {slugTaken && <em className="field-error gva-inline-error">Taken</em>}
            </label>
            <label className="span-2">
              <span>Owner’s email</span>
              <input type="email" value={form.owner} onChange={set("owner")} placeholder="owner@school.in" autoComplete="off" />
            </label>
            <label>
              <span>Plan</span>
              <select value={form.plan} onChange={set("plan")}>
                {PLANS.map(([k, label]) => (
                  <option key={k} value={k}>
                    {label}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <p className="row-sub gva-note">Starts in session {year.session} with the usual classes and fee plans. The owner signs in with this Google account.</p>
          {error && <p className="field-error">{error}</p>}
        </div>
        <footer className="modal-footer">
          <button type="button" className="btn btn-secondary" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button className="btn btn-primary" disabled={!ready || busy}>
            {busy ? "Adding…" : "Add school"}
          </button>
        </footer>
      </form>
    </div>
  );
}

function EditSchool({ school, hired, onClose, onChanged, onDeleted }) {
  const initial = { name: school.name, short_name: school.short_name ?? "", slug: school.slug, plan: school.plan };
  const [form, setForm] = useState(initial);
  const [busy, setBusy] = useState(""); // what's saving
  const [error, setError] = useState("");
  const [note, setNote] = useState("");
  const [owner, setOwner] = useState("");
  const [confirm, setConfirm] = useState("");
  const file = useRef(null);
  const film = useRef(null);
  useEscape(onClose, !!busy);

  const dirty = Object.keys(initial).some((k) => form[k] !== initial[k]);
  const empty = Number(school.students) === 0 && Number(school.payments) === 0;

  async function run(what, fn, done) {
    setBusy(what);
    setError("");
    setNote("");
    try {
      await fn();
      await onChanged();
      if (done) setNote(done);
    } catch (e) {
      setError(why(e, "Couldn’t save. Check your connection and try again."));
    } finally {
      setBusy("");
    }
  }

  return (
    <div className="modal-backdrop" onClick={() => !busy && onClose()}>
      <section className="modal modal-lg gva-modal" role="dialog" aria-modal="true" aria-label={school.name} onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <span className="gva-edit-title">
            <Mark school={school} size={40} />
            <span>
              <h2>{school.name}</h2>
              <span className="row-sub">
                {n(school.students)} students · {n(school.staff)} staff · {school.session ?? "No session"} · Join code {school.join_code}
              </span>
            </span>
          </span>
          <button className="btn-icon" onClick={onClose} aria-label="Close" disabled={!!busy}>
            <Icon name="x" size={18} />
          </button>
        </div>

        <div className="modal-body gva-edit">
          <form
            onSubmit={(e) => {
              e.preventDefault();
              if (dirty) run("details", () => adminUpdateSchool(school.id, form), "Saved");
            }}
          >
            <h3>Details</h3>
            <div className="form-grid">
              <label className="span-2">
                <span>School name</span>
                <input value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} maxLength={120} />
              </label>
              <label>
                <span>Short name</span>
                <input value={form.short_name} onChange={(e) => setForm({ ...form, short_name: e.target.value })} maxLength={40} />
              </label>
              <label>
                <span>Web name</span>
                <input value={form.slug} onChange={(e) => setForm({ ...form, slug: slugify(e.target.value) })} />
              </label>
              <label>
                <span>Plan</span>
                <select value={form.plan} onChange={(e) => setForm({ ...form, plan: e.target.value })}>
                  {PLANS.map(([k, label]) => (
                    <option key={k} value={k}>
                      {label}
                    </option>
                  ))}
                </select>
              </label>
              <span className="gva-save">
                {dirty && (
                  <button className="btn btn-primary btn-sm" disabled={!!busy}>
                    {busy === "details" ? "Saving…" : "Save"}
                  </button>
                )}
              </span>
            </div>
          </form>

          <h3>Logo</h3>
          <div className="logo-box">
            {school.logo_path ? <img src={logoUrl(school.logo_path)} alt={`${school.name} logo`} /> : <span className="row-sub">No logo</span>}
            <input
              ref={file}
              type="file"
              accept="image/*"
              hidden
              onChange={(e) => {
                const f = e.target.files?.[0];
                e.target.value = "";
                if (f) run("logo", () => adminUploadLogo(school, f), "Logo updated");
              }}
            />
            <div className="logo-actions">
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => file.current.click()} disabled={!!busy}>
                <Icon name="upload" />
                {busy === "logo" ? "Uploading…" : school.logo_path ? "Replace" : "Upload logo"}
              </button>
            </div>
          </div>

          <h3>Home film</h3>
          <div className="gva-hero">
            {school.hero_video_path ? (
              <video key={school.hero_video_path} src={heroUrl(school.hero_video_path)} poster={heroUrl(school.hero_poster_path)} muted loop autoPlay playsInline />
            ) : (
              <span className="gva-hero-empty row-sub">Godview’s built-in film</span>
            )}
            <input
              ref={film}
              type="file"
              accept="video/mp4"
              hidden
              onChange={(e) => {
                const f = e.target.files?.[0];
                e.target.value = "";
                if (f) run("film", () => adminUploadHero(school, f), "Film updated. Phones show it the next time Home opens.");
              }}
            />
            <div className="logo-actions">
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => film.current.click()} disabled={!!busy}>
                <Icon name="upload" />
                {busy === "film" ? "Uploading…" : school.hero_video_path ? "Replace" : "Upload video"}
              </button>
              {school.hero_video_path && (
                <button type="button" className="btn btn-secondary btn-sm" onClick={() => run("film-off", () => adminClearHero(school), "Back to the built-in film")} disabled={!!busy}>
                  {busy === "film-off" ? "Removing…" : "Use built-in"}
                </button>
              )}
              <span className="row-sub">MP4, up to 20 MB. Plays on Home in the phone app.</span>
            </div>
          </div>

          <h3>AI staff{hired.some((h) => h.status === "working") && ` · ${monthly(hired.filter((h) => h.status === "working").reduce((a, h) => a + h.price, 0))}`}</h3>
          <ul className="gva-owners">
            {Object.entries(AI_ROLES).map(([role, { title }]) => {
              const h = hired.find((x) => x.role === role);
              const on = h?.status === "working";
              return (
                <li key={role}>
                  <span>
                    {title}
                    {h && <span className="row-sub"> {[h.name, monthly(h.price), !on && "asked"].filter(Boolean).join(" · ")}</span>}
                  </span>
                  <button className="btn btn-secondary btn-sm" disabled={!!busy} onClick={() => run(`ai-${role}`, () => adminAiSet(school.id, role, !on), on ? `${title} stopped` : `${title} started`)}>
                    {busy === `ai-${role}` ? "Saving…" : on ? "Stop" : "Start"}
                  </button>
                </li>
              );
            })}
          </ul>
          {form.plan !== "premium" && <p className="row-sub gva-note">They only work on the Premium plan.</p>}

          <WhatsApp school={school} busy={busy} run={run} />

          <h3>Owners</h3>
          <ul className="gva-owners">
            {(school.owners ?? []).map((email) => (
              <li key={email}>
                <span>{email}</span>
                {school.owners.length > 1 && (
                  <button className="icon-btn-sm" aria-label={`Remove ${email}`} title="Remove owner" disabled={!!busy} onClick={() => run("owner", () => adminRemoveOwner(school.id, email), "Owner removed")}>
                    <Icon name="x" size={15} />
                  </button>
                )}
              </li>
            ))}
          </ul>
          <form
            className="gva-add-owner"
            onSubmit={(e) => {
              e.preventDefault();
              if (owner.trim()) run("owner", () => adminAddOwner(school.id, owner).then(() => setOwner("")), "Owner added");
            }}
          >
            <input type="email" value={owner} onChange={(e) => setOwner(e.target.value)} placeholder="Add an owner by email" aria-label="Owner’s email" />
            <button className="btn btn-secondary btn-sm" disabled={!owner.trim() || !!busy}>
              <Icon name="plus" /> Add
            </button>
          </form>

          <h3>{school.archived_at ? "Archived" : "Remove"}</h3>
          <div className="gva-danger">
            <p className="row-sub">
              {school.archived_at
                ? `Archived ${new Date(school.archived_at).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" })}. Its staff can’t open it; everything is kept.`
                : "Archiving hides the school from its staff. Everything is kept, and it can be restored."}
            </p>
            <button className="btn btn-secondary btn-sm" disabled={!!busy} onClick={() => run("archive", () => adminArchiveSchool(school.id, !school.archived_at), school.archived_at ? "Restored" : "Archived")}>
              {busy === "archive" ? "Saving…" : school.archived_at ? "Restore" : "Archive"}
            </button>
          </div>
          {empty ? (
            <div className="gva-danger">
              <p className="row-sub">
                No students or payments, so it can be deleted for good. Type <strong>{school.slug}</strong> to confirm.
              </p>
              <span className="gva-delete">
                <input value={confirm} onChange={(e) => setConfirm(e.target.value)} placeholder={school.slug} aria-label="Type the web name to confirm" />
                <button
                  className="btn btn-danger btn-sm"
                  disabled={confirm.trim() !== school.slug || !!busy}
                  onClick={async () => {
                    setBusy("delete");
                    setError("");
                    try {
                      await adminDeleteSchool(school.id, confirm);
                      onDeleted();
                    } catch (e) {
                      setError(why(e, "Couldn’t delete. Check your connection and try again."));
                      setBusy("");
                    }
                  }}
                >
                  <Icon name="trash" /> {busy === "delete" ? "Deleting…" : "Delete"}
                </button>
              </span>
            </div>
          ) : (
            <p className="row-sub gva-note">With students or payments on record, a school can be archived but not deleted.</p>
          )}

          {error && <p className="field-error">{error}</p>}
          {note && !error && <p className="gva-saved">{note}</p>}
        </div>
      </section>
    </div>
  );
}
