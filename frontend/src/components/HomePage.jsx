import { useFeeSnapshot } from "../data/useFeeSnapshot.js";
import { useCallback, useEffect, useState } from "react";
import { admissionFollowUpsDue, feeSessionSummary, heroUrl, listDatesheet, listUpiClaims, listHomework, resultKeys, staffInbox } from "../data/api.js";
import { useAuth } from "./AuthGate.jsx";
import { peek, swr } from "../data/cache.js";
import { rupeesShort } from "../data/money.js";
import { NEEDS } from "../data/needs.js";
import { useUpcoming } from "./CalendarPage.jsx";
import { useNotices } from "./NoticeBoard.jsx";
import Icon from "./Icon.jsx";
import { picUrl } from "../data/icons.js";
import { NotifyPrompt } from "./Notify.jsx";
import { classText } from "./PersonCard.jsx";
import HomeDetails from "./HomeDetails.jsx";
import { useFeeTrend, useWide } from "./HomeTrend.jsx";
import { usePerms } from "../data/permissions.js";
import CheckInCard from "./CheckIn.jsx";
import { localDay as iso } from "../data/dates.js";

const n = (v) => Number(v || 0).toLocaleString("en-IN");
const pl = (count, one, many = `${one}s`) => `${n(count)} ${count === 1 ? one : many}`;
const dayLabel = (d, todayIso) => (d <= todayIso ? "Today" : new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short" }));

// Home, as in the phone app: the school's film with the main card in the
// school's colour over its foot (the greeting and the one number that
// matters to this person), then what needs doing (tap one to open it in
// place: the detail and the button that deals with it), then a bento of
// white cards with the rest. Every card and row opens its page.
// Sundays and calendar holidays are days off: no attendance to chase.
export default function HomePage({ school, me, role, students, loading, session, feeSessionId, feesAt, today, pendingCount, structureCount, actions = [], onAction, onGo, onNeed, onOpenStudent }) {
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
    swr(`homework:${session.id}`, () => listHomework(school.id, session.id), setHomework).catch(() => setHomework([]));
  }, [school.id, session]);
  const [threads, setThreads] = useState(() => peek(`inbox:${school.id}`) ?? null);
  useEffect(() => {
    swr(`inbox:${school.id}`, () => staffInbox(school.id), setThreads).catch(() => setThreads([]));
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
    }).catch(() => setExams({ sheet: [], keys: [] }));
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
  const tomorrow = iso(new Date(Date.now() + 864e5));
  const dueTomorrow = (homework ?? []).filter((h) => h.due_date === tomorrow).length;
  const unread = (threads ?? []).filter((t) => Number(t.unread) > 0).length;
  const requests = (threads ?? []).filter((t) => Number(t.open_requests) > 0).length;

  const cur = feeTrend?.chart?.cur ?? null;
  const todayIn = cur ? (cur.at(-1) ?? 0) - (cur.at(-2) ?? 0) : undefined;
  const attPct = today?.marked ? Math.round((today.present / today.marked) * 100) : null;
  // The focus cards: what's still outstanding for this person (the first
  // wide, the other two small), each with the button that gets on with it. The office: fees, documents,
  // results. Teachers: today's attendance, results, homework.
  const docRows = Object.entries(NEEDS)
    .filter(([, x]) => x.doc)
    .map(([key, x]) => ({ key, label: x.label, count: active.filter(x.test).length }))
    .filter((r) => r.count > 0)
    .sort((a, b) => b.count - a.count);
  const docTotal = docRows.reduce((t, r) => t + r.count, 0);
  // Papers already held (on the datesheet) whose marks aren't in yet, for
  // the classes this person can see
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
      if (ids.length && entered < ids.length) out.push({ ...e, entered, total: ids.length });
    }
    return out;
  })();
  const resultsSeg = {
    key: "results",
    label: "Results pending",
    value: pendingPapers === null ? undefined : n(pendingPapers.length),
    action: perms.results >= 2 ? "Enter marks" : "Check results",
    onClick: go("marks"),
  };
  // Academic heads: the tests entered so far this session (a class's
  // subject in one exam), to check
  const testsSeg = {
    key: "tests",
    label: "Tests entered",
    value: exams === null ? undefined : (() => {
      const byId = new Map(active.map((p) => [p.id, p]));
      return n(new Set(exams.keys.map((k) => byId.get(k.student_id) && `${k.exam}|${k.subject}|${byId.get(k.student_id).class}|${byId.get(k.student_id).section ?? ""}`).filter(Boolean)).size);
    })(),
    action: "Check results",
    onClick: go("marks"),
  };
  const docsSeg = {
    key: "docs",
    label: "Pending documents",
    value: loading ? undefined : n(docTotal),
    action: "Collect",
    onClick: docRows.length ? () => onNeed?.(docRows[0].key) : go("students"),
  };
  // Receptionists: enquiries and registrations waiting on a call today
  const admSeg = { key: "adm", label: "Follow-ups due", value: n(admissionsDue), action: "Open admissions", onClick: go("admissions") };
  const attSeg = {
    key: "att",
    label: "Attendance today",
    value: dayOff ? "Closed" : today === null ? undefined : leads ? (today?.marked ? `${attPct}%` : "Not marked") : today?.marked ? `${n(today.present)} / ${n(today.marked)}` : "Not taken",
    action: !leads && !today?.marked && !dayOff ? "Take attendance" : "Open register",
    onClick: go("attendance"),
  };
  // The main card already shows fees remaining and who's overdue.
  const focus = isAccountant
    ? []
    : isAcademicHead
    ? [perms.results >= 1 && testsSeg, seesAtt && attSeg].filter(Boolean)
    : isReceptionist
    ? [perms.admissions >= 1 && admSeg, perms.students >= 1 && docsSeg].filter(Boolean)
    : seesFees
      ? [perms.students >= 1 && docsSeg, perms.results >= 1 && resultsSeg].filter(Boolean)
      : leads
      ? [seesAtt && attSeg, perms.results >= 1 && resultsSeg, perms.students >= 1 ? docsSeg : { key: "hw", label: "Homework due tomorrow", value: homework === null ? undefined : n(dueTomorrow), action: "See homework", onClick: go("homework") }].filter(Boolean)
      : [seesAtt && attSeg, perms.results >= 1 && resultsSeg, { key: "hw", label: "Homework due tomorrow", value: homework === null ? undefined : n(dueTomorrow), action: "See homework", onClick: go("homework") }].filter(Boolean);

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
  const waiting = (threads ?? []).filter((t) => Number(t.open_requests) > 0);
  const hwTomorrow = (homework ?? []).filter((h) => h.due_date === tomorrow);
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
      info: "Parents paid the school's UPI ID. Find each UTR in the bank, then confirm it to give them a receipt.",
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
    !leads && dueTomorrow > 0 && {
      key: "hw",
      text: `${pl(dueTomorrow, "homework")} due tomorrow`,
      rows: hwTomorrow.slice(0, 4).map((h) => ({ key: h.id, label: h.subject || "Homework", value: h.body, quiet: true })),
      actions: [{ label: "See homework", onClick: go("homework") }],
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
    admissionsDue > 0 && {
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
  const areas = bentoAreas({ office: seesFees, focus: focus.length, present: seesFees && seesAtt, today: unreadCard, notices: latest.length > 0 });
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

      {rings.length > 0 && (
        <section className="hc-rings" style={{ "--n": rings.length }} aria-label="Progress">
          {rings.map((r) => (
            <button type="button" key={r.key} className="hc-ring-cell" onClick={r.onClick}>
              <Ring pct={r.total ? Math.min(100, Math.round((r.done / r.total) * 100)) : 0} label={r.center} size={84} />
              <strong>{r.label}</strong>
              <span>{r.sub}</span>
            </button>
          ))}
        </section>
      )}

      <HomeDetails
        key={`${school.id}:${session?.id}:${me}`}
        schoolId={school.id} sessionId={session?.id} me={me} role={role}
        staffAccess={perms.staff >= 1} studentAccess={leads ? perms.students >= 1 : role === "teacher"}
        students={active} feeTrend={seesFees ? feeTrend : null}
        claims={upiWaiting > 0 ? claims : null} pendingPapers={pendingPapers}
        onGo={onGo} onOpenStudent={onOpenStudent}
      />

      <div className="hc-bento" style={{ "--areas": areas.wide, "--areas-2": areas.narrow }}>
        {focus.map((f, i) => (
          <button type="button" key={f.key} className={`hc-card hc-pick hc-f${i + 1}${i === 0 ? " is-lead" : ""}`} onClick={f.onClick}>
            <CardHead pic={FOCUS_PIC[f.key]} title={f.label} action={f.action} />
            <strong className="hc-value">{f.value ?? "…"}</strong>
          </button>
        ))}

        {seesFees && (
          <button type="button" className="hc-card hc-month" onClick={go("collection")} aria-label={feeTrend?.note?.text ? `Collected this month, ${feeTrend.note.text}` : "Collected this month"}>
            <CardHead pic="rupee" title={`Collected in ${new Date().toLocaleDateString("en-IN", { month: "long" })}`} action="Fees" />
            <strong className="hc-value">{feeTrend?.failed ? "Unavailable" : monthIn === undefined ? "…" : rupeesShort(monthIn)}</strong>
            {feeTrend?.chart && cur.length > 0 && <Area chart={feeTrend.chart} />}
          </button>
        )}

        {seesFees && seesAtt && (
          <button type="button" className="hc-card hc-present" onClick={go("attendance")}>
            <CardHead pic="attendance" title="Attendance today" action="Attendance" />
            {dayOff ? (
              <div className="hc-att-off">
                <Pic name="sun" big />
                <strong className="hc-value">Closed</strong>
                <span className="hc-sub">{dayOff}</span>
              </div>
            ) : (
              <AttendanceToday today={today} />
            )}
          </button>
        )}


        {unreadCard && (
          <button type="button" className="hc-card hc-today is-center" onClick={go("requests")}>
            <CardHead pic="speech-balloon" title="Unread messages" action="Messages" />
            <Pic name="speech-balloon" big />
            <strong className="hc-value">{threads === null ? "…" : n(unread)}</strong>
          </button>
        )}

        <section className={`hc-card hc-coming${coming.length === 1 ? " is-solo" : ""}`}>
          <CardHead pic="calendar" title="Coming up" action="Planner" onAction={go("calendar")} />
          <WeekStrip items={upcoming ?? []} todayIso={todayIso} onClick={go("calendar")} />
          {upcoming === null ? (
            <p className="hc-quiet">…</p>
          ) : coming.length === 0 ? (
            <p className="hc-quiet">Nothing in the next two weeks</p>
          ) : (
            <>
              <button type="button" className="hc-next" onClick={go("calendar")}>
                <Leaf date={coming[0].start <= todayIso ? todayIso : coming[0].start} />
                <span className="hc-next-text">
                  <strong>{coming[0].title}</strong>
                  <span>{dayLabel(coming[0].start, todayIso)}</span>
                </span>
              </button>
              {coming.length > 1 && (
                <ul className="hc-list">
                  {coming.slice(1).map((it) => (
                    <li key={it.id}>
                      <button type="button" onClick={go("calendar")}>
                        <em>{dayLabel(it.start, todayIso)}</em>
                        <span>{it.title}</span>
                      </button>
                    </li>
                  ))}
                </ul>
              )}
            </>
          )}
        </section>

        {latest.length > 0 && (
          <section className="hc-card hc-notices">
            <CardHead pic="loudspeaker" title="Notices" action="Notices" onAction={go("notices")} />
            <ul className="hc-list">
              {latest.map((x) => (
                <li key={x.id}>
                  <button type="button" onClick={go("notices")}>
                    <Pic name="loudspeaker" />
                    <span>{x.title}</span>
                  </button>
                </li>
              ))}
            </ul>
          </section>
        )}
      </div>
    </div>
  );
}

