import Empty from "./Empty.jsx";
import { useCallback, useEffect, useLayoutEffect, useMemo, useState } from "react";
import { useDismiss } from "./useDismiss.js";
import {
  createParentRequest,
  listGrades,
  listResults,
  logoUrl,
  markParentSeen,
  parentUpiClaims,
  parentFamily,
  parentFees,
  childHomework,
  childDatesheet,
  childSyllabus,
  childTimetable,
  parentUnread,
  attendanceMonth,
  setParentPassword,
  parentHasOwnPassword,
  classmatesForParent,
  childRequests,
  familyDues,
  childBusRow,
  childReceipts,
  listAwards,
} from "../data/api.js";
import * as facts from "../data/homeFacts.js";
import * as more from "../data/homeFactsMore.js";
import { METHODS, rupees } from "../data/money.js";
import { AccountExit, logOut, switchAccount } from "./AuthGate.jsx";
import { LogoMark } from "./Logo.jsx";
import JoinPage, { Field, JoinAccount, SchoolPass, maskedPhone } from "./JoinPage.jsx";
import { Photo, tintFor } from "./PersonCard.jsx";
import Receipt from "./Receipt.jsx";
import InstallPrompt from "./InstallPrompt.jsx";
import { HapticsMenuItem, NotifyMenuItem, NotifyPrompt } from "./Notify.jsx";
import { onNotificationOpen, syncPush } from "../pwa/push.js";
import { onFresh } from "../pwa/fresh.js";
import PaymentHistory from "./PaymentHistory.jsx";
import Icon from "./Icon.jsx";
import AccountSwitcher from "./AccountSwitcher.jsx";
import Chat, { useBackToClose } from "./Chat.jsx";
import GlassPill from "./GlassPill.jsx";
import NoticeBoard, { AchievementsStrip, isWin, useImageUrls, useNotices } from "./NoticeBoard.jsx";
import CalendarPage, { ComingUp, useUpcoming } from "./CalendarPage.jsx";
import Ticker from "./Ticker.jsx";
import { PriorityCard, arrangeTiles } from "./Widgets.jsx";
import FactCard from "./FactCard.jsx";
import EditableHome, { useHomeLayout } from "./HomeWidgets.jsx";
import ClassCard, { ClassTeacherBadge, useClassTeachers } from "./ClassCard.jsx";
import { SchoolContactCard } from "./SchoolContact.jsx";
import "./parent.css";
import { useSchoolBranding } from "../pwa/branding.js";
import StudentAwards from "./StudentAwards.jsx";
import UpdatePrompt from "./UpdatePrompt.jsx";
import { useSwipeTabs } from "../pwa/swipeTabs.js";
import { usePageHistory } from "../pwa/pageHistory.js";
import { attendanceRate, familyGrades, parentDestination } from "../data/parentHome.js";
import { saveReport } from "../data/saveReport.js";
import ParentAgenda from "./ParentAgenda.jsx";
import ParentProfile from "./ParentProfile.jsx";
import { followSchoolAccent } from "../data/accent.js";
import { localDay, today } from "../data/dates.js";
import { UpiPay } from "./UpiPay.jsx";

const TABS = [
  ["home", "Home", "home"],
  ["fees", "Fees", "rupee"],
  ["results", "Results", "chart"],
  ["homework", "Homework", "book"],
  ["datesheet", "Datesheet", "exam"],
  ["inbox", "Messages", "plane"],
];
// Local date (India), not UTC: before 5:30 am UTC is still yesterday.
const dateText = (d, opts = { day: "numeric", month: "short", year: "numeric" }) =>
  d ? new Date(d).toLocaleDateString("en-IN", opts) : "";
const showPhone = (p = "") => p.replace(/^\+?91(\d{5})(\d{5})$/, "+91 $1 $2");

