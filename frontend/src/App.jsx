import Empty from "./components/Empty.jsx";
import StudentActions from "./components/StudentActions.jsx";
import { Suspense, lazy, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import InstallPrompt from "./components/InstallPrompt.jsx";
import TopBar from "./components/TopBar.jsx";
import PersonCard from "./components/PersonCard.jsx";
import Grid from "./components/Grid.jsx";
import PhotoUpgrade from "./components/PhotoUpgrade.jsx";
import { gradeOptions, gradeRank, gradesText } from "./components/GradeFilter.jsx";
import FilterSheet, { SortArrow } from "./components/FilterSheet.jsx";
import Icon from "./components/Icon.jsx";
import { gradeLabel, setGradeLabels } from "./components/PersonCard.jsx";
import SessionSelect from "./components/SessionSelect.jsx";
import ExportButton from "./components/ExportButton.jsx";
import GlobalSearch from "./components/GlobalSearch.jsx";
import QuickActions from "./components/QuickActions.jsx";
import { useWide } from "./components/HomeTrend.jsx";
import HomePage from "./components/HomePage.jsx";
import ClassAllocationGate from "./components/ClassAllocationGate.jsx";
import NoticeBoard from "./components/NoticeBoard.jsx";
import CalendarPage from "./components/CalendarPage.jsx";
import { attendanceOverview, countFeeStructureRequests, countPendingRequests, listAssignments, listGrades, listRoutes, loadAttendance, monthDues, sessionResultPercents, staffInbox } from "./data/api.js";
import StatCards from "./components/StatCards.jsx";
import { useAuth } from "./components/AuthGate.jsx";
import { usePeople } from "./data/usePeople.js";
import { useSessions } from "./data/useSessions.js";
import { forget, swr } from "./data/cache.js";
import { onNotificationOpen, syncPush } from "./pwa/push.js";
import { onFresh } from "./pwa/fresh.js";
import { useSchoolBranding } from "./pwa/branding.js";
import UpdatePrompt from "./components/UpdatePrompt.jsx";
import { useSwipeTabs } from "./pwa/swipeTabs.js";
import { usePageHistory } from "./pwa/pageHistory.js";
import { usePullRefresh } from "./pwa/pullRefresh.js";
import { useDemiSwipe } from "./pwa/demiSwipe.js";
import DemiPeek from "./components/DemiPeek.jsx";
import { demiAsks } from "./data/demiAsks.js";
import { PermsContext, useMyPermissions } from "./data/permissions.js";
import { SCREEN_AT, SECTION_OF, listScreens } from "./data/screens.js";
import { NEEDS } from "./data/needs.js";
import { CERT_KINDS } from "./data/certKinds.js";
import { AiCard, InsightsButton, useInsights } from "./components/AiInsights.jsx";
import { primeVoice } from "./components/voicePlayer.js";
import { followSchoolAccent } from "./data/accent.js";

const SEARCH_KEYS = {
  students: ["name", "parent_name", "mother_name", "admission_no", "class", "section", "roll_no", "parent_phone", "father_phone", "mother_phone", "srn", "city"],
  employees: ["name", "designation", "department", "employee_no"],
};

// The Students tile's label for the gender filter.
const GENDER_WHO = { F: "Girls", M: "Boys", none: "Students without a gender" };


// Each screen's code loads when it's first needed, and is fetched in the
// background once the app is up, so switching tabs never waits for it.
const SCREENS = {
  HomeworkPage: () => import("./components/HomeworkPage.jsx"),
  AdmissionsPage: () => import("./components/AdmissionsPage.jsx"),
  AddModal: () => import("./components/AddModal.jsx"),
  ProfileModal: () => import("./components/ProfileModal.jsx"),
  ImportModal: () => import("./components/ImportModal.jsx"),
  TeamPage: () => import("./components/TeamPage.jsx"),
  TransportRoutes: () => import("./components/TransportRoutes.jsx"),
  FeesPage: () => import("./components/FeesPage.jsx"),
  InboxPage: () => import("./components/InboxPage.jsx"),
  MarksPage: () => import("./components/MarksPage.jsx"),
  ResultsReview: () => import("./components/ResultsReview.jsx"),
  CollectFee: () => import("./components/CollectFee.jsx"),
};
const HomeworkPage = lazy(SCREENS.HomeworkPage);
const AdmissionsPage = lazy(SCREENS.AdmissionsPage);
const VisitorsPage = lazy(() => import("./components/VisitorsPage.jsx"));
const CertificatesRegister = lazy(() => import("./components/CertificatesTab.jsx").then((m) => ({ default: m.CertificatesRegister })));
const AddModal = lazy(SCREENS.AddModal);
const ProfileModal = lazy(SCREENS.ProfileModal);
const ImportModal = lazy(SCREENS.ImportModal);
const TeamPage = lazy(SCREENS.TeamPage);
const TransportRoutes = lazy(SCREENS.TransportRoutes);
const FeesPage = lazy(SCREENS.FeesPage);
const InboxPage = lazy(SCREENS.InboxPage);
const MarksPage = lazy(SCREENS.MarksPage);
const ResultsReview = lazy(SCREENS.ResultsReview);
const CollectFee = lazy(SCREENS.CollectFee);
const StudentMap = lazy(() => import("./components/StudentMap.jsx"));
const MyProfile = lazy(() => import("./components/MyProfile.jsx"));
const OrgChart = lazy(() => import("./components/OrgChart.jsx"));
const StaffCheckins = lazy(() => import("./components/StaffCheckins.jsx"));
const EmployeePage = lazy(() => import("./components/EmployeePage.jsx"));
const WaNews = lazy(() => import("./components/WaInbox.jsx").then((m) => ({ default: m.WaNews })));
const NameEmployee = lazy(() => import("./components/EmployeePage.jsx").then((m) => ({ default: m.NameEmployee })));
const loadConcierge = () => import("./components/Concierge.jsx");
const Concierge = lazy(loadConcierge);
// Today's attendance added up, from the per-class overview
const attendanceTotals = (rows) => ({
  present: rows.reduce((t, r) => t + Number(r.present) + Number(r.late), 0),
  absent: rows.reduce((t, r) => t + Number(r.absent), 0),
  leave: rows.reduce((t, r) => t + Number(r.on_leave), 0),
  marked: rows.reduce((t, r) => t + Number(r.students) - Number(r.unmarked), 0),
  notMarked: rows.filter((r) => Number(r.unmarked) > 0).length,
  classes: rows.length,
});

// Small things kept on this device; private windows just don't keep them
const readKey = (k) => {
  try {
    return localStorage.getItem(k) ?? 0;
  } catch {
    return 0;
  }
};
const keepKey = (k, v) => {
  try {
    localStorage.setItem(k, v);
  } catch {
    // fine
  }
};

// The page open in this browser tab and its tab, so a reload stays there
// (sessionStorage: one per browser tab, gone when it closes).
const PAGE_KEY = "godview.page";
const lastPage = (() => {
  if (window.location.hash === "#upi-statement") return { mode: "fees", feesView: "overview" };
  try {
    return JSON.parse(sessionStorage.getItem(PAGE_KEY) ?? "{}") ?? {};
  } catch {
    return {};
  }
})();

export default function App() {
  // Everyone lands on Home, or where they were before a reload.
  const [mode, setMode] = useState(lastPage.mode ?? "home");
  // Each page's tab, kept here so anything can open a screen directly.
  const [academicsView, setAcademicsView] = useState(lastPage.academicsView ?? "homework");
  const [feesView, setFeesView] = useState(lastPage.feesView ?? "overview");
  const [plannerView, setPlannerView] = useState(lastPage.plannerView ?? "calendar");
  const [inboxView, setInboxView] = useState(lastPage.inboxView ?? "all");
  const [admissionsView, setAdmissionsView] = useState(lastPage.admissionsView ?? "enquiry");
  const [certKind, setCertKind] = useState(lastPage.certKind ?? ""); // certificates listed: "" for all
  const [query, setQuery] = useState("");
  // Transport: the map starts as a small preview ("routes"); "map" opens it.
  const [view, setView] = useState("routes");
  // Full-screen map: Escape closes it, and the page behind doesn't scroll.
  useEffect(() => {
    if (view !== "map") return;
    const onKey = (e) => e.key === "Escape" && setView("routes");
    window.addEventListener("keydown", onKey);
    document.documentElement.classList.add("map-open");
    return () => {
      window.removeEventListener("keydown", onKey);
      document.documentElement.classList.remove("map-open");
    };
  }, [view]);
  const [adding, setAdding] = useState(false);
  const [openId, setOpenId] = useState(null);
  const [openTab, setOpenTab] = useState("details");
  // The assistant, full screen at /avatar.
  const [asking, setAsking] = useState(false);
  // Demi being pulled down over Home on a phone, and came that way
  const [askPeek, setAskPeek] = useState(false);
  const [askPulled, setAskPulled] = useState(false);
  const [pickedGrades, setPickedGrades] = useState([]); // picked grades; none means all
  // Show only students with something missing (data/needs.js), or none
  const [needPick, setNeedPick] = useState(null);
  // Transport: everyone, only those on the bus ("bus"), or those not on it ("none")
  const [busPick, setBusPick] = useState(null);
  // Gender: everyone, girls ("F"), boys ("M") or those with none recorded ("none")
  const [genderPick, setGenderPick] = useState(null);
  // Fees: everyone, or only those with a fee due this month still unpaid ("month")
  const [feePick, setFeePick] = useState(null);
  // This month's unpaid dues per student (Map), loaded when feePick is on; "error" if that failed
  const [monthDue, setMonthDue] = useState(null);
  const now = new Date();
  const thisMonth = now.toLocaleDateString("en-CA").slice(0, 7); // "YYYY-MM", device time
  const monthName = now.toLocaleDateString("en-IN", { month: "long" });
  const [statusPick, setStatusPick] = useState("active"); // active | inactive
  // Staff page: former staff (who left) instead of the current team
  const [showFormer, setShowFormer] = useState(false);
  const [importing, setImporting] = useState(false);
  const [pickedSession, setPickedSession] = useState(null);
  const { school, schools, role, user, setSchool } = useAuth();
  // The browser tab shows the school (logo and name), not Godview.
  // An owner's app also makes the school's home screen icon (pwa/branding.js).
  useSchoolBranding(school, { owner: role === "owner" });
  // Buttons, links and Home's main card in the school's colour (data/accent.js).
  useEffect(() => followSchoolAccent(school.theme_color), [school.theme_color]);
  const isOwner = role === "owner";
  const isAdmin = role === "owner" || role === "admin";
  // Principal: sees students, attendance, homework, requests and employees
  // across the school, and changes nothing (no imports, exports or edits).
  const isPrincipal = role === "principal";
  // Accountant: fees across the school (as the owner allows), student
  // records read-only, no classroom screens.
  const isAccountant = role === "accountant";
  // Academic head: checks every teacher's results (as the owner allows),
  // records read-only, no parent chats or classroom screens.
  const isAcademicHead = role === "academic_head";
  // Receptionist: admissions and certificates at the front desk (as the
  // owner allows), no parent chats or classroom screens.
  const isReceptionist = role === "receptionist";
  // Principal, accountant, academic head and receptionist: the whole school.
  const readsAll = isPrincipal || isAccountant || isAcademicHead || isReceptionist;
  // Homework, syllabus, datesheet, timetable and parent chats
  const classroom = !isAccountant && !isAcademicHead && !isReceptionist;
  // Owners, admins, the principal and accountants: they see the whole school.
  const leads = isAdmin || readsAll;
  // Role permissions: what the owner lets this person see (1) and change
  // (2) in each area (data/permissions.js; the database enforces them).
  const perms = useMyPermissions(school.id, role);
  const seesFees = leads && perms.fees >= 1;
  const editsFees = seesFees && perms.fees >= 2;
  const seesAdmissions = leads && perms.admissions >= 1;
  const seesCertificates = leads && perms.certificates >= 1;
  const seesTransport = leads && perms.transport >= 1;
  const seesStaff = leads && perms.staff >= 1;
  // Owners and admins on a phone: Excel uploads and exports, reports and the
  // fee structure stay on computers. Parents and teachers keep everything.
  const wideScreen = useWide();
  const computerOnly = isAdmin && !wideScreen;
  // Demi, the assistant: Premium, for everyone the owner has it on for. The
  // server reads the facts for anyone but owners, admins and the principal.
  const canAsk = perms.assistant >= 1 && school.plan === "premium";
  const demiLeads = isAdmin || isPrincipal;
  const [pendingCount, setPendingCount] = useState(0);
  // Owners: admins' fee structure changes waiting for approval
  const [structureCount, setStructureCount] = useState(0);
  const refreshStructureCount = useCallback(() => {
    if (isOwner) countFeeStructureRequests(school.id).then(setStructureCount, () => {});
  }, [isOwner, school.id]);
  // Inbox badge: conversations with unread parent messages or open requests.
  const [inboxCount, setInboxCount] = useState(0);
  const [chatCount, setChatCount] = useState(0); // waiting on WhatsApp (WaNews)
  // Badges refresh on opening, every minute, and when the app comes back to
  // the screen; not on every tab switch. (Inbox and Staff update them too.)
  useEffect(() => {
    const refresh = () => {
      if (document.visibilityState === "hidden") return;
      if (isOwner) countPendingRequests(school.id).then(setPendingCount, () => {});
      refreshStructureCount();
      staffInbox(school.id).then(
        (rows) => setInboxCount(rows.filter((t) => Number(t.unread) > 0 || Number(t.open_requests) > 0).length),
        () => {}
      );
    };
    refresh();
    const t = setInterval(refresh, 60000);
    const stop = onFresh(refresh); // back on screen, or a notification came in
    return () => {
      clearInterval(t);
      stop();
    };
  }, [isOwner, school.id, refreshStructureCount]);
  const { sessions, current: currentSession, reload: reloadSessions } = useSessions(school.id);

  // Warm the other screens' code in the background.
  useEffect(() => {
    const warm = () => Object.values(SCREENS).forEach((load) => load().catch(() => {}));
    const id = "requestIdleCallback" in window ? requestIdleCallback(warm, { timeout: 2500 }) : setTimeout(warm, 1500);
    return () => ("cancelIdleCallback" in window ? cancelIdleCallback(id) : clearTimeout(id));
  }, []);

  // The pinned search strip frosts only once the page has scrolled.
  useEffect(() => {
    const root = document.documentElement;
    const onScroll = () => root.classList.toggle("is-scrolled", window.scrollY > 4);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      window.removeEventListener("scroll", onScroll);
      root.classList.remove("is-scrolled");
    };
  }, []);

  // Teachers see Attendance only when they're a class's class teacher
  // (in-charge) this session; owners, admins and the principal always do.
  // `myAssignments` is null until loaded, so a teacher never flashes the
  // class-picker before we actually know whether they have any.
  const [myAssignments, setMyAssignments] = useState(null);
  useEffect(() => {
    if (role !== "teacher" || !currentSession) return;
    listAssignments(school.id).then(
      (rows) => setMyAssignments(rows.filter((a) => a.email === user.email && a.session_id === currentSession.id)),
      () => setMyAssignments([])
    );
  }, [role, school.id, currentSession, user.email]);
  const isClassTeacher = (myAssignments ?? []).some((a) => a.is_class_teacher);
  const seesAttendance = (role !== "teacher" || isClassTeacher) && perms.attendance >= 1;
  // A teacher with no classes this session picks them first, before anything else.
  const needsClasses = role === "teacher" && Boolean(currentSession) && myAssignments !== null && myAssignments.length === 0;

  // The school's grade list (names and sections); grade names everywhere use it.
  const [schoolGrades, setSchoolGrades] = useState([]);
  const loadGrades = useCallback(() => {
    swr(
      `grades:${school.id}`,
      () => listGrades(school.id),
      (rows) => {
        setGradeLabels(rows);
        setSchoolGrades(rows);
      },
      { persist: true }
    ).catch(() => {});
  }, [school.id]);
  useEffect(() => {
    loadGrades();
  }, [loadGrades]);

  // Bus routes with their stops (for the Add student card, profiles, Owner).
  const [routes, setRoutes] = useState([]);
  // Staff: the people (employees) and, for the owner, who can sign in.
  const [staffTab, setStaffTab] = useState(lastPage.staffTab ?? "people");
  const page = { mode, academicsView, feesView, plannerView, inboxView, admissionsView, certKind, staffTab };
  usePageHistory(page, (p) => {
    setMode(p.mode);
    setAcademicsView(p.academicsView);
    setFeesView(p.feesView);
    setPlannerView(p.plannerView);
    setInboxView(p.inboxView);
    setAdmissionsView(p.admissionsView);
    setCertKind(p.certKind);
    setStaffTab(p.staffTab);
  });
  useEffect(() => {
    try {
      sessionStorage.setItem(PAGE_KEY, JSON.stringify({ mode, academicsView, feesView, plannerView, inboxView, admissionsView, certKind, staffTab }));
    } catch {
      // Private mode without storage: a reload goes Home, as before.
    }
  }, [mode, academicsView, feesView, plannerView, inboxView, admissionsView, certKind, staffTab]);
  // Staff > People as cards or as the org chart, kept on this device.
  const [staffView, setStaffView] = useState(() => {
    try {
      return localStorage.getItem("godview.staffView") === "chart" ? "chart" : "list";
    } catch {
      return "list";
    }
  });
  const chooseStaffView = (v) => {
    setStaffView(v);
    try {
      localStorage.setItem("godview.staffView", v);
    } catch {
      /* private mode: fine */
    }
  };
  // School settings (profile) or the Transport tab.
  const openOwner = (tab) => switchMode(tab === "transport" ? "transport" : "team");
  const loadRoutes = useCallback(
    () => swr(`routes:${school.id}`, () => listRoutes(school.id), setRoutes, { persist: true }).catch(() => {}),
    [school.id]
  );
  useEffect(() => {
    loadRoutes();
  }, [loadRoutes]);
  const sessionId = pickedSession ?? currentSession?.id;
  // Fees, Requests and Team work on the session's students.
  const dataMode = mode === "employees" ? "employees" : "students";
  const { people, loading, source, errorText, add, patch, drop, reload, revalidate } = usePeople(dataMode, school.id, sessionId);

  // Past sessions are history: shown, not edited.
  const viewOnly = mode !== "employees" && Boolean(currentSession) && sessionId !== currentSession.id;
  // Records: owners/admins. Photos, notes, results: anyone who can see the student.
  const canEdit = source === "supabase" && !viewOnly && isAdmin;
  const canWrite = source === "supabase" && !viewOnly && !readsAll;
  // Entering results: teachers for their classes, the office for any class.
  const writesResults = source === "supabase" && !viewOnly && perms.results >= 2;
  // Principal and academic head (results View): every class's results, read-only
  const reviewsResults = !writesResults && leads && source === "supabase" && perms.results >= 1;
  // AI insights (Premium): Transport on its page, Results on Students
  const insT = useInsights(school, "transport", seesTransport && mode === "transport");
  const insS = useInsights(school, "staff", seesStaff && !viewOnly && source === "supabase" && mode === "employees" && staffTab === "people");
  const insR = useInsights(school, "results", leads && perms.results >= 1 && !viewOnly && source === "supabase" && mode === "students");

  // Students and staff who left stay in the database (history) but aren't
  // shown; the Staff page can list former staff instead.
  // Ordered by grade (Nursery → 12), then section, then name.
  const formerOnly = mode === "employees" && showFormer;
  const current = useMemo(
    () =>
      people
        .filter((p) => (formerOnly ? p.status === "left" : p.status !== "left"))
        .sort(
          (a, b) =>
            gradeRank(a.class ?? "") - gradeRank(b.class ?? "") ||
            String(a.section ?? "").localeCompare(String(b.section ?? "")) ||
            String(a.name ?? "").localeCompare(String(b.name ?? ""))
        ),
    [people, formerOnly]
  );
  const formerCount = mode === "employees" ? people.filter((p) => p.status === "left").length : 0;
  const [sectionPick, setSectionPick] = useState("");
  const sectionsInSession = useMemo(() => [...new Set(current.map((s) => s.section).filter(Boolean))].sort(), [current]);
  const [recentIds, setRecentIds] = useState([]);
  useEffect(() => {
    setRecentIds([]);
    setSectionPick("");
  }, [school.id, user.id, sessionId]);
  useEffect(() => {
    if (openId && dataMode === "students" && current.some((s) => s.id === openId)) {
      setRecentIds((prev) => prev[0] === openId ? prev : [openId, ...prev.filter((id) => id !== openId)].slice(0, 8));
    }
  }, [openId, dataMode, current]);
  const recentStudents = recentIds.map((id) => current.find((s) => s.id === id)).filter(Boolean);
  const gradeChoices = useMemo(() => (mode === "students" ? gradeOptions(current) : []), [current, mode]);
  const inGrade = useMemo(() => {
    let rows = current;
    if (mode === "students" && sectionPick) rows = rows.filter((p) => p.section === sectionPick);
    if (mode === "students" && pickedGrades.length) rows = rows.filter((p) => pickedGrades.includes(p.class));
    if (mode === "students" && NEEDS[needPick]) rows = rows.filter(NEEDS[needPick].test);
    if (mode === "students" && busPick) rows = rows.filter((p) => Boolean(p.uses_bus) === (busPick === "bus"));
    if (mode === "students" && genderPick) rows = rows.filter((p) => (genderPick === "none" ? !p.gender : p.gender === genderPick));
    if (mode === "students" && feePick === "month") rows = monthDue instanceof Map ? rows.filter((p) => monthDue.has(p.id)) : [];
    if (mode === "students" && statusPick !== "all") rows = rows.filter((p) => (p.status || "active") === statusPick);
    return rows;
  }, [current, mode, sectionPick, pickedGrades, needPick, busPick, genderPick, feePick, monthDue, statusPick]);

  const visible = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return inGrade;
    const phone = /^[+\d ()-]+$/.test(q) ? q.replace(/\D/g, "") : "";
    return inGrade.filter((p) =>
      (mode === "students" && phone.length >= 4 && [p.parent_phone, p.father_phone, p.mother_phone, p.admission_no].some((v) => String(v ?? "").replace(/\D/g, "").includes(phone))) ||
      SEARCH_KEYS[mode].some((k) => String(p[k] ?? "").toLowerCase().includes(q))
    );
  }, [inGrade, query, mode]);

  // Sort picked on the Students page: { by: grade | fee | perf, dir: asc |
  // desc }, kept on this device. Owners and admins start on the biggest dues
  // first; teachers (and the principal) start on the lowest results first.
  const sortKey = `godview.sort.${school.id}.${user.email}`;
  const [sortPick, setSortPick] = useState(() => {
    try {
      return JSON.parse(localStorage.getItem(sortKey) || "null");
    } catch {
      return null;
    }
  });
  const chooseSort = (next) => {
    setSortPick(next);
    try {
      localStorage.setItem(sortKey, JSON.stringify(next));
    } catch {
      /* private mode: fine */
    }
  };
  // Fee sorting is for those who see fees
  const sort =
    sortPick && (sortPick.by !== "fee" || seesFees)
      ? sortPick
      : seesFees
      ? { by: "fee", dir: "desc" }
      : { by: "perf", dir: "asc" };
  const [perf, setPerf] = useState(new Map());
  const needPerf = sort.by === "perf";
  useEffect(() => {
    if (!needPerf || !sessionId || source !== "supabase") return;
    sessionResultPercents(sessionId).then(setPerf, () => setPerf(new Map()));
  }, [needPerf, sessionId, source]);
  const ordered = useMemo(() => {
    if (mode !== "students") return visible;
    const dir = sort.dir === "desc" ? -1 : 1;
    const byGrade = (a, b) => gradeRank(a.class ?? "") - gradeRank(b.class ?? "") || String(a.section ?? "").localeCompare(String(b.section ?? ""));
    const byName = (a, b) => String(a.name ?? "").localeCompare(String(b.name ?? ""));
    return [...visible].sort((a, b) => {
      if (sort.by === "name") return dir * byName(a, b) || byGrade(a, b);
      if (sort.by === "roll" || sort.by === "admitted") {
        const field = sort.by === "roll" ? "roll_no" : "admission_date";
        const x = String(a[field] ?? "").trim(), y = String(b[field] ?? "").trim();
        if (!x || !y) return x ? -1 : y ? 1 : byName(a, b);
        return dir * x.localeCompare(y, "en", { numeric: true }) || byName(a, b);
      }
      if (sort.by === "grade") return dir * byGrade(a, b) || byName(a, b);
      if (sort.by === "fee") return dir * ((Number(a.fee_due) || 0) - (Number(b.fee_due) || 0)) || byGrade(a, b) || byName(a, b);
      // Performance: students without marks go last either way
      const pa = perf.get(a.id) ?? null;
      const pb = perf.get(b.id) ?? null;
      if (pa === null || pb === null) return pa === null ? (pb === null ? byGrade(a, b) || byName(a, b) : 1) : -1;
      return dir * (pa - pb) || byGrade(a, b) || byName(a, b);
    });
  }, [visible, mode, perf, sort]);

  // On the Students page the profile follows the filtered grid; elsewhere
  // (Fees, Requests) any student in the session can be opened.
  // A classmate opened from a profile may be outside the filtered grid.
  const profileList = (mode === "students" || mode === "employees") && (!openId || visible.some((p) => p.id === openId)) ? visible : current;
  const openIndex = profileList.findIndex((p) => p.id === openId);
  // Students open as a full page at /students/<id>: the browser's (or
  // phone's) Back button returns to the list, at the same scroll position.
  const listScroll = useRef(0);
  const closeProfile = useCallback(() => {
    if (window.history.state?.student) window.history.back();
    else {
      setOpenId(null);
      if (window.location.pathname.startsWith("/students/")) window.history.replaceState({ page: window.history.state?.page }, "", "/");
    }
  }, []);
  const openStudent = useCallback(
    (id, tab = "details") => {
      setOpenTab(tab);
      if (dataMode === "students") {
        if (!window.history.state?.student) listScroll.current = window.scrollY;
        const url = `/students/${id}`;
        if (window.history.state?.student) window.history.replaceState({ page: window.history.state.page, student: id }, "", url);
        else window.history.pushState({ page: window.history.state?.page, student: id }, "", url);
      }
      setOpenId(id);
    },
    [dataMode]
  );
  useEffect(() => {
    const onPop = (e) => {
      setOpenId(e.state?.student ?? null);
      setAsking(Boolean(e.state?.avatar));
    };
    window.addEventListener("popstate", onPop);
    // A link straight to /students/<id> (e.g. after a reload).
    const m = /^\/students\/([0-9a-f-]{36})$/.exec(window.location.pathname);
    if (m) {
      // On Students, so that tab is lit and Back goes to the list.
      setMode("students");
      setOpenId(m[1]);
      // History as if opened from the list: the list underneath, the
      // student on top. Otherwise Back (or closing the chat) lands on an
      // entry that isn't the student and closes the page.
      if (!window.history.state?.student) {
        const url = window.location.pathname + window.location.search;
        const list = { ...page, mode: "students" };
        window.history.replaceState({ page: list }, "", "/");
        window.history.pushState({ page: list, student: m[1] }, "", url);
      }
    }
    // A link straight to /avatar: Home underneath, so Back closes it.
    if (window.location.pathname === "/avatar") {
      window.history.replaceState({ page }, "", "/");
      if (canAsk) {
        window.history.pushState({ page, avatar: true }, "", "/avatar");
        setAsking(true);
      }
    }
    return () => window.removeEventListener("popstate", onPop);
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const studentPage = openIndex !== -1 && dataMode === "students";
  // Top of the page when a student opens; back where you were when it closes.
  useLayoutEffect(() => {
    window.scrollTo(0, studentPage ? 0 : listScroll.current);
  }, [studentPage, openId]); // eslint-disable-line react-hooks/exhaustive-deps
  // A new page opens at its top
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
  }, [mode]);

  // Opens a section or any screen in it (data/screens.js).
  function switchMode(next) {
    // Office has no page of its own: its first screen this person has.
    if (next === "office") next = screens.find((s) => s.section === "office")?.key ?? "students";
    const [page, tab] = SCREEN_AT[next] ?? [next];
    // A + action opens its form once; moving between pages clears it.
    setQuick({ kind: "", at: 0 });
    if (next === "people" || next === "org-chart") chooseStaffView(next === "people" ? "list" : "chart");
    const setTab = { homework: setAcademicsView, fees: setFeesView, calendar: setPlannerView, employees: setStaffTab, requests: setInboxView }[page];
    const first = { homework: seesAttendance ? "attendance" : classroom ? "homework" : "results", fees: "overview", calendar: "calendar", employees: "people", requests: "all" }[page];
    if (page === mode) {
      // The lit section again: out of a profile, or back to its first tab
      const now = { homework: academicsView, fees: feesView, calendar: plannerView, employees: staffTab, requests: inboxView }[page];
      if (openId !== null && tab && tab !== now) setOpenId(null);
      else if (openId !== null) return closeProfile();
      setTab?.(tab ?? first);
      return;
    }
    setMode(page);
    setTab?.(tab ?? first);
    setQuery("");
    setSectionPick("");
    setPickedGrades([]);
    setStatusPick("active");
    setOpenId(null);
  }

  const selectedSession = sessions.find((s) => s.id === sessionId);
  const currentLabel = selectedSession?.name ?? "";

  function switchSession(id) {
    setPickedSession(id);
    setSectionPick("");
    setPickedGrades([]);
    setOpenId(null);
  }

  const isStudents = mode === "students";
  const title = isStudents ? "Students" : "Staff";

  // Today's attendance for the overview cards: the whole school for leads
  // (the same remembered numbers as the Attendance page), a teacher's own
  // students otherwise.
  const todayIso = (() => {
    const d = new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  })();
  const [today, setToday] = useState(null); // { present, absent, marked }
  useEffect(() => {
    if ((mode !== "students" && mode !== "home") || !currentSession || viewOnly) return;
    if (leads) {
      if (perms.attendance < 1) return setToday(null);
      swr(`att-overview:${currentSession.id}:${todayIso}`, () => attendanceOverview(currentSession.id, todayIso), (rows) =>
        setToday({ ...attendanceTotals(rows), rows })
      ).catch(() => {});
    } else {
      swr(`att-day:${currentSession.id}:${todayIso}`, () => loadAttendance(currentSession.id, todayIso), (rows) => {
        const mine = new Set(current.map((p) => p.id));
        const own = rows.filter((r) => mine.has(r.student_id));
        setToday({
          present: own.filter((r) => r.status === "present" || r.status === "late").length,
          absent: own.filter((r) => r.status === "absent").length,
          leave: own.filter((r) => r.status === "leave").length,
          marked: own.length,
          own,
        });
      }).catch(() => {});
    }
  }, [mode, currentSession, viewOnly, leads, todayIso, current, perms.attendance]);

  const insHere = isStudents ? insR : insS;
  const filtered = Boolean(query.trim()) || (isStudents && (sectionPick || pickedGrades.length > 0 || needPick || busPick || genderPick || feePick || statusPick !== "active"));
  const showInsights = insHere.on && !filtered;
  // Today's attendance for who's showing. The school's numbers are per class,
  // so they narrow by grade but not by a search; a teacher's are per student.
  const todayShown = (() => {
    if (!filtered) return today;
    if (today?.own) {
      const ids = new Set(visible.map((p) => p.id));
      const own = today.own.filter((r) => ids.has(r.student_id));
      return { present: own.filter((r) => r.status === "present" || r.status === "late").length, marked: own.length };
    }
    if (today?.rows && !sectionPick && !query.trim() && !needPick && !busPick && !genderPick && !feePick && statusPick === "active") return attendanceTotals(today.rows.filter((r) => pickedGrades.includes(r.class)));
    return null;
  })();

  // Tiles at the top of Students and Staff: one number and a word each.
  const overview = (() => {
    // Shown while loading too, so the toolbar under the tiles stays put
    if (isStudents) {
      // One tile: how many students, with who's inactive and today's attendance
      const inactive = visible.filter((p) => p.status === "inactive").length;
      const present = todayShown?.marked ? `${todayShown.present.toLocaleString("en-IN")} present today` : null;
      // This month's unpaid total for the students showing
      const monthTotal = feePick && monthDue instanceof Map ? visible.reduce((t, p) => t + (monthDue.get(p.id) ?? 0), 0) : 0;
      const who = query.trim() ? "Matching students" : NEEDS[needPick] ? NEEDS[needPick].title : busPick ? (busPick === "bus" ? "Students on the bus" : "Students not on the bus") : genderPick ? (statusPick === "inactive" ? `Inactive ${GENDER_WHO[genderPick].toLowerCase()}` : GENDER_WHO[genderPick]) : feePick ? `Fee due in ${monthName}` : statusPick === "active" ? "Active students" : statusPick === "inactive" ? "Inactive students" : leads ? "Students" : "My students";
      return [
        {
          color: "indigo",
          label: pickedGrades.length && !query.trim() && !needPick && !busPick ? `${who} in ${gradesText(pickedGrades)}` : who,
          // Active students only, unless the filter asks for inactive ones
          value: loading || (feePick && monthDue === null) ? undefined : statusPick === "inactive" ? visible.length : visible.length - inactive,
          note: ((inactive > 0 && statusPick !== "inactive") || present || todayShown?.notMarked > 0 || monthTotal > 0) && (
            <span className="sw-facts">
              {monthTotal > 0 && <span>₹{Math.round(monthTotal).toLocaleString("en-IN")} due in {monthName}</span>}
              {inactive > 0 && statusPick !== "inactive" && <span>{inactive.toLocaleString("en-IN")} inactive</span>}
              {present &&
                (seesAttendance ? (
                  <button type="button" className="link-btn" onClick={() => switchMode("attendance")}>
                    {present}
                  </button>
                ) : (
                  <span>{present}</span>
                ))}
              {todayShown?.notMarked > 0 && <span>{todayShown.notMarked.toLocaleString("en-IN")} {todayShown.notMarked === 1 ? "class" : "classes"} incomplete</span>}
            </span>
          ),
        },
      ];
    }
    // One tile: how many staff, with who teaches and who's inactive
    const teaching = visible.filter((p) => /teach|prt|tgt|pgt|lecturer|faculty/i.test(`${p.designation ?? ""} ${p.department ?? ""}`)).length;
    const inactive = visible.filter((p) => p.status === "inactive").length;
    const leaving = visible.filter((p) => p.left_on && p.status !== "left").length;
    if (formerOnly) {
      return [
        {
          color: "pink",
          label: query.trim() ? "Matching former staff" : "Former staff",
          value: loading ? undefined : visible.length,
          note: (
            <span className="sw-facts">
              <button type="button" className="link-btn" onClick={() => setShowFormer(false)}>
                Back to current staff
              </button>
            </span>
          ),
        },
      ];
    }
    return [
      {
        color: "pink",
        label: query.trim() ? "Matching staff" : "Staff",
        value: loading ? undefined : visible.length,
        note: !loading && (visible.length > 0 || formerCount > 0) && (
          <span className="sw-facts">
            {visible.length > 0 && <span>{teaching.toLocaleString("en-IN")} teaching</span>}
            {visible.length > 0 && <span>{(visible.length - teaching).toLocaleString("en-IN")} other staff</span>}
            {inactive > 0 && <span>{inactive.toLocaleString("en-IN")} inactive</span>}
            {leaving > 0 && <span>{leaving.toLocaleString("en-IN")} leaving</span>}
            {formerCount > 0 && (
              <button type="button" className="link-btn" onClick={() => setShowFormer(true)}>
                {formerCount.toLocaleString("en-IN")} former
              </button>
            )}
          </span>
        ),
      },
    ];
  })();
  // The AI employee: for the people who run the school. The owner names her
  // the first time they open Home ("Later" asks again in a few days).
  const hasEmployee = (isAdmin || isPrincipal) && "ai_name" in school;
  const laterKey = `gv-ai-name:${school.id}`;
  const [namedLater, setNamedLater] = useState(false);
  const askHerName = isOwner && hasEmployee && !school.ai_name && !namedLater && mode === "home" && perms.ready && !loading && !asking && Date.now() - Number(readKey(laterKey)) > 3 * 864e5;
  const herName = useCallback((name) => setSchool({ ...school, ai_name: name }), [school, setSchool]);
  const nameLater = useCallback(() => {
    keepKey(laterKey, Date.now());
    setNamedLater(true);
  }, [laterKey]);
  const screens = listScreens({ employee: hasEmployee, isAdmin, isOwner, leads, classroom, seesAttendance, canWrite: writesResults, reviewsResults, computerOnly, pendingCount, chatCount, seesFees, editsFees, structureCount, seesAdmissions, seesCertificates, seesTransport, seesStaff, seesNotices: perms.notices >= 1 });
  // A page kept from before a reload that this person can't open any more
  // (their role or access changed): Home instead.
  useEffect(() => {
    if (!perms.ready || mode === "home") return;
    const pages = new Set(["home", "students", "me", "team", ...screens.map((s) => SCREEN_AT[s.key]?.[0] ?? s.key)]);
    if (!pages.has(mode)) setMode("home");
  }, [perms.ready, screens, mode]);
  // The top bar has every section, so nothing is more than one row of tabs
  // away (data/screens.js). School settings are in the account menu.
  const sections = [
    ["home", "Home"],
    ["students", "Students"],
    ...(screens.some((s) => s.section === "office") ? [["office", "Office"]] : []),
    ...(seesFees ? [["fees", "Fees"]] : []),
    ...(isAccountant || isReceptionist ? [] : [["academics", "Academics"]]),
    ["planner", "Planner"],
    ...(classroom ? [["requests", "Inbox", mode === "requests" ? 0 : inboxCount]] : []),
    ...(seesStaff || isOwner ? [["employees", "Staff", (isOwner ? pendingCount : 0) + chatCount]] : []),
    ...(seesTransport ? [["transport", "Transport"]] : []),
  ];
  // Phones have room for these; More lists everything else directly.
  const barKeys = isAccountant
    ? ["home", "students", ...(seesFees ? ["fees"] : []), "planner"]
    : isAcademicHead
    ? ["home", "students", "academics", "planner"]
    : isReceptionist
    ? ["home", "students", ...(seesAdmissions ? ["admissions"] : []), "planner"]
    : ["home", "students", seesFees ? "fees" : "academics", "requests"];
  const litMode = SECTION_OF[mode] ?? mode;
  // Phones: swipe sideways to the next or previous tab (not on a profile).
  useSwipeTabs(barKeys, litMode, switchMode, !studentPage);
  // Installed app: pull down at the top of a page to reload it.
  usePullRefresh();
  // The + in the middle of the phone tab bar: everything this person can
  // create, wherever they are. Pages open their form when `quick` changes.
  const [quick, setQuick] = useState({ kind: "", at: 0 });
  const [noticeCompose, setNoticeCompose] = useState(false);
  const [calAdding, setCalAdding] = useState(false);
  // Collect fee pop-up, over whatever page is open: {} to pick a student,
  // { student } when one was tapped. feesAt nudges the Fees page to refresh.
  const [actionsFor, setActionsFor] = useState(null);
  const [collect, setCollect] = useState(null);
  const [feesAt, setFeesAt] = useState(0);
  const refreshFees = useCallback(() => {
    forget("fees:");
    setFeesAt((version) => version + 1);
    return reload();
  }, [reload]);
  // A student put on the bus (or moved stop) gets transport dues from the
  // database at once, so fee figures reload after such a change.
  const patchStudent = useCallback(
    (id, fields) => {
      // Saving a profile sends the whole person: only a real change counts
      const was = people.find((p) => p.id === id);
      const busChanged =
        fields &&
        (("uses_bus" in fields && Boolean(fields.uses_bus) !== Boolean(was?.uses_bus)) ||
          ("bus_stop_id" in fields && (fields.bus_stop_id ?? null) !== (was?.bus_stop_id ?? null)));
      patch(id, fields);
      if (busChanged) refreshFees();
    },
    [patch, refreshFees, people]
  );
  // Past sessions, and people who can't see fees, don't get the fee filter
  useEffect(() => {
    if (viewOnly || !seesFees) setFeePick(null);
  }, [viewOnly, seesFees]);
  // "Fee due this month": this month's unpaid dues, again after a fee is collected.
  useEffect(() => {
    if (feePick !== "month" || !sessionId) {
      setMonthDue(null);
      return;
    }
    // A refresh keeps the list on screen until the new figures arrive
    let gone = false;
    monthDues(school.id, sessionId, thisMonth).then(
      (due) => !gone && setMonthDue(due),
      () => !gone && setMonthDue("error")
    );
    return () => {
      gone = true;
    };
  }, [feePick, school.id, sessionId, thisMonth, feesAt]);
  // The common search: the session's students (kept from the Students
  // load, so it works on every page) and a conversation to open in Inbox.
  const [searchStudents, setSearchStudents] = useState([]);
  useEffect(() => {
    if (dataMode === "students" && !loading) setSearchStudents(current);
  }, [dataMode, loading, current]);
  const [openThread, setOpenThread] = useState({ id: null, at: 0 });
  // Notifications: keep this device's subscription current, and open what
  // a tapped notification is about (a conversation, the noticeboard, or a
  // page for the everyday ones).
  const [briefAt, setBriefAt] = useState(0); // the AI staff's morning brief
  const [waChat, setWaChat] = useState(null); // { id, at }: a WhatsApp chat to open there
  const showTarget = useRef(null);
  showTarget.current = ({ thread, notice, go, brief, chat }) => {
    if (notice) return switchMode("notices");
    if (brief) setBriefAt(Date.now());
    if (chat) setWaChat({ id: chat, at: Date.now() });
    if (go) return switchMode(go);
    switchMode("requests");
    setOpenThread({ id: thread, at: Date.now() });
  };
  useEffect(() => {
    syncPush().catch(() => {});
    return onNotificationOpen((to) => showTarget.current(to));
  }, []);
  const globalSearch = (
    <GlobalSearch
      school={school}
      students={searchStudents}
      seesStaff={seesStaff}
      screens={screens}
      onScreen={switchMode}
      onStudent={(id) => {
        switchMode("students");
        openStudent(id);
      }}
      onStaff={(id) => {
        switchMode("employees");
        setStaffTab("people");
        setOpenId(id);
      }}
      onThread={(id) => {
        switchMode("requests");
        setOpenThread({ id, at: Date.now() });
      }}
    />
  );
  const plusActions = [
    ...(canEdit ? [["student", "Add student", "scholar"]] : []),
    // New enquiry isn't here: it's a button on Admissions (Office).
    ...(editsFees && !viewOnly ? [["fee", "Collect fee", "rupee"]] : []),
    // Teachers' daily work: their class register (class in-charges), homework
    // and marks. Owners, admins and the principal see these, not give them.
    ...(role === "teacher" && isClassTeacher && !viewOnly ? [["attendance", "Mark attendance", "register"]] : []),
    ...(role === "teacher" ? [["homework", "Give homework", "book"]] : []),
    ...(role === "teacher" && writesResults ? [["result", "Add result", "chart"]] : []),
    // Exams: teachers for their classes, the office for any class
    ...(role === "teacher" || (isAdmin && !viewOnly) ? [["datesheet", "Add exam", "exam"]] : []),
    ...(perms.notices >= 2 ? [["notice", "Post notice", "notice"]] : []),
    ...(isAdmin && !viewOnly ? [["bulk", "Message parents", "users"]] : []),
    ...(isAdmin ? [["event", "Add to calendar", "calendar"]] : []),
  ];
  function runAction(kind) {
    if (kind === "fee") {
      setCollect({});
      return;
    }
    if (kind === "attendance") return switchMode("attendance");
    if (kind === "event") {
      switchMode("calendar");
      setCalAdding(true);
      return;
    }
    if (kind === "notice") {
      switchMode("notices");
      setNoticeCompose(true);
      return;
    }
    const go = { student: "students", enquiry: "admissions", fee: "fees", homework: "homework", datesheet: "datesheet", staff: "employees", bulk: "requests", result: "marks" }[kind];
    switchMode(go);
    if (kind === "student" || kind === "staff") {
      if (kind === "staff") setStaffTab("people");
      setAdding(true);
    } else {
      setQuick({ kind, at: Date.now() });
    }
  }
  // The assistant: opens as its own history entry, so Back closes it.
  const openAsk = useCallback(() => {
    // This tap unlocks sound on phones, so her greeting can be heard.
    primeVoice();
    setAskPulled(false);
    if (!window.history.state?.avatar) window.history.pushState({ page: window.history.state?.page, avatar: true }, "", "/avatar");
    setAsking(true);
  }, []);
  const closeAsk = useCallback(() => {
    if (window.history.state?.avatar) window.history.back();
    else setAsking(false);
  }, []);
  // What it asked for: the page, a student, a form or the bus map. Its
  // /avatar entry gives way to the page, so Back doesn't reopen it.
  const askAct = useRef(null);
  askAct.current = ({ type, target, id }) => {
    setAsking(false);
    if (window.history.state?.avatar) window.history.replaceState({ page: window.history.state.page }, "", "/");
    if (type === "student") {
      switchMode("students");
      return openStudent(id);
    }
    if (type === "start") return runAction(target);
    if (type === "map") {
      switchMode("transport");
      return setView("map");
    }
    switchMode(target);
  };
  const onAskAct = useCallback((a) => askAct.current(a), []);
  useDemiSwipe({
    enabled: canAsk,
    atHome: mode === "home" && openId === null,
    open: asking,
    onPeek: (on) => {
      setAskPeek(on);
      if (on) setAskPulled(true);
    },
    onOpen: () => {
      if (!window.history.state?.avatar) window.history.pushState({ page: window.history.state?.page, avatar: true }, "", "/avatar");
      setAsking(true);
      setAskPeek(false);
    },
    onLeaveStart: () => mode !== "home" && switchMode("home"),
    onLeave: () => onAskAct({ type: "go", target: "home" }),
  });
  // Ready for the first pull: the code, the list of clips and the still.
  useEffect(() => {
    if (!canAsk || !window.matchMedia("(max-width: 760px)").matches) return;
    const t = setTimeout(() => loadConcierge().then((m) => m.preloadConcierge()).catch(() => {}), 2000);
    return () => clearTimeout(t);
  }, [canAsk]);
  // Pages it can open, each once; the chips are the most used of them.
  // What each section's panel in the top bar offers (computers): big links to
  // its screens, then columns of smaller ones. Everything is one click away.
  const openStudents = (status = "active", grade = null) => {
    switchMode("students");
    setStatusPick(status);
    setSectionPick("");
    setPickedGrades(grade ? [grade] : []);
    setNeedPick(null);
    setBusPick(null);
    setGenderPick(null);
    setFeePick(null);
    setQuery("");
  };
  const actions = (...kinds) => ({
    title: "Quick actions",
    links: plusActions.filter(([k]) => kinds.includes(k)).map(([k, l]) => [l, () => runAction(k)]),
  });
  const screenNow = {
    homework: { attendance: "attendance", homework: "homework", syllabus: "syllabus", results: "marks" }[academicsView],
    fees: { overview: "fees", collection: "collection", class: "class-report", dues: "dues-report", structure: "structure", log: "payment-log" }[feesView],
    calendar: { calendar: "calendar", datesheet: "datesheet", timetable: "timetable", notices: "notices" }[plannerView],
  }[mode];
  const bigLinks = (section, names = {}) => screens.filter((s) => s.section === section).map((s) => [names[s.key] ?? s.label, () => switchMode(s.key), { current: s.key === screenNow }]);
  const menus = {
    home: {
      big: [["Home", () => switchMode("home")], ["My profile", () => switchMode("me")], ...(isAdmin ? [["School settings", () => openOwner("profile")]] : [])],
      columns: [actions(...plusActions.map(([k]) => k))],
    },
    students: {
      big: [
        ["Active", () => openStudents("active"), { current: isStudents && statusPick === "active" }],
        ["Inactive", () => openStudents("inactive"), { current: isStudents && statusPick === "inactive" }],
      ],
      columns: [actions("student", "result"), { title: "Classes", wide: true, links: gradeOptions(searchStudents).map((g) => [gradeLabel(g.value), () => openStudents("active", g.value)]) }],
    },
    // The front office: applicants on their way in, and certificates out.
    office: {
      big: [
        ...(screens.some((s) => s.key === "admissions") ? [["Admissions", () => switchMode("admissions"), { current: mode === "admissions" }]] : []),
        ...(screens.some((s) => s.key === "certificates") ? [["Certificates", () => switchMode("certificates"), { current: mode === "certificates" }]] : []),
        ...(screens.some((s) => s.key === "visitors") ? [["Visitors", () => switchMode("visitors"), { current: mode === "visitors" }]] : []),
      ],
      columns: screens.some((s) => s.key === "admissions") && perms.admissions >= 2 && !viewOnly ? [{ title: "Quick actions", links: [["New enquiry", () => runAction("enquiry")]] }] : [],
    },
    fees: { big: bigLinks("fees", { fees: "Overview", "class-report": "Class-wise", "dues-report": "Month-wise dues", collection: "Report", structure: "Structure", "payment-log": "Payment log" }), columns: [actions("fee", "bulk")] },
    academics: { big: bigLinks("academics"), columns: [actions("attendance", "homework", "result")] },
    planner: { big: bigLinks("planner"), columns: [actions("event", "datesheet", "notice")] },
    requests: {
      big: [
        ["All messages", () => switchMode("requests"), { current: mode === "requests" && inboxView === "all" }],
        ["Unread", () => switchMode("unread"), { current: mode === "requests" && inboxView === "unread" }],
        ["Requests", () => switchMode("open-requests"), { current: mode === "requests" && inboxView === "requests" }],
      ],
      columns: [],
    },
    employees: {
      big: [
        ["People", () => switchMode("people"), { current: mode === "employees" && staffTab === "people" && staffView === "list" }],
        ["Org chart", () => switchMode("org-chart"), { current: mode === "employees" && staffTab === "people" && staffView === "chart" }],
        ...(seesStaff ? [["Attendance", () => switchMode("staff-attendance"), { current: mode === "employees" && staffTab === "checkins" }]] : []),
        ...(isOwner ? [["App access", () => switchMode("access"), { current: mode === "employees" && staffTab === "access", count: pendingCount }]] : []),
        ...(hasEmployee ? [["AI staff", () => switchMode("ai-employee"), { current: mode === "ai-employee", face: true, count: chatCount }]] : []),
      ],
      columns: seesStaff && perms.staff >= 2 ? [{ title: "Quick actions", links: [["Add staff", () => runAction("staff")]] }] : [],
    },
    transport: {
      big: [
        [
          "Routes and buses",
          () => {
            switchMode("transport");
            setView("routes");
            // They're under the map: go to them, once the page has drawn if coming from elsewhere
            setTimeout(() => document.querySelector(".bus-section")?.scrollIntoView({ behavior: "smooth", block: "start" }), 80);
          },
          { current: mode === "transport" && view !== "map" },
        ],
        ["Bus map", () => (switchMode("transport"), setView("map")), { current: mode === "transport" && view === "map" }],
      ],
      columns: [],
    },
  };
  // On Certificates, phones get its kinds in that row instead of a list
  if (mode === "certificates" && !wideScreen) {
    menus.office = {
      ...menus.office,
      big: [["", "All"], ...CERT_KINDS.map(([k, l]) => [k, l.replace(" (SLC / TC)", "")])].map(([k, l]) => [l, () => setCertKind(k), { current: certKind === k }]),
    };
  }
  // On Admissions, phones get just its stages in that row (one row at most)
  if (mode === "admissions" && !wideScreen) {
    menus.office = {
      ...menus.office,
      big: [
        ...[["enquiry", "Enquiries"], ["registered", "Registered"], ["admitted", "Admitted"], ["lost", "Not joining"]].map(([k, l]) => [l, () => setAdmissionsView(k), { current: admissionsView === k }]),
      ],
    };
  }
  // Where you are, for the phone's small heading: the section, and the
  // screen in it when that's something else (Office › Certificates).
  const whereSection = mode === "home" ? null : sections.find(([v]) => v === litMode)?.[1] ?? null;
  const wherePageLabel = screens.find((s) => s.key === (screenNow ?? mode))?.label;
  const wherePage = wherePageLabel && wherePageLabel !== whereSection ? wherePageLabel : null;
  const askPages = [...screens.map((s) => [s.key, s.label]), ["me", "My profile"]];
  const askChips = ["attendance", "fees", "students", "requests", "employees", "transport", "calendar", "homework", "notices"]
    .map((k) => askPages.find(([x]) => x === k))
    .filter(Boolean);
  // Figures the app already shows this person, for answers without a lookup.
  const askFacts = useMemo(() => {
    if (!asking || !demiLeads) return {};
    const f = { session: currentSession?.name ?? "", students: searchStudents.filter((p) => p.status !== "inactive").length };
    if (seesFees) {
      const owing = searchStudents.filter((p) => Number(p.fee_due) > 0);
      f.fees = {
        due_rupees: owing.reduce((t, p) => t + Number(p.fee_due), 0),
        students_owing: owing.length,
        students_overdue: searchStudents.filter((p) => p.fee_status === "overdue").length,
      };
      f.bus_routes = routes.length;
    }
    if (today) {
      f.attendance_today = { present: today.present, absent: today.absent, on_leave: today.leave, marked: today.marked };
      if (today.classes) f.attendance_today.classes_incomplete = `${today.notMarked} of ${today.classes}`;
    }
    // Class by class, so "how many in 5 A" or "which class owes most"
    // has an answer instead of a vague reply.
    const active = searchStudents.filter((p) => p.status !== "inactive");
    const classOf = (c, s) => [gradeLabel(c), s].filter(Boolean).join(" ") || "No class";
    const byClass = new Map();
    for (const p of active) {
      const name = classOf(p.class, p.section);
      if (!byClass.has(name)) byClass.set(name, { class: name, students: 0, ...(seesFees ? { fee_due: 0, owing: 0 } : {}) });
      const c = byClass.get(name);
      c.students += 1;
      if (seesFees && Number(p.fee_due) > 0) {
        c.fee_due += Number(p.fee_due);
        c.owing += 1;
      }
    }
    for (const r of today?.rows ?? []) {
      const c = byClass.get(classOf(r.class, r.section));
      if (!c) continue;
      if (Number(r.unmarked) === Number(r.students)) c.attendance = "not marked";
      else Object.assign(c, { present: Number(r.present) + Number(r.late), absent: Number(r.absent), on_leave: Number(r.on_leave) });
    }
    f.classes = [...byClass.values()].slice(0, 60);
    if (seesFees) {
      f.most_due = active
        .filter((p) => Number(p.fee_due) > 0)
        .sort((a, b) => Number(b.fee_due) - Number(a.fee_due))
        .slice(0, 10)
        .map((p) => ({ name: p.name, class: classOf(p.class, p.section), due: Number(p.fee_due) }));
    }
    f.inbox_waiting = inboxCount;
    if (isOwner) f.staff_waiting_for_app_access = pendingCount;
    return f;
  }, [asking, currentSession, searchStudents, seesFees, isOwner, routes, today, inboxCount, pendingCount]);
  if (needsClasses) {
    return <ClassAllocationGate school={school} session={currentSession} email={user.email} />;
  }

  return (
    <PermsContext.Provider value={perms}>
    <div className={`app${plusActions.length && !studentPage ? " has-plus" : ""}${mode === "home" && !studentPage ? " is-home" : ""}`} data-clarity-mask="True">
      <TopBar
        mode={litMode}
        // A student's page has its own tabs at the bottom: no Active / Inactive strip over them
        subNav={!studentPage}
        onMode={switchMode}
        sections={sections}
        barKeys={barKeys}
        screens={screens}
        menus={menus}
        // Owners: the whole school profile. Admins: its contact details for parents.
        onSettings={isAdmin ? () => openOwner("profile") : null}
        onProfile={() => switchMode("me")}
        session={sessions.length > 0 && <SessionSelect sessions={sessions} value={sessionId} current={currentSession} onChange={switchSession} />}
        search={globalSearch}
        onAsk={canAsk ? openAsk : null}
      />
      {/* Quietly shrinks full-size ERP photos in the background (computers, owners/admins). */}
      {!loading && isAdmin && dataMode === "students" && <PhotoUpgrade schoolId={school.id} students={people} onPhoto={patch} />}
      <InstallPrompt />
      <UpdatePrompt />

      {/* A student's page sits in front of the page it opened from, which stays
          as it was (filters, typed marks, scroll) for coming Back. */}
      {studentPage && (
        <main className="page">
        <Suspense fallback={<div className="grid" aria-busy="true"><div className="card card-skeleton" /><div className="card card-skeleton" /><div className="card card-skeleton" /></div>}>
          <ProfileModal
            asPage
            key={`${openId}-${openTab}`}
            person={profileList[openIndex]}
            mode={dataMode}
            initialTab={openTab}
            school={school}
            schoolId={school.id}
            sessionId={sessionId}
            me={user.email}
            isAdmin={isAdmin || isAccountant}
            accountant={isAccountant}
            noChats={!classroom}
            canEdit={canEdit}
            canWrite={canWrite}
            onUpdate={patchStudent}
            isOwner={isOwner}
            onDeleted={(id) => {
              closeProfile();
              drop(id);
              forget("people:");
            }}
            onFeesChanged={refreshFees}
            onClose={closeProfile}
            grades={schoolGrades}
            students={dataMode === "students" ? current : []}
            onOpenStudent={dataMode === "students" ? (id) => openStudent(id) : undefined}
            routes={routes}
          />
        </Suspense>
        </main>
      )}
      <main className="page" hidden={studentPage}>
        {/* Phones: where you are, small at the top (pages hide their titles there). */}
        {!wideScreen && whereSection && mode !== "ai-employee" && (
          <p className="page-where">
            <span>{whereSection}</span>
            {wherePage && (
              <>
                <Icon name="chevronRight" size={12} />
                <b>{wherePage}</b>
              </>
            )}
          </p>
        )}
        <Suspense fallback={<div className="grid" aria-busy="true"><div className="card card-skeleton" /><div className="card card-skeleton" /><div className="card card-skeleton" /></div>}>
        {mode === "ai-employee" && hasEmployee ? (
          <EmployeePage key={school.id} school={school} isOwner={isOwner} brief={briefAt} chat={waChat} onNamed={herName} />
        ) : mode === "me" ? (
          <MyProfile school={school} session={currentSession} email={user.email} googleName={user.displayName} onBack={() => switchMode("home")} />
        ) : mode === "employees" && isOwner && staffTab === "access" ? (
          <>
            <div className="page-header">
              <div className="page-meta">
                <h1 className="page-title">App access</h1>
              </div>
            </div>
            <TeamPage view="access" school={school} session={currentSession} me={user.email} onCount={setPendingCount} />
          </>
        ) : mode === "employees" && seesStaff && staffTab === "checkins" ? (
          <>
            <div className="page-header">
              <div className="page-meta">
                <h1 className="page-title">Staff attendance</h1>
              </div>
            </div>
            <StaffCheckins school={school} canEdit={perms.staff >= 2} canLocate={isAdmin} canDownload={isOwner} setUp={quick.kind === "checkin-setup"} />
          </>
        ) : mode === "home" ? (
          <HomePage
            school={school}
            me={user.email}
            name={user.displayName}
            role={role}
            students={current}
            everyone={people}
            schools={schools?.length ?? 1}
            loading={loading}
            session={currentSession}
            feeSessionId={selectedSession?.id}
            feesAt={feesAt}
            today={today}
            pendingCount={pendingCount}
            chatCount={chatCount}
            structureCount={structureCount}
            onOpenStudent={openStudent}
            routes={routes}
            actions={plusActions}
            onAction={runAction}
            onGo={(to) => {
              if (to === "whatsapp") return showTarget.current({ go: "ai-employee", chat: "all" });
              if (to !== "checkin-setup") return switchMode(to);
              switchMode("staff-attendance");
              setQuick({ kind: to, at: Date.now() });
            }}
            onNeed={(need) => {
              openStudents("active");
              setNeedPick(need);
            }}
          />
        ) : mode === "calendar" ? (
          <>
            <h1 className="sr-only">Planner</h1>
            <CalendarPage
              schoolId={school.id}
              canEdit={isAdmin}
              staff
              adding={calAdding}
              onAdding={setCalAdding}
              onOpenNotices={() => setPlannerView("notices")}
              view={plannerView}
              onView={setPlannerView}
              notices={perms.notices >= 1 ? <NoticeBoard school={school} schoolId={school.id} me={user.email} isAdmin={isAdmin} compose={noticeCompose} onCompose={setNoticeCompose} /> : null}
              noticeAction={
                !viewOnly && perms.notices >= 2 && (
                  <button className="btn btn-primary" onClick={() => setNoticeCompose(true)}>
                    <Icon name="plus" /> Post notice
                  </button>
                )
              }
              session={currentSession}
              students={current}
              me={user.email}
              dsIsAdmin={isAdmin}
              dsReadOnly={readsAll || viewOnly}
              dsCreateAt={quick.kind === "datesheet" ? quick.at : 0}
              ttIsAdmin={isAdmin}
              ttReadOnly={readsAll || viewOnly}
            />
          </>
        ) : mode === "team" && isAdmin ? (
          <TeamPage
            view="school"
            school={school}
            session={currentSession}
            me={user.email}
            isOwner={isOwner}
            onSchoolSaved={setSchool}
          />
        ) : mode === "fees" && seesFees ? (
          <FeesPage
            computerOnly={computerOnly}
            view={feesView}
            onView={setFeesView}
            onCollect={editsFees ? (student) => setCollect({ student }) : null}
            onOpenStudent={(id, tab) => openStudent(id, tab)}
            onOpened={revalidate}
            refreshAt={feesAt}
            school={school}
            role={role}
            grades={schoolGrades}
            onGradesChanged={loadGrades}
            session={selectedSession}
            pastSession={Boolean(currentSession) && sessionId !== currentSession.id}
            students={current}
            routes={routes}
            onChanged={refreshFees}
            editsFees={editsFees}
            onStructureRequests={refreshStructureCount}
          />
        ) : mode === "transport" && seesTransport ? (
          <>
            <h1 className="sr-only">Transport</h1>
            {school.plan !== "premium" && (
              <div className="ai-row">
                <InsightsButton section="transport" label="Transport insights" />
              </div>
            )}
            {(() => {
              // One tile: who's on the bus, with the routes and pinned homes
              const onBus = current.filter((s) => s.uses_bus).length;
              const pinned = current.filter((s) => s.home_lat != null).length;
              const tile = (
                <StatCards
                  items={[
                    {
                      color: "orange",
                      label: "On the bus",
                      value: onBus,
                      note: (
                        <span className="sw-facts">
                          <span>
                            {routes.length.toLocaleString("en-IN")} {routes.length === 1 ? "route" : "routes"}
                          </span>
                          <span>{pinned.toLocaleString("en-IN")} homes pinned</span>
                        </span>
                      ),
                    },
                  ]}
                />
              );
              if (!insT.on) return tile;
              return (
                <AiCard
                  ins={insT}
                  lead={tile}
                  opens={["routes", "buses", "map"]}
                  onOpen={(kind) => {
                    if (kind === "map") setView("map");
                    else document.querySelector(kind === "buses" ? ".bus-section" : ".tr-add")?.scrollIntoView({ behavior: "smooth", block: "start" });
                  }}
                />
              );
            })()}
            {/* The map on top: a short preview that opens to full size. */}
            {/* The map card; tapping it opens the map full screen on top. */}
            <Suspense fallback={<div className="card card-skeleton tr-map-skeleton" />}>
              <StudentMap school={school} students={current} allStudents={current} canEdit={canEdit && perms.transport >= 2} onOpenStudent={(id) => openStudent(id)} compact onExpand={() => setView("map")} />
            </Suspense>
            <TransportRoutes readOnly={perms.transport < 2} school={school} routes={routes} students={current} onOpenStudent={(id) => openStudent(id)} onChanged={loadRoutes} onStudentsChanged={(ids, fields) => (ids.slice(1).forEach((id) => patch(id, fields)), ids.length && patchStudent(ids[0], fields))} />
            {view === "map" && (
              <div className="map-full" role="dialog" aria-modal="true" aria-label="Map">
                <button className="map-full-close" onClick={() => setView("routes")} aria-label="Close map" title="Close">
                  <Icon name="x" size={20} />
                </button>
                <Suspense fallback={<p className="row-sub">Loading the map…</p>}>
                  <StudentMap
                    school={school}
                    students={current}
                    allStudents={current}
                    canEdit={canEdit && perms.transport >= 2}
                    onOpenStudent={(id) => (setView("routes"), openStudent(id))}
                  />
                </Suspense>
              </div>
            )}
          </>
        ) : mode === "homework" ? (
          <HomeworkPage school={school} session={currentSession} students={current} me={user.email} isAdmin={isAdmin} readOnly={leads} giveAt={quick.kind === "homework" ? quick.at : 0} view={academicsView === "results" && !writesResults && !reviewsResults ? "homework" : academicsView} onView={setAcademicsView} attIsAdmin={leads} attReadOnly={perms.attendance < 2} onOpenStudent={(id) => openStudent(id)} results={writesResults ? <MarksPage school={school} session={currentSession} students={current} noUpload={computerOnly} onOpenStudent={(id) => openStudent(id)} /> : reviewsResults ? <ResultsReview school={school} session={currentSession} students={current} onOpenStudent={(id) => openStudent(id)} /> : null} />
        ) : mode === "certificates" && seesCertificates ? (
          <CertificatesRegister school={school} kind={certKind} onKind={setCertKind} students={current} sessionId={currentSession?.id} onUpdate={patch} />
        ) : mode === "visitors" && seesAdmissions ? (
          <VisitorsPage school={school} readOnly={perms.admissions < 2} />
        ) : mode === "admissions" && seesAdmissions ? (
          <AdmissionsPage
            school={school}
            grades={schoolGrades}
            sessions={sessions}
            current={currentSession}
            students={current}
            routes={routes}
            me={user.email}
            readOnly={perms.admissions < 2}
            view={admissionsView}
            onView={setAdmissionsView}
            addAt={quick.kind === "enquiry" ? quick.at : 0}
            onSchoolSaved={setSchool}
            onGradesSaved={loadGrades}
            onSessionsChanged={reloadSessions}
            onAdmitted={reload}
            onOpenStudent={(id) => {
              switchMode("students");
              openStudent(id);
            }}
          />
        ) : mode === "requests" ? (
          <InboxPage
            filter={inboxView}
            onFilter={setInboxView}
            openThread={openThread}
            readOnly={readsAll}
            canBulk={isAdmin && !viewOnly}
            bulkAt={quick.kind === "bulk" ? quick.at : 0}
            school={school}
            students={current}
            me={user.email}
            onOpenStudent={(id) => openStudent(id)}
            onCount={setInboxCount}
          />
        ) : (
        <>
        <h1 className="sr-only">{title}</h1>
        {!loading && source === "error" && (
          <p className="notice notice-error">
            Couldn’t load {mode}. Check your connection, or ask your school’s administrator for access.
            {errorText && <span className="notice-detail">{errorText}</span>}
          </p>
        )}
        {isStudents && feePick && monthDue === "error" && (
          <p className="notice notice-error">Couldn’t load this month’s fee dues. Check your connection and try again.</p>
        )}

        {!loading && isStudents && !leads && current.length === 0 && (
          <Empty title="No classes yet" text="Ask the school’s owner to give you your classes." />
        )}

        {/* The numbers and her insights first; the toolbar under them stays
            pinned while scrolling. */}
        {!viewOnly && !showInsights && <StatCards items={overview} />}
        {showInsights && (
          <AiCard
            key={insHere.section}
            ins={insHere}
            lead={<StatCards items={overview} />}
            opens={isStudents ? (writesResults ? ["marks"] : []) : isOwner ? ["access"] : []}
            onOpen={(kind) => (kind === "marks" ? switchMode("marks") : setStaffTab("access"))}
            onPerson={(id) => openStudent(id)}
          />
        )}

        {/* Students: search, grades and the actions on one line; the count
            lives in the search box. */}
        {/* One row, pinned under the header while scrolling: search, filters
            and actions (Students and Staff alike). */}
        <div className="toolbar toolbar-students toolbar-sticky">
          {isStudents && (
            <FilterSheet
              grades={gradeChoices}
              sections={sectionsInSession}
              section={sectionPick}
              onSection={setSectionPick}
              recent={recentStudents}
              openRecent={openStudent}
              picked={pickedGrades}
              onPick={setPickedGrades}
              sort={sort}
              onSort={chooseSort}
              withSort={mode === "students"}
              withFee={seesFees}
              need={needPick}
              onNeed={isAdmin ? setNeedPick : null}
              bus={busPick}
              onBus={seesTransport ? setBusPick : null}
              gender={genderPick}
              onGender={setGenderPick}
              fee={feePick}
              onFee={seesFees && !viewOnly ? setFeePick : null}
              monthName={monthName}
              status={statusPick}
              onStatus={setStatusPick}
              shown={visible.length}
            />
          )}
          {mode === "students" && <SortArrow sort={sort} onSort={chooseSort} />}
          {/* Past sessions have no tile to show the filtered total */}
          {!loading && viewOnly && filtered && (
            <span className="toolbar-count">
              {visible.length} of {current.length}
            </span>
          )}
          {viewOnly && <span className="badge badge-neutral">Past session · view only</span>}
          {!isStudents && canEdit && (
            <div className="page-actions toolbar-actions">
              <button className="btn btn-primary" onClick={() => setAdding(true)}>
                <Icon name="plus" />
                Add staff
              </button>
            </div>
          )}
          {isStudents && (
            <div className="page-actions toolbar-actions">
              {mode === "students" && (isAdmin || isPrincipal) && !viewOnly && source === "supabase" && school.plan !== "premium" && (
                <InsightsButton section="results" label="Results insights" />
              )}
              {isAdmin && !computerOnly && !loading && <ExportButton school={school} sessionId={sessionId} role={role} people={current} preselect={visible} label={`students-${currentLabel}`} />}
              {canEdit && !computerOnly && (
                <button className="btn btn-secondary" onClick={() => setImporting(true)} aria-label="Import" title="Import">
                  <Icon name="upload" />
                  <span className="btn-label">Import</span>
                </button>
              )}
              {canEdit && (
                <button className="btn btn-primary" onClick={() => setAdding(true)}>
                  <Icon name="plus" />
                  Add student
                </button>
              )}
              {role === "teacher" && writesResults && (
                <button className="btn btn-primary" onClick={() => switchMode("marks")}>
                  <Icon name="chart" />
                  Add results
                </button>
              )}
            </div>
          )}
        </div>

        {loading || (isStudents && feePick && monthDue === null) ? (
          <div className="grid" aria-busy="true">
            {Array.from({ length: 10 }, (_, i) => (
              <div key={i} className="card card-skeleton" />
            ))}
          </div>
        ) : !isStudents && staffView === "chart" && current.length > 0 ? (
          <OrgChart
            staff={current}
            school={school}
            canEdit={canEdit && !viewOnly}
            matches={query.trim() ? new Set(visible.map((p) => p.id)) : null}
            onOpen={(id) => openStudent(id)}
            onPatch={patch}
          />
        ) : visible.length === 0 ? (
          <Empty
            about={query ? "matches" : isStudents ? (feePick ? "payment" : "student") : "class"}
            title={query ? "No matches" : feePick && monthDue instanceof Map ? `No ${monthName} fees left to collect` : `No ${statusPick} ${isStudents ? "students" : "staff"}`}
            text={pickedGrades.length ? `In ${gradesText(pickedGrades)}` : undefined}
          />
        ) : (
          <Grid
            items={ordered}
            resetKey={`${mode}|${query}|${sectionPick}|${pickedGrades.join(",")}|${needPick}|${busPick}|${genderPick}|${feePick}|${statusPick}`}
            render={(p, i) => {
                const card = <PersonCard key={p.id} person={p} mode={mode} index={i} showFee={seesFees} onOpen={() => openStudent(p.id)} />;
                if (mode !== "students" || viewOnly || p.status === "inactive") return card;
                return <div key={p.id} className="directory-person">
                  {card}
                  <button className="directory-more" aria-label={`Actions for ${p.name}`} aria-haspopup="dialog" onClick={() => setActionsFor(p)}>•••</button>
                </div>;
              }}
          />
        )}
        </>
        )}
        </Suspense>
      </main>

      {/* Phones: the + at the right end of the search row (not on a student's
          page, where it would sit on the page's own tabs). */}
      {canAsk && !wideScreen && mode === "home" && !studentPage && !asking && !askPeek && <DemiPeek onAsk={openAsk} />}
      {!studentPage && <QuickActions actions={plusActions} onAction={runAction} resetKey={`${mode}|${openId}`} />}

      <Suspense fallback={null}>
        {hasEmployee && (
          <Suspense fallback={null}>
            <WaNews key={school.id} school={school} onCount={setChatCount} onOpen={(id) => showTarget.current({ go: "ai-employee", chat: id })} />
          </Suspense>
        )}
        {askHerName && <NameEmployee school={school} onNamed={(name) => (herName(name), switchMode("ai-employee"))} onClose={nameLater} />}
        {(asking || askPeek) && canAsk && (
          <Concierge
            dormant={!asking}
            pulled={askPulled}
            school={school}
            sessionId={demiLeads ? currentSession?.id : null}
            seesFees={demiLeads && seesFees}
            name={user.displayName}
            students={searchStudents}
            facts={askFacts}
            page={mode}
            pages={askPages}
            forms={plusActions.map(([k, l]) => [k, l])}
            chips={demiLeads ? askChips : []}
            asks={demiAsks(role)}
            onAct={onAskAct}
            onClose={closeAsk}
          />
        )}
        {actionsFor && !viewOnly && (
          <StudentActions person={actionsFor} close={() => setActionsFor(null)}
            open={openStudent} chats={classroom} collect={editsFees ? () => setCollect({ student: actionsFor }) : null} />
        )}
        {collect && editsFees && (
          <CollectFee
            school={school}
            students={dataMode === "students" ? current : searchStudents}
            student={collect.student}
            onClose={() => setCollect(null)}
            onOpenStudent={(id) => {
              setCollect(null);
              if (dataMode !== "students") switchMode("students");
              openStudent(id, "fees");
            }}
            onPaid={refreshFees}
          />
        )}
      {openIndex !== -1 && !studentPage && (
        <ProfileModal
          key={`${openId}-${openTab}`}
          person={profileList[openIndex]}
          mode={dataMode}
          initialTab={openTab}
          school={school}
          schoolId={school.id}
          sessionId={sessionId}
          me={user.email}
          isAdmin={isAdmin || isAccountant}
          accountant={isAccountant}
          noChats={!classroom}
          canEdit={canEdit}
          canWrite={canWrite}
          onUpdate={patchStudent}
          isOwner={isOwner}
          onDeleted={(id) => {
            closeProfile();
            drop(id);
            forget("people:");
          }}
          onFeesChanged={refreshFees}
          onClose={closeProfile}
          grades={schoolGrades}
          students={dataMode === "students" ? current : []}
          onOpenStudent={dataMode === "students" ? (id) => openStudent(id) : undefined}
          routes={routes}
        />
      )}
      {importing && (
        <ImportModal
          schoolId={school.id}
          students={people}
          viewedSession={selectedSession?.name}
          onClose={() => setImporting(false)}
          onDone={reload}
        />
      )}
      {adding && (
        <AddModal
          mode={mode}
          schoolId={school.id}
          grades={schoolGrades}
          routes={routes}
          students={mode === "students" ? people : []}
          onClose={() => setAdding(false)}
          onSave={add}
          onManageRoutes={isOwner ? () => (setAdding(false), openOwner("transport")) : null}
        />
      )}
      </Suspense>
    </div>
    </PermsContext.Provider>
  );
}
