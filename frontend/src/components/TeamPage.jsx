import Empty from "./Empty.jsx";
import { useCallback, useEffect, useMemo, useState } from "react";
import {
  addAssignment,
  addMember,
  deleteStaffByEmail,
  approveAccessRequest,
  approveClassAllocation,
  decideExport,
  listAccessRequests,
  listAssignments,
  listClassAllocationRequests,
  listClassSections,
  listExportRequests,
  listMembers,
  regenerateJoinCode,
  rejectAccessRequest,
  rejectClassAllocation,
  removeAssignment,
  removeMember,
  setMemberRole,
  setClassTeacher,
  staffDocumentUrl,
  withPhotoUrls,
} from "../data/api.js";
import ClassPicker from "./ClassPicker.jsx";
import SchoolProfile from "./SchoolProfile.jsx";
import { SchoolContactPanel } from "./SchoolContact.jsx";
import SchoolUpi from "./SchoolUpi.jsx";
import { Photo, gradeLabel } from "./PersonCard.jsx";
import { gradeRank } from "./GradeFilter.jsx";
import Icon from "./Icon.jsx";
import { isOutdatedApp, reloadForNewRelease } from "../pwa/release.js";
import RolePermissions, { MemberPermissions } from "./RolePermissions.jsx";
import { loadPermissionSettings } from "../data/permissions.js";
import { roleFor } from "./Designation.jsx";
import RolePicker from "./RolePicker.jsx";
import { forget } from "../data/cache.js";

const fmtDate = (iso) => new Date(iso).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });

