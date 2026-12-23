// The accounts signed in on this device, so people can switch between them
// without signing out (like Instagram). Supabase keeps one session at a time
// under SESSION_KEY; the others wait here with theirs. The open account's
// entry has no session of its own: Supabase renews that one as it goes, so
// a copy here would go stale. An entry left without one (it ran out, or was
// signed out elsewhere) asks them to log in again.

const KEY = "gv-accounts";
const MAX = 6;

const read = (key) => {
  try {
    return JSON.parse(localStorage.getItem(key));
  } catch {
    return null;
  }
};
const write = (list) => {
  try {
    localStorage.setItem(KEY, JSON.stringify(list.slice(0, MAX)));
    return true;
  } catch {
    return false; // storage full or blocked
  }
};

export const listAccounts = () => {
  const list = read(KEY);
  return Array.isArray(list) ? list.filter((a) => a?.id) : [];
};
export const otherAccounts = (id) => listAccounts().filter((a) => a.id !== id);

export function describe(user) {
  const meta = user.user_metadata ?? {};
  if (!user.email) {
    const n = String(user.phone ?? "").replace(/\D/g, "").slice(-10);
    return { id: user.id, kind: "parent", name: `${n.slice(0, 5)} ${n.slice(5)}`.trim(), sub: "Parent", photo: "" };
  }
  return { id: user.id, kind: "staff", name: meta.full_name || meta.name || user.email, sub: user.email, photo: meta.avatar_url || meta.picture || "" };
}

// Signed in: this account is the open one.
export function noteAccount(user) {
  write([{ ...describe(user), session: null }, ...otherAccounts(user.id)]);
}

export function forgetAccount(id) {
  const rest = otherAccounts(id);
  if (rest.length) return write(rest);
  try {
    localStorage.removeItem(KEY);
  } catch {
    // nothing stored
  }
}

// Puts the open session aside and, with toId, opens that account's instead.
// False when there's nothing saved to open (or no room to save): the open
// session is left as it was.
export function swapSession(sessionKey, toId = null) {
  const now = read(sessionKey);
  const list = listAccounts();
  const target = toId ? list.find((a) => a.id === toId)?.session : null;
  if (toId && !target) return false;
  const next = list.map((a) => (a.id === toId ? { ...a, session: null } : a.id === now?.user?.id ? { ...a, session: now } : a));
  if (now?.user && !next.some((a) => a.id === now.user.id)) next.unshift({ ...describe(now.user), session: now });
  if (!write(next)) return false;
  if (target) localStorage.setItem(sessionKey, JSON.stringify(target));
  else localStorage.removeItem(sessionKey);
  return true;
}

export const sessionUser = (text) => {
  try {
    return JSON.parse(text)?.user?.id ?? null;
  } catch {
    return null;
  }
};
