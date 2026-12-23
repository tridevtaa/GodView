import Empty from "./Empty.jsx";
import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { studentLedger } from "../data/api.js";
import { savePhoto } from "../data/photos.js";
import { addMember, attendanceMonth, listAssignments, memberRoleFor, listResults, staffDocumentsFor, staffDocumentUrl, studentDocumentUrl, updateStudent, uploadStudentDocument } from "../data/api.js";
import { idText, roleFor } from "./Designation.jsx";
import RolePicker, { ROLE_LABEL } from "./RolePicker.jsx";
import { LeavingSection, isLeaving } from "./StaffLeaving.jsx";
import ProfileEdit from "./ProfileEdit.jsx";
import DeletePerson from "./DeletePerson.jsx";
import Chat, { useBackToClose } from "./Chat.jsx";
import StudentResults from "./StudentResults.jsx";
import FeeLedger from "./FeeLedger.jsx";
import CertificatesTab from "./CertificatesTab.jsx";
import StudentParents from "./StudentParents.jsx";
import StudentSiblings from "./StudentSiblings.jsx";
import StudentAwards from "./StudentAwards.jsx";
import { Photo, gradeLabel, tintFor } from "./PersonCard.jsx";
import { rupees } from "../data/money.js";
import { mapsLink } from "../data/maps.js";
import Icon, { WhatsAppLogo } from "./Icon.jsx";
import { ACTION_PIC, PROFILE_TAB_PIC, picUrl } from "../data/icons.js";
import ClassCard, { ClassTeacherBadge, useClassTeachers } from "./ClassCard.jsx";
import { usePerms } from "../data/permissions.js";

