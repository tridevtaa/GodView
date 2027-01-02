import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import Logo from "./Logo.jsx";
import GlassPill from "./GlassPill.jsx";
import AccountMenu from "./AccountMenu.jsx";
import DemiFace from "./DemiFace.jsx";
import { TeamFace } from "./EmployeeFace.jsx";
import Icon from "./Icon.jsx";
import { SCREEN_PIC, picUrl } from "../data/icons.js";
import { SECTION_LABEL } from "../data/screens.js";

const ICONS = { home: "home", students: "scholar", academics: "academics", planner: "calendar", fees: "rupee", requests: "plane", employees: "teacher", "ai-employee": "sparkle", transport: "bus" };

const useMedia = (query) => {
  const [on, setOn] = useState(() => window.matchMedia(query).matches);
  useEffect(() => {
    const list = window.matchMedia(query);
    const change = () => setOn(list.matches);
    change();
    list.addEventListener("change", change);
    return () => list.removeEventListener("change", change);
  }, [query]);
  return on;
};

// sections: [[value, label, badgeCount?], …], already filtered by role.
// The header holds the school, the session and the account. Everything
// else is in a glass bar at the bottom.
// Computers: one floating row, search then every section then the + (plus). The
// open section's screens sit above it, and pausing on another section shows
// that one's there instead, so any screen is one click away (menus: App.jsx).
// Phones: barKeys in the bar, then More (every other screen, directly; screens:
// data/screens.js), with search or the section's screens floating above it.
// onSettings: School settings (owners and admins), from the account menu.
// session: the session picker, shown beside the logo.
// onAsk: opens Demi (Premium), a row in More on phones. There Demi also looks in
// on Home (DemiPeek.jsx); on computers Demi waits in the corner (DemiLaunch.jsx).
export default function TopBar({ mode, onMode, sections, barKeys, screens, menus, subNav = true, onSettings, onProfile, session, search, plus, onAsk }) {
  const [more, setMore] = useState(false);
  const wide = useMedia("(min-width: 761px)");
  const canHover = useMedia("(hover: hover) and (min-width: 761px)");
  // Computers: the section being pointed at, whose screens show meanwhile
  const [peek, setPeek] = useState(null);
  const timer = useRef(0);
  const point = (value, ms) => {
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setPeek(value), ms);
  };
  useEffect(() => () => clearTimeout(timer.current), []);
  useEffect(() => (clearTimeout(timer.current), setPeek(null)), [mode]);

  const bar = sections.filter(([v]) => barKeys.includes(v));
  const rest = sections.filter(([v]) => !barKeys.includes(v));
  const inMore = rest.some(([v]) => v === mode);
  const at = inMore ? bar.length : bar.findIndex(([v]) => v === mode);
  const waiting = rest.reduce((n, [, , count]) => n + (count || 0), 0);
  const tab = ([value, label, count]) => (
    <button key={value} className={mode === value ? "active" : ""} aria-current={mode === value ? "page" : undefined} aria-label={label} onMouseEnter={() => wide && canHover && point(value, peek ? 60 : 140)} onClick={() => onMode(value)}>
      <Icon name={ICONS[value] ?? "file"} size={23} className="tab-icon" weight={mode === value ? "fill" : "regular"} />
      <span className="tab-label">{label}</span>
      {count > 0 && <span className="seg-count">{count > 99 ? "99+" : count}</span>}
    </button>
  );
  // On to search or the +, the other section's screens go; on them, they stay
  const over = (e) => {
    if (e.target.closest(".gsearch, .fab")) peek ? point(null, 90) : clearTimeout(timer.current);
    else if (e.target.closest(".sub-nav")) clearTimeout(timer.current);
  };
  // Inbox has its filters on its page, and Home is one screen
  const screensOf = (v) => (v && v !== "home" && v !== "requests" && menus[v]?.big.length > 1 ? menus[v].big : null);
  const above = screensOf(peek) ?? (peek || !subNav ? null : screensOf(mode));
  return (
    <>
      <header className="topbar">
        <div className="topbar-inner">
          <span className="topbar-left">
            <Logo />
            {session}
          </span>
          <span className="topbar-right">
            <AccountMenu onSettings={onSettings} onProfile={onProfile} />
          </span>
        </div>
      </header>
      {wide && (
        <div className="dock">
          <div className={`dock-in${peek ? " is-peek" : ""}`} onMouseLeave={() => point(null, 260)} onMouseOver={over}>
            {sections.length > 1 && above && <SubNav key={peek ?? mode} links={above} counts under={sections.findIndex(([v]) => v === (peek ?? mode))} />}
            <div className="dock-row">
              {search}
              {sections.length > 1 && (
                <nav className="dock-tabs" aria-label="Section" style={{ "--n": sections.length }}>
                  <GlassPill index={sections.findIndex(([v]) => v === mode)} count={sections.length} />
                  {sections.map(tab)}
                </nav>
              )}
              {plus}
            </div>
          </div>
        </div>
      )}
      {!wide && sections.length > 1 && (
        <nav className="tabbar" aria-label="Section">
          <GlassPill index={at} count={bar.length + 1} />
          {bar.map(tab)}
          <button className={inMore ? "active" : ""} aria-haspopup="dialog" aria-label="More" onClick={() => setMore(true)}>
            <Icon name="grid" size={23} className="tab-icon" weight={inMore ? "fill" : "regular"} />
            <span className="tab-label">More</span>
            {waiting > 0 && <span className="seg-count">{waiting > 99 ? "99+" : waiting}</span>}
          </button>
        </nav>
      )}
      {!wide && subNav && mode !== "home" && menus[mode]?.big.length > 1 && <SubNav links={menus[mode].big} />}
      {/* Phones: search floats above the bar, results opening upwards */}
      {!wide && sections.length > 1 && search}
      {more && (
        <MoreSheet
          screens={screens.filter((s) => s.section && !barKeys.includes(s.section))}
          onPick={(key) => {
            setMore(false);
            onMode(key);
          }}
          onAsk={onAsk && (() => (setMore(false), onAsk()))}
          onClose={() => setMore(false)}
        />
      )}
    </>
  );
}

