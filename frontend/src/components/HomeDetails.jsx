import { useEffect, useState } from "react";
import { checkinRegister, checkinSettings, listTimetable } from "../data/api.js";
import { localDay } from "../data/dates.js";
import { METHODS, rupees } from "../data/money.js";
import { classText } from "./PersonCard.jsx";

function Summary({ title, action, onClick, children }) {
  return (
    <section className="hc-card hc-detail">
      <header><h2>{title}</h2>{action && <button type="button" className="link-btn" onClick={onClick}>{action}</button>}</header>
      {children}
    </section>
  );
}

export default function HomeDetails({
  schoolId, sessionId, me, role, staffAccess, studentAccess, students,
  feeTrend, claims, pendingPapers, onGo, onOpenStudent,
}) {
  const now = new Date();
  const date = localDay(now);
  const [staff, setStaff] = useState(null);
  const [periods, setPeriods] = useState([]);
  useEffect(() => {
    if (!staffAccess) return;
    let active = true;
    checkinSettings(schoolId).then(async (settings) => {
      if (!settings.checkin_enabled || settings.lat == null || !active) return;
      const rows = await checkinRegister(schoolId, date, date);
      if (active) setStaff(rows);
    }).catch(() => {});
    return () => { active = false; };
  }, [staffAccess, schoolId, date]);

  useEffect(() => {
    if (role !== "teacher" || !sessionId) return;
    let active = true;
    listTimetable(schoolId, sessionId).then((rows) => {
      if (active) setPeriods(rows);
    }, () => {});
    return () => { active = false; };
  }, [role, schoolId, sessionId]);

  const mine = role === "teacher" ? periods.filter((row) =>
    Number(row.day_of_week) === now.getDay() && row.teacher_email?.toLowerCase() === me?.toLowerCase()
  ) : [];
  const birthdays = studentAccess ? students.filter((row) => row.dob?.slice(5) === date.slice(5)) : [];
  const staffTotal = staffAccess ? new Set(staff?.map((row) => row.email)).size : 0;
  const checkedIn = staffAccess ? new Set(staff?.filter((row) => row.in_at).map((row) => row.email)).size : 0;
  const highest = Math.max(1, ...(feeTrend?.week?.map((day) => day.amount) ?? []));
  return (
    <div className="hc-details">
      {!!claims?.length && (
        <Summary title="UPI verification" action="Open fees" onClick={() => onGo("fees")}>
          <strong>{rupees(claims.reduce((total, row) => total + Number(row.amount || 0), 0))} awaiting verification</strong>
          <p>{claims.length} pending · Oldest sent {localDay(new Date(claims[0].created_at))}</p>
        </Summary>
      )}
      {!!pendingPapers?.length && (
        <Summary title="Incomplete marks" action="View results" onClick={() => onGo("marks")}>
          <p>{pendingPapers.length} papers still need marks</p>
          <ul>{pendingPapers.slice(0, 3).map((row) => (
            <li key={row.id}><span>{row.subject} · {classText(row.class, row.section)}</span><strong>{row.entered}/{row.total} entered</strong></li>
          ))}</ul>
        </Summary>
      )}
      {feeTrend?.week && (
        <Summary title="Fees this week" action="Collection report" onClick={() => onGo("collection")}>
          <div className="hc-detail-bars">
            {feeTrend.week.map(({ day, amount }) => (
              <div key={day}>
                <span style={{ height: Math.max(2, 48 * amount / highest) }} aria-hidden="true" />
                <small>{new Date(day + "T12:00:00").toLocaleDateString("en-IN", { weekday: "short" })}</small>
                <small>{rupees(amount)}</small>
              </div>
            ))}
          </div>
          {feeTrend.note && <p>{feeTrend.note.text}</p>}
        </Summary>
      )}
      {feeTrend?.methods?.length > 0 && (
        <Summary title="Payments today" action="Payment log" onClick={() => onGo("payment-log")}>
          <ul>{feeTrend.methods.map(([method, total]) => (
            <li key={method}><span>{METHODS[method] ?? "Other"}</span><strong>{rupees(total)}</strong></li>
          ))}</ul>
        </Summary>
      )}
      {mine.length > 0 && (
        <Summary title="Today’s teaching periods" action="Timetable" onClick={() => onGo("timetable")}>
          <ul>{mine.map((row) => <li key={row.id}><span>{row.subject} · {classText(row.class, row.section)}</span><strong>Period {row.period_no}</strong></li>)}</ul>
        </Summary>
      )}
      {staffTotal > 0 && (
        <Summary title="Staff today" action="Register" onClick={() => onGo("staff-attendance")}>
          <strong>{checkedIn} of {staffTotal} checked in</strong>
          <p>{staffTotal - checkedIn} awaiting check-in</p>
        </Summary>
      )}
      {birthdays.length > 0 && (
        <Summary title="Birthdays today">
          <ul>{birthdays.slice(0, 4).map((row) => (
            <li key={row.id}><button type="button" className="link-btn" onClick={() => onOpenStudent(row.id)}>{row.name}</button><span>{classText(row.class, row.section)}</span></li>
          ))}</ul>
          {birthdays.length > 4 && <p>{birthdays.length - 4} more birthdays today</p>}
        </Summary>
      )}
    </div>
  );
}