// Two places:
// view "school": School settings. The owner: the profile and join code, and
// the contact details for parents. Admins: only the contact details.
// view "access": Staff > App access (join requests, export requests, who
// can sign in and with what role, class assignments).
export default function TeamPage({ view = "access", school, session, me, isOwner = true, onSchoolSaved, onCount }) {
  const [members, setMembers] = useState([]);
  const [assignments, setAssignments] = useState([]);
  const [classes, setClasses] = useState([]);
  const [requests, setRequests] = useState([]);
  const [classRequests, setClassRequests] = useState([]);
  const [exports, setExports] = useState([]);
  const [memberTab, setMemberTab] = useState("teachers");
  // Role permissions (owner): settings, and whose exceptions are open.
  const [perms, setPerms] = useState(null);
  const [permsFor, setPermsFor] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const load = useCallback(async () => {
    if (view !== "access") return setLoading(false);
    try {
      const [m, a, r, cr, x, c] = await Promise.all([
        listMembers(school.id),
        listAssignments(school.id),
        listAccessRequests(school.id).then(withPhotoUrls),
        listClassAllocationRequests(school.id),
        listExportRequests(school.id),
        session ? listClassSections(school.id, session.id) : [],
      ]);
      setMembers(m);
      setAssignments(a);
      loadPermissionSettings(school.id).then(setPerms, () => setPerms(null));
      setRequests(r);
      setClassRequests(cr);
      setExports(x);
      setClasses(
        c.sort((p, q) => gradeRank(p.class) - gradeRank(q.class) || p.section.localeCompare(q.section))
      );
      setError("");
    } catch {
      setError("Couldn’t load the team. Check your connection and try again.");
    } finally {
      setLoading(false);
    }
  }, [school.id, session, view]);

  useEffect(() => {
    load();
  }, [load]);

  // Every action reloads; errors surface in one place. If this page's code is
  // older than the database (left open across an update), reload into the
  // new release rather than blaming the connection.
  const act = (fn) => async (...args) => {
    try {
      await fn(...args);
      await load();
    } catch (err) {
      if (isOutdatedApp(err) && reloadForNewRelease()) return;
      setError(
        isOutdatedApp(err)
          ? "Godview has been updated. Reload the page and try again."
          : "That didn’t go through. Check your connection and try again."
      );
    }
  };

  const pendingExports = exports.filter((x) => x.status === "pending");
  const sessionAssignments = assignments.filter((a) => a.session_id === session?.id);
  const waiting = requests.length + classRequests.length + pendingExports.length;
  const memberName = (email) => members.find((m) => m.email === email)?.full_name || email;
  useEffect(() => {
    if (!loading) onCount?.(waiting);
  }, [waiting, loading, onCount]);

  // School settings: the profile and join code (transport is its own tab).
  if (view === "school") {
    return (
      <>
        <div className="page-header">
          <div className="page-meta">
            <h1 className="page-count">School</h1>
          </div>
        </div>
        {isOwner && <SchoolProfile key={school.id} school={school} onSaved={onSchoolSaved} aside={<JoinCode school={school} />} />}
        <SchoolContactPanel key={`contact-${school.id}`} school={school} onSaved={onSchoolSaved} />
        {isOwner && <SchoolUpi key={`upi-${school.id}`} school={school} onSaved={onSchoolSaved} />}
      </>
    );
  }

  return (
    <>
      {error && <p className="notice notice-error">{error}</p>}

      {requests.length > 0 && (
        <section className="panel">
          <h2 className="panel-title">
            Access requests <span className="badge badge-warning">{requests.length}</span>
          </h2>
          {requests.map((r) => (
            <AccessRequestRow
              key={r.id}
              request={r}
              onApprove={act((role, picked) => approveAccessRequest(r.id, role, picked))}
              onReject={act(() => rejectAccessRequest(r.id, me))}
            />
          ))}
        </section>
      )}

      {classRequests.length > 0 && (
        <section className="panel">
          <h2 className="panel-title">
            Class requests <span className="badge badge-warning">{classRequests.length}</span>
          </h2>
          {classRequests.map((r) => (
            <ClassAllocationRequestRow
              key={r.id}
              request={r}
              name={memberName(r.email)}
              classOptions={classes}
              current={assignments.filter((a) => a.email === r.email && a.session_id === r.session_id)}
              onApprove={act((picked) => approveClassAllocation(r.id, picked))}
              onReject={act(() => rejectClassAllocation(r.id, me))}
            />
          ))}
        </section>
      )}

      {pendingExports.length > 0 && (
        <section className="panel">
          <h2 className="panel-title">
            Export requests <span className="badge badge-warning">{pendingExports.length}</span>
          </h2>
          {pendingExports.map((x) => (
            <div key={x.id} className="row">
              <div className="row-main">
                <div className="row-title">{x.requested_by}</div>
                <div className="row-sub">
                  Wants to export {x.selection ? `${x.selection} (${x.student_ids?.length.toLocaleString("en-IN")})` : x.scope} · {fmtDate(x.created_at)}
                  {x.reason ? ` · “${x.reason}”` : ""}
                </div>
              </div>
              <div className="row-actions">
                <button className="btn btn-secondary btn-sm" onClick={act(() => decideExport(x.id, false, me))}>
                  Reject
                </button>
                <button className="btn btn-primary btn-sm" onClick={act(() => decideExport(x.id, true, me))}>
                  Approve once
                </button>
              </div>
            </div>
          ))}
        </section>
      )}

      <section className="panel">
        <div className="members-head">
          <h2 className="panel-title">Who can sign in</h2>
          <nav className="segmented members-tabs" aria-label="Member groups">
            {MEMBER_GROUPS.map(([group, title, short]) => (
              <button key={group} className={memberTab === group ? "active" : ""} onClick={() => setMemberTab(group)}>
                <span className="tab-full">{title}</span>
                <span className="tab-short">{short}</span>
                <span className="members-tab-count">{members.filter((m) => memberGroup(m) === group).length}</span>
              </button>
            ))}
          </nav>
        </div>
        {memberTab === "teachers" && <p className="row-sub members-hint">★ marks the class teacher, who takes attendance.</p>}
        {MEMBER_GROUPS.filter(([group]) => group === memberTab).map(([group, title]) => {
          const list = members.filter((m) => memberGroup(m) === group).sort((x, y) => (x.full_name || x.email).localeCompare(y.full_name || y.email));
          if (!list.length) return loading ? <p key={group} className="row-sub members-empty">Loading…</p> : <Empty key={group} small about="class" title={`No ${title.toLowerCase()} yet`} />;
          return (
            <div key={group} className="member-group">
        {list.map((m) => (
          <MemberRow
            key={m.email}
            member={m}
            isMe={m.email === me}
            classes={classes}
            assignments={sessionAssignments.filter((a) => a.email === m.email)}
            onRole={act((role) => setMemberRole(school.id, m.email, role))}
            onRemove={act(() => removeMember(school.id, m.email))}
            onRemoveAll={act(async () => {
              await deleteStaffByEmail(school.id, m.email);
              forget("people:employees");
            })}
            onAssign={act((k, s) => addAssignment(school.id, session.id, m.email, k, s))}
            onUnassign={act((id) => removeAssignment(id))}
            onClassTeacher={async (a) => {
              try {
                await setClassTeacher(a.id, !a.is_class_teacher);
                await load();
              } catch {
                setError(
                  `${gradeLabel(a.class)}${a.section ? ` · ${a.section}` : ""} already has a class teacher. Remove the star from them first.`
                );
              }
            }}
            canAssign={Boolean(session)}
            onPermissions={perms ? () => setPermsFor(m) : null}
            custom={Object.keys(perms?.members[m.email] ?? {}).length}
          />
        ))}
            </div>
          );
        })}
        <AddMember
          key={memberTab}
          onAdd={act((email, role, details) => addMember(school.id, email, role, details))}
          existing={members}
          defaultRole={memberTab === "lead" ? "admin" : memberTab === "others" ? "accountant" : "teacher"}
          defaultDesignation={memberTab === "teachers" ? "Teacher" : ""}
        />
      </section>

      {perms && <RolePermissions school={school} settings={perms} onChange={setPerms} />}
      {perms && permsFor && <MemberPermissions school={school} member={permsFor} settings={perms} onChange={setPerms} onClose={() => setPermsFor(null)} />}
    </>
  );
}