// A card's top, as in the app: its picture on a soft tile in the school's
// colour, the title, and where it leads in a pill (a button of its own on
// cards that hold other buttons).
const FOCUS_PIC = { docs: "id-card", results: "results", tests: "results", adm: "admission", att: "attendance", hw: "books" };

function CardHead({ pic, title, action, onAction }) {
  return (
    <span className="hc-head">
      <span className="hc-badge">
        <img src={picUrl(pic ?? "memo")} alt="" width={26} height={26} loading="lazy" decoding="async" />
      </span>
      <span className="hc-title">{title}</span>
      {action &&
        (onAction ? (
          <button type="button" className="hc-pill" onClick={onAction}>
            {action}
            <Icon name="chevronRight" size={14} />
          </button>
        ) : (
          <span className="hc-pill">
            {action}
            <Icon name="chevronRight" size={14} />
          </span>
        ))}
    </span>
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
function Pic({ name, big = false }) {
  const size = big ? 60 : 28;
  return <img className={`hc-pic${big ? " is-big" : ""}`} src={picUrl(name)} alt="" width={size} height={size} loading="lazy" decoding="async" />;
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
function WeekStrip({ items, todayIso, onClick }) {
  const days = Array.from({ length: 7 }, (_, i) => {
    const d = new Date(`${todayIso}T12:00:00`);
    d.setDate(d.getDate() + i);
    return d;
  });
  return (
    <button type="button" className="hc-week" onClick={onClick} aria-label="Open the calendar">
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
    </button>
  );
}

// Today's attendance, as in the app: a half-moon gauge with the share
// present, what needs a look, then a pill for each class (not marked first,
// then the lowest).
const tone = (share) => (share >= 0.75 ? "good" : share >= 0.5 ? "mid" : "low");
function AttendanceToday({ today }) {
  if (today === null || today === undefined) return <div className="hc-att is-loading" />;
  const rows = today.rows ?? [];
  const total = rows.length ? rows.reduce((t, r) => t + Number(r.students), 0) : 0;
  const marked = today.marked ?? 0;
  const waiting = marked === 0;
  const share = marked ? today.present / marked : 0;
  const unmarked = rows.reduce((t, r) => t + Number(r.unmarked), 0);
  const late = rows.reduce((t, r) => t + Number(r.late), 0);
  const parts = [
    ["late", late, "late"],
    ["leave", today.leave ?? 0, "on leave"],
    ["absent", today.absent ?? 0, "absent"],
  ].filter((p) => p[1] > 0);
  const classes = rows
    .map((r) => {
      const m = Number(r.students) - Number(r.unmarked);
      return { key: `${r.class}|${r.section ?? ""}`, label: classText(r.class, r.section), marked: m, total: Number(r.students), share: m ? (Number(r.present) + Number(r.late)) / m : 0 };
    })
    .sort((a, b) => (!a.marked !== !b.marked ? (a.marked ? 1 : -1) : a.share - b.share));
  const done = classes.filter((c) => c.marked > 0 && c.marked === c.total).length;
  const MOST = 12;
  const n = (x) => Number(x).toLocaleString("en-IN");
  return (
    <div className="hc-att">
      <div className="hc-att-top">
        <Gauge share={waiting ? null : share} tone={tone(share)} center={`${Math.round(share * 100)}%`} caption={waiting ? "marked" : "present"} />
        <div className="hc-att-text">
          <strong>{waiting ? "Not marked yet" : `${n(today.present)} of ${n(marked)} present`}</strong>
          {waiting || unmarked > 0 ? (
            <span className="hc-att-live">
              <i aria-hidden="true" />
              {waiting ? "Waiting for the first class" : `${n(unmarked)} not marked yet`}
            </span>
          ) : (
            <span className="hc-sub">Everyone marked{total ? `, ${n(total)} students` : ""}</span>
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
      {classes.length > 1 && (
        <div className="hc-att-classes">
          <div className="hc-att-head">
            <span>Classes</span>
            <span>
              {done} of {classes.length} complete
            </span>
          </div>
          <span className="hc-att-bar">
            <span style={{ width: `${(done / classes.length) * 100}%` }} />
          </span>
          <div className="hc-att-pills">
            {classes.slice(0, MOST).map((c) => (
              <span key={c.key} className={`hc-att-pill${c.marked ? ` t-${c.marked < c.total ? "mid" : tone(c.share)}` : ""}`}>
                <i aria-hidden="true" />
                {c.label}
                {c.marked > 0 && <b>{c.marked < c.total ? `${c.marked}/${c.total} marked` : `${Math.round(c.share * 100)}%`}</b>}
              </span>
            ))}
            {classes.length > MOST && <span className="hc-att-pill is-more">+{classes.length - MOST}</span>}
          </div>
        </div>
      )}
    </div>
  );
}

// A half-moon gauge: a gradient arc with a knob at its end. While nothing is
// marked a soft light sweeps the empty track.
function Gauge({ share, tone: t, center, caption }) {
  const W = 128;
  const S = 12;
  const r = W / 2 - S / 2;
  const c = W / 2;
  const len = Math.PI * r;
  const arc = `M ${c - r} ${c} A ${r} ${r} 0 0 1 ${c + r} ${c}`;
  const a = Math.PI + Math.PI * (share ?? 0);
  const kx = c + r * Math.cos(a);
  const ky = c + r * Math.sin(a);
  return (
    <span className={`hc-gauge t-${t}`} role="img" aria-label={share === null ? "Not marked yet" : `${center} present`}>
      <svg width={W} height={W / 2 + S / 2 + 2} viewBox={`0 0 ${W} ${W / 2 + S / 2 + 2}`}>
        <defs>
          <linearGradient id={`hc-gauge-${t}`} x1="0" x2="1" y1="0" y2="0">
            <stop offset="0" stopColor="var(--g-light)" />
            <stop offset="1" stopColor="var(--g)" />
          </linearGradient>
        </defs>
        <path d={arc} className="hc-gauge-track" strokeWidth={S} />
        {share === null ? (
          <path d={arc} className="hc-gauge-scan" strokeWidth={S} style={{ "--len": len }} strokeDasharray={`${len * 0.26} ${len}`} />
        ) : (
          share > 0 && (
            <>
              <path d={arc} className="hc-gauge-fill" stroke={`url(#hc-gauge-${t})`} strokeWidth={S} strokeDasharray={`${len * share} ${len}`} style={{ "--len": len }} />
              <circle className="hc-gauge-knob" cx={kx} cy={ky} r={S * 0.62} />
              <circle className="hc-gauge-dot" cx={kx} cy={ky} r={S * 0.32} />
            </>
          )
        )}
      </svg>
      <span className="hc-gauge-label">
        <strong>{center}</strong>
        <em>{caption}</em>
      </span>
    </span>
  );
}

// A tear-off calendar leaf: the month in a red strip, the day big.
function Leaf({ date }) {
  const d = new Date(`${date}T12:00:00`);
  return (
    <span className="hc-leaf" aria-hidden="true">
      <span>{d.toLocaleDateString("en-IN", { month: "short" })}</span>
      <strong>{d.getDate()}</strong>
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

// Where each card sits: four columns on computers, two on tablets and
// phones, for whichever cards this person has.
function bentoAreas({ office, focus, present, today, notices }) {
  const rows = (list) => list.filter(Boolean).map((r) => `"${r}"`).join(" ");
  // The to-do figures: one across, two side by side, or one big and two small.
  const narrowF = [[], ["f1 f1"], ["f1 f2"], ["f1 f1", "f2 f3"]][focus];
  if (office) {
    const right = present ? "present coming" : "coming coming";
    const left = focus ? [focus === 1 ? "f1 f1" : "f1 f2", "month month"] : ["month month"];
    return {
      wide: rows(left.map((l) => `${l} ${right}`)),
      // Phones, as in the app: attendance and the week each across
      narrow: rows([...narrowF, "month month", present && "present present", "coming coming"]),
    };
  }
  const topRow = ["", "f1 f1 f1 f1", "f1 f1 f2 f2", "f1 f1 f2 f3"][focus];
  const second = today ? (notices ? "today notices notices coming" : "today today coming coming") : notices ? "notices notices coming coming" : "coming coming coming coming";
  return {
    wide: rows([topRow, second]),
    narrow: rows([...narrowF, today && "today today", "coming coming", notices && "notices notices"]),
  };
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
// when motion is reduced), or Godview's.
function HeroFilm({ school }) {
  const video = school.hero_video_path ? heroUrl(school.hero_video_path) : "/hero/hero.mp4";
  const poster = school.hero_poster_path ? heroUrl(school.hero_poster_path) : "/hero/hero.jpg";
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
