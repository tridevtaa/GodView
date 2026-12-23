import { useFeeSnapshot } from "../data/useFeeSnapshot.js";
import { useCallback, useEffect, useState } from "react";
import { admissionFollowUpsDue, feeSessionSummary, heroUrl, listDatesheet, listUpiClaims, listHomework, logoUrl, resultKeys, staffInbox } from "../data/api.js";
import { useAuth } from "./AuthGate.jsx";
import { peek, swr } from "../data/cache.js";
import { rupees, rupeesShort } from "../data/money.js";
import { NEEDS } from "../data/needs.js";
import { useUpcoming } from "./CalendarPage.jsx";
import { useNotices } from "./NoticeBoard.jsx";
import Icon from "./Icon.jsx";
import { picUrl } from "../data/icons.js";
import { NotifyPrompt } from "./Notify.jsx";
import { classText } from "./PersonCard.jsx";
import { useHomeDetails } from "./HomeDetails.jsx";
import { DONE, bars, homeworkDue, missing, none, papersPending, ring, split } from "../data/homeFacts.js";
import FactCard, { EmptyPic } from "./FactCard.jsx";
import CustomiseHome from "./CustomiseHome.jsx";
import { useHomeLayout } from "./HomeWidgets.jsx";
import { fillRows } from "../data/homeOrder.js";
import { useFeeTrend, useWide } from "./HomeTrend.jsx";
import { usePerms } from "../data/permissions.js";
import CheckInCard from "./CheckIn.jsx";
import { localDay as iso } from "../data/dates.js";

