import { useEffect, useMemo, useState } from "react";
import {
  absencesSince, attendanceShare, cancelledPaymentRows, checkinRegister, checkinSettings, concessionRows, feeClassSummary, latestPaymentRows,
  listAdmissions, listAwards, listBuses, listDatesheet, listGrades, listHandIns, listRoutes, listSchoolCertificates, listTimetable, listVisitors,
  loadAttendance, mySchools, sessionResultsAll, syllabusProgress, transportBalances, upcomingDues,
} from "../data/api.js";
import { swr } from "../data/cache.js";
import { CERT_KINDS } from "../data/certKinds.js";
import { localDay } from "../data/dates.js";
import * as facts from "../data/homeFacts.js";
import * as more from "../data/homeFactsMore.js";
import { METHODS, rupees, rupeesShort } from "../data/money.js";
import { isLate } from "./CheckIn.jsx";
import BirthdayCard from "./BirthdayCard.jsx";
import FactCard from "./FactCard.jsx";
import { classText } from "./PersonCard.jsx";

// The cards each role gets on top of the shared ones, as far as their
// permissions go.
const FOR = {
  "fees-ageing": ["owner", "accountant"],
  "class-fees": ["accountant"],
  "latest-payments": ["accountant"],
  funnel: ["owner", "admin"],
  seats: ["owner", "receptionist"],
  followups: ["receptionist"],
  absentees: ["admin", "teacher"],
  "absent-today": ["teacher"],
  "attendance-trend": ["principal"],
  "class-marks": ["principal", "academic_head"],
  "subject-marks": ["academic_head"],
  support: ["principal", "academic_head"],
  "due-soon": ["accountant"],
  "transport-dues": ["accountant"],
  concessions: ["accountant"],
  cancelled: ["accountant"],
  "fee-days": ["accountant"],
  schools: ["owner"],
  strength: ["owner"],
  punctual: ["owner", "principal"],
  fleet: ["owner", "admin", "receptionist"],
  certs: ["admin", "receptionist"],
  visitors: ["admin", "receptionist"],
  admitted: ["receptionist"],
  tests: ["receptionist"],
  teaching: ["principal"],
  exams: ["principal", "academic_head"],
  spread: ["academic_head"],
  improvement: ["academic_head"],
  syllabus: ["principal", "academic_head", "teacher"],
  awards: ["principal", "teacher"],
  week: ["teacher"],
  "handed-in": ["teacher"],
};