// Above the bar, the section's screens. The current one is kept in view when
// they scroll. Computers: counts, how many wait on each; under, which of the
// bar's buttons it's centred over (as far as the window's edges allow).
function SubNav({ links, counts, under }) {
  const row = useRef(null);
  const nav = useRef(null);
  useLayoutEffect(() => {
    if (under === undefined) return;
    const el = nav.current;
    const dock = el.closest(".dock"); // as wide as the page
    const button = dock.querySelectorAll(".dock-tabs > button")[under];
    const place = () => {
      if (!button) return;
      const d = dock.getBoundingClientRect();
      const b = button.getBoundingClientRect();
      const room = Math.max(0, d.width / 2 - el.offsetWidth / 2 - 12);
      el.style.left = `${Math.max(-room, Math.min(room, b.left + b.width / 2 - d.left - d.width / 2))}px`;
    };
    place();
    const watch = new ResizeObserver(place);
    [el, button, dock].forEach((x) => x && watch.observe(x));
    return () => watch.disconnect();
  }, [under]);
  const [cut, setCut] = useState(false); // more to the right: it fades out
  const check = () => row.current && setCut(row.current.scrollLeft + row.current.clientWidth < row.current.scrollWidth - 2);
  const current = links.findIndex(([, , o]) => o?.current);
  useEffect(() => {
    row.current?.querySelector(".is-current")?.scrollIntoView({ inline: "center", block: "nearest" });
    check();
  }, [current, links.length]);
  return (
    <nav className="sub-nav" aria-label="In this section" ref={nav}>
      <div className="sub-nav-row">
        <div className={`sub-nav-scroll no-swipe${cut ? " is-cut" : ""}`} ref={row} onScroll={check}>
          {links.map(([text, go, o]) => (
            <button key={text} type="button" className={o?.current ? "is-current" : ""} aria-current={o?.current ? "page" : undefined} onClick={go}>
              {text}
              {counts && o?.count > 0 && <span className="seg-count">{o.count > 99 ? "99+" : o.count}</span>}
            </button>
          ))}
        </div>
      </div>
    </nav>
  );
}

// Phones: every screen that isn't in the bottom bar, one tap away.
const MORE_TONE = {
  attendance: "green",
  homework: "teal",
  syllabus: "indigo",
  marks: "violet",
  calendar: "pink",
  datesheet: "amber",
  timetable: "violet",
  notices: "orange",
  employees: "indigo",
  "org-chart": "teal",
  access: "amber",
  transport: "orange",
  collection: "green",
  "class-report": "teal",
  "dues-report": "pink",
  structure: "amber",
};

function MoreSheet({ screens, onPick, onAsk, onClose }) {
  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && onClose();
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [onClose]);
  const her = screens.find((s) => s.key === "ai-employee");
  const places = screens.filter((s) => s !== her);
  const groups = [...new Set(places.map((s) => s.section))];
  return createPortal(
    <div className="more-back" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <section className="more-sheet" role="dialog" aria-modal="true" aria-label="More">
        {her && (
          <button type="button" className="more-her" onClick={() => onPick(her.key)}>
            <TeamFace />
            <span>
              <b>{her.label}</b>
            </span>
            <Icon name="chevronRight" size={18} />
          </button>
        )}
        {onAsk && (
          <button type="button" className="more-her" onClick={onAsk}>
            <span className="more-demi">
              <DemiFace />
            </span>
            <span>
              <b>Ask Demi</b>
            </span>
            <Icon name="chevronRight" size={18} />
          </button>
        )}
        {groups.map((g) => (
          <div key={g} className="more-group">
            <h3>{SECTION_LABEL[g]}</h3>
            <div className="more-grid">
              {places
                .filter((s) => s.section === g)
                .map((s) => (
                  <button key={s.key} type="button" className="more-item" onClick={() => onPick(s.key)}>
                    {SCREEN_PIC[s.key] ? (
                      <span className="more-icon is-pic">
                        <img src={picUrl(SCREEN_PIC[s.key])} alt="" width="48" height="48" decoding="async" />
                      </span>
                    ) : (
                      <span className={`more-icon t-${MORE_TONE[s.key] ?? "indigo"}`}>
                        <Icon name={s.icon} size={24} weight="fill" />
                      </span>
                    )}
                    <span>{s.label}</span>
                    {s.count > 0 && <span className="seg-count">{s.count}</span>}
                  </button>
                ))}
            </div>
          </div>
        ))}
      </section>
    </div>,
    document.body
  );
}