// Home for a signed-in parent: their children, and for each one the fees,
// results, notes the school shared, and requests to the school.
export default function ParentApp({ phone }) {
  const [children, setChildren] = useState(null);
  const [attempt, setAttempt] = useState(0);
  const [loadingFamily, setLoadingFamily] = useState(true);
  const [error, setError] = useState("");
  const badgeKey = `parent.badges.${phone}`;
  const [muted, setMuted] = useState(() => {
    try { return new Set(JSON.parse(localStorage.getItem(badgeKey) || "[]")); }
    catch { return new Set(); }
  });
  const [badgeError, setBadgeError] = useState(false);
  function toggleBadge(section) {
    const next = new Set(muted);
    if (next.has(section)) next.delete(section);
    else next.add(section);
    try {
      localStorage.setItem(badgeKey, JSON.stringify([...next]));
      setMuted(next);
      setBadgeError(false);
    } catch { setBadgeError(true); }
  }
  const [target, setTarget] = useState(null);
  const [childId, setChildId] = useState(null);
  // Parents land on Home: everything about the child at a glance.
  const [tab, setTab] = useState("home");
  usePageHistory({ tab }, (p) => setTab(p.tab));
  // A new tab (or child) opens at the top, with the bars back to full size:
  // keeping Home's scroll left a short tab scrolled under the top bar.
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
    document.documentElement.classList.remove("bars-compact");
  }, [tab, childId]);
  const [pwOpen, setPwOpen] = useState(false);
  // First sign-in (on the school's one-time login code): choose a
  // password before anything else. null while checking.
  const [mustSetPw, setMustSetPw] = useState(null);
  useEffect(() => {
    parentHasOwnPassword().then(
      (own) => setMustSetPw(!own),
      () => setMustSetPw(false)
    );
  }, []);
  // "<child>:<section>" -> { unread, seen_at }, from the database.
  const [unread, setUnread] = useState(new Map());
  // When the open section was last seen before this visit, to mark items New.
  const [since, setSince] = useState(null);

  const loadUnread = useCallback(
    () =>
      parentUnread().then(
        (rows) => setUnread(new Map(rows.map((r) => [`${r.student_id}:${r.section}`, { unread: Number(r.unread), seen_at: r.seen_at }]))),
        () => {}
      ),
    []
  );

  // Refresh the dots when the parent comes back to the app or a
  // notification comes in, and every minute.
  useEffect(() => {
    if (!children?.length) return;
    loadUnread();
    const stop = onFresh(loadUnread);
    const t = setInterval(loadUnread, 60000);
    return () => {
      stop();
      clearInterval(t);
    };
  }, [loadUnread, children]);

  useEffect(() => {
    let active = true;
    const fail = () => {
      if (!active) return;
      active = false;
      setError("Couldn’t load your children’s details");
      setLoadingFamily(false);
    };
    const timer = setTimeout(fail, 15000);
    parentFamily()
      .then((kids) => familyGrades(kids, listGrades))
      .then((kids) => {
        if (!active) return;
        clearTimeout(timer);
        setChildren(kids);
        setChildId((id) => (kids.some((k) => k.id === id) ? id : kids[0]?.id ?? null));
        setLoadingFamily(false);
      }, fail);
    return () => { active = false; clearTimeout(timer); };
  }, [attempt]);

  // Notifications: keep this device's subscription current, and open what
  // a tapped notification is about (a conversation, the noticeboard, or a
  // section for the everyday ones: fees, homework, calendar).
  useEffect(() => {
    syncPush().catch(() => {});
    return onNotificationOpen(setTarget);
  }, []);

  useEffect(() => {
    if (!target || !children) return;
    const destination = parentDestination(target, children);
    setTarget(null);
    if (!destination) return;
    if (destination.id) setChildId(destination.id);
    setTab(destination.tab);
  }, [target, children]);

  const child = children?.find((c) => c.id === childId);
  // The browser tab shows the chosen child's school (logo and name).
  useSchoolBranding(child?.school);
  useEffect(() => followSchoolAccent(child?.school?.theme_color), [child?.school?.theme_color]);
  const school = child?.school ?? children?.[0]?.school;
  // New-item counts, shown like the Owner page's red number badges.
  const count = (id, section) => muted.has(section) ? 0 : unread.get(`${id}:${section}`)?.unread ?? 0;
  const childCount = (id) => TABS.reduce((t, [v]) => t + count(id, v), count(id, "notices"));
  const badge = (n, label) =>
    n > 0 && (
      <span className="seg-count" aria-label={`${n} new ${label}`}>
        {n > 99 ? "99+" : n}
      </span>
    );

  // The noticeboard opens from Home, so Home stays lit there.
  const lit = tab === "preferences" || tab === "notices" || tab === "calendar" || tab === "attendance" || tab === "profile" ? "home" : tab;
  // Phones: swipe sideways to the next or previous tab (not in a chat).
  useSwipeTabs(
    TABS.map(([key]) => key),
    lit,
    setTab,
    tab !== "inbox"
  );

  // Opening a section marks it seen; keep the previous time to show "New".
  useEffect(() => {
    if (!childId || tab === "home" || tab === "preferences") return;
    const key = `${childId}:${tab}`;
    setSince(unread.get(key)?.seen_at ?? null);
    if (!unread.has(key)) return; // dots not loaded yet
    if (unread.get(key).unread === 0 && unread.get(key).seen_at) return;
    markParentSeen(childId, tab).then(
      () => setUnread((m) => new Map(m).set(key, { unread: 0, seen_at: new Date().toISOString() })),
      () => {}
    );
  }, [childId, tab, unread.size]); // eslint-disable-line react-hooks/exhaustive-deps

  if (mustSetPw) return <FirstPassword phone={phone} onDone={() => setMustSetPw(false)} />;
  if (!children) return (
    <JoinPage
      pass={<SchoolPass name="Family access" caption={maskedPhone(phone)} checking={loadingFamily} picture={error ? "magnifier" : "backpack"} />}
      title={error || "Opening your family account"}
      text={error ? "Try again or choose another account." : "Checking your school records…"}
    >
      {error && <button className="btn btn-primary btn-block" disabled={loadingFamily} onClick={() => {
        setLoadingFamily(true);
        setAttempt((n) => n + 1);
      }}>{loadingFamily ? "Trying again…" : "Try again"}</button>}
      <AccountExit />
    </JoinPage>
  );
  if (!children.length) return <NotLinked phone={phone} />;

  return (
    <div className="pa" data-clarity-mask="True">
      <header className="pa-top">
        <div className="pa-top-inner">
          <span className="pa-brand">
            {/* Just the school's logo (else its name); Godview only before it loads */}
            {!school ? (
              <LogoMark size={24} />
            ) : school.logo_path ? (
              <img className="pa-school-logo" src={logoUrl(school.logo_path)} alt={school.short_name || school.name} style={{ "--logo-scale": school.logo_scale ?? 1 }} />
            ) : (
              <span className="pa-school-name">{school.short_name || school.name}</span>
            )}
          </span>
          <ParentMenu onPreferences={() => setTab("preferences")} phone={phone} onPassword={() => setPwOpen(true)} onProfile={() => setTab("profile")} />
        </div>
      </header>

      <InstallPrompt />
      <UpdatePrompt />
      <main className="pa-main">
        {pwOpen && <ChangePassword onDone={() => setPwOpen(false)} />}

        {children?.length > 1 && (
          <nav className="pa-kids" aria-label="Your children">
            {children.map((c) => (
              <button key={c.id} aria-pressed={c.id === childId} className={c.id === childId ? "is-on" : ""} onClick={() => setChildId(c.id)}>
                <Photo person={c} className="pa-kid-photo" />
                <span className="pa-kid-label">
                  {children.some((k) => k.id !== c.id && k.name.split(" ")[0] === c.name.split(" ")[0]) ? c.name : c.name.split(" ")[0]}
                  <small>{[c.gradeLabel, c.section].filter(Boolean).join(" · ")}{children.some((k) => k.school_id !== c.school_id) && ` · ${c.school?.short_name || c.school?.name || ""}`}</small>
                </span>
                {c.id !== childId && badge(childCount(c.id), "updates")}
              </button>
            ))}
          </nav>
        )}

        {child && (
          <>
            <ChildHero key={child.id} child={child} onTab={setTab} />

            <nav className="ig-tabs pa-tabs" aria-label="Sections">
              {TABS.map(([v, l, icon]) => (
                <button key={v} className={lit === v ? "is-on" : ""} onClick={() => setTab(v)} aria-current={lit === v ? "page" : undefined}>
                  <span className="pa-tab-icon">
                    <Icon name={icon} size={20} weight={lit === v ? "fill" : "regular"} />
                    {lit !== v && badge(count(child.id, v), l.toLowerCase())}
                  </span>
                  <span>{l}</span>
                </button>
              ))}
            </nav>

            {/* Phones: the same sections in a bottom bar, like the staff app. */}
            <nav className="tabbar" aria-label="Sections">
              <GlassPill index={Math.max(0, TABS.findIndex(([v]) => v === lit))} count={TABS.length} />
              {TABS.map(([v, l, icon]) => (
                <button key={v} className={lit === v ? "active" : ""} aria-current={lit === v ? "page" : undefined} onClick={() => setTab(v)}>
                  <Icon name={icon} size={22} className="tab-icon" weight={lit === v ? "fill" : "regular"} />
                  <span className="tab-label">{l}</span>
                  {lit !== v && count(child.id, v) > 0 && <span className="seg-count">{count(child.id, v) > 99 ? "99+" : count(child.id, v)}</span>}
                </button>
              ))}
            </nav>

            {tab === "preferences" && (
              <section className="pa-card pa-preferences">
                <button type="button" className="link-btn" onClick={() => setTab("home")}>Back to Home</button>
                <h2 className="pa-h2">Notification preferences</h2>
                <NotifyMenuItem settings />
                <h3>Unread badges</h3>
                <p className="row-sub">Choose which counts appear on this device for all your children. Push delivery stays the same.</p>
                {[...TABS.slice(1), ["notices", "Notices"]].map(([key, label]) => (
                  <label key={key}>{label}<input type="checkbox" checked={!muted.has(key)} onChange={() => toggleBadge(key)} /></label>
                ))}
                {badgeError && <p role="alert">Couldn’t save preferences on this device.</p>}
              </section>
            )}
            {tab === "calendar" && (
              <>
                <div className="pa-page-head">
                  <button className="back-btn" onClick={() => setTab("home")} aria-label="Back to Home" title="Back">
                    <Icon name="chevronLeft" size={22} />
                  </button>
                  <h2 className="nb-page-title">
                    <Icon name="calendar" /> Calendar
                  </h2>
                </div>
                <CalendarPage key={child.school_id} schoolId={child.school_id} onOpenNotices={() => setTab("notices")} />
              </>
            )}
            {tab === "profile" && (
              <>
                <div className="pa-page-head">
                  <button className="back-btn" onClick={() => setTab("home")} aria-label="Back to Home" title="Back">
                    <Icon name="chevronLeft" size={22} />
                  </button>
                  <h2 className="nb-page-title">
                    <Icon name="idcard" /> My profile
                  </h2>
                </div>
                <ParentProfile
                  family={children ?? []}
                  onOpenChild={(id) => {
                    setChildId(id);
                    setTab("home");
                  }}
                />
              </>
            )}
            {tab === "attendance" && (
              <>
                <div className="pa-page-head">
                  <button className="back-btn" onClick={() => setTab("home")} aria-label="Back to Home" title="Back">
                    <Icon name="chevronLeft" size={22} />
                  </button>
                  <h2 className="nb-page-title">
                    <Icon name="register" /> Attendance
                  </h2>
                </div>
                <ChildAttendance key={child.id} child={child} />
              </>
            )}
            {tab === "notices" && (
              <>
                <div className="pa-page-head">
                  <button className="back-btn" onClick={() => setTab("home")} aria-label="Back to Home" title="Back">
                    <Icon name="chevronLeft" size={22} />
                  </button>
                  <h2 className="nb-page-title">
                    <Icon name="notice" /> Noticeboard
                  </h2>
                </div>
                <NoticeBoard key={child.school_id} school={school} schoolId={child.school_id} since={since} />
              </>
            )}
            {tab === "home" && <NotifyPrompt text="Get notified about school messages and notices." />}
            {tab === "home" && <ParentHome key={child.id} child={child} family={children} news={(v) => count(child.id, v)} onGo={setTab} />}
            {tab === "home" && <SchoolContactCard school={child.school} />}
            {tab === "fees" && <FeesTab key={child.id} child={child} family={children} onPick={setChildId} since={since} />}
            {tab === "results" && <ResultsTab key={child.id} child={child} since={since} />}
            {tab === "results" && <StudentAwards key={`awards-${child.id}`} studentId={child.id} className="pa-card" />}
            {tab === "homework" && <HomeworkTab key={child.id} child={child} since={since} />}
            {tab === "datesheet" && <DatesheetTab key={child.id} child={child} since={since} />}
            {tab === "inbox" && <MessagesTab key={child.id} child={child} phone={phone} onClose={() => setTab("home")} />}
          </>
        )}
      </main>
    </div>
  );
}

// ----------------------------------------------------------------- home ---

const plural = (k, word) => `${k} ${word}${k === 1 ? "" : "s"}`;

