import { useState } from "react";
import { supabase } from "../supabase.js";
import { forgetAccount, listAccounts } from "../data/accounts.js";
import { parentLoginLive } from "../pwa/install.js";
import JoinPage, { GoogleG } from "./JoinPage.jsx";
import Icon from "./Icon.jsx";

export function Face({ account }) {
  return (
    <span className="account-face" aria-hidden="true">
      {account.photo ? <img src={account.photo} alt="" referrerPolicy="no-referrer" /> : account.kind === "parent" ? <Icon name="phone" size={16} /> : account.name[0]?.toUpperCase()}
    </span>
  );
}

// Signed out with accounts saved on this device (or adding another one):
// open one of them, or log in to a new one.
export default function ChooseAccount({ onOpen, onStaff, onParent, error }) {
  const [accounts, setAccounts] = useState(listAccounts);
  const [busy, setBusy] = useState(false);

  async function open(a) {
    if (!a.session) return a.kind === "parent" ? onParent() : onStaff(a.sub);
    setBusy(true);
    await onOpen(a.id).catch(() => setBusy(false));
  }

  function remove(a) {
    // Signed out for good, not just hidden (best effort)
    if (a.session) supabase.auth.admin.signOut(a.session.access_token, "local").catch(() => {});
    forgetAccount(a.id);
    const left = listAccounts();
    if (!left.length) return window.location.assign("/");
    setAccounts(left);
  }

  return (
    <JoinPage art="door" title="Choose an account">
      <ul className="account-list">
        {accounts.map((a) => (
          <li key={a.id}>
            <button type="button" className="account-row" onClick={() => open(a)} disabled={busy}>
              <Face account={a} />
              <span className="menu-item-text">
                {a.name}
                <span className="menu-item-sub">{a.session ? a.sub : "Log in again"}</span>
              </span>
            </button>
            <button type="button" className="account-remove" aria-label={`Remove ${a.name} from this device`} title="Remove from this device" onClick={() => remove(a)}>
              <Icon name="x" size={14} />
            </button>
          </li>
        ))}
      </ul>
      <span className="choose-or">Add another</span>
      <button className="btn btn-secondary btn-block" onClick={() => onStaff()}>
        <GoogleG /> School staff
      </button>
      {parentLoginLive && (
        <button className="btn btn-secondary btn-block" onClick={onParent}>
          <Icon name="phone" size={18} /> Parent
        </button>
      )}
      {error && <p className="field-error">{error}</p>}
    </JoinPage>
  );
}