// Members are listed in three groups by their app role: teachers, the
// school's leadership (owner, admins, principal, academic head), and other
// staff (accountants, receptionists). The job title never moves anyone between groups.
const MEMBER_GROUPS = [
  ["teachers", "Teachers", "Teachers"],
  ["lead", "Admin & principal", "Admin"],
  ["others", "Other staff", "Others"],
];
const memberGroup = (m) => (m.role === "teacher" ? "teachers" : m.role === "accountant" || m.role === "receptionist" ? "others" : "lead");

function JoinCode({ school }) {
  const [code, setCode] = useState(school.join_code);
  const [state, setState] = useState("idle"); // idle | copied | confirm | busy | error

  async function copy() {
    try {
      await navigator.clipboard.writeText(code);
      setState("copied");
      setTimeout(() => setState("idle"), 1500);
    } catch {
      setState("idle");
    }
  }

  async function regenerate() {
    setState("busy");
    try {
      setCode(await regenerateJoinCode(school.id));
      setState("idle");
    } catch {
      setState("error");
    }
  }

  return (
    <div className="join-inline" title="Staff sign in with Google and enter this code. You approve them in Staff, App access.">
      <span className="join-label">Join code</span>
      <div className="join-code-row">
        <code className="join-code">{code}</code>
        <button className="btn btn-secondary btn-sm" onClick={copy}>
          {state === "copied" ? "Copied" : "Copy"}
        </button>
        {state === "confirm" ? (
          <>
            <button className="btn btn-secondary btn-sm" onClick={() => setState("idle")}>
              Cancel
            </button>
            <button className="btn btn-danger btn-sm" onClick={regenerate} title="The old code will stop working">
              New code, old one stops
            </button>
          </>
        ) : (
          <button className="btn btn-secondary btn-sm" onClick={() => setState("confirm")} disabled={state === "busy"}>
            New code
          </button>
        )}
        {state === "error" && <span className="field-error">Couldn’t change the code.</span>}
      </div>
    </div>
  );
}

const ADDRESS_PROOF_LABEL = { aadhaar: "Aadhaar card", pan: "PAN card", dl: "Driving licence", passport: "Passport", voter_id: "Voter ID", other: "Other" };