// Home for a parent, like the staff Home: what needs them now (tap to go
// there) and a card per part of the child's school life. Each card fills in
// as its data arrives.
function ParentHome({ child, family, news, onGo }) {
  const [fees, setFees] = useState(null);
  const [upiClaims, setUpiClaims] = useState(null);
  const [previousAttendance, setPreviousAttendance] = useState(null);
  useEffect(() => {
    let active = true;
    if (child.school?.upi_id) parentUpiClaims(child.id).then((rows) => {
      if (active) setUpiClaims(rows);
    }, () => { if (active) setUpiClaims(false); });
    const date = new Date();
    const previous = localDay(new Date(date.getFullYear(), date.getMonth() - 1, 1));
    attendanceMonth(child.id, previous).then((rows) => {
      if (active) setPreviousAttendance(attendanceRate(rows));
    }, () => {});
    return () => { active = false; };
  }, [child.id, child.school?.upi_id]);
  const pendingUpi = (upiClaims || []).filter((row) => row.status === "pending");
  const pendingUpiAmount = pendingUpi.reduce((sum, row) => sum + Number(row.amount), 0);
  const [results, setResults] = useState(null);
  const [homework, setHomework] = useState(null);
  const [attDays, setAttDays] = useState(null);
  const [exams, setExams] = useState(null);
  const [syllabus, setSyllabus] = useState(null);
  // false: it couldn't load
  const [timetable, setTimetable] = useState(null);
  const [requests, setRequests] = useState(null);
  const [allDues, setAllDues] = useState(null);
  const [paidRows, setPaidRows] = useState(null);
  const [bus, setBus] = useState(null);
  const [won, setWon] = useState(null);
  const ids = family.length > 1 ? family.map((c) => c.id).join() : "";
  useEffect(() => {
    if (ids) familyDues(ids.split(",")).then(setAllDues, () => setAllDues(false));
  }, [ids]);
  useEffect(() => {
    parentFees(child.id, child.school_id).then(setFees, () => setFees(false));
    (child.session ? listResults(child.id, child.session.id) : Promise.resolve([])).then(setResults, () => setResults(false));
    childHomework(child.id).then(setHomework, () => setHomework(false));
    attendanceMonth(child.id, today()).then(setAttDays, () => setAttDays(false));
    childDatesheet(child.id).then(setExams, () => setExams(false));
    childTimetable(child.id).then(setTimetable, () => setTimetable(false));
    childRequests(child.id).then(setRequests, () => setRequests(false));
    childReceipts(child.id).then(setPaidRows, () => setPaidRows(false));
    childBusRow(child.id).then((row) => setBus(row ?? {}), () => setBus(false));
    listAwards({ studentId: child.id }).then(setWon, () => setWon(false));
  }, [child.id, child.school_id, child.session]);

  const now = today();
  // Fees
  const open = fees ? fees.dues.filter((d) => Number(d.balance) > 0.009) : [];
  const dueNow = open.filter((d) => !d.due_date || d.due_date <= now);
  const overdue = dueNow.filter((d) => d.due_date && d.due_date < now);
  const dueTotal = dueNow.reduce((t, d) => t + Number(d.balance), 0);
  const next = open.filter((d) => d.due_date && d.due_date > now).sort((a, b) => a.due_date.localeCompare(b.due_date))[0];
  const paid = fees ? fees.payments.filter((p) => p.status === "success").reduce((t, p) => t + Number(p.amount), 0) : 0;
  const openTotal = open.reduce((t, d) => t + Number(d.balance), 0);

  // Latest exam
  const exam = useMemo(() => {
    if (!results || !results.length) return null;
    const m = new Map();
    for (const row of results) m.set(row.exam, [...(m.get(row.exam) ?? []), row]);
    const [name, rows] = [...m].sort(
      (a, b) => Math.max(...b[1].map((x) => Date.parse(x.updated_at) || 0)) - Math.max(...a[1].map((x) => Date.parse(x.updated_at) || 0))
    )[0];
    const scored = rows.filter((x) => x.marks != null && Number(x.max_marks) > 0).map((x) => ({ ...x, pct: (Number(x.marks) / Number(x.max_marks)) * 100 }));
    const got = scored.reduce((t, x) => t + Number(x.marks), 0);
    const max = scored.reduce((t, x) => t + Number(x.max_marks), 0);
    const sorted = [...scored].sort((a, b) => b.pct - a.pct);
    return {
      name,
      // One decimal, as on the Results tab (59.5%, not 60%)
      pct: max ? Math.round((got / max) * 1000) / 10 : null,
      best: sorted[0],
      low: sorted.length > 1 ? sorted[sorted.length - 1] : null,
    };
  }, [results]);

  // Homework
  const hw = homework || [];
  const hwToday = hw.filter((h) => h.due_date === now).length;
  const tomorrow = (() => {
    const d = new Date();
    d.setDate(d.getDate() + 1);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  })();
  const hwTomorrow = hw.filter((h) => h.due_date === tomorrow).length;
  const hwUpcoming = hw.filter((h) => h.due_date && h.due_date >= now).length;

  const unread = news("inbox");
  const go = (to) => () => onGo(to);
  // The school's notices: a tile is the way into the Noticeboard.
  const [notices] = useNotices(child.school_id);
  const latestNotice = (notices ?? [])[0];
  const noticeUrls = useImageUrls(notices);
  const wins = (notices ?? []).filter(isWin);

  // Attendance this month, and today's mark
  const marked = attDays || [];
  const presentDays = marked.filter((d) => d.status === "present" || d.status === "late").length;
  const attPct = marked.length ? Math.round((presentDays / marked.length) * 100) : null;
  const todayMark = marked.find((d) => d.day === now);
  // The next exam on the datesheet
  const nextExam = (exams || []).filter((d) => d.exam_date >= now).sort((a, b) => a.exam_date.localeCompare(b.exam_date))[0];
  const daysTo = nextExam ? Math.round((new Date(`${nextExam.exam_date}T12:00:00`) - new Date(`${now}T12:00:00`)) / 864e5) : null;

  // Fees, the wide tile: what's due now (red when overdue, amber when due,
  // green when all paid) and a ring of how much of the year is paid.
  const overdueTotal = overdue.reduce((t, d) => t + Number(d.balance), 0);
  const paidPct = paid + openTotal > 0 ? Math.round((paid / (paid + openTotal)) * 100) : null;
  const feeTone = overdue.length ? "red" : dueTotal ? "amber" : "green";

  // The top card: what this parent should do next. Overdue fees first,
  // then homework due today or tomorrow, then fees due now. Whatever it
  // shows leaves the tiles below, so nothing repeats.
  const hwSoon = hwToday + hwTomorrow;
  const prio = overdue.length ? "fees" : hwSoon ? "homework" : dueTotal ? "fees" : null;
  const priority =
    prio === "fees"
      ? {
          tone: overdue.length ? "red" : "amber",
          urgent: overdue.length > 0,
          label: overdue.length ? "Fees overdue" : "Fees due",
          title: overdue.length ? rupees(overdueTotal) : rupees(dueTotal),
          sub: next ? `Next: ${rupees(next.balance)} on ${dateText(next.due_date, { day: "numeric", month: "short" })}` : plural(dueNow.length, "fee"),
          pct: paidPct,
          cta: child.school?.upi_id ? "Pay fees" : "View fees",
          onClick: go("fees"),
        }
      : prio === "homework"
      ? {
          tone: "teal",
          label: "Homework",
          title: hwToday ? `${hwToday} due today` : `${hwTomorrow} due tomorrow`,
          sub: hwToday && hwTomorrow ? `${hwTomorrow} more due tomorrow` : `${hwUpcoming} still to hand in`,
          cta: "See homework",
          onClick: go("homework"),
        }
      : null;

  // One tile each, written out for anything new or waiting, and the
  // latest update under the ones that need a look (arranged like staff Home).
  const lastResult = (results || []).reduce((t, r) => (!t || r.updated_at > t ? r.updated_at : t), null);
  const lastHomework = hw.reduce((t, h) => (!t || h.created_at > t.created_at ? h : t), null);
  // A card's words as a tile (data/homeFacts.js)
  const factTile = (key, icon, fact, to) => ({
    key,
    icon,
    tone: "indigo",
    label: fact?.text ?? "Loading",
    value: fact ? fact.value ?? "–" : undefined,
    // Several children's dues: one bar, a part for each
    art: fact?.art ?? facts.split((fact?.rows ?? []).map((r, i) => [r.share ?? 0, ["brand", "mid", "good", "soft"][i % 4]])),
    facts: fact?.rows.map((r) => `${r.label}: ${r.value}`),
    wide: true,
    onClick: go(to),
  });
  const upcoming = useUpcoming(child.school_id, false, 365);
  const onTomorrow = (upcoming ?? []).filter((it) => it.forParents !== false && it.start <= tomorrow && (it.end ?? it.start) >= tomorrow);
  const weekday = new Date(`${tomorrow}T12:00:00`).getDay();
  const nextDay =
    timetable && homework && exams && upcoming
      ? facts.tomorrow({
          closed: onTomorrow.find((it) => it.kind === "holiday")?.title ?? (weekday === 0 ? "Sunday" : null),
          periods: timetable.filter((r) => Number(r.day_of_week) === weekday).length,
          homework: hw.filter((h) => h.due_date === tomorrow).map((h) => h.subject || "Homework"),
          exams: exams.filter((d) => d.exam_date === tomorrow).map((d) => d.subject),
          events: onTomorrow.filter((it) => it.kind !== "holiday").map((it) => it.title),
        })
      : null;

  // Notices in each of the last six weeks
  const weekAgo = (when) => Math.floor((Date.now() - new Date(when)) / 6048e5);
  const noticeWeeks = facts.bars(Array.from({ length: 6 }, (_, i) => (notices ?? []).filter((x) => weekAgo(x.created_at) === 5 - i).length), null, 5);

  const rawTiles = [
    ![timetable, homework, exams].includes(false) && factTile("tomorrow", "calendar", nextDay, "calendar"),
    requests !== false && factTile("requests", "plane", requests && facts.requestStatus(requests), "inbox"),
    ids && allDues !== false && factTile("family-fees", "rupee", allDues && facts.familyFees(family, allDues, now, rupees), "fees"),
    paidRows !== false && factTile("receipts", "file", paidRows && more.receipts(paidRows, rupees), "fees"),
    bus !== false && factTile("bus", "bus", bus && more.childBus(bus), "inbox"),
    factTile("holiday", "holiday", upcoming && more.nextHoliday(upcoming.filter((it) => it.kind === "holiday" && it.forParents !== false), now), "calendar"),
    won !== false && factTile("awards", "trophy", won && more.awards(won.filter((r) => r.won_on >= (child.session?.starts_on ?? ""))), "results"),
    child.school?.upi_id && upiClaims !== false && {
      key: "upi-pending",
      label: pendingUpiAmount > 0 ? "UPI verification" : "No UPI payment waiting",
      icon: "rupee",
      tone: "amber",
      value: upiClaims === null ? undefined : pendingUpiAmount > 0 ? rupees(pendingUpiAmount) : "–",
      // Paid, waiting for the school, confirmed
      art: pendingUpiAmount > 0 ? facts.steps(3, 2) : facts.DONE,
      sub: pendingUpiAmount > 0 ? "Awaiting school confirmation" : null,
      onClick: go("fees"),
    },

    fees !== false && prio !== "fees" && {
      key: "fees",
      icon: "rupee",
      tone: fees === null ? "indigo" : feeTone,
      label: dueTotal ? "Fees Due" : "Fees",
      // All paid only when nothing is left; later instalments may still be to come
      value: fees === null ? undefined : dueTotal ? rupees(dueTotal) : openTotal ? "Nothing due now" : "All paid",
      sub: next ? `Next: ${rupees(next.balance)} on ${dateText(next.due_date, { day: "numeric", month: "short" })}` : null,
      art: paidPct === null ? facts.ring(0) : paidPct === 100 ? facts.DONE : facts.ring(paidPct / 100, "good"),
      facts: [paidPct !== null && `${paidPct}% of the year paid`],
      onClick: go("fees"),
    },
    results !== false && {
      key: "results",
      icon: "chart",
      tone: "violet",
      label: exam ? exam.name : "Results",
      // Text, not a counting number: counting rounds to whole numbers.
      value: results === null ? undefined : exam?.pct != null ? `${exam.pct}%` : "–",
      art: facts.ring((exam?.pct ?? 0) / 100, facts.markTone((exam?.pct ?? 0) / 100)),
      badge: news("results"),
      sub: exam?.best && `Best in ${exam.best.subject}${exam.low ? `, most to work on in ${exam.low.subject}` : ""}`,
      fresh: lastResult,
      facts: [news("results") > 0 && plural(news("results"), "new result")],
      onClick: go("results"),
    },
    homework !== false && prio !== "homework" && {
      key: "homework",
      icon: "book",
      tone: "teal",
      label: "Homework",
      value: homework === null ? undefined : hwUpcoming,
      art: facts.homeworkDue(hw, now).art,
      badge: hwToday + hwTomorrow,
      sub: lastHomework && `${lastHomework.subject || "Homework"}${lastHomework.due_date ? ` · due ${dateText(lastHomework.due_date, { weekday: "short", day: "numeric", month: "short" })}` : ""}`,
      fresh: lastHomework?.created_at,
      facts: [hwToday > 0 && `${hwToday} due today`, hwTomorrow > 0 && `${hwTomorrow} due tomorrow`],
      onClick: go("homework"),
    },
    {
      key: "inbox",
      icon: "plane",
      tone: "indigo",
      label: unread ? "New messages" : "Messages",
      value: unread,
      art: unread ? facts.steps(1, 1) : facts.DONE,
      hot: unread > 0,
      sub: unread ? "From the school, waiting for you" : null,
      onClick: go("inbox"),
    },
    attDays !== false && {
      key: "attendance",
      icon: "register",
      tone: attPct === null ? "indigo" : attPct >= 90 ? "green" : attPct >= 75 ? "amber" : "red",
      label: "Attendance",
      value: attDays === null ? undefined : attPct === null ? "–" : `${attPct}%`,
      art: facts.split([["present", "good"], ["late", "mid"], ["leave", "soft"], ["absent", "low"]].map(([k, tone]) => [marked.filter((d) => d.status === k).length, tone])),
      sub: previousAttendance != null ? `Last month: ${previousAttendance}% present` : todayMark ? `Today: ${MARK_TEXT[todayMark.status]}` : attDays?.length ? "Today: not marked yet" : null,
      facts: [attPct !== null && "This month"],
      onClick: go("attendance"),
    },
    exams && !nextExam && { key: "exam", icon: "exam", tone: "pink", label: "No exams coming up", value: "–", art: facts.steps(7, 0), onClick: go("datesheet") },
    nextExam && {
      key: "exam",
      icon: "exam",
      tone: daysTo <= 2 ? "red" : daysTo <= 7 ? "amber" : "pink",
      label: nextExam.exam_name,
      value: nextExam.subject,
      art: facts.steps(7, Math.max(0, 7 - daysTo)), // fills up over the last week
      badge: news("datesheet"),
      facts: [news("datesheet") > 0 && "New on the datesheet"],
      sub: `${dateText(nextExam.exam_date, { weekday: "short", day: "numeric", month: "short" })}${nextExam.start_time ? ` · ${nextExam.start_time}` : ""} · ${daysTo === 0 ? "today" : daysTo === 1 ? "tomorrow" : `in ${daysTo} days`}`,
      hot: daysTo <= 2,
      onClick: go("datesheet"),
    },
    {
      key: "syllabus",
      icon: "academics",
      tone: "teal",
      label: "Syllabus",
      value: syllabus === null ? undefined : syllabus.length ? syllabus[0].subject : "–",
      art: facts.steps(5, Math.min(5, syllabus?.length ?? 0)),
      sub: syllabus?.[0]?.body,
      onClick: go("homework"),
    },
    {
      key: "notices",
      icon: "notice",
      tone: "orange",
      label: "Notices",
      // Wide by default: the latest notice's title fits beside the count
      wide: true,
      value: notices === null ? undefined : notices.length,
      art: noticeWeeks,
      badge: news("notices"),
      facts: [news("notices") > 0 && plural(news("notices"), "new notice")],
      sub: latestNotice?.title,
      fresh: latestNotice?.created_at,
      onClick: go("notices"),
    },
  ].filter(Boolean);

  // The thin banner up top: what needs doing, then what's new and coming
  const tickerEnd = localDay(new Date(Date.now() + 14 * 864e5));
  const shortDay = (d) => (d === now ? "Today" : dateText(d, { day: "numeric", month: "short" }));
  const tickerItems = [
    overdue.length > 0 && { key: "fees", icon: "rupee", tone: "red", text: `${rupees(overdueTotal)} fees overdue`, onClick: go("fees") },
    hwToday > 0 && { key: "hwt", icon: "book", tone: "amber", text: `${hwToday} homework due today`, onClick: go("homework") },
    hwTomorrow > 0 && { key: "hwm", icon: "book", tone: "teal", text: `${hwTomorrow} homework due tomorrow`, onClick: go("homework") },
    nextExam && daysTo <= 7 && { key: "exam", icon: "exam", tone: "pink", text: `${nextExam.subject} exam ${daysTo === 0 ? "today" : daysTo === 1 ? "tomorrow" : `in ${daysTo} days`}`, onClick: go("datesheet") },
    ...(notices ?? []).slice(0, 3).map((x) => ({ key: `n${x.id}`, icon: "notice", tone: "orange", text: x.title, onClick: go("notices") })),
    ...(upcoming ?? []).filter((it) => it.forParents !== false && it.start <= tickerEnd).slice(0, 3).map((it) => ({ key: `e${it.id}`, icon: "calendar", tone: "violet", text: `${shortDay(it.start)}: ${it.title}`, onClick: go(it.source === "notice" ? "notices" : "calendar") })),
  ].filter(Boolean);

  // Home is laid out by each parent (HomeWidgets.jsx). Messages starts off
  // (it's in the bar below); + Add widget brings it back.
  // Off at first: Messages (it's in the bar) and Syllabus (in Homework)
  const meta = [
    ...rawTiles.map((t) => ({ key: t.key, defaultOn: t.key !== "inbox" && t.key !== "syllabus" })),
    { key: "news" },
    { key: "class" },
    { key: "upcoming" },
  ].filter(Boolean);
  const layout = useHomeLayout("home:parent", meta);
  const on = new Set(layout.visible);
  const wantSyllabus = on.has("syllabus");
  useEffect(() => {
    if (wantSyllabus) childSyllabus(child.id).then((rows) => setSyllabus([...rows].sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)))), () => setSyllabus([]));
  }, [child.id, wantSyllabus]);
  const auto = arrangeTiles(rawTiles.filter((t) => on.has(t.key) && !t.wide));
  const autoWide = new Set(auto.tiles.filter((t) => t.big).map((t) => t.key));
  const items = Object.fromEntries(
    rawTiles.map(({ fresh, wide, ...t }) => [t.key, { kind: "tile", label: t.label, icon: t.icon, tone: t.tone, size: wide || autoWide.has(t.key) ? "wide" : "small", tile: t }])
  );
  items.news = {
    kind: "section",
    label: "News & Achievements",
    icon: "trophy",
    tone: "amber",
    size: "full",
    node: wins.length ? (
      <AchievementsStrip items={wins} urls={noticeUrls} onOpenNotices={() => onGo("notices")} />
    ) : (
      <FactCard fact={{ value: null, text: "No school achievements yet", rows: [], art: facts.steps(5, 0) }} onClick={go("notices")} />
    ),
  };
  items.class = { kind: "section", label: "Class", icon: "academics", tone: "indigo", size: "full", node: <ParentClass child={child} /> };
  items.upcoming = {
    kind: "section",
    label: "Coming up",
    icon: "calendar",
    tone: "violet",
    size: "full",
    node: (
      <ParentAgenda today={now} homework={hw} exams={exams || []} upcoming={upcoming ?? []} onGo={onGo}>
        <ComingUp schoolId={child.school_id} onOpenCalendar={() => onGo("calendar")} />
      </ParentAgenda>
    ),
  };

  return (
    <div className="home hw pa-home home-roomy">
      <Ticker items={tickerItems} />
      {priority && (
        <div className="home-row1 is-solo">
          <PriorityCard {...priority} />
        </div>
      )}

      <EditableHome layout={layout} items={items} />
    </div>
  );
}

