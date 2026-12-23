import { useState } from "react";
import { SESSION_KEY } from "../supabase.js";
import { otherAccounts, sessionUser } from "../data/accounts.js";
import { switchAccount } from "./AuthGate.jsx";
import { Face } from "./ChooseAccount.jsx";
import Icon from "./Icon.jsx";

// In the account menu (staff and parents): the other accounts on this
// device, one tap to open, and Add account. Nobody is signed out.
export default function AccountSwitcher() {
  const [accounts] = useState(() => otherAccounts(sessionUser(localStorage.getItem(SESSION_KEY))));
  const [state, setState] = useState(""); // "" | busy | failed
  const go = (id) => {
    setState("busy");
    switchAccount(id).catch(() => setState("failed"));
  };
  return (
    <div className="menu-accounts" role="group" aria-label="Switch account">
      {accounts.map((a) => (
        <button key={a.id} role="menuitem" className="menu-item" disabled={state === "busy"} onClick={() => go(a.id)}>
          <Face account={a} />
          <span className="menu-item-text">
            {a.name}
            <span className="menu-item-sub">{a.session ? a.sub : "Log in again"}</span>
          </span>
        </button>
      ))}
      <button role="menuitem" className="menu-item" disabled={state === "busy"} onClick={() => go()}>
        <Icon name="plus" />
        {state === "failed" ? "Couldn’t switch. Try again" : "Add account"}
      </button>
    </div>
  );
}