function AccessRequestRow({ request, onApprove, onReject }) {
  // Starts from what they picked at signup (Admin, Principal, Teacher…)
  const [role, setRole] = useState(() => roleFor(request.designation));
  // The classes they asked for: approved along with them, once checked here
  const asked = request.requested_classes ?? [];
  const classKey = (c) => `${c.class}|${c.section ?? ""}`;
  const [dropped, setDropped] = useState([]); // keys of the ones the owner unticked
  const teaches = role === "teacher" && asked.length > 0;
  const [showDocs, setShowDocs] = useState(false);
  const [opening, setOpening] = useState(""); // which document is being opened
  const facts = [
    request.designation,
    request.phone,
    request.subjects && `Teaches ${request.subjects}`,
    request.qualification,
    request.joining_date && `Joined ${fmtDate(request.joining_date)}`,
  ].filter(Boolean);
  const docs = [
    ["id_proof_path", "ID proof"],
    ["address_proof_path", request.address_proof_type ? `Address proof (${ADDRESS_PROOF_LABEL[request.address_proof_type] ?? request.address_proof_type})` : "Address proof"],
    ["education_cert_path", "Education / employment certificate"],
  ].filter(([k]) => request[k]);
  // Teachers need all three before they can be approved (the database checks too)
  const complete = docs.length === 3 && Boolean(request.address_proof_type);
  const waitingForDocs = !complete && (role === "teacher" || roleFor(request.designation) === "teacher");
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

  return (
    <div className="row row-request">
      <Photo person={{ ...request, name: request.name || request.email }} className="request-photo" />
      <div className="row-main">
        <div className="row-title">{request.name || request.email}</div>
        <div className="row-sub">
          {request.email} · {fmtDate(request.created_at)}
        </div>
        {facts.length > 0 && <div className="row-sub">{facts.join(" · ")}</div>}
        {request.message && <div className="row-sub">“{request.message}”</div>}
        {waitingForDocs && <div className="row-sub request-waiting">Waiting for their documents ({docs.length} of 3). They can add them by signing in.</div>}
        {teaches && (
          <div className="request-classes chips" role="group" aria-label="Classes they asked for">
            {asked.map((c) => {
              const k = classKey(c);
              const on = !dropped.includes(k);
              return (
                <button type="button" key={k} className={`chip-toggle${on ? " on" : ""}`} aria-pressed={on} onClick={() => setDropped(on ? [...dropped, k] : dropped.filter((x) => x !== k))}>
                  {gradeLabel(c.class)}
                  {c.section ? ` · ${c.section}` : ""}
                  {c.in_charge ? " · class teacher" : ""}
                </button>
              );
            })}
          </div>
        )}
        {docs.length > 0 && (
          <div className="request-classes">
            <button type="button" className="link-btn" onClick={() => setShowDocs((v) => !v)}>
              {showDocs ? "Hide documents" : "KYC documents:"}
            </button>{" "}
            {!showDocs && (
              <span className="row-sub">
                {docs.length} submitted{request.policy_agreed_at ? " · agreed to the staff policy" : ""}
              </span>
            )}
            {showDocs && (
              <ul className="doc-view-list">
                {docs.map(([key, label]) => (
                  <li key={key}>
                    <button type="button" className="link-btn" onClick={() => openDoc(request[key], key)} disabled={opening === key}>
                      <Icon name="file" size={14} /> {label} {opening === key ? "…" : ""}
                    </button>
                  </li>
                ))}
                {request.policy_agreed_at && <li className="row-sub">Agreed to the staff policy on {fmtDate(request.policy_agreed_at)}.</li>}
              </ul>
            )}
          </div>
        )}
      </div>
      <div className="row-actions">
        <RolePicker value={role} onChange={setRole} />
        <button className="btn btn-secondary btn-sm" onClick={onReject}>
          Reject
        </button>
        <button className="btn btn-primary btn-sm" disabled={waitingForDocs} title={waitingForDocs ? "Teachers need their documents first" : undefined} onClick={() => onApprove(role, teaches ? asked.filter((c) => !dropped.includes(classKey(c))) : undefined)}>
          Approve
        </button>
      </div>
    </div>
  );
}