const phone = (n) => n && <a href={`tel:${n}`}>{n}</a>;
const longDate = (d) => (d ? new Date(d).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" }) : "");
function age(dob) {
  if (!dob) return "";
  const b = new Date(dob);
  const now = new Date();
  let y = now.getFullYear() - b.getFullYear();
  if (now < new Date(now.getFullYear(), b.getMonth(), b.getDate())) y -= 1;
  return y >= 0 ? `${y} yrs` : "";
}
const digits = (n = "") => String(n).replace(/\D/g, "").slice(-10);

// Facts shown as an icon and the value (the label is the tooltip); facts
// without an icon keep a small label.
// Each detail's picture: one of Godview's icons (data/icons.js).
const FACT_PIC = {
  Father: "man",
  Mother: "woman",
  "Parent phone": "mobile-phone",
  "Father phone": "mobile-phone",
  "Mother phone": "mobile-phone",
  Email: "email",
  "Date of birth": "cake",
  Category: "label",
  Religion: "place-of-worship",
  Aadhaar: "id-card",
  Home: "house",
  Stream: "books",
  "Admission date": "calendar",
  "Admission type": "school",
  House: "flag",
  "Left on": "door",
  Remarks: "memo",
  Phone: "mobile-phone",
  Joined: "calendar",
  "Student ID": "id-card",
  "Staff ID": "id-card",
  "Aadhaar / PAN": "id-card",
  "Emergency contact": "telephone",
  Qualification: "graduation-cap",
  Subjects: "books",
  Classes: "backpack",
};

// Details in groups; empty rows and empty groups are left out.
const GROUPS = {
  students: [
    [
      "Family",
      [
        ["Father", (p) => p.parent_name],
        ["Mother", (p) => p.mother_name],
        // Owners and admins see the numbers under Parent app instead.
        ["Parent phone", (p) => phone(p.parent_phone), null, "staff"],
        ["Father phone", (p) => p.father_phone !== p.parent_phone && phone(p.father_phone), null, "staff"],
        ["Mother phone", (p) => p.mother_phone !== p.parent_phone && phone(p.mother_phone), null, "staff"],
        ["Email", (p) => p.email && <a href={`mailto:${p.email}`}>{p.email}</a>],
      ],
    ],
    [
      "Personal",
      [
        ["Date of birth", (p) => p.dob && `${longDate(p.dob)}${age(p.dob) ? ` · ${age(p.dob)}` : ""}`],
        ["Category", (p) => p.category],
        ["Religion", (p) => p.religion],
        // Only the last 4 digits are stored.
        ["Aadhaar", (p) => p.aadhaar && <span className="masked">•••• •••• {p.aadhaar}</span>],
        [
          "Home",
          (p) => {
            const text = [p.address, p.city, p.state].filter(Boolean).filter((v, i, a) => a.indexOf(v) === i).join(", ");
            if (p.home_lat == null) return text;
            return (
              <span className="home-line">
                {text || "Pinned on the map"}
                <a className="pin-link" href={mapsLink(p.home_lat, p.home_lng)} target="_blank" rel="noreferrer">
                  <Icon name="pin" size={13} />
                  Map
                </a>
              </span>
            );
          },
        ],
      ],
    ],
    [
      "School",
      [
        ["Student ID", (p) => p.ref_no],
        ["Stream", (p) => p.stream],
        // Office details: teachers don't need them. (The bus is in the header.)
        ["Admission date", (p) => longDate(p.admission_date), null, "admin"],
        ["Admission type", (p) => [p.admission_type, p.admission_category].filter(Boolean).join(" · "), null, "admin"],
        ["House", (p) => p.srn],
        ["Left on", (p) => p.status === "left" && longDate(p.left_as_of)],
        ["Remarks", (p) => p.remarks, "wide"],
      ],
    ],
  ],
  employees: [
    [
      "Contact",
      [
        ["Phone", (p) => phone(p.phone)],
        ["Email", (p) => p.email && <a href={`mailto:${p.email}`}>{p.email}</a>],
        ["Emergency contact", (p) => (p.emergency_name || p.emergency_phone) && <>{p.emergency_name}{p.emergency_name && p.emergency_phone ? " · " : ""}{phone(p.emergency_phone)}</>],
      ],
    ],
    [
      "Work",
      [
        ["Staff ID", (p) => [p.ref_no, p.employee_no].filter(Boolean).join(" · ")],
        ["Joined", (p) => longDate(p.joining_date)],
        ["Classes", (p) => p.classes_text, "wide"],
        ["Subjects", (p) => p.subjects],
        ["Qualification", (p) => p.qualification],
      ],
    ],
    ["Identity", [["Aadhaar / PAN", (p) => p.id_last4 && <span className="masked">{idText(p.id_type, p.id_last4)}</span>]]],
  ],
};

// kind (matches uploadStudentDocument) -> the students column its path is
// kept in, and the label shown.
const DOC_KINDS = [
  ["aadhaar", "aadhaar_doc_path", "Aadhaar card"],
  ["birth_certificate", "birth_cert_path", "Birth certificate"],
  ["transfer_certificate", "transfer_cert_path", "Transfer certificate (SLC)"],
];

// The three documents collected at admission (or added later): a signed
// link to view whichever are on file, and — for owners/admins — a way to
// upload or replace one. Uploading the SLC also clears "collect later".
function StudentDocuments({ person, schoolId, sessionId, canEdit, onUpdate }) {
  const [docs, setDocs] = useState({}); // kind -> { busy, error }
  const [opening, setOpening] = useState("");

  async function openDoc(path, kind) {
    setOpening(kind);
    try {
      window.open(await studentDocumentUrl(path), "_blank", "noopener");
    } catch {
      // best effort; the link just won't open
    } finally {
      setOpening("");
    }
  }

  async function pick(kind, pathField, e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setDocs((d) => ({ ...d, [kind]: { busy: true, error: "" } }));
    try {
      const path = await uploadStudentDocument(schoolId, person.id, kind, file);
      const changes = { [pathField]: path, ...(kind === "transfer_certificate" ? { transfer_cert_pending: false } : {}) };
      onUpdate(person.id, await updateStudent(person, sessionId, changes));
      setDocs((d) => ({ ...d, [kind]: { busy: false, error: "" } }));
    } catch {
      setDocs((d) => ({ ...d, [kind]: { busy: false, error: "Couldn’t upload. Try a smaller photo or PDF." } }));
    }
  }

  return (
    <section className="profile-group g-documents">
      <h3 className="facts-title">Documents</h3>
      <ul className="profile-docs">
        {DOC_KINDS.map(([kind, pathField, label]) => {
          const path = person[pathField];
          const doc = docs[kind];
          return (
            <li key={kind} className="profile-doc-row">
              <span className="profile-doc-label">
                {label}
                {kind === "transfer_certificate" && !path && person.transfer_cert_pending && <span className="badge badge-warning">Pending</span>}
              </span>
              <span className="profile-doc-actions">
                {path && (
                  <button type="button" className="link-btn" onClick={() => openDoc(path, kind)} disabled={opening === kind}>
                    {opening === kind ? "Opening…" : "View"}
                  </button>
                )}
                {canEdit ? (
                  <label className="doc-pick-box profile-doc-pick">
                    <Icon name="upload" size={13} />
                    {doc?.busy ? "Uploading…" : path ? "Replace" : "Upload"}
                    <input type="file" accept="image/*,application/pdf" onChange={(e) => pick(kind, pathField, e)} hidden />
                  </label>
                ) : (
                  !path && <span className="row-sub">Not uploaded</span>
                )}
              </span>
              {doc?.error && <span className="field-error">{doc.error}</span>}
            </li>
          );
        })}
      </ul>
    </section>
  );
}

const ADDRESS_PROOF_LABEL = { aadhaar: "Aadhaar card", pan: "PAN card", dl: "Driving licence", passport: "Passport", voter_id: "Voter ID", other: "Other" };

// The KYC documents submitted with a staff member's join request, if they
// joined that way — owners and admins only, unlike the student documents
// above, which anyone who can see that student also sees. Nothing shows for
// staff added directly (no request), or once there's truly nothing on file.
// Owner: whether this staff member can sign in, and if not, give them
// access with a role (their staff profile and the login join by email).
function StaffAccess({ schoolId, person }) {
  const email = String(person.email).trim().toLowerCase();
  const [role, setRole] = useState(undefined); // undefined: loading, null: no access
  const [pick, setPick] = useState(() => roleFor(`${person.designation ?? ""} ${person.department ?? ""}`));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    let live = true;
    setRole(undefined);
    memberRoleFor(schoolId, email).then(
      (r) => live && setRole(r),
      () => live && setRole(undefined)
    );
    return () => {
      live = false;
    };
  }, [schoolId, email]);

  async function give() {
    setBusy(true);
    setError("");
    try {
      await addMember(schoolId, email, pick, { full_name: person.name ?? "", designation: person.designation ?? "", phone: person.phone ?? "" });
      setRole(pick);
    } catch {
      setError("Couldn’t give access. Try again.");
    } finally {
      setBusy(false);
    }
  }

  if (role === undefined) return null;
  return (
    <section className="profile-group profile-facts g-access">
      <h3 className="facts-title">App access</h3>
      {role ? (
        <ul className="facts">
          <li>
            <span className="fact-icon is-pic" aria-hidden="true">
              <img src={picUrl("door")} alt="" width="34" height="34" loading="lazy" decoding="async" />
            </span>
            <span className="fact-text">
              <span className="fact-value">{ROLE_LABEL[role] ?? role}</span>
              <span className="fact-label">Can sign in</span>
            </span>
          </li>
        </ul>
      ) : (
        <div className="staff-access-give">
          <span className="fact-label">Can’t sign in yet</span>
          <RolePicker value={pick} onChange={setPick} disabled={busy} className="select select-sm" />
          <button type="button" className="btn btn-primary btn-sm" onClick={give} disabled={busy}>
            Give access
          </button>
          {error && <p className="field-error">{error}</p>}
        </div>
      )}
    </section>
  );
}