// The child's class: teachers with photos, classmates by first name only.
function ParentClass({ child }) {
  const sessionId = child.session?.id;
  const teachers = useClassTeachers(child.id, sessionId);
  const [mates, setMates] = useState([]);
  useEffect(() => {
    if (!sessionId) return;
    let live = true;
    classmatesForParent(child.id, sessionId).then((r) => live && setMates(r), () => {});
    return () => {
      live = false;
    };
  }, [child.id, sessionId]);
  if (!sessionId || !child.class || (teachers !== null && !teachers.length && !mates.length)) return <FactCard fact={{ value: null, text: "No class details yet", rows: [], art: facts.ring(0) }} />;
  return (
    <ClassCard
      title={`${child.gradeLabel}${child.section ? ` ${child.section}` : ""}`}
      teachers={teachers}
      mates={mates}
    />
  );
}

// Newer than the parent's last visit to this section (never on a first visit,
// when everything would be "new").
const isNew = (when, since) => Boolean(when && since && when > since);
const NewTag = () => <span className="pa-new-tag">New</span>;

// "Today: Present" and this month's tally, on the child's card.
const MARK_TEXT = { present: "Present", absent: "Absent", late: "Late", leave: "On leave" };
// The child at the top, like the staff student page: the soft card with a
// round photo, name, three small figures (each opens its section), then
// the class with today's attendance, and ways to reach the school.
function ChildHero({ child, onTab }) {
  const [days, setDays] = useState(null);
  const [result, setResult] = useState(null);
  const [fees, setFees] = useState(null);
  useEffect(() => {
    let off = false;
    attendanceMonth(child.id, today()).then((d) => !off && setDays(d), () => !off && setDays(false));
    if (child.session) {
      listResults(child.id, child.session.id).then(
        (rows) => {
          if (off) return;
          // The most recently entered exam's overall percentage.
          const latest = [...rows].sort((a, b) => String(b.updated_at).localeCompare(String(a.updated_at)))[0]?.exam;
          const scored = rows.filter((r) => r.exam === latest && r.marks !== null && r.max_marks);
          const max = scored.reduce((t, r) => t + Number(r.max_marks), 0);
          if (max) setResult({ pct: Math.round((scored.reduce((t, r) => t + Number(r.marks), 0) / max) * 100), exam: latest });
        },
        () => {}
      );
    }
    parentFees(child.id, child.school_id).then((f) => !off && setFees(f), () => !off && setFees(false));
    return () => {
      off = true;
    };
  }, [child.id, child.school_id, child.session]);

  const now = today();
  const present = (days || []).filter((d) => d.status === "present" || d.status === "late").length;
  const att = days?.length ? Math.round((present / days.length) * 100) : null;
  const mark = (days || []).find((d) => d.day === now);
  const dueNow = fees ? fees.dues.filter((d) => Number(d.balance) > 0.009 && (!d.due_date || d.due_date <= now)) : [];
  const dueTotal = dueNow.reduce((t, d) => t + Number(d.balance), 0);
  const overdue = dueNow.some((d) => d.due_date && d.due_date < now);
  const anyLeft = fees ? fees.dues.some((d) => Number(d.balance) > 0.009) : false;
  const stats = [
    ["Attendance", days === false ? "Unavailable" : att === null ? "–" : `${att}%`, "green", "attendance"],
    ["Result", result ? `${result.pct}%` : "–", "violet", "results"],
    fees !== false && ["Fees due", fees === null ? "–" : dueTotal > 0 ? rupees(dueTotal) : anyLeft ? "None" : "Paid", fees === null ? "indigo" : overdue ? "red" : dueTotal > 0 ? "amber" : "green", "fees"],
  ].filter(Boolean);
  const schoolPhone = child.school?.phone;
  const teachers = useClassTeachers(child.id, child.session?.id);

  return (
    <div className="profile-page pa-profile">
      <header className="ig-hero" style={{ "--tint": tintFor(child) }}>
        <div className="ig-top">
          <div className="ig-photo">
            <Photo person={child} className="ig-photo-img" />
          </div>
          <div className="ig-head">
            <div>
              <h1 className="ig-name">{child.name}</h1>
              {child.admission_no && <p className="ig-id">#{child.admission_no}</p>}
            </div>
            <ClassTeacherBadge teachers={teachers} />
            <ul className="ig-stats">
              {stats.map(([label, value, tone, to]) => (
                <li key={label}>
                  <button type="button" className={`ig-stat t-${tone}`} onClick={() => onTab(to)}>
                    <span>{label}</span>
                    <strong>{value}</strong>
                  </button>
                </li>
              ))}
            </ul>
          </div>
        </div>
        <div className="ig-bio-row">
          <div className="ig-bio">
            <p className="ig-bio-main">
              <span>
                {child.class && child.gradeLabel}
                {child.section && <span className="ig-section"> · {child.section}</span>}
              </span>
              {days && <span className={`pa-att-today is-${mark?.status ?? "none"}`}>Today: {mark ? MARK_TEXT[mark.status] : "Not marked yet"}</span>}
            </p>
          </div>
          <div className="ig-actions">
            <button className="ig-act ig-act-msg" onClick={() => onTab("inbox")} aria-label="Message the school" title="Message the school">
              <Icon name="message" size={18} />
            </button>
            {schoolPhone && (
              <a className="ig-act" href={`tel:${schoolPhone}`} aria-label="Call the school" title="Call the school">
                <Icon name="phone" size={18} />
              </a>
            )}
          </div>
        </div>
      </header>
    </div>
  );
}

// This month's attendance: a dot for each marked day, and the totals.
function ChildAttendance({ child }) {
  const [offset, setOffset] = useState(0);
  const [absent, setAbsent] = useState(false);
  const [retry, setRetry] = useState(0);
  const [months, setMonths] = useState({});
  const now = new Date();
  const month = (n) => localDay(new Date(now.getFullYear(), now.getMonth() - n, 1));
  const current = month(offset);
  const previous = month(offset + 1);
  useEffect(() => {
    let live = true;
    for (const key of [current, previous]) {
      const put = (value) => live && setMonths((old) => ({ ...old, [key]: value }));
      attendanceMonth(child.id, key).then(put, () => put(false));
    }
    return () => { live = false; };
  }, [child.id, current, previous, retry]);
  const days = months[current];
  const prev = attendanceRate(months[previous]);
  const rows = (days || []).filter((d) => !absent || d.status === "absent").sort((a, b) => b.day.localeCompare(a.day));
  const monthLabel = (date) => dateText(date + "T12:00:00", { month: "long", year: "numeric" });
  const retryButton = <button className="btn btn-secondary btn-sm" onClick={() => setRetry((n) => n + 1)}>Retry</button>;
  return (
    <section className="pa-card pa-history">
      <header>
        <button type="button" aria-label="Previous month" onClick={() => setOffset(offset + 1)}>‹</button>
        <h3 className="pa-h2">{monthLabel(current)}</h3>
        <button type="button" aria-label="Next month" disabled={!offset} onClick={() => setOffset(offset - 1)}>›</button>
      </header>
      {days === false ? <p role="alert">Couldn’t load attendance. {retryButton}</p> :
       !days ? <p role="status">Loading attendance…</p> :
       !days.length ? <Empty small about="attendance" title="No attendance this month" /> : (
        <>
          <strong>{attendanceRate(days)}% present</strong>
          <progress value={attendanceRate(days)} max="100" aria-label="Attendance percentage" />
          <p>{days.length} days marked · {days.filter((d) => d.status === "absent").length} absent · {days.filter((d) => d.status === "leave").length} on leave</p>
          {prev != null && <p>{monthLabel(previous)} · {prev}% present</p>}
          {months[previous] === false && <p>Previous month unavailable. {retryButton}</p>}
          <p className="row-sub">Late arrivals count as present.</p>
          <label><input type="checkbox" checked={absent} onChange={(e) => setAbsent(e.target.checked)} /> Absences only</label>
          {!rows.length && <Empty small done about="absences" title="No absences this month" />}
          {rows.map((d) => <div key={d.day} className="pa-history-row">
            <time dateTime={d.day}>{dateText(d.day + "T12:00:00", { weekday: "short", day: "numeric", month: "short" })}</time>
            <strong><i className={`att-dot att-${d.status}`} /> {MARK_TEXT[d.status] ?? d.status}</strong>
          </div>)}
        </>
      )}
    </section>
  );
}

// Top right: the parent's number, Change password and Log out, in one menu.
function ParentMenu({ onPreferences, phone, onPassword, onProfile }) {
  const [open, setOpen] = useState(false);
  const ref = useDismiss(open, useCallback(() => setOpen(false), []));
  return (
    <div className="popover-anchor" ref={ref}>
      <button className="avatar-btn" aria-label="Account" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
        <Icon name="settings" size={18} />
      </button>
      {open && (
        <div className="menu menu-right" role="menu">
          {/* Their number at the top opens their profile */}
          <button
            role="menuitem"
            className="menu-header menu-header-link"
            onClick={() => {
              setOpen(false);
              onProfile();
            }}
          >
            <span className="menu-title">{showPhone(phone)}</span>
            <span className="menu-subtitle">
              My profile <Icon name="chevronRight" size={12} />
            </span>
          </button>
          <button
            role="menuitem"
            className="menu-item"
            onClick={() => {
              setOpen(false);
              onPassword();
            }}
          >
            <Icon name="edit" />
            Change password
          </button>
          <button role="menuitem" className="menu-item" onClick={() => { setOpen(false); onPreferences(); }}>
            <Icon name="bell" /> Notification preferences
          </button>
          <HapticsMenuItem />
          <AccountSwitcher />
          <button role="menuitem" className="menu-item" onClick={logOut}>
            <Icon name="logout" />
            Log out
          </button>
        </div>
      )}
    </div>
  );
}

// A parent sets their own password (8+ characters). After this, login codes
// from the school no longer work for them.
function ChangePassword({ onDone }) {
  const [pw, setPw] = useState("");
  const [again, setAgain] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [done, setDone] = useState(false);

  async function save(e) {
    e.preventDefault();
    if (pw.length < 8) return setError("Use at least 8 characters.");
    if (pw !== again) return setError("The two passwords don’t match.");
    setBusy(true);
    setError("");
    try {
      await setParentPassword(pw);
      setDone(true);
    } catch {
      setError("Couldn’t change the password. Please try again.");
    } finally {
      setBusy(false);
    }
  }

  if (done)
    return (
      <section className="pa-card pa-pw">
        <p className="pa-pw-done">
          <Icon name="check" size={16} /> Password changed. Use your new password next time you log in.
        </p>
        <button className="btn btn-sm btn-secondary" onClick={onDone}>
          Done
        </button>
      </section>
    );

  return (
    <form className="pa-card pa-pw pa-form" onSubmit={save}>
      <h2 className="pa-h2">Choose your own password</h2>
      <p className="row-sub">After this, only the new password works.</p>
      <label>
        <span>New password</span>
        <input className="input" type="password" autoComplete="new-password" value={pw} onChange={(e) => setPw(e.target.value)} minLength={8} />
      </label>
      <label>
        <span>Type it again</span>
        <input className="input" type="password" autoComplete="new-password" value={again} onChange={(e) => setAgain(e.target.value)} />
      </label>
      {error && <p className="field-error">{error}</p>}
      <div className="pa-form-foot">
        <button type="button" className="btn btn-secondary" onClick={onDone}>
          Cancel
        </button>
        <button className="btn btn-primary" disabled={busy}>
          {busy ? "Saving…" : "Save password"}
        </button>
      </div>
    </form>
  );
}

// The first time in, on the school's one-time code: choose a password before
// anything else.
function FirstPassword({ phone, onDone }) {
  const [pw, setPw] = useState("");
  const [again, setAgain] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function save(e) {
    e.preventDefault();
    if (pw !== again) return setError("The two passwords don’t match.");
    setBusy(true);
    setError("");
    try {
      await setParentPassword(pw);
      onDone();
    } catch {
      setError("Couldn’t save the password. Try again.");
      setBusy(false);
    }
  }

  return (
    <JoinPage art="login" title="Choose a password" text="You’ll use it with your mobile number from now on." account={<JoinAccount email={showPhone(phone)} actions={[["Log out", logOut]]} />}>
      <form className="join-form" onSubmit={save}>
        <input type="text" autoComplete="username" value={phone} readOnly hidden />
        <Field label="New password" type="password" autoComplete="new-password" value={pw} onChange={(e) => (setPw(e.target.value), setError(""))} />
        <Field label="Type it again" type="password" autoComplete="new-password" value={again} onChange={(e) => (setAgain(e.target.value), setError(""))} />
        {error ? <p className="field-error" role="alert">{error}</p> : <p className="join-note">At least 8 characters.</p>}
        <button className="btn btn-primary btn-block" disabled={busy || pw.length < 8 || !again}>
          {busy ? "Saving…" : "Save and open"} <Icon name="arrowRight" size={19} />
        </button>
      </form>
    </JoinPage>
  );
}

function NotLinked({ phone }) {
  return (
    <JoinPage pass={<SchoolPass name="Family access" caption={maskedPhone(phone)} picture="magnifier" />} title="We couldn’t find your child" text="This number isn’t linked to a current student. Ask the school office to add it, then log in again.">
      <button className="btn btn-primary btn-block" onClick={logOut}>
        Use a different number
      </button>
      <button className="join-text-btn" onClick={() => switchAccount().catch(() => {})}>Switch account</button>
    </JoinPage>
  );
}

function useLoad(load) {
  const [data, setData] = useState(null);
  const [error, setError] = useState("");
  const run = useCallback(() => {
    load().then(
      (d) => (setData(d), setError("")),
      () => setError("Couldn’t load this. Check your connection and try again.")
    );
  }, [load]);
  useEffect(run, [run]);
  return { data, error, reload: run };
}

// ----------------------------------------------------------------- fees ---

function FamilyFees({family, onPick, child, current}) {
  const [open, setOpen] = useState(false);
  const [totals, setTotals] = useState(null);
  useEffect(()=>{
    if (!open) return;
    let live = true;
    setTotals(null);
    Promise.all(family.map(async (kid)=>{
      if(kid.id===child.id) return current;
      try {
        const {dues}=await parentFees(kid.id,kid.school_id);
        return dues.reduce((sum,d)=>sum+((!d.due_date || d.due_date<=today()) && Number(d.balance)>0 ? Number(d.balance) : 0),0);
      } catch { return null; }
    })).then((values)=>live && setTotals(values));
    return ()=>{live=false;};
  },[child.id,current,family,open]);
  return <details className="pa-card phase3-stack" onToggle={(e)=>setOpen(e.currentTarget.open)}>
    <summary>Family fees</summary>
    {totals ? <>
      <strong>{totals.includes(null) ? "Some balances are unavailable. Reopen to retry." : "Due now · "+ rupees(totals.reduce((a,b)=>a+b,0))}</strong>
      <p className="row-sub">Choose a child to view or pay their fees separately.</p>
      {family.map((k,i)=><button className="btn btn-secondary phase3-line" key={k.id} onClick={()=>onPick(k.id)}>
        <span>{k.name} · {k.school?.name}</span><strong>{totals[i] === null ? "Unavailable" : rupees(totals[i])}</strong>
      </button>)}
    </> : <p>Loading…</p>}
  </details>;
}

function FeesTab({ child, family, onPick, since }) {
  const load = useCallback(() => parentFees(child.id, child.school_id), [child.id, child.school_id]);
  const [revision, setRevision] = useState(0);
  const refresh = () => setRevision((v) => v + 1);
  const [snapshot, setSnapshot] = useState(null);
  useEffect(() => {
    let active = true;
    const put = (value) => active && setSnapshot({ revision, ...value });
    load().then((data) => put({ data }), () => put({ error: "Couldn’t load fees." }));
    return () => { active = false; };
  }, [load, revision]);
  const { data, error } = snapshot?.revision === revision ? snapshot : {};
  const [receipt, setReceipt] = useState(null);
  const [showAll, setShowAll] = useState(false);

  const view = useMemo(() => {
    if (!data) return null;
    const now = today();
    const open = data.dues.filter((d) => Number(d.balance) > 0.009);
    const dueNow = open.filter((d) => !d.due_date || d.due_date <= now);
    const upcoming = open.filter((d) => d.due_date && d.due_date > now);
    return {
      dueNow,
      upcoming,
      payments: data.payments,
      dueTotal: dueNow.reduce((t, d) => t + Number(d.balance), 0),
    };
  }, [data]);

  if (error) return <p className="notice notice-error">{error} <button className="link-btn" onClick={refresh}>Retry</button></p>;
  if (!view) return <div className="pa-card pa-skeleton" aria-busy="true" />;

  const later = showAll ? view.upcoming : view.upcoming.slice(0, 3);
  return (
    <>
      {/* Each card carries its own total, so there's no separate summary. */}
      {family?.length > 1 && <FamilyFees family={family} child={child} current={view.dueTotal} onPick={onPick}/>}
      {view.dueNow.length > 0 ? (
        <>
          {/* The total in the school's navy, then what it's made of */}
          <section className="pa-due navy-card">
            <span className="row-sub">Due now</span>
            <strong>{rupees(view.dueTotal)}</strong>
            {!child.school?.upi_id && <span className="row-sub">Pay at the school office.</span>}
          </section>
          {child.school?.upi_id && <UpiPay key={child.id} onRefresh={refresh} child={child} due={view.dueTotal} />}
          <section className="pa-card">
            <ul className="pa-list">
              {view.dueNow.map((d) => (
                <DueRow key={d.id} due={d} overdue={d.due_date && d.due_date < today()} fresh={isNew(d.created_at, since)} />
              ))}
            </ul>
          </section>
        </>
      ) : (
        <>
          <Empty small done about="payment" title="Nothing due right now" />
          {/* Still shows UPI payments the school is checking */}
          {child.school?.upi_id && <UpiPay onRefresh={refresh} child={child} due={0} />}
        </>
      )}

      {view.upcoming.length > 0 && (
        <section className="pa-card">
          <h2 className="pa-h2">Coming up</h2>
          <ul className="pa-list">
            {later.map((d) => (
              <DueRow key={d.id} due={d} fresh={isNew(d.created_at, since)} />
            ))}
          </ul>
          {view.upcoming.length > 3 && (
            <button className="link-btn pa-more" onClick={() => setShowAll((s) => !s)}>
              {showAll ? "Show fewer" : `Show all ${view.upcoming.length}`}
            </button>
          )}
        </section>
      )}

      {view.payments.length > 0 && (
        <section className="pa-card">
          <h2 className="pa-h2">Paid</h2>
          <PaymentHistory
            schoolId={child.school_id}
            payments={view.payments}
            listClass="pa-list"
            row={(p) => (
              <li key={p.id} className="pa-row">
                <span className="pa-row-icon is-paid">
                  <Icon name="check" size={14} />
                </span>
                <span className="pa-row-main">
                  <strong>
                    {rupees(p.amount)} {isNew(p.created_at, since) && <NewTag />}
                  </strong>
                  <span className="row-sub">
                    {dateText(p.paid_on)} · {METHODS[p.method] ?? p.method} · <span className="pa-nowrap">{p.receipt_no}</span>
                    {p.status === "cancelled" && " · Cancelled"}
                  </span>
                </span>
                <button className="btn btn-secondary btn-sm" onClick={() => setReceipt(p)}>
                  <Icon name="file" /> Receipt
                </button>
              </li>
            )}
          />
        </section>
      )}

      {receipt && <Receipt school={child.school} person={child} payment={receipt} dues={data.dues} onClose={() => setReceipt(null)} />}
    </>
  );
}

function DueRow({ due, overdue, fresh }) {
  return (
    <li className="pa-row">
      <span className={`pa-row-icon${overdue ? " is-overdue" : " is-due"}`}>₹</span>
      <span className="pa-row-main">
        <strong>
          {[due.head_name ?? "Fee", due.label].filter(Boolean).join(" · ")} {fresh && <NewTag />}
        </strong>
        <span className="row-sub">
          {due.due_date ? `Due ${dateText(due.due_date)}` : "Due now"}
          {Number(due.paid) > 0 && ` · ${rupees(due.paid)} paid`}
        </span>
      </span>
      <span className="pa-row-amount">
        {rupees(due.balance)}
        {overdue && <span className="badge badge-danger">Overdue</span>}
      </span>
    </li>
  );
}

// -------------------------------------------------------------- results ---

function ResultsTab({ child, since }) {
  const load = useCallback(() => (child.session ? listResults(child.id, child.session.id) : Promise.resolve([])), [child.id, child.session]);
  const { data, error } = useLoad(load);

  const exams = useMemo(() => {
    const m = new Map();
    for (const r of data ?? []) m.set(r.exam, [...(m.get(r.exam) ?? []), r]);
    return [...m];
  }, [data]);

  if (error) return <p className="notice notice-error">{error}</p>;
  if (!data) return <div className="pa-card pa-skeleton" aria-busy="true" />;
  if (!exams.length) return <Empty title="No results yet" text="Marks appear here once the school enters them." />;

  return exams.map(([exam, rows]) => {
    const scored = rows.filter((r) => r.marks != null && r.max_marks);
    const got = scored.reduce((t, r) => t + Number(r.marks), 0);
    const max = scored.reduce((t, r) => t + Number(r.max_marks), 0);
    const pct = max ? Math.round((got / max) * 1000) / 10 : null;
    const grades = rows.some((r) => r.grade);
    return (
      <section key={exam} className="pa-card">
        <div className="pa-exam-head">
          <h2 className="pa-h2">{exam}</h2>
          {pct != null && <span className="pa-pct">{pct}%</span>}
        </div>
        <table className={`pa-table${grades ? " has-grades" : ""}`}>
          <thead>
            <tr>
              <th>Subject</th>
              <th>Marks</th>
              {grades && <th>Grade</th>}
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id}>
                <td>
                  {r.subject} {isNew(r.updated_at, since) && <NewTag />}
                  {r.remarks && <span className="row-sub pa-remark">{r.remarks}</span>}
                </td>
                <td className="pa-num">
                  {r.marks ?? "–"}
                  {r.max_marks ? <span className="row-sub"> / {Number(r.max_marks)}</span> : null}
                </td>
                {grades && <td>{r.grade || ""}</td>}
              </tr>
            ))}
          </tbody>
          {max > 0 && (
            <tfoot>
              <tr>
                <th>Total</th>
                <th className="pa-num">
                  {got} <span className="row-sub">/ {max}</span>
                </th>
                {grades && <th />}
              </tr>
            </tfoot>
          )}
        </table>
        <button type="button" className="btn btn-secondary btn-sm" onClick={(event) => saveReport(child, exam, pct, event.currentTarget.closest("section").querySelector("table"))}>
          <Icon name="file" /> Download report card
        </button>
      </section>
    );
  });
}