const n = (v) => Number(v || 0).toLocaleString("en-IN");
const pl = (count, one, many = `${one}s`) => `${n(count)} ${count === 1 ? one : many}`;
const shortDate = (d) => new Date(d).toLocaleDateString("en-IN", { day: "numeric", month: "short" });
const dayLabel = (d, todayIso) => (d <= todayIso ? "Today" : new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short" }));

const WIDTH = { small: 1, wide: 2, full: 4 };
const NO_SMALL = new Set(["rings", "attendance", "coming", "notices"]); // too much in them

// Home, as in the phone app: the school's film with the main card in the
// school's colour over its foot (the greeting and the one number that
// matters to this person), then what needs doing (tap one to open it in
// place: the detail and the button that deals with it), then a grid of
// white cards with the rest: a figure, what it is, and a few lines at most.
// Every card shows, with a few words when there's nothing in it.
// Sundays and calendar holidays are days off: no attendance to chase.
export default function HomePage({ school, me, role, students, loading, session, feeSessionId, feesAt, today, pendingCount, structureCount, everyone = students, schools = 1, actions = [], onAction, onGo, onNeed, onOpenStudent }) {
  const isAdmin = role === "owner" || role === "admin";
  const isAccountant = role === "accountant";
  // Academic head: checks results; no parent chats or classroom screens
  const isAcademicHead = role === "academic_head";
  // Receptionist: the front desk; admissions and certificates
  const isReceptionist = role === "receptionist";
  const leads = isAdmin || role === "principal" || isAccountant || isAcademicHead || isReceptionist;
  const isOwner = role === "owner";
  const perms = usePerms();
  const seesFees = leads && perms.fees >= 1;
  const seesAtt = leads ? perms.attendance >= 1 : Boolean(today);
  const go = (to) => () => onGo(to);
  // Quick actions show on computers; phones have the + beside search
  const wide = useWide();

  // Data (the same remembered lists as the pages, so it's quick)
  const [homework, setHomework] = useState(() => (session ? peek(`homework:${session.id}`) ?? null : null));
  useEffect(() => {
    if (!session) return;
    swr(`homework:${session.id}`, () => listHomework(school.id, session.id), setHomework).catch(() => setHomework((v) => v ?? false));
  }, [school.id, session]);
  const [threads, setThreads] = useState(() => peek(`inbox:${school.id}`) ?? null);
  useEffect(() => {
    swr(`inbox:${school.id}`, () => staffInbox(school.id), setThreads).catch(() => setThreads((v) => v ?? false));
  }, [school.id]);
  const [admissionsDue, setAdmissionsDue] = useState(0);
  useEffect(() => {
    if (!leads || perms.admissions < 1) return;
    admissionFollowUpsDue(school.id, iso(new Date())).then((c) => setAdmissionsDue(Number(c) || 0), () => {});
  }, [school.id, leads, perms.admissions]);
  // UPI payments parents say they made, for those who can confirm them
  const [claims, setClaims] = useState(null);
  const upiWaiting = perms.fees >= 2 ? claims?.length ?? 0 : 0;
  useEffect(() => {
    if (perms.fees < 2) return;
    let active = true;
    listUpiClaims(school.id).then((rows) => { if (active) setClaims(rows); }, () => { if (active) setClaims(null); });
    return () => { active = false; };
  }, [school.id, perms.fees, feesAt]);
  const [notices] = useNotices(school.id);
  const upcoming = useUpcoming(school.id, true, 14);
  const feeTrend = useFeeTrend(school.id, seesFees, feesAt);
  // The datesheet and which marks are in, for "results pending"
  const examsKey = session ? `home:results:${session.id}` : null;
  const [exams, setExams] = useState(() => (examsKey ? peek(examsKey) ?? null : null));
  useEffect(() => {
    if (!examsKey || perms.results < 1) return;
    swr(examsKey, () => Promise.all([listDatesheet(school.id, session.id), resultKeys(session.id)]).then(([sheet, keys]) => ({ sheet, keys })), setExams, {
      persist: true,
      maxAge: 300000,
    }).catch(() => setExams((v) => v ?? false));
  }, [examsKey, school.id, session, perms.results]);

  // This session's billed and collected, for the Fees ring
  const loadFees = useCallback(() => feeSessionSummary(feeSessionId), [feeSessionId]);
  const feeSum = useFeeSnapshot(seesFees && feeSessionId ? school.id : null, feesAt, loadFees)?.value;

  const todayIso = iso(new Date());
  const [openTask, setOpenTask] = useState(null);
  const holiday = (upcoming ?? []).find((it) => it.kind === "holiday" && it.start <= todayIso && (it.end ?? it.start) >= todayIso);
  const dayOff = holiday ? holiday.title : new Date().getDay() === 0 ? "Sunday" : null;

  // Numbers
  const active = students.filter((p) => (p.status || "active") === "active");
  // Fees count active students only, not inactive ones or those who left
  const due = active.reduce((t, p) => t + Math.max(0, Number(p.fee_due) || 0), 0);
  const overdue = active.filter((p) => p.fee_status === "overdue").length;
  const monthIn = feeTrend?.chart?.cur?.at(-1);
  const left = today?.notMarked ?? 0;
  const unread = (threads || []).filter((t) => Number(t.unread) > 0).length;
  const requests = (threads || []).filter((t) => Number(t.open_requests) > 0).length;

  const cur = feeTrend?.chart?.cur ?? null;
  const todayIn = cur ? (cur.at(-1) ?? 0) - (cur.at(-2) ?? 0) : undefined;
  const attPct = today?.marked ? Math.round((today.present / today.marked) * 100) : null;
  const docGaps = Object.entries(NEEDS)
    .filter(([, x]) => x.doc)
    .map(([key, x]) => ({ key, label: x.label, count: active.filter(x.test).length }));
  const topDoc = docGaps.reduce((t, g) => (g.count > (t?.count ?? 0) ? g : t), null);
  // Papers already held (on the datesheet) whose marks aren't in yet, for
  // the classes this person can see
  let held = 0; // every paper sat so far
  const pendingPapers = (() => {
    if (!exams || perms.results < 1) return null;
    const inClass = new Map();
    for (const p of active) {
      const k = `${p.class}|${p.section ?? ""}`;
      if (!inClass.has(k)) inClass.set(k, []);
      inClass.get(k).push(p.id);
    }
    const has = new Set(exams.keys.map((r) => `${r.student_id}|${r.exam}|${r.subject}`));
    const seen = new Set();
    const out = [];
    for (const e of exams.sheet) {
      if (!e.exam_date || e.exam_date >= todayIso) continue;
      const key = `${e.class}|${e.section ?? ""}|${e.exam_name}|${e.subject}`;
      if (seen.has(key)) continue;
      seen.add(key);
      const ids = [...inClass].filter(([k]) => k.split("|")[0] === e.class && (!e.section || k.split("|")[1] === e.section)).flatMap(([, list]) => list);
      const entered = ids.filter((id) => has.has(`${id}|${e.exam_name}|${e.subject}`)).length;
      if (ids.length) held += 1;
      if (ids.length && entered < ids.length) out.push({ ...e, entered, total: ids.length });
    }
    return out;
  })();
  // Each card's words: see data/homeFacts.js
  // false: it couldn't load
  const papersFact = exams === false ? false : pendingPapers && papersPending(pendingPapers.map((e) => ({ id: e.id, label: `${e.subject} · ${classText(e.class, e.section)}`, entered: e.entered, total: e.total })));
  // Academic heads: the tests entered so far this session (a class's
  // subject in one exam), to check
  const testsFact = exams && (() => {
    const byId = new Map(active.map((p) => [p.id, p]));
    const tests = new Set(exams.keys.map((k) => byId.get(k.student_id) && `${k.exam}|${k.subject}|${byId.get(k.student_id).class}|${byId.get(k.student_id).section ?? ""}`).filter(Boolean));
    if (!tests.size) return none("No tests entered yet", bars([0, 0, 0, 0]));
    const per = new Map();
    for (const t of tests) per.set(t.split("|")[0], (per.get(t.split("|")[0]) ?? 0) + 1);
    const list = [...per].sort((a, b) => b[1] - a[1]);
    return { value: n(tests.size), text: `${tests.size === 1 ? "test" : "tests"} entered this session`, rows: list.slice(0, 3).map(([exam, k]) => ({ key: exam, label: exam, value: n(k), share: k / list[0][1] })) };
  })();
  const docsFact = loading ? undefined : missing(docGaps, active.length, "documents to collect", "All documents collected");
  const homeworkFact = homework && homeworkDue(homework.map((h) => ({ id: h.id, due_date: h.due_date, label: h.subject || "Homework", klass: classText(h.class, h.section) })), todayIso);
  const messagesFact = threads && (unread ? { value: n(unread), text: `unread of ${pl(threads.length, "chat")}`, art: ring(unread / threads.length), rows: [] } : none("No unread messages", DONE));

  // To do: what's waiting on this person, most pressing first
  // Each task opens in place: a line of context, the rows behind it, and
  // the button that deals with it.
  const gapRows = Object.entries(NEEDS)
    .filter(([, x]) => !x.doc)
    .map(([key, x]) => ({ key, label: x.label, value: n(active.filter(x.test).length), count: active.filter(x.test).length, cta: "Fix", onClick: () => onNeed?.(key) }))
    .filter((r) => r.count > 0)
    .sort((a, b) => b.count - a.count);
  const gapTotal = gapRows.reduce((t, r) => t + r.count, 0);
  const byId = new Map(students.map((p) => [p.id, p]));
  const overdueAmt = active.filter((p) => p.fee_status === "overdue").reduce((t, p) => t + Math.max(0, Number(p.fee_due) || 0), 0);
  const waiting = (threads || []).filter((t) => Number(t.open_requests) > 0);
  const todo = [
    isOwner && pendingCount > 0 && {
      key: "access",
      text: `${pl(pendingCount, "approval")} to review`,
      info: "Review staff access, class allocation and data export requests.",
      actions: [{ label: "Review requests", onClick: go("access") }],
    },
    isOwner && structureCount > 0 && {
      key: "fee-approvals",
      text: `${pl(structureCount, "fee structure request")} to review`,
      actions: [{ label: "Review fee changes", onClick: go("structure") }],
    },
    upiWaiting > 0 && {
      key: "upi",
      text: `${pl(upiWaiting, "UPI payment")} to confirm`,
      info: `${rupees(claims.reduce((t, c) => t + Number(c.amount || 0), 0))} in all, the oldest sent ${shortDate(claims[0].created_at)}. Find each UTR in the bank, then confirm it to give a receipt.`,
      actions: [{ label: "Open fees", onClick: go("fees") }],
    },
    !dayOff && seesAtt && left > 0 && {
      key: "att",
      text: leads ? `${pl(left, "class", "classes")} with incomplete attendance` : "Take today's attendance",
      info: leads
        ? today?.marked
          ? `${pl(today.marked, "student")} marked so far, ${n(today.present)} present. ${pl(left, "class", "classes")} still to go.`
          : "No class has marked attendance yet today."
        : "Mark who's in today for your class.",
      actions: [{ label: leads ? "Open attendance" : "Take attendance", onClick: go("attendance") }],
    },
    requests > 0 && {
      key: "requests",
      text: `${pl(requests, "parent request")} waiting`,
      rows: waiting.slice(0, 3).map((t) => ({ key: t.student_id, label: byId.get(t.student_id)?.name ?? "A parent", value: t.last_body, quiet: true })),
      actions: [{ label: "Open inbox", onClick: go("requests") }],
    },
    seesFees && overdue > 0 && actions.some(([k]) => k === "bulk") && {
      key: "remind",
      text: `Remind ${pl(overdue, "family", "families")} with overdue fees`,
      info: `${pl(overdue, "student")} ${overdue === 1 ? "is" : "are"} past the due date, ${rupeesShort(overdueAmt)} in all. Send their parents one reminder, or see who owes what first.`,
      actions: [
        { label: "Message parents", onClick: () => onAction("bulk"), primary: true },
        { label: "See who owes", onClick: go("fees") },
      ],
    },
    // The receptionist has these as a card, with the numbers to call
    admissionsDue > 0 && !isReceptionist && {
      key: "admissions",
      text: `${pl(admissionsDue, "admission follow-up")} due`,
      info: "Families you planned to call back today about joining.",
      actions: [{ label: "Open admissions", onClick: go("admissions") }],
    },
    isAdmin && gapTotal > 0 && {
      key: "records",
      text: `${pl(gapTotal, "gap")} in student records`,
      info: "Active students with something missing. Fix opens just those students.",
      rows: gapRows,
    },
  ].filter(Boolean);

  const coming = (upcoming ?? []).filter((it) => (it.end ?? it.start) >= todayIso).slice(0, 3);
  // Teachers and the principal also get the latest notices (the office posts them)
  const latest = isAdmin ? [] : (notices ?? []).slice(0, 3);

  const tasks = todo.map((t) => ({ ...t, id: t.key }));

  // The rings, as in the app: fees collected this session, the latest
  // exam's marks, and today's homework (leads see fees first, teachers
  // homework)
  const rings = (() => {
    const out = {};
    const billed = Number(feeSum?.billed) || 0;
    if (seesFees && billed > 0) {
      const got = Number(feeSum.collected) || 0;
      out.fees = { key: "fees", label: "Fees", done: got, total: billed, sub: `${rupeesShort(got)} of ${rupeesShort(billed)}`, onClick: go("fees") };
    }
    const held = (exams?.sheet ?? []).filter((e) => e.exam_date && e.exam_date <= todayIso).sort((a, b) => (a.exam_date < b.exam_date ? 1 : -1));
    const latest = held[0]?.exam_name;
    if (latest && active.length && !isAccountant && !isReceptionist) {
      const ids = new Set((exams?.keys ?? []).filter((k) => k.exam === latest).map((k) => k.student_id));
      const done = active.filter((p) => ids.has(p.id)).length;
      out.results = { key: "results", label: "Results", done, total: active.length, center: `${done}/${active.length}`.length <= 7 ? `${done}/${active.length}` : null, sub: `${latest} entered`, onClick: go("marks") };
    }
    if (!isAccountant && !isAcademicHead && !isReceptionist && homework) {
      const classes = [...new Set(active.map((p) => `${p.class}|${p.section ?? ""}`))];
      const given = new Set();
      for (const h of homework) {
        if (!h.created_at || iso(new Date(h.created_at)) !== todayIso) continue;
        for (const c of classes) {
          const [k, sec] = c.split("|");
          if (k === h.class && (!h.section || sec === h.section)) given.add(c);
        }
      }
      if (classes.length) out.hw = { key: "hw", label: "Homework", done: given.size, total: classes.length, center: `${given.size}/${classes.length}`, sub: "classes today", onClick: go("homework") };
    }
    return (leads ? [out.fees, out.results, out.hw] : [out.hw, out.results, out.fees]).filter(Boolean).slice(0, 3);
  })();
  const classes = new Set(active.map((p) => `${p.class}|${p.section ?? ""}`)).size;
  const unreadCard = !seesFees && !isAcademicHead && !isReceptionist;
  const detail = useHomeDetails({
    schoolId: school.id, sessionId: session?.id, me, role, perms,
    students: active, feesAccess: seesFees, attAccess: seesAtt, feeTrend: seesFees ? feeTrend : null, feesAt, today,
    studentAccess: leads ? perms.students >= 1 : role === "teacher",
    everyone, sessionStart: session?.starts_on, schools, homework,
    papers: pendingPapers && [held - pendingPapers.length, held],
    onGo, onOpenStudent,
  });
  const fact = (key, label, words, onClick, width) => ({ key, label, width, node: <FactCard name={label} fact={words === false ? null : words ?? undefined} onClick={onClick} /> });

  // Every card this person can have, in the recommended order. width:
  // columns out of four (two on phones); rows are filled out by fillRows.
  const cards = [
    (seesFees || !(isAccountant || isReceptionist)) && {
      key: "rings",
      label: "Progress rings",
      width: 4,
      node: !rings.length ? (
        <FactCard fact={loading ? undefined : none("Nothing to track yet")} onClick={go("calendar")} />
      ) : (
        <section className="hc-rings" style={{ "--n": rings.length }} aria-label="Progress">
          {rings.map((r) => (
            <button type="button" key={r.key} className="hc-ring-cell" onClick={r.onClick}>
              <Ring pct={r.total ? Math.min(100, Math.round((r.done / r.total) * 100)) : 0} label={r.center} size={84} />
              <strong>{r.label}</strong>
              <span>{r.sub}</span>
            </button>
          ))}
        </section>
      ),
    },
    seesAtt && {
      key: "attendance",
      label: "Attendance today",
      width: 2,
      node: dayOff ? (
        <FactCard fact={none(`School's closed today: ${dayOff}`)} onClick={go("attendance")} />
      ) : (
        <button type="button" className="hc-card hc-fact" onClick={go("attendance")}>
          <AttendanceToday today={today} />
        </button>
      ),
    },
    detail.schools,
    detail["attendance-trend"],
    detail.periods,
    detail.week,
    detail["absent-today"],
    detail.absentees,
    role === "teacher" && fact("hw", "Homework due tomorrow", homeworkFact, go("homework")),
    detail["handed-in"],
    detail.followups,
    detail["admission-tests"],
    detail.admitted,
    detail.visitors,
    detail.teaching,
    detail["class-marks"],
    detail["subject-marks"],
    detail.support,
    detail.improvement,
    detail.spread,
    detail.exams,
    detail.syllabus,
    detail.awards,
    isAcademicHead && perms.results >= 1 && fact("tests", "Tests entered", testsFact, go("marks")),
    !isAccountant && !isReceptionist && perms.results >= 1 && fact("marks", "Results pending", papersFact, go("marks")),
    seesFees && {
      key: "fees-month",
      label: "Collected this month",
      width: 2,
      node: (
        <FactCard
          name="Fees this month"
          fact={feeTrend?.failed ? null : monthIn === undefined ? undefined : { value: rupeesShort(monthIn), text: `collected in ${new Date().toLocaleDateString("en-IN", { month: "long" })}`, rows: [] }}
          onClick={go("collection")}
        >
          {feeTrend?.chart && cur.length > 0 && <Area chart={feeTrend.chart} />}
        </FactCard>
      ),
    },
    detail["fees-week"],
    detail.payments,
    detail["fees-ageing"],
    detail["class-fees"],
    detail["latest-payments"],
    detail["due-soon"],
    detail["fee-days"],
    detail["transport-dues"],
    detail.concessions,
    detail.cancelled,
    detail.funnel,
    detail.seats,
    detail.strength,
    detail.certs,
    detail.fleet,
    leads && !isAccountant && !isAcademicHead && perms.students >= 1 && fact("docs", "Pending documents", docsFact, topDoc ? () => onNeed?.(topDoc.key) : go("students")),
    detail.staff,
    detail.punctual,
    unreadCard && fact("messages", "Unread messages", messagesFact, go("requests")),
    {
      key: "coming",
      label: "Coming up",
      width: 2,
      node: (
        <button type="button" className="hc-card hc-fact hc-coming" onClick={go("calendar")}>
          <WeekStrip items={upcoming ?? []} todayIso={todayIso} />
          {coming.length ? (
            <span className="hc-fact-rows">
              {coming.map((it) => (
                <span key={it.id}>
                  <span>{it.title}</span>
                  <b>{dayLabel(it.start, todayIso)}</b>
                </span>
              ))}
            </span>
          ) : (
            <span className="hc-fact-text">{upcoming === null ? "…" : "Nothing in the next two weeks"}</span>
          )}
        </button>
      ),
    },
    !isAdmin &&
      fact("notices", "Notices", notices && (latest.length ? { ...none("Latest notices"), art: null, rows: latest.map((x) => ({ key: x.id, label: x.title, value: shortDate(x.created_at), tone: x.pinned ? "mid" : "brand" })) } : none("No notices yet", split([]))), go("notices"), 2),
    detail.birthdays,
  ].filter(Boolean);
  const layout = useHomeLayout(`home:cards:${school.id}:${role}`, cards, `home:cards:${school.id}:${role}:${me}`);
  const cardAt = new Map(cards.map((c) => [c.key, c]));
  const shown = layout.visible.map((k) => cardAt.get(k));
  // Their own size for a card, or the recommended one
  const widthOf = (c) => WIDTH[layout.sizes[c.key]] ?? c.width ?? 1;
  const widths = fillRows(shown.map(widthOf), 4);
  const narrow = fillRows(shown.map((c) => (layout.sizes[c.key] === "small" ? 1 : 2)), 2);
  const sizes = Object.fromEntries(cards.map((c) => [c.key, widthOf(c) >= 4 ? "full" : widthOf(c) >= 2 ? "wide" : "small"]));
  const [customising, setCustomising] = useState(false);
  const closeCustomise = useCallback(() => setCustomising(false), []);

  return (
    <div className="hc">
      {/* The film with the main card beside it (computers) or over its foot
          (phones); what needs doing underneath */}
      <div className="hc-lead">
        <HeroFilm school={school} />
        {tasks.length > 0 && (
          <div className="hc-todo">
            <ul className="hc-checks" aria-label="To do">
              {tasks.map((t, i) => {
                return (
                  <li key={t.id} className={`hc-line${openTask === t.id ? " is-open" : ""}`} style={{ "--i": i }}>
                    <div className="hc-line-row">
                      <button type="button" className="hc-task" aria-expanded={openTask === t.id} onClick={() => setOpenTask((cur) => (cur === t.id ? null : t.id))}>
                        <span className={`hc-task-pic${URGENT.has(t.key) ? " is-urgent" : ""}`}>
                          <img src={picUrl(TASK_PIC[t.key] ?? "memo")} alt="" width={26} height={26} decoding="async" />
                        </span>
                        <span>{bolded(t.text)}</span>
                        <Icon name="chevronDown" size={15} />
                      </button>
                    </div>
                    <div className="hc-more" aria-hidden={openTask !== t.id}>
                      <div className="hc-more-inner">
                        {t.info && <p className="hc-info">{t.info}</p>}
                        {t.rows?.length > 0 && (
                          <ul className="hc-rows">
                            {t.rows.map((r) => (
                              <li key={r.key}>
                                <span>{r.label}</span>
                                <em className={r.quiet ? "is-quiet" : ""}>{r.value}</em>
                                {r.onClick && (
                                  <button type="button" className="hc-mini" onClick={r.onClick} tabIndex={openTask === t.id ? 0 : -1}>
                                    {r.cta}
                                  </button>
                                )}
                              </li>
                            ))}
                          </ul>
                        )}
                        {t.actions?.length > 0 && (
                          <div className="hc-actions">
                            {t.actions.map((x, i) => (
                              <button type="button" key={x.label} className={`hc-act${x.primary || (i === 0 && t.actions.length === 1) ? " is-primary" : ""}`} onClick={x.onClick} tabIndex={openTask === t.id ? 0 : -1}>
                                {x.label}
                              </button>
                            ))}
                          </div>
                        )}
                      </div>
                    </div>
                  </li>
                );
              })}
            </ul>
          </div>
        )}
        <MainCard
          figure={
            seesFees
              ? { label: "Collected today", value: todayIn === undefined ? undefined : rupeesShort(todayIn), sub: dayOff ? "School's closed" : "so far today", onClick: go("collection") }
              : { label: leads ? "Students" : "My students", value: loading ? undefined : n(active.length), sub: loading ? "" : pl(classes, "class", "classes"), onClick: go("students") }
          }
          tiles={
            seesFees
              ? [
                  { key: "due", label: "Due now", value: loading ? undefined : rupeesShort(due), onClick: go("fees") },
                  { key: "overdue", label: "Overdue", value: loading ? undefined : n(overdue), alert: overdue > 0, onClick: go("fees") },
                  { key: "students", label: "Students", value: loading ? undefined : n(active.length), onClick: go("students") },
                ]
              : []
          }
        />
      </div>

      {wide && <QuickActions actions={actions} onAction={onAction} />}

      {role !== "owner" && <CheckInCard schoolId={school.id} />}
      {!isAccountant && !isAcademicHead && !isReceptionist && <NotifyPrompt text="Get notified when parents write." />}

      <div className="hc-bento">
        {shown.map((c, i) => (
          <div key={c.key} className={`hc-slot${narrow[i] === 1 ? " is-half" : ""}`} style={{ "--w": widths[i], "--n": narrow[i] }}>
            {c.node}
          </div>
        ))}
      </div>

      <button type="button" className="link-btn hw-edit-link" onClick={() => setCustomising(true)}>
        <Icon name="edit" size={14} /> Customise Home
      </button>
      {customising && <CustomiseHome layout={layout} sizes={sizes} noSmall={NO_SMALL} showing={shown.map((c) => c.key)} labels={Object.fromEntries(cards.map((c) => [c.key, c.label]))} onClose={closeCustomise} />}
    </div>
  );
}

// Everyday shortcuts, one button each: the + menu's actions as
// [key, label, icon], each with its 3D picture.
const ACTION_PIC = { student: "backpack", enquiry: "telephone", fee: "rupee", attendance: "check-mark", homework: "books", result: "graduation-cap", datesheet: "memo", notice: "loudspeaker", bulk: "speech-balloon", event: "calendar" };

function QuickActions({ actions, onAction }) {
  if (!actions.length) return null;
  return (
    <div className="hc-quick">
      {actions.map(([key, label]) => (
        <button type="button" key={key} className="hc-act-card" onClick={() => onAction(key)}>
          <Pic name={ACTION_PIC[key] ?? "memo"} />
          <span>{label}</span>
        </button>
      ))}
    </div>
  );
}

// A small 3D picture, the same set as the student profile's details
// (Godview's icons, data/icons.js).
function Pic({ name }) {
  return <img className="hc-pic" src={picUrl(name)} alt="" width={28} height={28} loading="lazy" decoding="async" />;
}

// Present today as a ring (pct 0 to 100).
function Ring({ pct, empty = false, size = 96, label }) {
  const stroke = Math.round(size * 0.094);
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  return (
    <span className="hc-ring" role="img" aria-label={empty ? "Not marked yet" : `${pct}% present`}>
      <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`}>
        <defs>
          <linearGradient id="hc-ring-grad" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0" style={{ stopColor: "var(--brand-light)" }} />
            <stop offset="1" style={{ stopColor: "var(--brand-deep)" }} />
          </linearGradient>
        </defs>
        <circle className="hc-ring-track" cx={size / 2} cy={size / 2} r={r} strokeWidth={stroke} />
        {!empty && (
          <circle
            className="hc-ring-fill"
            cx={size / 2}
            cy={size / 2}
            r={r}
            strokeWidth={stroke}
            strokeDasharray={c}
            strokeDashoffset={c * (1 - pct / 100)}
            transform={`rotate(-90 ${size / 2} ${size / 2})`}
          />
        )}
      </svg>
      <span className="hc-ring-num">{empty ? "–" : label ?? `${pct}%`}</span>
    </span>
  );
}

// The next seven days, as in the app: today in the school's colour, Sundays
// shaded, a dot for each kind of thing on that day.
function WeekStrip({ items, todayIso }) {
  const days = Array.from({ length: 7 }, (_, i) => {
    const d = new Date(`${todayIso}T12:00:00`);
    d.setDate(d.getDate() + i);
    return d;
  });
  return (
    <span className="hc-week">
      {days.map((d, i) => {
        const day = iso(d);
        const kinds = [...new Set(items.filter((it) => it.start <= day && (it.end ?? it.start) >= day).map((it) => it.kind))].slice(0, 3);
        return (
          <span key={day} className={`hc-day${i === 0 ? " is-today" : ""}${d.getDay() === 0 ? " is-sun" : ""}`}>
            <em>{d.toLocaleDateString("en-IN", { weekday: "short" })}</em>
            <strong>{d.getDate()}</strong>
            <span className="hc-dots">
              {kinds.map((k) => (
                <i key={k} className={`k-${k}`} />
              ))}
            </span>
          </span>
        );
      })}
    </span>
  );
}

// Today's attendance, as in the app: a half-moon gauge with the share
// present, how many classes are in, and what needs a look. Two lines while
// nothing is marked: the classes themselves are on the Attendance page.
const tone = (share) => (share >= 0.75 ? "good" : share >= 0.5 ? "mid" : "low");
function AttendanceToday({ today }) {
  if (today === null || today === undefined) return <div className="hc-att is-loading" />;
  const rows = (today.rows ?? []).filter((r) => Number(r.students) > 0);
  const marked = today.marked ?? 0;
  const share = marked ? today.present / marked : 0;
  const late = rows.reduce((t, r) => t + Number(r.late), 0);
  const parts = [
    ["late", late, "late"],
    ["leave", today.leave ?? 0, "on leave"],
    ["absent", today.absent ?? 0, "absent"],
  ].filter((p) => p[1] > 0);
  const done = rows.filter((r) => Number(r.unmarked) === 0).length;
  const all = done === rows.length;
  if (!marked && !rows.length) return <div className="hc-empty">Attendance not marked yet<EmptyPic text="attendance" /></div>;
  return (
    <div className="hc-att">
      <div className="hc-att-top">
        {marked > 0 && <Gauge share={share} tone={tone(share)} center={`${Math.round(share * 100)}%`} caption="present" />}
        <div className="hc-att-text">
          <strong>{marked ? `${n(today.present)} of ${n(marked)} present` : "Attendance not marked yet"}</strong>
          {rows.length > 0 && (
            <span className={`hc-att-in${marked && !all ? " is-left" : ""}`}>{all ? `All ${pl(done, "class", "classes")} marked` : `${done} of ${pl(rows.length, "class", "classes")} marked`}</span>
          )}
          {parts.length > 0 && (
            <span className="hc-att-legend">
              {parts.map(([k, v, label]) => (
                <span key={k} className={`m-${k}`}>
                  <i aria-hidden="true" />
                  {n(v)} {label}
                </span>
              ))}
            </span>
          )}
        </div>
      </div>
      {rows.length > 0 && !all && (
        <span className="ha-line t-mid hc-att-bar" aria-hidden="true">
          <i style={{ width: `${(done / rows.length) * 100}%` }} />
        </span>
      )}
    </div>
  );
}

// A half-moon gauge: a gradient arc with a knob at its end.
function Gauge({ share, tone: t, center, caption }) {
  const W = 128;
  const S = 12;
  const r = W / 2 - S / 2;
  const c = W / 2;
  const len = Math.PI * r;
  const arc = `M ${c - r} ${c} A ${r} ${r} 0 0 1 ${c + r} ${c}`;
  const a = Math.PI + Math.PI * share;
  const kx = c + r * Math.cos(a);
  const ky = c + r * Math.sin(a);
  return (
    <span className={`hc-gauge t-${t}`} role="img" aria-label={`${center} present`}>
      <svg width={W} height={W / 2 + S / 2 + 2} viewBox={`0 0 ${W} ${W / 2 + S / 2 + 2}`}>
        <defs>
          <linearGradient id={`hc-gauge-${t}`} x1="0" x2="1" y1="0" y2="0">
            <stop offset="0" stopColor="var(--g-light)" />
            <stop offset="1" stopColor="var(--g)" />
          </linearGradient>
        </defs>
        <path d={arc} className="hc-gauge-track" strokeWidth={S} />
        {share > 0 && (
          <>
            <path d={arc} className="hc-gauge-fill" stroke={`url(#hc-gauge-${t})`} strokeWidth={S} strokeDasharray={`${len * share} ${len}`} style={{ "--len": len }} />
            <circle className="hc-gauge-knob" cx={kx} cy={ky} r={S * 0.62} />
            <circle className="hc-gauge-dot" cx={kx} cy={ky} r={S * 0.32} />
          </>
        )}
      </svg>
      <span className="hc-gauge-label">
        <strong>{center}</strong>
        <em>{caption}</em>
      </span>
    </span>
  );
}