function StaffDocuments({ schoolId, email }) {
  const [request, setRequest] = useState(null); // null = still loading
  const [opening, setOpening] = useState("");

  useEffect(() => {
    let live = true;
    setRequest(null);
    staffDocumentsFor(schoolId, email).then(
      (r) => live && setRequest(r ?? {}),
      () => live && setRequest({})
    );
    return () => {
      live = false;
    };
  }, [schoolId, email]);

  async function openDoc(path, key) {
    setOpening(key);
    try {
      window.open(await staffDocumentUrl(path), "_blank", "noopener");
    } catch {
      // best effort; the link just won't open
    } finally {
      setOpening("");
    }
  }

  if (!request) return null;
  const docs = [
    ["id_proof_path", "ID proof"],
    ["address_proof_path", request.address_proof_type ? `Address proof (${ADDRESS_PROOF_LABEL[request.address_proof_type] ?? request.address_proof_type})` : "Address proof"],
    ["education_cert_path", "Education / employment certificate"],
  ].filter(([k]) => request[k]);
  if (!docs.length) return null;

  return (
    <section className="profile-group g-documents">
      <h3 className="facts-title">Documents</h3>
      <ul className="profile-docs">
        {docs.map(([key, label]) => (
          <li key={key} className="profile-doc-row">
            <span className="profile-doc-label">{label}</span>
            <span className="profile-doc-actions">
              <button type="button" className="link-btn" onClick={() => openDoc(request[key], key)} disabled={opening === key}>
                {opening === key ? "Opening…" : "View"}
              </button>
            </span>
          </li>
        ))}
      </ul>
    </section>
  );
}

// Use local calendar months so midnight UTC cannot shift the selected month.
export function MonthAttendance({ studentId, title = "Attendance" }) {
  const [offset, setOffset] = useState(0);
  const [retry, setRetry] = useState(0);
  const [result, setResult] = useState(null);
  const now = new Date();
  const month = new Date(now.getFullYear(), now.getMonth() + offset, 1);
  const date = `${month.getFullYear()}-${String(month.getMonth() + 1).padStart(2, "0")}-01`;
  const key = `${studentId}:${date}:${retry}`;
  useEffect(() => {
    let live = true;
    attendanceMonth(studentId, date).then(
      (days) => live && setResult({ key, days }),
      () => live && setResult({ key, error: true })
    );
    return () => { live = false; };
  }, [studentId, date, key]);
  const days = result?.key === key ? result.days : null;
  const present = days?.filter((d) => ["present", "late"].includes(d.status)).length;
  return (
    <section className="profile-group month-att">
      <h3>{title}</h3>
      <div className="student-month">
        <button type="button" className="btn-icon" aria-label="Previous month" onClick={() => setOffset(offset - 1)}>‹</button>
        <strong>{month.toLocaleDateString("en-IN", { month: "long", year: "numeric" })}</strong>
        <button type="button" className="btn-icon" aria-label="Next month" disabled={offset === 0} onClick={() => setOffset(offset + 1)}>›</button>
      </div>
      <div aria-live="polite">
        {result?.key !== key ? "Loading attendance…" : result.error ? (
          <p>Couldn’t load attendance. <button className="link-btn" onClick={() => setRetry(retry + 1)}>Retry</button></p>
        ) : !days.length ? <Empty small about="attendance" title="No attendance this month" /> : (
          <>
            <div className="month-att-dots" aria-hidden="true">
              {days.map((d) => <i key={d.day} className={`att-dot att-${d.status}`} title={`${d.day}: ${d.status}`} />)}
            </div>
            <p className="month-att-sum">
              <strong>{present} of {days.length} days present · {Math.round(100 * present / days.length)}%</strong>
              {["absent", "late", "leave"].map((status) => {
                const n = days.filter((d) => d.status === status).length;
                return n ? ` · ${n} ${status === "leave" ? "on leave" : status}` : null;
              })}
            </p>
            <details className="student-days" key={date}>
              <summary>Daily records</summary>
              {[...days].reverse().map((d) => <div key={d.day}><time dateTime={d.day}>{d.day}</time><span>{d.status}</span></div>)}
            </details>
          </>
        )}
      </div>
    </section>
  );
}

const TAB_ICONS = { details: "file", fees: "rupee", messages: "plane", results: "chart", certificates: "certificate" };

// One of Godview's pictures (data/icons.js), or the line icon until it exists
function Pic({ name, size, fallback, className = "" }) {
  const [missing, setMissing] = useState(false);
  if (missing || !name) return <Icon name={fallback} size={size} />;
  return <img className={`pic-icon ${className}`} src={picUrl(name)} alt="" width={size} height={size} decoding="async" onError={() => setMissing(true)} />;
}

