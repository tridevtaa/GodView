import Empty from "./Empty.jsx";
import { useCallback, useEffect, useState } from "react";
import { addGuardian, listGuardians, loginCodeText, parentLoginCodes, removeGuardianLink } from "../data/api.js";
import Icon, { WhatsAppLogo } from "./Icon.jsx";
import Loader from "./Loader.jsx";

const RELATIONS = { father: "Father", mother: "Mother", guardian: "Guardian" };
const show = (phone) => phone.replace(/^\+91(\d{5})(\d{5})$/, "+91 $1 $2");

// Parents who can see this student in the parent app (they sign in with
// these mobile numbers). Owners/admins manage the links. Shown inside the
// student's Details, under Family.
export default function StudentParents({ person, canEdit }) {
  const [adding, setAdding] = useState(false);
  const [links, setLinks] = useState(null);
  const [form, setForm] = useState({ phone: "", name: "", relation: "guardian" });
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [confirm, setConfirm] = useState(null);
  const [codes, setCodes] = useState({}); // phone -> a login code just made, to send

  const load = useCallback(async () => {
    try {
      setLinks(await listGuardians(person.id));
    } catch {
      setError("Couldn’t load parents.");
    }
  }, [person.id]);

  useEffect(() => {
    load();
  }, [load]);

  async function add(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      await addGuardian(person.id, form);
      setForm({ phone: "", name: "", relation: "guardian" });
      setAdding(false);
      await load();
    } catch (err) {
      setError(/10-digit/.test(err?.message ?? "") ? "Enter a 10-digit Indian mobile number." : "Couldn’t add that parent.");
    } finally {
      setBusy(false);
    }
  }

  async function remove(guardianId) {
    try {
      await removeGuardianLink(guardianId, person.id);
      setConfirm(null);
      await load();
    } catch {
      setError("Couldn’t remove that link.");
    }
  }

  // A one-time app login code for this parent, sent from this person's
  // WhatsApp. The code is shown only now; a new one replaces it.
  async function makeCode(phone) {
    setError("");
    try {
      const [row] = await parentLoginCodes([person.id], phone);
      if (!row) throw new Error("none");
      setCodes((c) => ({ ...c, [phone]: row.code }));
    } catch {
      setError("Couldn’t make a login code.");
    }
  }

  return (
    <div className="parents-view">
      <div className="parents-head">
        <h4 title="These numbers sign in to the Godview parent app">Parent app</h4>
        {canEdit && !adding && (
          <button type="button" className="icon-btn-sm" onClick={() => setAdding(true)} aria-label="Add a parent number" title="Add a parent number">
            <Icon name="plus" size={16} />
          </button>
        )}
      </div>
      {links === null ? (
        <Loader block />
      ) : links.length === 0 ? (
        <Empty small about="callback" title="No numbers yet" />
      ) : (
        <ul className="parent-list">
          {links.map((l) => (
            <li key={l.guardian.id}>
              <div>
                <a href={`tel:${l.guardian.phone}`}>
                  <Icon name="phone" size={14} /> {show(l.guardian.phone)}
                </a>
                <span className="row-sub">
                  {[l.guardian.name, RELATIONS[l.relation]].filter(Boolean).join(" · ")}
                </span>
                {canEdit &&
                  (codes[l.guardian.phone] ? (
                    <a
                      className="link-btn parent-code"
                      href={`https://wa.me/${l.guardian.phone.replace(/\D/g, "")}?text=${encodeURIComponent(loginCodeText(codes[l.guardian.phone]))}`}
                      target="_blank"
                      rel="noreferrer"
                    >
                      <WhatsAppLogo size={14} /> Send code {codes[l.guardian.phone]}
                    </a>
                  ) : (
                    <button type="button" className="link-btn parent-code" onClick={() => makeCode(l.guardian.phone)} title="A one-time code to log in to the parent app">
                      App login code
                    </button>
                  ))}
              </div>
              {canEdit &&
                (confirm === l.guardian.id ? (
                  <span className="cancel-confirm">
                    <span className="row-sub">Remove access?</span>
                    <button className="link-btn link-danger" onClick={() => remove(l.guardian.id)}>
                      Remove
                    </button>
                    <button className="link-btn" onClick={() => setConfirm(null)}>
                      Keep
                    </button>
                  </span>
                ) : (
                  <button className="icon-btn-sm" onClick={() => setConfirm(l.guardian.id)} aria-label="Remove this number" title="Remove this number">
                    <Icon name="x" size={15} />
                  </button>
                ))}
            </li>
          ))}
        </ul>
      )}
      {canEdit && adding && (
        <form className="parent-add" onSubmit={add}>
          <input
            className="input"
            type="tel"
            placeholder="Mobile number"
            value={form.phone}
            onChange={(e) => setForm({ ...form, phone: e.target.value })}
            required
            autoFocus
          />
          <input className="input" placeholder="Name (optional)" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} />
          <select className="select" value={form.relation} onChange={(e) => setForm({ ...form, relation: e.target.value })}>
            {Object.entries(RELATIONS).map(([k, v]) => (
              <option key={k} value={k}>
                {v}
              </option>
            ))}
          </select>
          <button type="button" className="btn btn-secondary btn-sm" onClick={() => setAdding(false)}>
            Cancel
          </button>
          <button className="btn btn-primary btn-sm" disabled={busy}>
            Add
          </button>
        </form>
      )}
      {error && <p className="field-error">{error}</p>}
    </div>
  );
}