// This month's running total (solid, soft fill under it) against last
// month's (dashed), each named at its end, last month with its total.
function Area({ chart }) {
  const { cur, prev, days, curName, prevName } = chart;
  const w = 300;
  const h = 76;
  const max = Math.max(...cur, ...prev, 1);
  const x = (i) => (days > 1 ? (i / (days - 1)) * w : 0);
  const y = (v) => h - 4 - (v / max) * (h - 14);
  const path = (list) => list.map((v, i) => `${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(" ");
  const curLine = path(cur);
  const end = [x(cur.length - 1), y(cur.at(-1))];
  const prevEnd = [x(prev.length - 1), y(prev.at(-1) ?? 0)];
  const pct = ([px, py]) => ({ left: `${(px / w) * 100}%`, top: `${(py / h) * 100}%` });
  return (
    <span className="hc-area" aria-hidden="true">
      <svg viewBox={`0 0 ${w} ${h}`} preserveAspectRatio="none">
        <defs>
          <linearGradient id="hc-area-grad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" style={{ stopColor: "var(--brand)" }} stopOpacity="0.26" />
            <stop offset="1" style={{ stopColor: "var(--brand)" }} stopOpacity="0" />
          </linearGradient>
        </defs>
        {prev.length > 1 && <polyline className="hc-area-prev" points={path(prev)} vectorEffect="non-scaling-stroke" />}
        {cur.length > 1 && <polygon points={`0,${h} ${curLine} ${end[0].toFixed(1)},${h}`} fill="url(#hc-area-grad)" />}
        {cur.length > 1 && <polyline className="hc-area-cur" points={curLine} vectorEffect="non-scaling-stroke" />}
      </svg>
      <span className="hc-area-dot" style={pct(end)} />
      <span className="hc-area-tag is-cur" style={pct(end)}>
        {curName}
      </span>
      {prev.length > 1 && (
        <span className="hc-area-tag is-prev" style={pct(prevEnd)}>
          {prevName} <strong>{rupeesShort(prev.at(-1) ?? 0)}</strong>
        </span>
      )}
    </span>
  );
}

// Each to-do's picture; the urgent ones on red
const TASK_PIC = { access: "key", upi: "rupee", att: "attendance", requests: "speech-balloon", hw: "books", remind: "rupee", admissions: "admission", records: "id-card" };
const URGENT = new Set(["att", "remind"]);

// "14 classes haven't marked attendance": the count and its noun in bold
function bolded(text) {
  const m = /^(\d[\d,]*\s+\S+)(.*)$/.exec(text);
  return m ? (
    <>
      <strong>{m[1]}</strong>
      {m[2]}
    </>
  ) : (
    text
  );
}

// The school's own film across the top (its poster first; the still alone
// when motion is reduced), or its logo until it has one.
function HeroFilm({ school }) {
  if (!school.hero_video_path) {
    return (
      <div className="hc-film hc-film-logo">
        {school.logo_path ? <img src={logoUrl(school.logo_path)} alt={school.name} /> : <strong>{school.name}</strong>}
      </div>
    );
  }
  const video = heroUrl(school.hero_video_path);
  const poster = heroUrl(school.hero_poster_path);
  const still = typeof window !== "undefined" && window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
  return (
    <div className="hc-film" aria-hidden="true">
      {still ? <img src={poster} alt="" /> : <video key={video} src={video} poster={poster} muted loop autoPlay playsInline preload="auto" />}
    </div>
  );
}

const hello = () => {
  const h = new Date().getHours();
  return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening";
};

// The card over the film's foot, in the school's colour: the greeting and
// the one number that matters to this person, then up to three smaller.
function MainCard({ figure, tiles }) {
  const { user } = useAuth();
  const first = (user?.displayName || "").split(" ")[0];
  const day = new Date().toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short" });
  return (
    <section className="hc-main">
      <div className="hc-main-top">
        <span>{first ? `${hello()}, ${first}` : hello()}</span>
        <time>{day}</time>
      </div>
      <button type="button" className="hc-main-figure" onClick={figure.onClick}>
        <span className="hc-main-label">{figure.label}</span>
        <strong>{figure.value ?? "…"}</strong>
        {figure.sub && <span className="hc-main-sub">{figure.sub}</span>}
      </button>
      {tiles.length > 0 && (
        <div className="hc-main-tiles">
          {tiles.map((t) => (
            <button type="button" key={t.key} className="hc-main-tile" onClick={t.onClick}>
              <span>
                {t.alert && <i className="hc-main-dot" />}
                {t.label}
              </span>
              <strong>{t.value ?? "…"}</strong>
            </button>
          ))}
        </div>
      )}
    </section>
  );
}