// ------------------------------------------------------- homework & syllabus ---

function HomeworkTab({ child, since }) {
  const [view, setView] = useState("homework");
  const loadHomework = useCallback(() => childHomework(child.id), [child.id]);
  const loadSyllabus = useCallback(() => childSyllabus(child.id), [child.id]);
  const hw = useLoad(loadHomework);
  const syll = useLoad(loadSyllabus);
  const { data, error } = view === "homework" ? hw : syll;
  const now = today();
  const due = (d) => (!d ? "" : d < now ? "Was due" : d === now ? "Due today" : `Due ${dateText(d, { weekday: "short", day: "numeric", month: "short" })}`);
  // Unit wise, grouped by subject — same as the staff view.
  const syllBySubject = useMemo(() => {
    const m = new Map();
    for (const y of syll.data ?? []) m.set(y.subject, [...(m.get(y.subject) ?? []), y]);
    return [...m].sort(([a], [b]) => a.localeCompare(b));
  }, [syll.data]);

  return (
    <>
      <nav className="segmented segmented-sm ds-tabs pa-switch" aria-label="Homework or syllabus">
        <button className={view === "homework" ? "active" : ""} onClick={() => setView("homework")}>
          <Icon name="book" size={15} /> Homework
        </button>
        <button className={view === "syllabus" ? "active" : ""} onClick={() => setView("syllabus")}>
          <Icon name="academics" size={15} /> Syllabus
        </button>
      </nav>
      {error ? (
        <p className="notice notice-error">{error}</p>
      ) : !data ? (
        <div className="pa-card pa-skeleton" aria-busy="true" />
      ) : !data.length ? (
        view === "homework" ? (
          <Empty title="No homework yet" text="Homework from the teachers appears here." />
        ) : (
          <Empty title="No syllabus posted yet" text="The syllabus appears here." />
        )
      ) : view === "homework" ? (
        <ul className="pa-hw">
          {data.map((h) => (
            <li key={h.id} className={`pa-card pa-hw-item${isNew(h.created_at, since) ? " is-new" : ""}`}>
              <div className="pa-hw-head">
                <strong>{h.subject || "Homework"}</strong>
                {isNew(h.created_at, since) && <NewTag />}
                {h.just_some && <span className="badge badge-brand">Just for {child.name.split(" ")[0]}</span>}
                {h.due_date && <span className={`pa-hw-due${h.due_date <= now ? " is-soon" : ""}`}>{due(h.due_date)}</span>}
              </div>
              <p className="pa-hw-body">{h.body}</p>
              <span className="row-sub">
                Given {dateText(h.created_at, { day: "numeric", month: "short" })}
                {h.author_name ? ` by ${h.author_name}` : ""}
              </span>
            </li>
          ))}
        </ul>
      ) : (
        <ul className="syll-list">
          {syllBySubject.map(([subject, units]) => {
            // One byline for the whole subject when every unit shares an
            // author; otherwise each unit shows its own.
            const authors = [...new Set(units.map((y) => y.author_name).filter(Boolean))];
            const singleAuthor = authors.length === 1 ? authors[0] : null;
            const freshHere = units.some((y) => isNew(y.created_at, since));
            return (
              <li key={subject} className="syll-subject-card">
                <div className="syll-subject-head">
                  <h3>{subject}</h3>
                  {freshHere && <NewTag />}
                  {singleAuthor && <span className="row-sub">By {singleAuthor}</span>}
                </div>
                <ul className="syll-units">
                  {units.map((y) => (
                    <li key={y.id} className="syll-unit-row">
                      <div className="syll-unit-label">
                        <span className="syll-unit-badge">{y.unit || "General"}</span>
                        {y.chapter && <strong className="syll-unit-chapter">{y.chapter}</strong>}
                        {!singleAuthor && y.author_name && <span className="row-sub">By {y.author_name}</span>}
                      </div>
                      <div className="syll-unit-topics">
                        {y.unit ? (
                          <p className="syll-topics">
                            {y.body
                              .split(",")
                              .map((t) => t.trim())
                              .filter(Boolean)
                              .map((t, i) => (
                                <span key={i} className="syll-topic">
                                  {t}
                                </span>
                              ))}
                          </p>
                        ) : (
                          <p className="pa-hw-body">{y.body}</p>
                        )}
                      </div>
                    </li>
                  ))}
                </ul>
              </li>
            );
          })}
        </ul>
      )}
    </>
  );
}