function ClassAllocationRequestRow({ request, name, classOptions, current, onApprove, onReject }) {
  const [picked, setPicked] = useState(request.classes ?? []);
  // The class they asked to be class teacher of rides along on approval
  const asked = (request.classes ?? []).find((c) => c.in_charge);
  const sameClass = (a, b) => a.class === b.class && (a.section ?? "") === (b.section ?? "");
  // What they teach now but isn't picked goes when this is approved
  const dropped = current.filter((c) => !picked.some((p) => sameClass(p, c)));
  const facts = [
    request.subjects && `Teaches ${request.subjects}`,
    asked && `Class teacher of ${gradeLabel(asked.class)}${asked.section ? ` · ${asked.section}` : ""}`,
  ].filter(Boolean);

  return (
    <div className="row row-request">
      <div className="row-main">
        <div className="row-title">{name}</div>
        <div className="row-sub">
          {request.email} · {fmtDate(request.created_at)}
        </div>
        {facts.length > 0 && <div className="row-sub">{facts.join(" · ")}</div>}
        {request.note && <div className="row-sub">“{request.note}”</div>}
        {dropped.length > 0 && (
          <div className="row-sub request-waiting">Removes {dropped.map((c) => `${gradeLabel(c.class)}${c.section ? ` · ${c.section}` : ""}`).join(", ")}</div>
        )}
        <div className="request-classes">
          <ClassPicker options={classOptions} value={picked} onChange={setPicked} />
        </div>
      </div>
      <div className="row-actions">
        <button className="btn btn-secondary btn-sm" onClick={onReject}>
          Reject
        </button>
        <button className="btn btn-primary btn-sm" disabled={!picked.length} onClick={() => onApprove(picked.map((c) => ({ ...c, in_charge: Boolean(asked && sameClass(asked, c)) })))}>
          Approve
        </button>
      </div>
    </div>
  );
}