// The student page's sections (the highlight slides: see pwa/slideTabs.js)
function SectionTabs({ tabs, tab, onTab }) {
  return (
    <nav className="ig-tabs" aria-label="Profile sections">
      {tabs.map(([value, label]) => (
        <button key={value} className={tab === value ? "is-on" : ""} onClick={() => onTab(value)} aria-current={tab === value ? "page" : undefined}>
          <Pic name={PROFILE_TAB_PIC[value]} size={22} fallback={TAB_ICONS[value]} className="ig-tab-pic" />
          <span>{label}</span>
        </button>
      ))}
    </nav>
  );
}

// The student page header, kept minimal: photo, name and three numbers
// (each opens its tab), a line about the student, and the main actions.
// Owners and admins: active or inactive, changed through a sheet that says what
// will happen, so a stray tap can't stop a student's billing. Cancel starts
// focused. Dues already raised stay as they are.
function StudentStatus({ person, sessionId, onUpdate }) {
  const [asking, setAsking] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const active = person.status !== "inactive";
  const first = person.name?.split(" ")[0] ?? "this student";
  useEffect(() => {
    if (!asking) return;
    const onKey = (e) => {
      if (e.key !== "Escape") return;
      // Just this sheet, not the profile behind it
      e.stopPropagation();
      setAsking(false);
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [asking]);
  async function change() {
    setBusy(true);
    setError("");
    try {
      onUpdate(person.id, await updateStudent(person, sessionId, { status: active ? "inactive" : "active" }));
      setAsking(false);
    } catch {
      setError("Couldn’t change that. Try again.");
    } finally {
      setBusy(false);
    }
  }
  return (
    <>
      <button
        type="button"
        role="switch"
        aria-checked={active}
        aria-haspopup="dialog"
        aria-label={active ? "Active. Tap to make inactive" : "Inactive. Tap to make active"}
        title={active ? "Active" : "Inactive"}
        className={`ig-switch${active ? " on" : ""}`}
        onClick={() => (setError(""), setAsking(true))}
      >
        <span className="ig-switch-knob" />
      </button>
      {asking &&
        createPortal(
          <div className="filter-back" onMouseDown={(e) => e.target === e.currentTarget && !busy && setAsking(false)}>
            <section className="filter-sheet status-sheet" role="dialog" aria-modal="true" aria-label="Change student status">
              <header className="filter-head">
                <h2>{active ? `Make ${first} inactive?` : `Make ${first} active again?`}</h2>
              </header>
              <div className="filter-body">
                <p>
                  {active
                    ? "No new dues, and they leave attendance, results and message lists. Dues already raised stay."
                    : "They return to attendance, results and message lists. Create dues will bill them again, including any months missed."}
                </p>
                {person.class === "12" && <p>{active ? "If they finished school last session, their parents also lose the app." : "If they finished school last session, their parents get the app back."}</p>}
                {error && <p className="field-error">{error}</p>}
              </div>
              <footer className="filter-foot">
                <button type="button" className="link-btn" autoFocus disabled={busy} onClick={() => setAsking(false)}>
                  Cancel
                </button>
                <button type="button" className={`btn ${active ? "btn-danger" : "btn-primary"}`} disabled={busy} onClick={change}>
                  {active ? "Make inactive" : "Make active"}
                </button>
              </footer>
            </section>
          </div>,
          document.body
        )}
    </>
  );
}

function StudentHero({ person, mode, school, schoolId, sessionId, routes, isAdmin, chats = true, canEdit, canWrite, editing, callNo, onEdit, onDelete, onUpdate, onTab }) {
  const [att, setAtt] = useState(null);
  const [result, setResult] = useState(null);
  const teachers = useClassTeachers(person.id, sessionId);

  useEffect(() => {
    let off = false;
    const d = new Date();
    const local = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
    attendanceMonth(person.id, local).then(
      (days) => {
        if (off || !days.length) return;
        const present = days.filter((x) => x.status === "present" || x.status === "late").length;
        setAtt(Math.round((present / days.length) * 100));
      },
      () => {}
    );
    if (sessionId) {
      listResults(person.id, sessionId).then(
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
    return () => {
      off = true;
    };
  }, [person.id, sessionId]);

  const perms = usePerms();
  const due = Number(person.fee_due) || 0;
  const feeKnown = isAdmin && perms.fees >= 1 && person.fee_status && person.fee_status !== "unknown";
  // Transport (owners and admins see it): route as the value, stop below
  const busRoute = routes.find((r) => r.stops.some((st) => st.id === person.bus_stop_id));
  const busStop = busRoute?.stops.find((st) => st.id === person.bus_stop_id);
  const bus = !person.uses_bus
    ? ["No bus", ""]
    : busRoute
      ? [busRoute.name, busStop.name]
      : person.transport_route || person.pickup_point
        ? [person.pickup_point || person.transport_route, person.pickup_point ? person.transport_route ?? "" : ""]
        : ["On the bus", "no stop yet"];
  const showBus = isAdmin && perms.transport >= 1 && mode === "students" && (routes.length > 0 || person.uses_bus);
  // Each a small tile in the app's colours: [label, value, note, tone, tap, sub]
  const stats = [
    ["Attendance", att === null ? "–" : `${att}%`, "this month", "green", () => onTab("details")],
    ["Result", result ? `${result.pct}%` : "–", result?.exam ?? "no marks yet", "violet", () => onTab("results")],
    isAdmin && perms.fees >= 1
      ? ["Fees due", feeKnown ? (due > 0 ? rupees(due) : "Paid") : "–", feeKnown ? (due > 0 ? "due now" : "all clear") : "not set", !feeKnown ? "indigo" : person.fee_status === "overdue" ? "red" : due > 0 ? "amber" : "green", () => onTab("fees")]
      : null,
    showBus ? ["Transport", bus[0], bus[1] || "", "teal", () => onTab("fees"), bus[1]] : null,
  ].filter(Boolean);

  // The photo fills the card's left side, uncropped by a circle; the name,
  // class and status, figures and actions sit beside it.
  return (
    <header className="ig-hero ig-side">
      <div className="ig-side-photo">
        <EditablePhoto person={person} kind={mode} schoolId={schoolId} canWrite={canWrite} onSaved={(patch) => onUpdate(person.id, patch)} />
      </div>
      <div className="ig-side-main">
        <div className="ig-head">
          <div className="ig-side-title">
            <div className="ig-name-row">
              <h2 className="ig-name">
                {person.name}
                <GenderMark gender={person.gender} />
              </h2>
              {person.status === "left" ? (
                <span className="badge badge-danger">Left</span>
              ) : canEdit ? (
                <StudentStatus person={person} sessionId={sessionId} onUpdate={onUpdate} />
              ) : (
                person.status === "inactive" && <span className="badge badge-neutral">Inactive</span>
              )}
            </div>
            <p className="ig-id">
              <span className="ig-id-in">
                {person.admission_no && <span>#{person.admission_no}</span>}
                <span className="ig-grade">
                  {gradeLabel(person.class)}
                  {person.section ? ` · ${person.section}` : ""}
                </span>
                {person.roll_no && <span>Roll {person.roll_no}</span>}
              </span>
            </p>
          </div>
          {mode === "students" && <ClassTeacherBadge teachers={teachers} />}
          <ul className="ig-stats">
            {stats.map(([label, value, note, tone, onClick, sub]) => (
              <li key={label} title={`${label}: ${value} ${note}`}>
                <button type="button" className={`ig-stat t-${tone}`} onClick={onClick}>
                  <span>{label}</span>
                  <strong>{value}</strong>
                  {sub && <small className="ig-stat-sub">{sub}</small>}
                </button>
              </li>
            ))}
          </ul>
        </div>

        {!editing && (
          <div className="ig-actions">
            {/* Messages with the parents, beside the other ways to reach them */}
            {chats && (
              <button className="ig-act ig-act-msg is-pic" onClick={() => onTab("messages")} aria-label="Messages" title="Messages">
                <Pic name={ACTION_PIC.message} size={24} fallback="message" />
              </button>
            )}
            {callNo && (
              <a className="ig-act is-pic" href={`tel:${callNo}`} aria-label="Call parent" title="Call parent">
                <Pic name={ACTION_PIC.call} size={24} fallback="phone" />
              </a>
            )}
            {callNo && (
              <a className="ig-act" href={`https://wa.me/91${digits(callNo)}`} target="_blank" rel="noreferrer" aria-label="WhatsApp parent" title="WhatsApp parent">
                <WhatsAppLogo size={26} />
              </a>
            )}
            {canEdit && (
              <button className="ig-act is-pic" onClick={onEdit} aria-label="Edit details" title="Edit details">
                <Pic name={ACTION_PIC.edit} size={24} fallback="edit" />
              </button>
            )}
            {/* Owners only: opens the delete check (what goes with it, or Mark as Left) */}
            {onDelete && (
              <button className="ig-act ig-act-del is-pic" onClick={onDelete} aria-label="Delete student" title="Delete student">
                <Pic name={ACTION_PIC.delete} size={24} fallback="trash" />
              </button>
            )}
          </div>
        )}
      </div>
    </header>
  );
}

// The student's photo. Tapping it opens it large; staff who can write get
// a Replace photo button there. With no photo yet, it goes straight to the
// file picker.
function EditablePhoto({ person, kind, schoolId, canWrite, onSaved }) {
  const input = useRef(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [viewing, setViewing] = useState(false);
  const hasPhoto = Boolean(person.photo_src || person.has_photo || person.photo_url);
  const closeView = useBackToClose(viewing, () => setViewing(false));

  // Esc closes the pop-up only, not the profile behind it.
  useEffect(() => {
    if (!viewing) return;
    const onKey = (e) => {
      if (e.key !== "Escape") return;
      e.stopPropagation();
      if (!busy) closeView();
    };
    window.addEventListener("keydown", onKey, true);
    return () => window.removeEventListener("keydown", onKey, true);
  }, [viewing, busy, closeView]);

  const img = <Photo person={person} className="ig-photo-img" eager />;
  if (!canWrite && !hasPhoto) return <div className="ig-photo">{img}</div>;

  async function onFile(e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setBusy(true);
    setError("");
    try {
      onSaved(await savePhoto(schoolId, kind, person, file));
    } catch (err) {
      console.error("[profile-photo]", err);
      setError(err.message === "not-an-image" ? "Choose an image." : "Upload failed.");
    } finally {
      setBusy(false);
    }
  }

  const label = hasPhoto ? "View photo" : "Add photo";
  return (
    <div className="ig-photo-wrap">
      <button
        type="button"
        className={`ig-photo is-editable${hasPhoto ? " is-viewable" : ""}${busy ? " is-busy" : ""}`}
        onClick={() => (hasPhoto ? (setError(""), setViewing(true)) : input.current.click())}
        disabled={busy && !viewing}
        title={label}
        aria-label={label}
      >
        {img}
        {(!hasPhoto || (busy && !viewing)) && (
          <span className="ig-photo-hint" aria-hidden="true">
            {busy ? <span className="spinner" /> : <Icon name="camera" size={22} />}
          </span>
        )}
      </button>
      {canWrite && <input ref={input} type="file" accept="image/*" hidden onChange={onFile} />}
      {error && !viewing && <p className="field-error">{error}</p>}
      {viewing &&
        createPortal(
          <div className="photo-view" onMouseDown={(e) => e.target === e.currentTarget && !busy && closeView()}>
            <section className="photo-view-box" role="dialog" aria-modal="true" aria-label={`${person.name}'s photo`}>
              <button type="button" className="photo-view-close" onClick={closeView} disabled={busy} aria-label="Close" autoFocus>
                <Icon name="x" size={18} />
              </button>
              <Photo person={person} className="photo-view-img" />
              {canWrite && (
                <footer className="photo-view-foot">
                  {error && <p className="field-error">{error}</p>}
                  <button type="button" className="btn btn-primary" disabled={busy} onClick={() => input.current.click()}>
                    {busy ? <span className="spinner" /> : <Icon name="camera" size={16} />}
                    {busy ? "Uploading…" : "Replace photo"}
                  </button>
                </footer>
              )}
            </section>
          </div>,
          document.body
        )}
    </div>
  );
}

// Boy / girl mark beside a student's name.
function GenderMark({ gender }) {
  const g = { M: ["male", "Boy"], F: ["female", "Girl"] }[gender];
  if (!g) return null;
  return (
    <span className={`gender gender-${g[0]}`} title={g[1]} aria-label={g[1]}>
      <Icon name={g[0]} size={14} />
    </span>
  );
}

// canEdit: change the record (owners/admins, current session)
// canWrite: photos, notes and results (anyone who can see the student, current session)
// A student's or employee's profile. Students open as a full page (asPage),
// with a back bar and previous/next; employees as a pop-up.
// noChats: no parent chats (accountants, academic heads).
// accountant: the office view for fees, without parent chats, results or
// the parents panel (those stay with the office and teachers).
export default function ProfileModal({ person, mode, initialTab = "details", school, schoolId, sessionId, me, isAdmin, accountant = false, noChats = accountant, isOwner = false, canEdit, canWrite, onUpdate, onDeleted, onFeesChanged, onClose, routes = [], asPage = false, students = [], onOpenStudent }) {
  const [editing, setEditing] = useState(false);
  const editGuard = useRef(null);
  const cancelEdit = () => {
    if (editGuard.current?.() !== false) setEditing(false);
  };
  const closeProfile = () => {
    if (editGuard.current?.() !== false) onClose();
  };
  const [deleting, setDeleting] = useState(false);
  const [tab, setTab] = useState(initialTab);
  // Phones: Messages opens as a screen of its own; Back returns to Details.
  const closeChat = useBackToClose(tab === "messages", () => setTab("details"));

  // Esc leaves edit mode first, so unsaved changes aren't lost with the pop-up.
  useEffect(() => {
    const onKey = (e) => {
      if (e.key !== "Escape") return;
      if (editing) cancelEdit();
      else onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, editing]);

  const isStudent = mode === "students";
  // Role permissions: tabs and sections for the areas this person can see.
  const perms = usePerms();
  // Staff: their classes this session (the class teacher one starred)
  const [staffClasses, setStaffClasses] = useState("");
  useEffect(() => {
    if (mode !== "employees" || !person.email || !sessionId || !isAdmin) return;
    let live = true;
    listAssignments(schoolId).then(
      (rows) => {
        if (!live) return;
        const mine = rows.filter((r) => r.session_id === sessionId && r.email === String(person.email).toLowerCase());
        setStaffClasses(mine.map((r) => `${r.is_class_teacher ? "★ " : ""}${gradeLabel(r.class)}${r.section ? ` · ${r.section}` : ""}`).join(", "));
      },
      () => {}
    );
    return () => {
      live = false;
    };
  }, [mode, person.email, sessionId, schoolId, isAdmin]);
  const shown = mode === "employees" ? { ...person, classes_text: staffClasses } : person;
  const groups = GROUPS[mode]
    .map(([title, rows]) => [
      title,
      rows
        .filter(([, , , only]) => (only !== "admin" || isAdmin) && (only !== "staff" || !isAdmin))
        .map(([label, get, wide]) => [label, get(shown, routes), wide])
        .filter(([, v]) => v),
    ])
    .filter(([, rows]) => rows.length);
  const callNo = person.parent_phone || person.father_phone || person.mother_phone || person.phone;
  const tabs = [
    ["details", "Details"],
    ...(isAdmin && (perms.fees >= 1 || perms.transport >= 1) ? [["fees", "Fees"]] : []),
    // On the full page, Messages is a button beside Call instead
    ...(asPage || noChats ? [] : [["messages", "Messages"]]),
    ...(accountant ? [] : [["results", "Results"]]),
    ...(isAdmin && isStudent && perms.certificates >= 1 ? [["certificates", "Certificates"]] : []),
  ];

  const card = (
      <section
        className={asPage ? "profile profile-full" : "modal modal-lg profile"}
        {...(asPage ? { "aria-label": `${person.name} profile` } : { role: "dialog", "aria-modal": "true", "aria-label": `${person.name} profile` })}
        onClick={(e) => e.stopPropagation()}
        style={{ "--tint": tintFor(person) }}
      >
        {asPage && isStudent ? (
          <StudentHero
          school={school}
            person={person}
            mode={mode}
            schoolId={schoolId}
            sessionId={sessionId}
            routes={routes}
            isAdmin={isAdmin}
            chats={!noChats}
            canEdit={canEdit}
            canWrite={canWrite}
            editing={editing}
            callNo={callNo}
            onEdit={() => setEditing(true)}
            onDelete={isOwner && onDeleted ? () => setDeleting(true) : null}
            onUpdate={onUpdate}
            onTab={setTab}
          />
        ) : (
        <header className="ig-hero staff-hero">
          <div className="ig-top">
            <EditablePhoto person={person} kind={mode} schoolId={schoolId} canWrite={canWrite} onSaved={(patch) => onUpdate(person.id, patch)} />
            <div className="ig-head">
              <div>
                {/* Account status, on top */}
                {isLeaving(person) ? (
                  <span className="staff-status is-leaving">Leaving {new Date(`${person.left_on}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" })}</span>
                ) : (
                  <span className={`staff-status is-${person.status || "active"}`}>{{ active: "Active", inactive: "Inactive", left: "Left" }[person.status || "active"]}</span>
                )}
                <h2 className="ig-name">{person.name}</h2>
                <p className="ig-id">{[person.ref_no, person.designation, person.department].filter(Boolean).join(" · ")}</p>
              </div>
              {!editing && (
                <div className="ig-actions">
                  {callNo && (
                    <a className="ig-act is-pic" href={`tel:${callNo}`} aria-label="Call" title="Call">
                      <Pic name={ACTION_PIC.call} size={24} fallback="phone" />
                    </a>
                  )}
                  {callNo && (
                    <a className="ig-act" href={`https://wa.me/91${digits(callNo)}`} target="_blank" rel="noreferrer" aria-label="WhatsApp" title="WhatsApp">
                      <WhatsAppLogo size={26} />
                    </a>
                  )}
                  {canEdit && (
                    <button className="ig-act is-pic" onClick={() => setEditing(true)} aria-label="Edit details" title="Edit details">
                      <Pic name={ACTION_PIC.edit} size={24} fallback="edit" />
                    </button>
                  )}
                </div>
              )}
            </div>
          </div>
          <button className="btn-icon profile-close staff-close" onClick={closeProfile} aria-label="Close">
            <Icon name="x" size={18} />
          </button>
        </header>
        )}

        {isStudent && !editing && asPage && <SectionTabs tabs={tabs} tab={tab} onTab={setTab} />}
        {isStudent && !editing && !asPage && (
          <nav className="segmented profile-tabs" aria-label="Profile sections">
            {tabs.map(([value, label]) => (
              <button key={value} className={tab === value ? "active" : ""} onClick={() => setTab(value)}>
                {label}
              </button>
            ))}
          </nav>
        )}

        <div className={`modal-body profile-body${isStudent && !editing && asPage && tab !== "messages" ? " tab-in" : ""}`} key={isStudent && asPage ? tab : undefined}>
          {isStudent && !editing && tab === "fees" ? (
            <FeeLedger
              school={school}
              person={person}
              sessionId={sessionId}
              canEdit={canEdit}
              onChanged={onFeesChanged}
            />
          ) : isStudent && isAdmin && perms.certificates >= 1 && !editing && tab === "certificates" ? (
            <CertificatesTab school={school} person={person} sessionId={sessionId} onUpdate={onUpdate} />
          ) : isStudent && !editing && tab === "messages" ? (
            <Chat
              screen
              studentId={person.id}
              viewer="staff"
              me={me}
              canSend={canWrite}
              canAnswer={canWrite}
              headOnPhone
              head={
                <>
                  <button className="btn-icon chat-back" onClick={closeChat} aria-label="Back to the student">
                    <Icon name="arrowLeft" size={20} />
                  </button>
                  <span className="inbox-who">
                    <Photo person={person} className="inbox-photo" />
                    <span className="inbox-main">
                      <strong>{person.name}</strong>
                      <span className="row-sub">
                        {person.class ? gradeLabel(person.class) : ""}
                        {person.section ? ` · ${person.section}` : ""}
                      </span>
                    </span>
                  </span>
                </>
              }
            />
          ) : isStudent && !editing && tab === "results" ? (
            <StudentResults school={school} person={person} sessionId={sessionId} me={me} isAdmin={isAdmin} canWrite={canWrite && perms.results >= 2} autoFocus={initialTab === "results"} />
          ) : editing ? (
            <ProfileEdit
              person={person}
              kind={mode}
              sessionId={sessionId}
              routes={routes}
              editGuard={editGuard}
              onCancel={cancelEdit}
              onDelete={isOwner && onDeleted ? () => setDeleting(true) : undefined}
              onSaved={(changes) => {
                onUpdate(person.id, changes);
                setEditing(false);
              }}
              editsFees={isAdmin && perms.fees >= 2}
              schoolId={schoolId ?? school?.id}
              onFeesChanged={onFeesChanged}
            />
          ) : (
            <div className="profile-groups">
              {isStudent && <StudentActivity person={person} sessionId={sessionId} fees={isAdmin && perms.fees >= 1} results={perms.results >= 1} attendance={perms.attendance >= 1}/>}
              {isStudent && perms.attendance >= 1 && <MonthAttendance studentId={person.id} />}
              {groups.length === 0 && <Empty small about="document" title="No details yet" />}
              {/* One card per group (Family, Personal, School…): each fact
                  with its icon, its value, and what it is underneath */}
              {groups.map(([title, rows]) => (
                <section key={title} className={`profile-group profile-facts g-${title.toLowerCase()}`}>
                  <h3 className="facts-title">{title}</h3>
                  <ul className="facts">
                    {rows.map(([label, value, wide]) => (
                      <li key={label} className={wide ? "is-wide" : ""}>
                        <span className="fact-icon is-pic" aria-hidden="true">
                          <img src={picUrl(FACT_PIC[label] ?? "memo")} alt="" width="34" height="34" loading="lazy" decoding="async" />
                        </span>
                        <span className="fact-text">
                          <span className="fact-value">{value}</span>
                          <span className="fact-label">{label}</span>
                        </span>
                      </li>
                    ))}
                  </ul>
                </section>
              ))}
              {isStudent && <StudentAwards schoolId={schoolId ?? school?.id} studentId={person.id} me={me} canAdd={perms.students >= 2 || (canWrite && !isAdmin)} canRemoveAny={isAdmin && perms.students >= 2} />}
              {isStudent && <StudentSiblings person={person} students={students} canEdit={canEdit && isAdmin && perms.students >= 2} onOpenStudent={onOpenStudent} />}
              {isStudent && <StudentClass person={person} sessionId={sessionId} students={students} onOpenStudent={onOpenStudent} />}
              {isStudent && (!isAdmin || perms.students >= 1) && <StudentDocuments person={person} schoolId={schoolId} sessionId={sessionId} canEdit={canEdit && perms.students >= 2} onUpdate={onUpdate} />}
              {!isStudent && isOwner && person.email && person.status !== "left" && <StaffAccess schoolId={schoolId} person={person} />}
              {!isStudent && isAdmin && perms.staff >= 1 && person.email && <StaffDocuments schoolId={schoolId} email={person.email} />}
              {!isStudent && isAdmin && perms.staff >= 1 && <LeavingSection person={person} canManage={perms.staff >= 2 && canEdit} onUpdate={onUpdate} />}
              {isStudent && isAdmin && !accountant && perms.students >= 1 && (
                <section className="profile-group profile-facts g-parents">
                  <StudentParents person={person} canEdit={canEdit} />
                </section>
              )}
            </div>
          )}
        </div>
      </section>
  );

  const del = deleting && (
    <DeletePerson
      person={person}
      kind={mode}
      sessionId={sessionId}
      onClose={() => setDeleting(false)}
      onDeleted={(id) => {
        setDeleting(false);
        onDeleted(id);
      }}
      onLeft={(changes) => {
        setDeleting(false);
        setEditing(false);
        onUpdate(person.id, changes);
      }}
    />
  );

  if (!asPage) {
    return (
      <>
        <div className="modal-backdrop" onClick={() => !editing && onClose()}>
          {card}
        </div>
        {del}
      </>
    );
  }
  return (
    <div className="profile-page">
      {del}
      <nav className="profile-page-bar" aria-label="Student">
        <button className="back-btn" onClick={closeProfile} aria-label="Back to students" title="Back">
          <Icon name="chevronLeft" size={22} />
        </button>
      </nav>
      {card}
    </div>
  );
}

// The student's class (see ClassCard). Classmates come from the
// session's students already loaded; teachers from the class's assignments.
function StudentClass({ person, sessionId, students, onOpenStudent }) {
  const teachers = useClassTeachers(person.id, sessionId);

  if (!person.class) return null;
  const mates = students
    .filter((p) => p.id !== person.id && p.class === person.class && (p.section ?? "") === (person.section ?? "") && p.status !== "left" && p.status !== "inactive")
    .sort((a, b) => a.name.localeCompare(b.name));
  return (
    <ClassCard
      title={`${gradeLabel(person.class)}${person.section ? ` ${person.section}` : ""}`}
      teachers={teachers}
      mates={mates}
      onOpenMate={onOpenStudent}
    />
  );
}


function StudentActivity({person, sessionId, fees, results, attendance}) {
  const [open,setOpen]=useState(false);
  const [events,setEvents]=useState(null);
  useEffect(()=>{
    if(!open) return;
    let live=true;
    setEvents(null);
    const now = new Date();
    const month = `${now.getFullYear()}-${String(now.getMonth()+1).padStart(2,"0")}-01`;
    Promise.all([
      fees ? studentLedger(person.id) : null,
      results && sessionId ? listResults(person.id,sessionId) : [],
      attendance ? attendanceMonth(person.id,month) : [],
    ]).then(([ledger,marks,days])=>{
      if(!live)return;
      const items=[];
      if(person.admission_date) items.push([person.admission_date,"Admitted"]);
      for(const p of ledger?.payments ?? []) {
        items.push([p.paid_on,`Receipt ${p.receipt_no} · ${rupees(p.amount)}`]);
        if(p.status==="cancelled") items.push([p.cancelled_at ?? p.paid_on,`Receipt ${p.receipt_no} cancelled`]);
      }
      for(const r of marks) if(r.marks!=null) items.push([r.updated_at,`${r.exam} · ${r.subject} · ${r.marks}/${r.max_marks}`]);
      for(const d of days) if(d.status!=="present") items.push([d.day,"Attendance · "+d.status]);
      setEvents(items.sort((a,b)=>String(b[0]??"").localeCompare(String(a[0]??""))).slice(0,20));
    }).catch(()=>live && setEvents(false));
    return ()=>{live=false;};
  },[open,person.id,person.admission_date,sessionId,fees,results,attendance]);
  return <details className="profile-group phase3-stack" onToggle={(e)=>setOpen(e.currentTarget.open)}>
    <summary>Student activity</summary>
    {events===null?"Loading…":events===false?"Couldn’t load activity. Reopen to retry.":!events.length?<Empty small about="track" title="No activity yet" />:
      events.map(([date,label],i)=><div className="phase3-line" key={i}><time>{String(date??"").slice(0,10)}</time><span>{label}</span></div>)}
  </details>;
}