// ------------------------------------------------------------- datesheet ---

const DAY_NAME = { 1: "Monday", 2: "Tuesday", 3: "Wednesday", 4: "Thursday", 5: "Friday", 6: "Saturday", 7: "Sunday" };

function DatesheetTab({ child, since }) {
  const [view, setView] = useState("datesheet");
  const loadDates = useCallback(() => childDatesheet(child.id), [child.id]);
  const loadTimetable = useCallback(() => childTimetable(child.id), [child.id]);
  const dates = useLoad(loadDates);
  const timetable = useLoad(loadTimetable);
  const { data, error } = view === "datesheet" ? dates : timetable;

  return (
    <>
      <nav className="segmented segmented-sm ds-tabs pa-switch" aria-label="Datesheet or timetable">
        <button className={view === "datesheet" ? "active" : ""} onClick={() => setView("datesheet")}>
          <Icon name="exam" size={15} /> Datesheet
        </button>
        <button className={view === "timetable" ? "active" : ""} onClick={() => setView("timetable")}>
          <Icon name="table" size={15} /> Timetable
        </button>
      </nav>
      {error ? (
        <p className="notice notice-error">{error}</p>
      ) : !data ? (
        <div className="pa-card pa-skeleton" aria-busy="true" />
      ) : !data.length ? (
        view === "datesheet" ? (
          <Empty title="No exams on the datesheet yet" text="The exam schedule appears here." />
        ) : (
          <Empty title="No timetable set yet" text="The weekly timetable appears here." />
        )
      ) : view === "datesheet" ? (
        <ul className="pa-hw">
          {data.map((d) => (
            <li key={d.id} className={`pa-card pa-hw-item${isNew(d.created_at, since) ? " is-new" : ""}`}>
              <div className="pa-hw-head">
                <strong>{d.subject}</strong>
                {isNew(d.created_at, since) && <NewTag />}
                <span className="badge badge-brand">{d.exam_name}</span>
              </div>
              <p className="pa-hw-body">
                {dateText(d.exam_date, { weekday: "short", day: "numeric", month: "short" })}
                {d.start_time ? ` · ${d.start_time}` : ""}
                {d.notes ? ` · ${d.notes}` : ""}
              </p>
            </li>
          ))}
        </ul>
      ) : (
        [...new Set(data.map((x) => x.day_of_week))].sort((a, b) => a - b).map((day) => (
          <section key={day} className="pa-tt-day">
            <h3 className="pa-tt-day-title">{DAY_NAME[day]}</h3>
            <ul className="pa-hw">
              {data
                .filter((x) => x.day_of_week === day)
                .sort((a, b) => a.period_no - b.period_no)
                .map((x) => (
                  <li key={`${x.day_of_week}-${x.period_no}`} className="pa-card pa-hw-item">
                    <div className="pa-hw-head">
                      <span className="badge badge-brand">Period {x.period_no}</span>
                      <strong>{x.subject}</strong>
                    </div>
                    {x.teacher_name && <p className="pa-hw-body">{x.teacher_name}</p>}
                  </li>
                ))}
            </ul>
          </section>
        ))
      )}
    </>
  );
}

