import { useCallback, useState } from "react";
import { logOut, logOutEverywhere, switchSchool, useAuth } from "./AuthGate.jsx";
import { useDismiss } from "./useDismiss.js";
import Icon from "./Icon.jsx";
import AccountSwitcher from "./AccountSwitcher.jsx";
import { HapticsMenuItem, NotifyMenuItem } from "./Notify.jsx";
import { ACCENTS, schoolAccent, setMyAccent, setSchoolAccentNow, useAccent } from "../data/accent.js";
import { setThemeColor } from "../data/api.js";

export default function AccountMenu({ onSettings, onProfile }) {
  const { user, school, role, schools = [], godviewAdmin } = useAuth();
  const ROLE = { owner: "Owner", admin: "Admin", principal: "Principal", accountant: "Accountant", academic_head: "Academic head", receptionist: "Receptionist", teacher: "Teacher" };
  const [open, setOpen] = useState(false);
  const [leaving, setLeaving] = useState(""); // signing out of all devices: "" | "sure" | "busy" | "failed"
  const ref = useDismiss(open, useCallback(() => setOpen(false), []));
  const initial = (user?.displayName || user?.email || "?")[0].toUpperCase();

  return (
    <div className="popover-anchor" ref={ref}>
      <button className="avatar-btn" aria-label="Account" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
        {user?.photoURL ? <img src={user.photoURL} alt="" referrerPolicy="no-referrer" /> : initial}
      </button>
      {open && (
        <div className="menu menu-right" role="menu">
          {/* Their name at the top opens My profile */}
          <button
            role="menuitem"
            className="menu-header menu-header-link"
            onClick={() => {
              setOpen(false);
              onProfile?.();
            }}
            disabled={!onProfile}
          >
            {user?.displayName && <span className="menu-title">{user.displayName}</span>}
            <span className="menu-subtitle">{user?.email}</span>
            <span className="menu-subtitle">
              {ROLE[role]} · {school?.name}
            </span>
            {onProfile && (
              <span className="menu-header-cta">
                My profile <Icon name="chevronRight" size={12} />
              </span>
            )}
          </button>
          {/* In more than one school: switch to another */}
          {schools
            .filter((m) => m.school.id !== school?.id)
            .map((m) => (
              <button key={m.school.id} role="menuitem" className="menu-item" onClick={() => switchSchool(m.school.id)}>
                <Icon name="home" />
                <span className="menu-item-text">
                  Switch to {m.school.short_name || m.school.name}
                  <span className="menu-item-sub">{ROLE[m.role]}</span>
                </span>
              </button>
            ))}
          {onSettings && (
            <button
              role="menuitem"
              className="menu-item"
              onClick={() => {
                setOpen(false);
                onSettings();
              }}
            >
              <Icon name="settings" />
              School settings
            </button>
          )}
          {godviewAdmin && (
            <button role="menuitem" className="menu-item" onClick={() => window.location.assign("/admin")}>
              <Icon name="lock" />
              Godview admin
            </button>
          )}
          <ColourPicker owner={role === "owner"} school={school} />
          <NotifyMenuItem />
          <HapticsMenuItem />
          <AccountSwitcher />
          <button role="menuitem" className="menu-item" onClick={logOut}>
            <Icon name="logout" />
            Sign out
          </button>
          {role === "owner" && (
            <button
              role="menuitem"
              className="menu-item"
              disabled={leaving === "busy"}
              onClick={() => {
                if (leaving !== "sure") return setLeaving("sure");
                setLeaving("busy");
                logOutEverywhere().catch(() => setLeaving("failed"));
              }}
            >
              <Icon name="lock" />
              {{ sure: "Tap again to confirm", busy: "Signing out…", failed: "Couldn’t do that. Try again" }[leaving] ?? "Sign out of all devices"}
            </button>
          )}
        </div>
      )}
    </div>
  );
}

// Buttons, links and Home's main card take this colour. Owners pick it for
// the whole school; anyone else for themselves, on this device.
function ColourPicker({ owner, school }) {
  const { setSchool } = useAuth();
  const current = useAccent();
  const [saving, setSaving] = useState(false);
  const pick = async (key) => {
    if (key === current || saving) return;
    if (!owner) return setMyAccent(key);
    const was = schoolAccent().key;
    setSchoolAccentNow(key);
    setSaving(true);
    try {
      await setThemeColor(school.id, key);
      setSchool?.({ ...school, theme_color: key });
    } catch {
      setSchoolAccentNow(was);
    }
    setSaving(false);
  };
  return (
    <div className="menu-colours" role="group" aria-label={owner ? "School colour" : "App colour"}>
      <span className="menu-colours-label">{owner ? "School colour" : `App colour · ${schoolAccent().name} is your school's`}</span>
      <div className="menu-colours-row">
        {ACCENTS.map((a) => (
          <button
            key={a.key}
            type="button"
            className={`menu-colour${a.key === current ? " is-on" : ""}`}
            style={{ "--c": a.main, "--c2": a.deep }}
            aria-label={a.name}
            aria-pressed={a.key === current}
            title={a.name}
            onClick={() => pick(a.key)}
          />
        ))}
      </div>
    </div>
  );
}