// Remembered for ten minutes: these move slowly. undefined while loading,
// null if it failed.
function useList(key, on, load, maxAge = 600000) {
  const [rows, setRows] = useState(undefined);
  useEffect(() => {
    if (!on) return;
    let live = true;
    swr(key, load, (v) => live && setRows(v), { maxAge }).catch(() => live && setRows((v) => v ?? null));
    return () => {
      live = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, on]);
  return rows;
}

// Home's cards that load their own data: { [key]: { key, label, node } }
export function useHomeDetails({ schoolId, sessionId, me, role, perms, students, feesAccess, attAccess, studentAccess, feeTrend, feesAt, today, everyone, sessionStart, schools = 1, homework, papers, onGo, onOpenStudent }) {
  const date = localDay(new Date());
  const go = (to) => () => onGo(to);
  const has = (key, allowed) => Boolean(allowed && sessionId && FOR[key].includes(role));
  const sees = { adm: perms.admissions >= 1, res: perms.results >= 1 };
  const names = useMemo(() => new Map(students.map((p) => [p.id, p.name])), [students]);
  const classes = useMemo(() => new Map(students.map((p) => [p.id, classText(p.class, p.section)])), [students]);

  const admissions = useList(`admissions:${schoolId}`, sees.adm && (has("funnel", true) || has("followups", true) || has("admitted", true)), () => listAdmissions(schoolId), 60000);
  const grades = useList(`grades:${schoolId}`, has("seats", sees.adm), () => listGrades(schoolId));
  const absences = useList(`home:absences:${sessionId}:${date}`, has("absentees", attAccess), () => absencesSince(sessionId, facts.daysBefore(date, 30)));
  const share = useList(`home:share:${sessionId}:${date}`, has("attendance-trend", attAccess), () =>
    Promise.all([attendanceShare(sessionId, facts.daysBefore(date, 29), date), attendanceShare(sessionId, facts.daysBefore(date, 59), facts.daysBefore(date, 30))])
  );
  const marks = useList(`home:marks:${sessionId}:${date}:${today?.marked ?? 0}`, has("absent-today", attAccess), () => loadAttendance(sessionId, date), 60000);
  const results = useList(`home:results-all:${sessionId}`, has("class-marks", sees.res), () => sessionResultsAll(sessionId));
  const byClass = useList(`home:class-fees:${sessionId}:${feesAt ?? ""}`, has("class-fees", feesAccess), () => feeClassSummary(sessionId));
  const payments = useList(`home:latest-payments:${schoolId}:${feesAt ?? ""}`, has("latest-payments", feesAccess), () => latestPaymentRows(schoolId), 60000);
  const periods = useList(`home:timetable:${sessionId}`, role === "teacher" && Boolean(sessionId), () => listTimetable(schoolId, sessionId));
  // Staff check-in: undefined while loading, null if it failed
  const checkin = useList(`home:checkin:${schoolId}`, perms.staff >= 1, () => checkinSettings(schoolId), 0);
  const checkinOn = checkin && Boolean(checkin.checkin_enabled && checkin.lat != null);
  const staff = useList(`home:staff:${schoolId}:${date}`, checkinOn, () => checkinRegister(schoolId, date, date), 60000);

  const month = facts.daysBefore(date, 30);
  const soon = useList(`home:due-soon:${sessionId}:${date}:${feesAt ?? ""}`, has("due-soon", feesAccess), () => upcomingDues(sessionId, date, facts.daysBefore(date, -30)));
  const busDues = useList(`home:transport-dues:${sessionId}:${feesAt ?? ""}`, has("transport-dues", feesAccess), () => transportBalances(schoolId, sessionId));
  const cuts = useList(`home:concessions:${sessionId}`, has("concessions", feesAccess), () => concessionRows(sessionId));
  const cancelled = useList(`home:cancelled:${schoolId}:${date}:${feesAt ?? ""}`, has("cancelled", feesAccess), () => cancelledPaymentRows(schoolId, `${month}T00:00:00+05:30`));
  const mine = useList(`home:schools:${me}:${date}`, has("schools", schools > 1), mySchools);
  const seesBuses = has("fleet", perms.transport >= 1);
  const buses = useList(`home:fleet:${schoolId}`, seesBuses, () => Promise.all([listBuses(schoolId), listRoutes(schoolId)]));
  const certs = useList(`home:certs:${schoolId}`, has("certs", perms.certificates >= 1), () => listSchoolCertificates(schoolId), 60000);
  const visitors = useList(`home:visitors:${schoolId}:${date}`, has("visitors", sees.adm), () => listVisitors(schoolId, `${date}T00:00:00+05:30`), 0);
  const sheet = useList(`home:sheet:${sessionId}`, has("exams", sees.res), () => listDatesheet(schoolId, sessionId));
  const units = useList(`home:syllabus:${sessionId}`, has("syllabus", role === "teacher" || sees.res), () => syllabusProgress(sessionId), 0);
  const won = useList(`home:awards:${schoolId}:${sessionStart ?? ""}`, has("awards", studentAccess), () => listAwards({ schoolId, since: sessionStart }), 0);
  const checkins = useList(`home:punctual:${schoolId}:${date}`, has("punctual", checkinOn), () => checkinRegister(schoolId, facts.daysBefore(date, 6), date));
  // Homework due in the last week, for who handed it in
  const recent = useMemo(() => (homework || []).filter((h) => h.due_date && h.due_date <= date && h.due_date > facts.daysBefore(date, 7)), [homework, date]);
  const handIns = useList(`home:hand-ins:${sessionId}:${recent.map((h) => h.id).join()}`, has("handed-in", Boolean(homework)), () => listHandIns(recent.map((h) => h.id)), 0);

  // The card's words once its rows are in
  const from = (rows, say) => (rows ? say(rows) : rows);
  const { none } = facts;
  const classLabel = (code) => classText(code, "");

  const teaching = (rows) => {
    const mine = rows.filter((r) => Number(r.day_of_week) === new Date().getDay() && r.teacher_email?.toLowerCase() === me?.toLowerCase());
    if (!mine.length) return none("No periods today", facts.steps(6, 0));
    return { value: mine.length, text: `period${mine.length === 1 ? "" : "s"} today`, art: facts.steps(mine.length, mine.length), rows: mine.slice(0, 4).map((r) => ({ key: r.id, label: `${r.period_no}. ${r.subject}`, value: classText(r.class, r.section) })) };
  };
  const paid = (methods) => facts.paidToday(methods.map(([m, sum]) => [METHODS[m] ?? "Other", sum]), rupees);
  const inToday = (rows) => {
    const count = (list) => new Set(list.map((r) => r.email)).size;
    return facts.staffIn(count(rows.filter((r) => r.in_at)), count(rows));
  };
  const kids = useMemo(() => new Map(students.map((p) => [p.id, { ...p, klass: classText(p.class, p.section) }])), [students]);
  const taken = () => {
    const out = new Map();
    for (const p of students) out.set(p.class, (out.get(p.class) ?? 0) + 1);
    return out;
  };

  const onHomework = (rows) =>
    more.handedIn(
      recent.map((h) => {
        const some = new Set((h.students ?? []).map((x) => x.student_id));
        const kids = new Set(students.filter((p) => p.class === h.class && (!h.section || h.section === p.section) && (!some.size || some.has(p.id))).map((p) => p.id));
        const got = rows.filter((r) => r.homework_id === h.id && kids.has(r.student_id));
        return { id: h.id, label: h.subject || "Homework", klass: classText(h.class, h.section), done: got.filter((r) => !r.late).length, late: got.filter((r) => r.late).length, total: kids.size };
      })
    );
  const riders = () => {
    const out = new Map();
    for (const p of students) if (p.uses_bus && p.transport_route) out.set(p.transport_route, (out.get(p.transport_route) ?? 0) + 1);
    return out;
  };
  // Classes with homework this week, marked today, and papers with every mark in
  const work = () => {
    const all = [...new Set(students.map((p) => `${p.class}|${p.section ?? ""}`))];
    const given = homework.filter((h) => localDay(new Date(h.created_at)) > facts.daysBefore(date, 7));
    const rows = (today?.rows ?? []).filter((r) => Number(r.students) > 0);
    return more.teaching({
      homework: [all.filter((k) => given.some((h) => h.class === k.split("|")[0] && (!h.section || h.section === k.split("|")[1]))).length, all.length],
      attendance: [rows.filter((r) => Number(r.unmarked) === 0).length, rows.length],
      marks: papers ?? [0, 0],
    });
  };
  const daily = feeTrend?.chart?.cur?.map((v, i, all) => v - (all[i - 1] ?? 0));
  const active = (rows) => rows.filter((r) => names.has(r.student_id));
  const kindName = (k) => CERT_KINDS.find(([x]) => x === k)?.[1] ?? k;

  const week = feeTrend?.week;
  const weekTotal = week?.reduce((t, d) => t + d.amount, 0) ?? 0;
  const card = (key, label, fact, to, more) => ({ key, label, node: <FactCard fact={fact} name={label} onClick={go(to)} onStudent={studentAccess ? onOpenStudent : undefined} />, ...more });

  const cards = [
    role === "teacher" && card("periods", "Today’s periods", from(periods, teaching), "timetable"),
    has("absent-today", attAccess) && card("absent-today", "Absent today", from(marks, (m) => facts.absentToday(m, names)), "attendance"),
    has("absentees", attAccess) && card("absentees", "Often absent", from(absences, (a) => facts.oftenAbsent(a, names)), "attendance"),
    has("attendance-trend", attAccess) &&
      card("attendance-trend", "Attendance in 30 days", from(share, ([now, last]) => facts.attendanceTrend({ ...now, lastMarked: last.marked, lastAway: last.away })), "attendance"),
    feesAccess && {
      key: "fees-week",
      label: "Fees this week",
      width: 2,
      node: (
        <FactCard
          name="Fees this week"
          fact={feeTrend?.failed ? null : week && { ...(weekTotal ? { value: rupees(weekTotal), text: "in the last 7 days", rows: [] } : none("No fees in the last 7 days")), art: facts.bars(week.map((d) => d.amount), week.map((d) => new Date(`${d.day}T12:00:00`).toLocaleDateString("en-IN", { weekday: "narrow" })), 6) }}
          onClick={go("collection")}
        />
      ),
    },
    feesAccess && card("payments", "Payments today", feeTrend?.failed ? null : from(feeTrend?.methods, paid), "payment-log"),
    has("fees-ageing", feesAccess) && card("fees-ageing", "Fees overdue by age", facts.feeAgeing(students.map((p) => ({ due: Number(p.fee_due) || 0, since: p.fee_next_due })), date, rupeesShort), "fees"),
    has("class-fees", feesAccess) && card("class-fees", "Fees by class", from(byClass, (rows) => facts.classFees(rows, classLabel)), "collection"),
    has("latest-payments", feesAccess) && card("latest-payments", "Latest payments", from(payments, (rows) => facts.latestPayments(rows, rupees)), "payment-log"),
    has("due-soon", feesAccess) && card("due-soon", "Dues coming up", from(soon, (rows) => more.dueSoon(active(rows), date, rupeesShort)), "fees"),
    has("fee-days", feesAccess) && card("fee-days", "Collection calendar", feeTrend?.failed ? null : from(daily, (d) => more.feeDays(d, date, rupees)), "collection"),
    has("transport-dues", feesAccess) && card("transport-dues", "Transport dues", from(busDues, (rows) => more.transportDues(active(rows), date, rupeesShort)), "fees"),
    has("concessions", feesAccess) && card("concessions", "Concessions", from(cuts, (rows) => more.concessions(rows, rupeesShort)), "class-report"),
    has("cancelled", feesAccess) && card("cancelled", "Cancelled payments", from(cancelled, (rows) => more.cancelledPayments(rows, rupees)), "fees"),
    has("schools", schools > 1) && card("schools", "Your schools", from(mine, more.schoolsBeside), "home", { width: 2 }),
    has("strength", true) && card("strength", "Student strength", more.strength(everyone.map((p) => ({ joined: p.admission_date ?? "", active: (p.status || "active") === "active" })), sessionStart ?? date), "students"),
    has("punctual", checkinOn) &&
      card("punctual", "Late arrivals", from(checkins, (rows) => more.punctual(rows.filter((r) => r.in_at).map((r) => ({ day: r.day, name: r.name || r.email, late: isLate(r.in_at, checkin.checkin_late_after) })), date)), "staff-attendance"),
    seesBuses && card("fleet", "Transport health", from(buses, ([b, r]) => more.fleet(b, r, riders(), date)), "transport"),
    has("certs", perms.certificates >= 1) && card("certs", "Certificates", from(certs, (rows) => more.certificates(rows, date, names, kindName)), "certificates"),
    has("visitors", sees.adm) && card("visitors", "Visitors", from(visitors, more.onCampus), "visitors"),
    has("admitted", sees.adm) && card("admitted", "New admissions", from(admissions, (rows) => more.recentlyAdmitted(rows, date)), "admissions"),
    has("tests", sees.adm) && card("admission-tests", "Admission tests", from(admissions, (rows) => more.admissionTests(rows, date)), "admissions"),
    has("teaching", true) && card("teaching", "Class work", homework === false ? null : from(homework, work), "homework"),
    has("exams", sees.res) && card("exams", "Exams ahead", from(sheet, (rows) => more.examsAhead(rows.map((e) => ({ ...e, klass: classText(e.class, e.section) })), date)), "calendar"),
    has("spread", sees.res) && card("spread", "Spread of marks", from(results, (rows) => more.markSpread(rows, names)), "marks"),
    has("improvement", sees.res) && card("improvement", "Change since last exam", from(results, (rows) => more.improvement(rows, names)), "marks"),
    has("syllabus", role === "teacher" || sees.res) && card("syllabus", "Syllabus done", from(units, (rows) => more.syllabusDone(rows, classText)), role === "academic_head" ? "marks" : "syllabus"),
    has("awards", studentAccess) && card("awards", "Students’ awards", from(won, (rows) => more.awards(rows, names)), "students"),
    has("week", true) && card("week", "Periods this week", from(periods, (rows) => more.weekPeriods(rows.filter((r) => r.teacher_email?.toLowerCase() === me?.toLowerCase()), new Date().getDay())), "timetable"),
    has("handed-in", true) && card("handed-in", "Homework handed in", homework === false ? null : homework ? from(handIns, onHomework) : undefined, "homework"),
    has("followups", sees.adm) && card("followups", "Callbacks", from(admissions, (rows) => facts.callbacks(rows, date)), "admissions"),
    has("funnel", sees.adm) && card("funnel", "Admissions", from(admissions, facts.funnel), "admissions"),
    has("seats", sees.adm) && card("seats", "Seats open", from(grades, (rows) => facts.seatsLeft(rows, taken(), classLabel)), "admissions"),
    has("class-marks", sees.res) && card("class-marks", "Class performance", from(results, (rows) => facts.classMarks(rows, (id) => classes.get(id) ?? null)), "marks"),
    has("subject-marks", sees.res) && card("subject-marks", "Subject performance", from(results, facts.subjectMarks), "marks"),
    has("support", sees.res) && card("support", "Students needing support", from(results, (rows) => facts.needSupport(rows, names)), "marks"),
    // Off: owners can turn it on, and nobody else needs to know
    (checkinOn || checkin === null) && card("staff", "Staff today", checkin && from(staff, inToday), "staff-attendance"),
    checkinOn === false && role === "owner" && {
      key: "staff",
      label: "Staff today",
      node: (
        <section className="hc-card hc-fact is-none">
          <span className="hc-fact-top hc-off">
            <span className="hc-fact-text">Staff check-in is off</span>
            <button type="button" className="hc-mini" onClick={go("checkin-setup")}>Turn on</button>
          </span>
        </section>
      ),
    },
    studentAccess && { key: "birthdays", label: "Birthdays", node: <BirthdayCard born={facts.birthdays(students, date)} people={kids} onClick={go("students")} onStudent={onOpenStudent} /> },
  ].filter(Boolean);
  return Object.fromEntries(cards.map((c) => [c.key, c]));
}