// ------------------------------------------------------------- messages ---

const CERTIFICATES = ["Bonafide certificate", "Character certificate", "Transfer certificate", "Fee certificate", "Other"];

// The child's conversation with the school (teachers and office), with
// Leave and Certificate buttons that send a request card into it.
// Phones: a screen of its own (Back returns to Home), with the child at the
// top. Computers: in the page, under the child.
function MessagesTab({ child, phone, onClose }) {
  const [form, setForm] = useState(null); // "leave" | "certificate"
  const [tick, setTick] = useState(0);
  const me = `+91${String(phone).replace(/\D/g, "").slice(-10)}`;
  const close = useBackToClose(true, onClose);
  return (
    <>
      {form && <RequestForm child={child} kind={form} onCancel={() => setForm(null)} onSent={() => (setForm(null), setTick((t) => t + 1))} />}
      <section className="pa-chat">
        <Chat
          screen
          studentId={child.id}
          viewer="parent"
          me={me}
          refreshKey={tick}
          headOnPhone
          head={
            <>
              <button className="btn-icon chat-back" onClick={close} aria-label="Back to Home">
                <Icon name="arrowLeft" size={20} />
              </button>
              <span className="inbox-who">
                <Photo person={child} className="inbox-photo" />
                <span className="inbox-main">
                  <strong>{child.name}</strong>
                  <span className="row-sub">Teachers and school office</span>
                </span>
              </span>
            </>
          }
          actions={
            <span className="chat-actions">
              <button type="button" className="chat-chip" onClick={() => setForm("leave")}>
                <Icon name="plus" size={14} /> Leave
              </button>
              <button type="button" className="chat-chip" onClick={() => setForm("certificate")}>
                <Icon name="plus" size={14} /> Certificate
              </button>
            </span>
          }
        />
      </section>
    </>
  );
}