function MemberRow({ member, isMe, classes, assignments, onRole, onRemove, onRemoveAll, onAssign, onUnassign, onClassTeacher, canAssign, onPermissions, custom = 0 }) {
  const [confirming, setConfirming] = useState(false);
  const [pick, setPick] = useState("");
  const isOwner = member.role === "owner";
  const taken = new Set(assignments.map((a) => `${a.class}|${a.section ?? ""}`));
  const options = useMemo(() => {
    const byClass = new Map();
    classes.forEach((c) => byClass.set(c.class, [...(byClass.get(c.class) ?? []), c.section]));
    return [...byClass].flatMap(([k, sections]) => [
      { value: `${k}|`, label: `${gradeLabel(k)} · all sections` },
      ...sections.filter(Boolean).map((s) => ({ value: `${k}|${s}`, label: `${gradeLabel(k)} · ${s}` })),
    ]);
  }, [classes]);

  return (
    <div className="row row-member">
      <div className="row-main">
        <div className="row-title">
          {member.full_name || member.email} {isMe && <span className="badge badge-neutral">You</span>}
        </div>
        <div className="row-sub">
          {[member.full_name && member.email, member.designation, member.phone].filter(Boolean).join(" · ")}
        </div>
        {member.role === "teacher" && (
          <div className="chips">
            {assignments.map((a) => (
              <span key={a.id} className={`chip${a.is_class_teacher ? " chip-ct" : ""}`}>
                <button
                  className="chip-star"
                  aria-pressed={a.is_class_teacher}
                  title={a.is_class_teacher ? "Class teacher (marks attendance). Tap to remove." : "Make class teacher"}
                  aria-label={a.is_class_teacher ? "Remove as class teacher" : "Make class teacher"}
                  onClick={() => onClassTeacher(a)}
                >
                  {a.is_class_teacher ? "★" : "☆"}
                </button>
                {gradeLabel(a.class)}
                {a.section ? ` · ${a.section}` : " · all"}
                {a.is_class_teacher && <span className="chip-ct-label">Class teacher</span>}
                <button aria-label="Remove class" onClick={() => onUnassign(a.id)}>
                  <Icon name="x" size={12} />
                </button>
              </span>
            ))}
            {canAssign && (
              <select
                className="select select-sm"
                value={pick}
                onChange={(e) => {
                  const [k, s] = e.target.value.split("|");
                  if (k) onAssign(k, s);
                  setPick("");
                }}
              >
                <option value="">+ Assign class</option>
                {options
                  .filter((o) => !taken.has(o.value))
                  .map((o) => (
                    <option key={o.value} value={o.value}>
                      {o.label}
                    </option>
                  ))}
              </select>
            )}
            {!assignments.length && <span className="row-sub">No classes yet</span>}
          </div>
        )}
      </div>
      <div className="row-actions">
        {isOwner ? (
          <span className="badge badge-brand">Owner</span>
        ) : confirming ? (
          <>
            <span className="row-sub">Remove {member.full_name || "them"}?</span>
            <button className="btn btn-secondary btn-sm" onClick={() => setConfirming(false)}>
              Cancel
            </button>
            <button className="btn btn-secondary btn-sm" onClick={onRemove} title="They can't sign in; their staff profile stays">
              Remove access
            </button>
            <button className="btn btn-danger btn-sm" onClick={onRemoveAll} title="Also deletes their staff profile">
              Remove and delete profile
            </button>
          </>
        ) : (
          <>
            <RolePicker value={member.role} onChange={onRole} />
            {onPermissions && (
              <button
                className={`icon-btn-sm perm-key${custom ? " is-custom" : ""}`}
                onClick={onPermissions}
                aria-label={custom ? `Permissions (${custom} exceptions)` : "Permissions"}
                title={custom ? `${custom} exception${custom === 1 ? "" : "s"} to the ${member.role} setting` : "Permissions"}
              >
                <Icon name="lock" size={16} />
                {custom > 0 && <span className="perm-key-n">{custom}</span>}
              </button>
            )}
            <button className="icon-btn-sm" onClick={() => setConfirming(true)} aria-label="Remove access" title="Remove access">
              <Icon name="trash" size={16} />
            </button>
          </>
        )}
      </div>
    </div>
  );
}

// A button first; the form opens when needed.
function AddMember({ onAdd, existing, defaultRole = "teacher", defaultDesignation = "" }) {
  const [open, setOpen] = useState(false);
  const [email, setEmail] = useState("");
  const [fullName, setFullName] = useState("");
  const [designation, setDesignation] = useState(defaultDesignation);
  const [role, setRole] = useState(defaultRole);
  const duplicate = existing.some((m) => m.email === email.trim().toLowerCase());
  if (!open) {
    return (
      <div className="row row-add">
        <button type="button" className="btn btn-secondary btn-sm" onClick={() => setOpen(true)}>
          <Icon name="plus" />
          Add someone
        </button>
      </div>
    );
  }
  return (
    <form
      className="row row-add"
      onSubmit={(e) => {
        e.preventDefault();
        if (duplicate) return;
        onAdd(email, role, { full_name: fullName, designation });
        setEmail("");
        setFullName("");
        setDesignation("");
        setOpen(false);
      }}
    >
      <input className="input" type="email" required autoFocus placeholder="Google email" value={email} onChange={(e) => setEmail(e.target.value)} />
      <input className="input" placeholder="Full name" value={fullName} onChange={(e) => setFullName(e.target.value)} maxLength={120} />
      <input className="input" placeholder="Designation" value={designation} onChange={(e) => setDesignation(e.target.value)} maxLength={80} />
      <RolePicker value={role} onChange={setRole} />
      <button type="button" className="btn btn-secondary btn-sm" onClick={() => setOpen(false)}>
        Cancel
      </button>
      <button className="btn btn-primary btn-sm" disabled={!email || duplicate}>
        Add
      </button>
      {duplicate && <span className="row-sub">Already a member.</span>}
    </form>
  );
}