// Leave or certificate request; it appears in the conversation as a card.
function RequestForm({ child, kind, onCancel, onSent }) {
  const [form, setForm] = useState({ kind, subject: "", body: "", leave_from: today(), leave_to: today(), certificate_type: CERTIFICATES[0] });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  const first = child.name.split(" ")[0];

  function subjectFor(f) {
    if (f.subject.trim()) return f.subject.trim();
    if (f.kind === "leave") return `Leave for ${first}`;
    if (f.kind === "certificate") return `${f.certificate_type} for ${first}`;
    return "";
  }

  async function submit(e) {
    e.preventDefault();
    const subject = subjectFor(form);
    if (!subject) return setError("Add a subject for your message.");
    if (form.kind === "leave" && form.leave_to < form.leave_from) return setError("The last day can’t be before the first day.");
    setBusy(true);
    setError("");
    try {
      await createParentRequest(child.id, {
        kind: form.kind,
        subject,
        body: form.body.trim(),
        leave_from: form.kind === "leave" ? form.leave_from : null,
        leave_to: form.kind === "leave" ? form.leave_to : null,
        certificate_type: form.kind === "certificate" ? form.certificate_type : null,
      });
      onSent();
    } catch {
      setError("Couldn’t send the request. Please try again.");
      setBusy(false);
    }
  }

  // A sheet over the conversation (phones: from the bottom).
  return (
    <div className="modal-backdrop" onClick={onCancel}>
    <form className="modal pa-card pa-form pa-request-sheet" onSubmit={submit} onClick={(e) => e.stopPropagation()}>
      <h2 className="pa-h2">{kind === "leave" ? `Leave for ${first}` : `Certificate for ${first}`}</h2>
      {form.kind === "leave" && (
        <div className="pa-dates">
          <label>
            <span>From</span>
            <input type="date" className="input" value={form.leave_from} onChange={set("leave_from")} required />
          </label>
          <label>
            <span>To</span>
            <input type="date" className="input" value={form.leave_to} min={form.leave_from} onChange={set("leave_to")} required />
          </label>
        </div>
      )}
      {form.kind === "certificate" && (
        <label>
          <span>Certificate</span>
          <select className="select" value={form.certificate_type} onChange={set("certificate_type")}>
            {CERTIFICATES.map((c) => (
              <option key={c}>{c}</option>
            ))}
          </select>
        </label>
      )}
      <label>
        <span>{form.kind === "leave" ? "Reason" : "Details"}</span>
        <textarea className="textarea" rows={3} value={form.body} onChange={set("body")} maxLength={2000} />
      </label>
      {error && <p className="field-error">{error}</p>}
      <div className="pa-form-foot">
        <button type="button" className="btn btn-secondary" onClick={onCancel}>
          Cancel
        </button>
        <button className="btn btn-primary" disabled={busy}>
          {busy ? "Sending…" : "Send"}
        </button>
      </div>
    </form>
    </div>
  );
}
