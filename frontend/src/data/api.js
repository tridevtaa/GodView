import { supabase } from "../supabase.js";
import { deviceInfo } from "./device.js";
import { clean, splitFields, toPerson } from "./personMapping.js";
import { announceBatch, announceMessage, announceNotice } from "../pwa/push.js";

// Supabase access for the app. Screens work with "person" objects whose field
// names predate the database (parent_name, aadhaar, fee_due…); this module maps
// between those and the tables in supabase/migrations.
//
// Row Level Security does the access control: every query here is limited to
// schools the signed-in user is a member of, whatever filters we pass.

const PAGE = 1000; // PostgREST returns at most this many rows per request

async function all(build) {
  const rows = [];
  for (let from = 0; ; from += PAGE) {
    const { data, error } = await build().range(from, from + PAGE - 1);
    if (error) throw error;
    rows.push(...data);
    if (data.length < PAGE) return rows;
  }
}

const must = ({ data, error }) => {
  if (error) throw error;
  return data;
};

// -------------------------------------------------------------- reading ---

export async function listMemberships(email) {
  const rows = must(
    await supabase
      .from("school_members")
      .select("role, full_name, school:schools(*)")
      .eq("email", email.toLowerCase())
  );
  // Oldest school first: someone in two schools opens their original one
  // until they switch (Mav before Berries Kids, split out of it).
  // Archived schools (by a Godview admin) drop off their staff's list.
  return rows.filter((r) => r.school && !r.school.archived_at).sort((a, b) => String(a.school.created_at).localeCompare(String(b.school.created_at)));
}

// Newest first.
export async function listSessions(schoolId) {
  return must(
    await supabase.from("academic_sessions").select("id, name, starts_on, ends_on").eq("school_id", schoolId)
  ).sort((a, b) => b.name.localeCompare(a.name));
}

// Students enrolled in a session, with that session's class and fee dues.
// Owners and admins use two fast database functions (one access check for
// the whole list); teachers, or a database without them yet, use the normal
// reads, where access is checked row by row.
export async function loadStudents(schoolId, sessionId) {
  const [fast, fastDues] = await Promise.all([
    supabase.rpc("session_students", { session: sessionId }).then(({ data, error }) => (error ? null : data), () => null),
    supabase.rpc("session_fee_totals", { session: sessionId }).then(({ data, error }) => (error ? null : data), () => null),
  ]);
  const [enrolments, dues] = await Promise.all([
    fast?.length
      ? fast
      : all(() =>
          supabase
            .from("student_enrolments")
            .select("class, section, stream, roll_no, status, student:students(*, private:student_private(*))")
            .eq("school_id", schoolId)
            .eq("session_id", sessionId)
            .order("student_id")
        ),
    // Fee totals: owners/admins (and parents) get rows; teachers get none.
    // Optional: if fees can't be read, students still load (fees show as
    // not recorded) rather than the whole list failing.
    fastDues?.length
      ? fastDues
      : all(() =>
          supabase
            .from("fee_student_totals")
            .select("student_id, billed, paid, balance, due_now, next_due_date")
            .eq("school_id", schoolId)
            .eq("session_id", sessionId)
            .order("student_id")
        ).catch(() => []),
  ]);
  const duesBy = new Map(dues.map((d) => [d.student_id, d]));
  return enrolments.filter((e) => e.student).map((e) => toPerson(e.student, e, duesBy.get(e.student.id)));
}

export async function loadEmployees(schoolId) {
  return all(() => supabase.from("employees").select("*").eq("school_id", schoolId).order("name"));
}

// ------------------------------------------------------------- writing ---

async function savePrivate(schoolId, rows) {
  const filled = rows.filter((r) => Object.keys(r).length > 2); // more than the two ids
  if (filled.length) must(await supabase.from("student_private").upsert(filled, { onConflict: "student_id" }));
}

export async function addStudent(schoolId, sessionId, fields) {
  // `id` lets the caller pre-generate the id, so documents can be uploaded to
  // their final storage path (keyed by student id) before this insert runs.
  const { id, ...rest } = fields;
  const { student, private: priv, enrolment } = splitFields(rest);
  const saved = must(
    await supabase.from("students").insert({ ...(id ? { id } : {}), ...student, school_id: schoolId }).select().single()
  );
  await savePrivate(schoolId, [{ student_id: saved.id, school_id: schoolId, ...priv }]);
  const enrol = { student_id: saved.id, session_id: sessionId, school_id: schoolId, class: "", ...enrolment };
  must(await supabase.from("student_enrolments").insert(enrol));
  return toPerson({ ...saved, private: priv }, enrol);
}

export async function updateStudent(person, sessionId, changes) {
  const { student, private: priv, enrolment } = splitFields(changes);
  if (enrolment.status) {
    student.status = enrolment.status;
    student.left_on = enrolment.status === "left" ? new Date().toISOString().slice(0, 10) : null;
  }
  if (Object.keys(student).length) {
    must(await supabase.from("students").update(student).eq("id", person.id));
  }
  await savePrivate(person.school_id, [{ student_id: person.id, school_id: person.school_id, ...priv }]);
  if (Object.keys(enrolment).length) {
    must(
      await supabase.from("student_enrolments").update(enrolment).eq("student_id", person.id).eq("session_id", sessionId)
    );
  }
  // Same shape as the person on screen (keeps fees and photo_src).
  return { ...person, ...changes, ...(enrolment.status ? { left_as_of: student.left_on } : {}) };
}

export async function addEmployee(schoolId, fields) {
  const row = Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, clean(k, v)]));
  return must(await supabase.from("employees").insert({ ...row, school_id: schoolId }).select().single());
}

export async function updateEmployee(person, changes) {
  const row = Object.fromEntries(Object.entries(changes).map(([k, v]) => [k, clean(k, v)]));
  must(await supabase.from("employees").update(row).eq("id", person.id));
  return { ...person, ...row };
}

// Finds or creates a session by name ("2026-27"); creating needs an admin.
export async function ensureSession(schoolId, name) {
  const existing = must(
    await supabase.from("academic_sessions").select("id").eq("school_id", schoolId).eq("name", name).maybeSingle()
  );
  if (existing) return existing.id;
  const [start] = name.split("-");
  return must(
    await supabase
      .from("academic_sessions")
      .insert({ school_id: schoolId, name, starts_on: `${start}-04-01`, ends_on: `${Number(start) + 1}-03-31` })
      .select("id")
      .single()
  ).id;
}

// Writes an import plan from studentImport.planImport. `upserts` carry
// person-shaped data keyed by admission number; `leaving` lists admission
// numbers of students not in the file. Calls onProgress(done, total).
export async function applyImport(schoolId, sessionName, { upserts, leaving }, onProgress = () => {}) {
  const sessionId = await ensureSession(schoolId, sessionName);
  const total = upserts.length + leaving.length;
  let done = 0;

  for (let i = 0; i < upserts.length; i += 500) {
    const chunk = upserts.slice(i, i + 500).map(({ data }) => splitFields(data));
    const saved = must(
      await supabase
        .from("students")
        .upsert(
          chunk.map(({ student }) => ({ ...student, school_id: schoolId })),
          { onConflict: "school_id,admission_no" }
        )
        .select("id, admission_no")
    );
    const idByAdmission = new Map(saved.map((s) => [s.admission_no, s.id]));
    await savePrivate(
      schoolId,
      chunk.map(({ student, private: priv }) => ({
        student_id: idByAdmission.get(student.admission_no),
        school_id: schoolId,
        ...priv,
      }))
    );
    must(
      await supabase.from("student_enrolments").upsert(
        chunk.map(({ student, enrolment }) => ({
          student_id: idByAdmission.get(student.admission_no),
          session_id: sessionId,
          school_id: schoolId,
          class: "",
          ...enrolment,
        })),
        { onConflict: "student_id,session_id" }
      )
    );
    done += chunk.length;
    onProgress(done, total);
  }

  if (leaving.length) {
    const today = new Date().toISOString().slice(0, 10);
    for (let i = 0; i < leaving.length; i += 200) {
      const ids = leaving.slice(i, i + 200).map((l) => l.id);
      must(await supabase.from("students").update({ status: "left", left_on: today }).in("id", ids));
      must(
        await supabase.from("student_enrolments").update({ status: "left" }).in("student_id", ids).eq("session_id", sessionId)
      );
      done += ids.length;
      onProgress(done, total);
    }
  }
  return sessionId;
}

// --------------------------------------------------------------- photos ---

const BUCKET = "photos";
const SIGNED_FOR = 60 * 60 * 12; // seconds

// Signed photo links are reused while they have hours left (kept on the
// device), so each load doesn't re-sign hundreds of photos and the same
// link keeps hitting the phone's image cache.
const SIGNED_KEY = "godview.signed";
const REUSE_MIN = 3 * 60 * 60 * 1000; // reuse links with 3h+ left
function signedStore() {
  try {
    return JSON.parse(localStorage.getItem(SIGNED_KEY) || "{}");
  } catch {
    return {};
  }
}

// Adds `photo_src` (a temporary signed URL) to people with an uploaded photo.
export async function withPhotoUrls(people) {
  const paths = [...new Set(people.map((p) => p.photo_path).filter(Boolean))];
  if (!paths.length) return people;
  const now = Date.now();
  const store = signedStore();
  const urls = new Map();
  const missing = [];
  for (const path of paths) {
    const hit = store[path];
    // Join photos keep one name per person (requests/<user id>.jpg), so a
    // saved link for one could show the photo from an earlier request: they
    // always get a fresh link, which the device hasn't kept a picture for.
    if (hit && hit[1] - now > REUSE_MIN && !path.startsWith("requests/")) urls.set(path, hit[0]);
    else missing.push(path);
  }
  for (let i = 0; i < missing.length; i += 500) {
    // Photos are extra: if their links can't be made, the list still loads
    // (initials show instead) rather than failing as a whole.
    const signed = await supabase.storage
      .from(BUCKET)
      .createSignedUrls(missing.slice(i, i + 500), SIGNED_FOR)
      .then(must)
      .catch((err) => (console.warn("[photos] couldn't sign photo links", err), []));
    signed.forEach((s) => {
      if (!s.signedUrl) return;
      urls.set(s.path, s.signedUrl);
      if (!s.path.startsWith("requests/")) store[s.path] = [s.signedUrl, now + SIGNED_FOR * 1000];
    });
  }
  if (missing.length) {
    // Drop expired links, then save.
    for (const [k, v] of Object.entries(store)) if (v[1] < now) delete store[k];
    try {
      localStorage.setItem(SIGNED_KEY, JSON.stringify(store));
    } catch {
      // Storage full or private mode: links just aren't reused.
    }
  }
  return people.map((p) => (p.photo_path && urls.has(p.photo_path) ? { ...p, photo_src: urls.get(p.photo_path) } : p));
}

// Uploads a JPEG blob as the person's photo; returns the fields to update.
export async function uploadPhoto(schoolId, kind, person, blob) {
  // A new file name for every new photo: phones keep photos by name, so a
  // reused name left the old photo showing on everyone else's device. The
  // file keeps a .jpg name (the database expects it); the content type says
  // what it really is (WebP or JPEG).
  const path = `${schoolId}/${kind}/${person.id}-${Date.now()}.jpg`;
  const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: blob.type || "image/jpeg" });
  if (error) throw error;
  // Students go through set_student_photo so their teachers can change photos
  // without update rights on the rest of the record.
  if (kind === "students") must(await supabase.rpc("set_student_photo", { student: person.id, path }));
  else must(await supabase.from(kind).update({ photo_path: path }).eq("id", person.id));
  // The old file isn't used any more (best effort).
  if (person.photo_path && person.photo_path !== path) supabase.storage.from(BUCKET).remove([person.photo_path]).catch(() => {});
  const { signedUrl } = must(await supabase.storage.from(BUCKET).createSignedUrl(path, SIGNED_FOR));
  // Use the new link from now on (not a reused one for the old photo).
  try {
    const store = signedStore();
    store[path] = [signedUrl, Date.now() + SIGNED_FOR * 1000];
    localStorage.setItem(SIGNED_KEY, JSON.stringify(store));
  } catch {
    // not stored: fine
  }
  return { photo_path: path, photo_src: signedUrl };
}

// ------------------------------------------------------- student docs ---

const STUDENT_DOCS_BUCKET = "student-documents";
const STUDENT_DOC_EXT = { "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp", "application/pdf": "pdf" };

// Aadhaar card, birth certificate or transfer certificate for a student, kept
// at <school>/students/<student>/<kind>.<ext>. `studentId` may be a freshly
// generated id for a student not yet inserted: addStudent is given that same
// id, so the document lands at its final path before the row exists.
export async function uploadStudentDocument(schoolId, studentId, kind, file) {
  const ext = STUDENT_DOC_EXT[file.type];
  if (!ext) throw new Error("unsupported-file-type");
  const path = `${schoolId}/students/${studentId}/${kind}.${ext}`;
  const { error } = await supabase.storage.from(STUDENT_DOCS_BUCKET).upload(path, file, { upsert: true, contentType: file.type });
  if (error) throw error;
  return path;
}

// A short-lived link to view one of the documents above.
export async function studentDocumentUrl(path) {
  const { data, error } = await supabase.storage.from(STUDENT_DOCS_BUCKET).createSignedUrl(path, 60 * 10);
  if (error) throw error;
  return data.signedUrl;
}

// ------------------------------------------------------ notes & results ---

// Class-wise marks: the exams and subjects already used this session (for
// suggestions), one test's marks, and saving a whole class at once.
export async function sessionTests(sessionId) {
  const rows = await all(() => supabase.from("exam_results").select("exam, subject, max_marks").eq("session_id", sessionId));
  const exams = [...new Set(rows.map((r) => r.exam))].sort();
  const subjects = [...new Set(rows.map((r) => r.subject))].sort();
  return { exams, subjects };
}

export async function testResults(sessionId, exam, subject) {
  return must(
    await supabase
      .from("exam_results")
      .select("student_id, marks, max_marks")
      .eq("session_id", sessionId)
      .eq("exam", exam.trim())
      .eq("subject", subject.trim())
  );
}

// rows: [{ student_id, marks }] (marks "" = absent / not entered: skipped)
export async function saveClassResults(schoolId, sessionId, { exam, subject, max_marks }, rows) {
  const list = rows
    .filter((r) => r.marks !== "" && r.marks !== null && r.marks !== undefined)
    .map((r) => ({
      school_id: schoolId,
      session_id: sessionId,
      student_id: r.student_id,
      exam: exam.trim(),
      subject: subject.trim(),
      marks: Number(r.marks),
      max_marks: Number(max_marks),
    }));
  if (!list.length) return [];
  return must(await supabase.from("exam_results").upsert(list, { onConflict: "student_id,session_id,exam,subject" }).select("student_id"));
}

// Every mark this session the caller can see, with who entered it (the
// read-only Results review).
export async function sessionResultsAll(sessionId) {
  return all(() =>
    supabase
      .from("exam_results")
      .select("id, student_id, exam, subject, marks, max_marks, entered_by, updated_by, updated_at")
      .eq("session_id", sessionId)
      .order("id")
  );
}

// Each student's overall result this session (all marks / all max marks),
// for the students the caller can see. Map: student id -> percent.
export async function sessionResultPercents(sessionId) {
  const rows = await all(() => supabase.from("exam_results").select("student_id, marks, max_marks").eq("session_id", sessionId));
  const sums = new Map();
  for (const r of rows) {
    if (r.marks === null || !r.max_marks) continue;
    const t = sums.get(r.student_id) ?? [0, 0];
    sums.set(r.student_id, [t[0] + Number(r.marks), t[1] + Number(r.max_marks)]);
  }
  return new Map([...sums].map(([id, [m, max]]) => [id, max ? (m / max) * 100 : null]));
}

// Which exam + subject each student has marks for this session (Home's
// "results pending": papers held that have no marks yet).
export async function resultKeys(sessionId) {
  return all(() => supabase.from("exam_results").select("student_id, exam, subject").eq("session_id", sessionId));
}

export async function listResults(studentId, sessionId) {
  return must(
    await supabase
      .from("exam_results")
      .select("*")
      .eq("student_id", studentId)
      .eq("session_id", sessionId)
      .order("exam")
      .order("subject")
  );
}

// Adds or replaces the mark for one exam + subject.
export async function saveResult(schoolId, sessionId, studentId, { exam, subject, marks, max_marks, grade, remarks }) {
  const num = (v) => (v === "" || v === null || v === undefined ? null : Number(v));
  return must(
    await supabase
      .from("exam_results")
      .upsert(
        {
          school_id: schoolId,
          session_id: sessionId,
          student_id: studentId,
          exam: exam.trim(),
          subject: subject.trim(),
          marks: num(marks),
          max_marks: num(max_marks),
          grade: grade?.trim() || null,
          remarks: remarks?.trim() || null,
        },
        { onConflict: "student_id,session_id,exam,subject" }
      )
      .select()
      .single()
  );
}

export async function deleteResult(id) {
  must(await supabase.from("exam_results").delete().eq("id", id));
}

// ----------------------------------------------------- team (owner only) ---

export async function listMembers(schoolId) {
  return must(await supabase.from("school_members").select("*").eq("school_id", schoolId).order("email"));
}

export async function addMember(schoolId, email, role, details = {}) {
  const clean = Object.fromEntries(Object.entries(details).map(([k, v]) => [k, v?.trim() || null]));
  must(
    await supabase
      .from("school_members")
      .insert({ school_id: schoolId, email: email.trim().toLowerCase(), role, ...clean })
  );
}

export async function setMemberRole(schoolId, email, role) {
  must(await supabase.from("school_members").update({ role }).eq("school_id", schoolId).eq("email", email));
}

// ------------------------------------------------------- staff leaving ---
// (migration 20261214000000)

// What marking someone as leaving would change: { access, self, classes, reports, manager }.
export async function offboardPreview(id) {
  return must(await supabase.rpc("offboard_preview", { p_id: id }));
}

// Returns "left" (done now: the last day is today or earlier) or "leaving".
export async function offboardStaff(id, lastDay, reason, note) {
  const { data, error } = await supabase.rpc("offboard_staff", { p_id: id, p_last_day: lastDay, p_reason: reason, p_note: note || null });
  if (error) throw error;
  return data;
}

export async function undoLeaving(id) {
  must(await supabase.rpc("undo_leaving", { p_id: id }));
}

export async function saveExitChecklist(id, checklist) {
  must(await supabase.from("employees").update({ exit_checklist: checklist }).eq("id", id));
}

// Someone's app role in the school, or null if they can't sign in (owner).
export async function memberRoleFor(schoolId, email) {
  const row = must(await supabase.from("school_members").select("role").eq("school_id", schoolId).eq("email", email.trim().toLowerCase()).maybeSingle());
  return row?.role ?? null;
}

// Removes someone's app access and deletes their staff profile too
// (delete_employee does both). No profile: just the access.
export async function deleteStaffByEmail(schoolId, email) {
  const exact = email.replace(/[\\%_]/g, (c) => `\\${c}`);
  const rows = must(await supabase.from("employees").select("id, photo_path").eq("school_id", schoolId).ilike("email", exact));
  if (!rows.length) return removeMember(schoolId, email);
  for (const e of rows) await deletePerson("employees", e);
}

export async function removeMember(schoolId, email) {
  must(await supabase.from("school_members").delete().eq("school_id", schoolId).eq("email", email));
}

// A student's teachers this session (class teacher first), with photos.
export async function classTeachersFor(studentId, sessionId) {
  const rows = must(await supabase.rpc("class_teachers_for_student", { student: studentId, session: sessionId }));
  return withPhotoUrls(rows ?? []);
}

// Parents: the first names of their child's classmates this session.
export async function classmatesForParent(studentId, sessionId) {
  const rows = must(await supabase.rpc("classmates_for_parent", { student: studentId, session: sessionId }));
  return (rows ?? []).map((r, i) => ({ name: r.first_name, key: i }));
}

export async function listAssignments(schoolId) {
  return must(await supabase.from("teacher_classes").select("*").eq("school_id", schoolId).order("class"));
}

export async function addAssignment(schoolId, sessionId, email, klass, section) {
  return must(
    await supabase
      .from("teacher_classes")
      .insert({ school_id: schoolId, session_id: sessionId, email, class: klass, section: section || null })
      .select()
      .single()
  );
}

// Owner: make (or stop making) this assignment the class's class teacher.
export async function setClassTeacher(id, on) {
  must(await supabase.from("teacher_classes").update({ is_class_teacher: on }).eq("id", id));
}

export async function removeAssignment(id) {
  must(await supabase.from("teacher_classes").delete().eq("id", id));
}

// ------------------------------------------------------ access requests ---

// School name, current session and class list for a join code; null if unknown.
export async function lookupJoinCode(code) {
  const rows = must(await supabase.rpc("lookup_join_code", { code }));
  return rows?.[0] ?? null;
}

// Photo for a join request, saved before the person is a member: only they
// can write it; the owner and admins of a school they ask to join can see it.
export async function uploadJoinPhoto(blob) {
  const { data } = await supabase.auth.getUser();
  if (!data?.user) throw new Error("not-signed-in");
  const path = `requests/${data.user.id}.jpg`;
  const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { upsert: true, contentType: blob.type || "image/jpeg" });
  if (error) throw error;
  return path;
}

// The three KYC documents (ID proof, address proof, education/employment
// certificates), saved the same "not a member yet" way as the join photo,
// but in their own bucket since they're often PDFs, not photos.
const DOCS_BUCKET = "staff-documents";
const EXT = { "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp", "application/pdf": "pdf" };
export async function uploadStaffDocument(kind, file) {
  const { data } = await supabase.auth.getUser();
  if (!data?.user) throw new Error("not-signed-in");
  const ext = EXT[file.type];
  if (!ext) throw new Error("unsupported-file-type");
  const path = `requests/${data.user.id}/${kind}.${ext}`;
  const { error } = await supabase.storage.from(DOCS_BUCKET).upload(path, file, { upsert: true, contentType: file.type });
  if (error) throw error;
  return path;
}

// A short-lived link to view one of the documents above (the applicant, or
// the school's owner/admins once they can see the request).
export async function staffDocumentUrl(path) {
  const { data, error } = await supabase.storage.from(DOCS_BUCKET).createSignedUrl(path, 60 * 10);
  if (error) throw error;
  return data.signedUrl;
}

// The KYC documents from a staff member's own (most recent) join request, if
// they joined that way — owners and admins only. null when there isn't one
// (added directly, without a request).
export async function staffDocumentsFor(schoolId, email) {
  const rows = must(
    await supabase
      .from("access_requests")
      .select("id_proof_path, address_proof_path, address_proof_type, education_cert_path")
      .eq("school_id", schoolId)
      .eq("email", email.toLowerCase())
      .order("created_at", { ascending: false })
      .limit(1)
  );
  return rows[0] ?? null;
}

export async function requestAccess(
  code,
  { fullName, designation, phone, subjects, note, photoPath, policyAgreed }
) {
  must(
    await supabase.rpc("request_access", {
      p_code: code,
      p_full_name: fullName,
      p_designation: designation,
      p_phone: phone,
      p_subjects: subjects,
      p_note: note,
      p_photo_path: photoPath,
      p_policy_agreed: policyAgreed,
      // Added next, while they wait (updateMyAccessRequest)
      p_id_proof_path: null,
      p_address_proof_type: null,
      p_address_proof_path: null,
      p_education_cert_path: null,
      p_joining_date: null,
    })
  );
}

// Adds to their own request while it waits: documents and a few details
// for their staff record. Only what's passed changes.
export async function updateMyAccessRequest(id, details) {
  must(await supabase.rpc("update_my_access_request", { p_request: id, p_details: details }));
}

export async function listAccessRequests(schoolId) {
  return must(
    await supabase
      .from("access_requests")
      .select("*")
      .eq("school_id", schoolId)
      .eq("status", "pending")
      .order("created_at")
  );
}

// Approve: adds the member (owner only). Classes are a separate request.
export async function approveAccessRequest(id, role, classes) {
  // classes: a teacher's, as the owner left them (only when they asked for any)
  must(await supabase.rpc("approve_access_request", { request: id, as_role: role, ...(classes ? { classes } : {}) }));
}

export async function rejectAccessRequest(id, decidedBy) {
  must(
    await supabase
      .from("access_requests")
      .update({ status: "rejected", decided_by: decidedBy, decided_at: new Date().toISOString() })
      .eq("id", id)
  );
}

// -------------------------------------------------- class allocation requests ---

// A teacher with no classes this session picks them from their dashboard;
// resubmitting while pending just replaces the earlier pick.
export async function requestClassAllocation(schoolId, classes, subjects, note) {
  must(
    await supabase.rpc("request_class_allocation", {
      p_school_id: schoolId,
      p_classes: classes,
      p_subjects: subjects,
      p_note: note,
    })
  );
}

// That teacher's own latest request, whatever its status (RLS already
// limits this to their own rows unless they're the owner).
export async function myClassAllocationRequest(schoolId) {
  const rows = must(
    await supabase
      .from("class_allocation_requests")
      .select("*")
      .eq("school_id", schoolId)
      .order("created_at", { ascending: false })
      .limit(1)
  );
  return rows[0] ?? null;
}

export async function listClassAllocationRequests(schoolId) {
  return must(
    await supabase
      .from("class_allocation_requests")
      .select("*")
      .eq("school_id", schoolId)
      .eq("status", "pending")
      .order("created_at")
  );
}

// Approve: the list becomes all the classes they teach (owner only).
export async function approveClassAllocation(id, classes) {
  must(await supabase.rpc("approve_class_allocation", { request: id, classes }));
}

export async function rejectClassAllocation(id, decidedBy) {
  must(
    await supabase
      .from("class_allocation_requests")
      .update({ status: "rejected", decided_by: decidedBy, decided_at: new Date().toISOString() })
      .eq("id", id)
  );
}

export async function regenerateJoinCode(schoolId) {
  return must(await supabase.rpc("regenerate_join_code", { school: schoolId }));
}

// ------------------------------------------------------ export requests ---

export async function listExportRequests(schoolId) {
  return must(
    await supabase.from("export_requests").select("*").eq("school_id", schoolId).order("created_at", { ascending: false })
  );
}

export async function requestExport(schoolId, reason, studentIds, selection) {
  return must(await supabase.from("export_requests").insert({ school_id: schoolId, reason, student_ids: studentIds, selection }).select().single());
}

export async function decideExport(id, approve, decidedBy) {
  must(
    await supabase
      .from("export_requests")
      .update({ status: approve ? "approved" : "rejected", decided_by: decidedBy, decided_at: new Date().toISOString() })
      .eq("id", id)
  );
}

// Consumes an approved request; true if the export may go ahead.
export async function consumeExportRequest(id) {
  return must(await supabase.rpc("use_export_request", { request: id }));
}

// Distinct class/section pairs enrolled in a session, for assignment pickers.
export async function listClassSections(schoolId, sessionId) {
  const rows = await all(() =>
    supabase
      .from("student_enrolments")
      .select("class, section")
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .order("student_id")
  );
  const seen = new Map();
  rows.forEach((r) => seen.set(`${r.class}|${r.section ?? ""}`, { class: r.class, section: r.section ?? "" }));
  return [...seen.values()];
}

// Pending access + class allocation + export requests, for the owner's Team badge.
export async function countPendingRequests(schoolId) {
  const [a, c, x] = await Promise.all([
    supabase.from("access_requests").select("id", { count: "exact", head: true }).eq("school_id", schoolId).eq("status", "pending"),
    supabase.from("class_allocation_requests").select("id", { count: "exact", head: true }).eq("school_id", schoolId).eq("status", "pending"),
    supabase.from("export_requests").select("id", { count: "exact", head: true }).eq("school_id", schoolId).eq("status", "pending"),
  ]);
  return (a.count ?? 0) + (c.count ?? 0) + (x.count ?? 0);
}

// ------------------------------------------------------- school profile ---

const LOGOS = "school-logos";

export const logoUrl = (path) => (path ? supabase.storage.from(LOGOS).getPublicUrl(path).data.publicUrl : "");

// ------------------------------------------------------- Godview admins ---
// People who run Godview itself (godview_admins): every school, at /admin.

// Two-step login for this session: "ok", "code" (they've set it up; this
// session still needs the code) or "setup" (an owner or Godview admin who
// must set it up first).
export async function twoStepState() {
  const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (error) throw error;
  const key = await deviceKey();
  if (data.currentLevel === "aal2") {
    // Signed in before devices were remembered: from now on it is.
    if (key && !localStorage.getItem(key)) await rememberDevice(true);
    return "ok";
  }
  if (data.nextLevel === "aal2") return (await deviceKnown(key)) ? "ok" : "code";
  // If this can't be checked, let them in: the database still asks for the
  // second step from anyone who has set it up.
  const { data: need } = await supabase.rpc("two_step_required");
  return need === true ? "setup" : "ok";
}

// The code is asked once on each device. After it, the database gives the
// device a key of its own, kept here past signing out; shown again after the
// next Google sign-in, it stands in for the code. "no": they chose not to
// be remembered here (a shared computer).
async function deviceKey() {
  const { data } = await supabase.auth.getSession();
  const id = data.session?.user?.id;
  return id && globalThis.localStorage ? `godview.device.${id}` : null;
}

async function deviceKnown(key) {
  const saved = key && localStorage.getItem(key);
  if (!saved || saved === "no") return false;
  const { data, error } = await supabase.rpc("use_trusted_device", { p_key: saved });
  // Offline is not "forgotten": the gate offers to try again.
  if (error) throw error;
  if (data !== true) localStorage.removeItem(key);
  return data === true;
}

// Never in the way of signing in: if it can't be saved, the code is asked
// again next time.
export async function rememberDevice(on) {
  try {
    const key = await deviceKey();
    if (!key) return;
    if (!on) return localStorage.setItem(key, "no");
    const { data } = await supabase.rpc("trust_device");
    if (data) localStorage.setItem(key, data);
  } catch {
    // asked again next time
  }
}

export const forgetDevices = async () => must(await supabase.rpc("forget_devices"));

export async function isGodviewAdmin() {
  const { data, error } = await supabase.rpc("is_godview_admin");
  return !error && data === true;
}

export const adminSchools = async () => must(await supabase.rpc("admin_schools"));

export async function adminCreateSchool({ name, short_name, slug, owner, session, starts_on, ends_on, plan }) {
  return must(
    await supabase.rpc("admin_create_school", {
      p_name: name,
      p_short_name: short_name,
      p_slug: slug,
      p_owner_email: owner,
      p_session: session,
      p_starts_on: starts_on,
      p_ends_on: ends_on,
      p_plan: plan,
    })
  );
}

export async function adminUpdateSchool(id, { name, short_name, slug, plan }) {
  must(await supabase.rpc("admin_update_school", { p_school: id, p_name: name, p_short_name: short_name, p_slug: slug, p_plan: plan }));
}

export async function adminUploadLogo(school, file) {
  if (!file.type.startsWith("image/")) throw new Error("not-an-image");
  const path = `${school.id}/logo-${Date.now()}.png`;
  const { error } = await supabase.storage.from(LOGOS).upload(path, await toLogoPng(file), { contentType: "image/png" });
  if (error) throw error;
  must(await supabase.rpc("admin_set_logo", { p_school: school.id, p_logo_path: path }));
  if (school.logo_path) await supabase.storage.from(LOGOS).remove([school.logo_path]); // best effort
  return path;
}

// The school's film at the top of Home in the phone app, with a still from
// it that shows while it loads. MP4 only (both phones play it).
const VIDEOS = "school-videos";
export const heroUrl = (path) => (path ? supabase.storage.from(VIDEOS).getPublicUrl(path).data.publicUrl : "");
const said = (message) => Object.assign(new Error(message), { code: "22023" });

// A frame a second in (or halfway, if shorter), as a JPEG at most 1280 wide.
function stillOf(file) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const v = document.createElement("video");
    const done = (fn) => (x) => (URL.revokeObjectURL(url), fn(x));
    v.muted = true;
    v.playsInline = true;
    v.preload = "auto";
    v.onerror = done(() => reject(said("That video can’t be played. Use an MP4 (H.264).")));
    v.onloadedmetadata = () => (v.currentTime = Math.min(1, (v.duration || 0) / 2));
    v.onseeked = () => {
      const scale = Math.min(1, 1280 / v.videoWidth);
      const c = document.createElement("canvas");
      c.width = Math.round(v.videoWidth * scale);
      c.height = Math.round(v.videoHeight * scale);
      c.getContext("2d").drawImage(v, 0, 0, c.width, c.height);
      c.toBlob(done((b) => (b ? resolve(b) : reject(said("Couldn’t read that video.")))), "image/jpeg", 0.82);
    };
    v.src = url;
  });
}

export async function adminUploadHero(school, file) {
  if (file.type !== "video/mp4" && !/\.mp4$/i.test(file.name)) throw said("Use an MP4 video.");
  if (file.size > 20 * 1024 * 1024) throw said("That video is over 20 MB. Shorten or compress it.");
  const still = await stillOf(file);
  const base = `${school.id}/hero-${Date.now()}`;
  const store = supabase.storage.from(VIDEOS);
  const up = await store.upload(`${base}.mp4`, file, { contentType: "video/mp4" });
  if (up.error) throw up.error;
  const pic = await store.upload(`${base}.jpg`, still, { contentType: "image/jpeg" });
  if (pic.error) {
    await store.remove([`${base}.mp4`]);
    throw pic.error;
  }
  must(await supabase.rpc("admin_set_hero", { p_school: school.id, p_video_path: `${base}.mp4`, p_poster_path: `${base}.jpg` }));
  const old = [school.hero_video_path, school.hero_poster_path].filter(Boolean);
  if (old.length) await store.remove(old); // best effort
}

// Back to the app's built-in film.
export async function adminClearHero(school) {
  must(await supabase.rpc("admin_set_hero", { p_school: school.id, p_video_path: null, p_poster_path: null }));
  const old = [school.hero_video_path, school.hero_poster_path].filter(Boolean);
  if (old.length) await supabase.storage.from(VIDEOS).remove(old); // best effort
}

export const adminAddOwner = async (id, email) => must(await supabase.rpc("admin_add_owner", { p_school: id, p_email: email }));
export const adminRemoveOwner = async (id, email) => must(await supabase.rpc("admin_remove_owner", { p_school: id, p_email: email }));
export const adminArchiveSchool = async (id, archived) => must(await supabase.rpc("admin_archive_school", { p_school: id, p_archived: archived }));
export const adminDeleteSchool = async (id, slug) => must(await supabase.rpc("admin_delete_school", { p_school: id, p_confirm_slug: slug }));

// The owner's school profile; contact details are saved by updateSchoolContact.
export const SCHOOL_FIELDS = ["name", "short_name", "board", "affiliation_no", "udise_code", "principal_name", "staff_policy"];

// Owner only: the school's colour (data/accent.js), for everyone there.
export const setThemeColor = async (schoolId, key) => must(await supabase.from("schools").update({ theme_color: key }).eq("id", schoolId).select("id, theme_color").single());

// Owner only (enforced by RLS and column grants). Returns the saved school.
export async function updateSchool(schoolId, fields) {
  const row = Object.fromEntries(
    SCHOOL_FIELDS.filter((k) => k in fields).map((k) => [k, fields[k]?.trim?.() || (k === "name" ? fields[k] : null)])
  );
  return must(await supabase.from("schools").update(row).eq("id", schoolId).select().single());
}

// The school's contact details for parents (owners and admins). Returns the
// school with them applied.
export const CONTACT_FIELDS = ["phone", "phone_2", "email", "website", "address", "city", "state", "pincode", "office_hours"];
export async function updateSchoolContact(school, fields) {
  must(await supabase.rpc("update_school_contact", { p_school: school.id, ...Object.fromEntries(CONTACT_FIELDS.map((k) => [`p_${k}`, fields[k] ?? ""])) }));
  return { ...school, ...Object.fromEntries(CONTACT_FIELDS.map((k) => [k, String(fields[k] ?? "").trim() || null])) };
}

// How big the logo shows in the header (0.5 to 2; 1 = default).
export async function setLogoScale(schoolId, scale) {
  return must(await supabase.from("schools").update({ logo_scale: scale }).eq("id", schoolId).select().single());
}

// Any image (incl. SVG) → PNG no larger than 512px, transparent background kept.
async function toLogoPng(file) {
  const url = URL.createObjectURL(file);
  try {
    const img = await new Promise((resolve, reject) => {
      const i = new Image();
      i.onload = () => resolve(i);
      i.onerror = reject;
      i.src = url;
    });
    const w = img.naturalWidth || 512;
    const h = img.naturalHeight || 512;
    const scale = Math.min(1, 512 / Math.max(w, h));
    const canvas = document.createElement("canvas");
    canvas.width = Math.round(w * scale);
    canvas.height = Math.round(h * scale);
    canvas.getContext("2d").drawImage(img, 0, 0, canvas.width, canvas.height);
    return await new Promise((resolve, reject) =>
      canvas.toBlob((b) => (b ? resolve(b) : reject(new Error("encode-failed"))), "image/png")
    );
  } finally {
    URL.revokeObjectURL(url);
  }
}

// Uploads a new logo (new file name each time so browsers don't show a stale
// copy) and points the school at it. Returns the saved school.
export async function uploadSchoolLogo(school, file) {
  if (!file.type.startsWith("image/")) throw new Error("not-an-image");
  const path = `${school.id}/logo-${Date.now()}.png`;
  const { error } = await supabase.storage.from(LOGOS).upload(path, await toLogoPng(file), { contentType: "image/png" });
  if (error) throw error;
  const saved = must(await supabase.from("schools").update({ logo_path: path }).eq("id", school.id).select().single());
  if (school.logo_path) await supabase.storage.from(LOGOS).remove([school.logo_path]); // best effort
  return saved;
}

export async function removeSchoolLogo(school) {
  const saved = must(await supabase.from("schools").update({ logo_path: null }).eq("id", school.id).select().single());
  if (school.logo_path) await supabase.storage.from(LOGOS).remove([school.logo_path]);
  return saved;
}

// The signed-in person's own join requests (newest first), with school name/logo.
export async function myAccessRequests() {
  return must(await supabase.rpc("my_access_requests"));
}

// ------------------------------------------------------------------ fees ---

export async function listFeeHeads(schoolId) {
  return must(await supabase.from("fee_heads").select("*").eq("school_id", schoolId).order("sort").order("name"));
}

export async function addFeeHead(schoolId, name) {
  return must(await supabase.from("fee_heads").insert({ school_id: schoolId, name: name.trim() }).select().single());
}

export async function ensureFeeHead(schoolId, name, heads) {
  const found = heads.find((h) => h.name.toLowerCase() === name.trim().toLowerCase());
  return found ?? (await addFeeHead(schoolId, name));
}

export async function listSchedule(sessionId) {
  return must(await supabase.from("fee_schedule").select("*").eq("session_id", sessionId).order("created_at"));
}

export async function generateInvoices(sessionId) {
  return must(await supabase.rpc("generate_invoices", { session: sessionId }));
}

export async function feeSessionSummary(sessionId) {
  const rows = must(await supabase.rpc("fee_session_summary", { session: sessionId }));
  return rows?.[0] ?? null;
}

// Every due and payment for one student (all sessions), newest first.
export async function studentLedger(studentId) {
  const [dues, payments, remarks] = await Promise.all([
    all(() => supabase.from("fee_invoice_balances").select("*").eq("student_id", studentId).order("due_date")),
    all(() =>
      supabase
        .from("fee_payments")
        .select("*, allocations:fee_allocations(amount, invoice_id)")
        .eq("student_id", studentId)
        .order("paid_on", { ascending: false })
    ),
    // Concession remarks (the balances view predates them). Before the
    // database has them, the ledger just shows no remarks.
    supabase
      .from("fee_invoices")
      .select("id, concession_reason, concession_by, concession_at")
      .eq("student_id", studentId)
      .gt("concession", 0)
      .then(({ data }) => data ?? [], () => []),
  ]);
  const byId = new Map(remarks.map((r) => [r.id, r]));
  return { dues: dues.map((d) => (byId.has(d.id) ? { ...d, ...byId.get(d.id) } : d)), payments };
}

// collected_by: who took the money (required). The device details go to the
// owner's payment log.
// dues: ids of the dues being paid for (ticked on the student's Fees tab);
// they're paid first. Left out, the oldest dues are paid first.
export async function recordPayment(studentId, { amount, method, reference, paid_on, note, collected_by, dues, requestId, second }) {
  const rows = must(
    await supabase.rpc(second ? "record_split_payment" : "record_payment", {
      ...(second ? { p_second_amount: second.amount, p_second_method: second.method, p_second_reference: second.reference } : {}),
      p_student: studentId,
      p_amount: Number(amount),
      p_method: method,
      p_reference: reference || null,
      p_paid_on: paid_on || null,
      p_note: note || null,
      p_collected_by: collected_by,
      p_device: { ...deviceInfo(), payment_request_id: requestId },
      ...(dues?.length ? { p_dues: dues } : {}),
    })
  );
  if (rows?.length !== (second ? 2 : 1) || rows.some((r) => !r.payment_id || !r.receipt_no)) throw new Error("Missing payment confirmation");
  return { ...rows[0], receipts: rows };
}

// Owners/admins: payments received since a day (for Home's chart).
// Owners and admins: every due in a session, for the class-wise report.
export async function sessionFeeLines(sessionId) {
  // The fast totals, as the Overview uses; the fee lines' view takes many slow
  // requests for a whole session. Totals leave out concessions, so those come
  // on their own (few students have any).
  const [totals, concessions] = await Promise.all([
    all(() => supabase.rpc("session_fee_totals", { session: sessionId }).order("student_id")),
    all(() => supabase.from("fee_invoices").select("id, student_id, concession").eq("session_id", sessionId).gt("concession", 0).order("id")),
  ]);
  const off = new Map();
  for (const c of concessions) off.set(c.student_id, (off.get(c.student_id) ?? 0) + Number(c.concession));
  return totals.map((t) => {
    const concession = off.get(t.student_id) ?? 0;
    const dueNow = Number(t.due_now ?? 0);
    return { student_id: t.student_id, fees: Number(t.billed) + concession, concession, collected: Number(t.paid), dueNow, dueLater: Number(t.balance) - dueNow };
  });
}

// Owners and admins: payments received between two days, newest first.
export async function feeCollection(schoolId, from, to) {
  return all(() =>
    supabase
      .from("fee_payments")
      .select("id, student_id, amount, method, reference, paid_on, receipt_no, collected_by, received_by, student:students(name, admission_no)")
      .eq("school_id", schoolId)
      .eq("status", "success")
      .gte("paid_on", from)
      .lte("paid_on", to)
      .order("paid_on", { ascending: false })
      .order("receipt_no", { ascending: false })
  );
}

export async function paymentsSince(schoolId, day) {
  return all(() => supabase.from("fee_payments").select("amount, paid_on, method").eq("school_id", schoolId).eq("status", "success").gte("paid_on", day));
}

// ------------------------------------------------- UPI to the school ---
// Parents pay the school's own UPI ID, then give the UTR; the fees team
// confirms it against the bank (supabase/migrations/20261227000000_upi_pay.sql).

// Owner only. Empty clears it (parents then see "Pay at the school office").
export async function setSchoolUpi(schoolId, upiId, upiName, merchantCode) {
  return must(
    await supabase
      .from("schools")
      .update({ upi_id: upiId?.trim() || null, upi_name: upiName?.trim() || null,
        ...(merchantCode === undefined ? {} : { upi_mcc: upiId?.trim() && merchantCode ? merchantCode : null }) })
      .eq("id", schoolId)
      .select(merchantCode === undefined ? "id, upi_id, upi_name" : "id, upi_id, upi_name, upi_mcc")
      .single()
  );
}

// Waiting for the fees team, oldest first.
export async function listUpiClaims(schoolId) {
  return must(
    await supabase
      .from("upi_claims")
      .select("id, student_id, amount, utr, paid_on, phone, created_at, student:students(name, admission_no)")
      .eq("school_id", schoolId)
      .eq("status", "pending")
      .order("created_at")
  );
}

// Only send reference numbers to the school-scoped queries. Statement rows stay local.
export async function statementRecords(schoolId, references, includePending = true) {
  const claims = () => supabase.from("upi_claims")
    .select("id, student_id, amount, utr, paid_on, status, student:students(name, admission_no)")
    .eq("school_id", schoolId).order("id");
  const pending = includePending ? await all(() => claims().eq("status", "pending")) : [];
  const records = new Map(pending.map(c => [c.id, c]));
  const payments = [];
  for (let i = 0; i < references.length; i += 100) {
    const batch = references.slice(i, i + 100);
    const [found, receipts] = await Promise.all([
      all(() => claims().in("utr", batch)),
      all(() => supabase.from("fee_payments").select("id, student_id, amount, reference, paid_on, status, student:students(name, admission_no)")
        .eq("school_id", schoolId).in("reference", batch).order("id")),
    ]);
    for (const c of found) records.set(c.id, c);
    payments.push(...receipts);
  }
  return { claims: [...records.values()], payments };
}

export async function confirmUpiClaim(id, confirmedBy) {
  const rows = must(await supabase.rpc("confirm_upi_claim", { p_claim: id, p_collected_by: `UPI, confirmed by ${confirmedBy || "the office"}`.slice(0, 80), p_device: deviceInfo() }));
  return rows?.[0] ?? null;
}

export const rejectUpiClaim = async (id, reason) => must(await supabase.rpc("reject_upi_claim", { p_claim: id, p_reason: reason }));

// A parent: the UPI payments they've told the school about, newest first.
export async function parentUpiClaims(studentId) {
  // Pending amounts still reduce the payable balance even after newer payments.
  const since = new Date(Date.now() - 14 * 864e5).toISOString();
  return must(
    await supabase.from("upi_claims").select("id, amount, utr, paid_on, status, reason, decided_at, created_at")
      .eq("student_id", studentId).or(`status.eq.pending,created_at.gte.${since}`).order("created_at", { ascending: false })
  );
}

export async function claimUpiPayment(studentId, amount, utr, paidOn) {
  return must(await supabase.rpc("claim_upi_payment", { p_student: studentId, p_amount: Number(amount), p_utr: String(utr).replace(/\s/g, ""), p_paid_on: paidOn || null }));
}

// A remark (why) is required; the database refuses one without: "cancel-reason".
export async function cancelPayment(id, reason) {
  must(await supabase.rpc("cancel_payment", { payment: id, p_reason: reason?.trim() || null, p_device: deviceInfo() }));
}

// Transport fee heads: named like transport, or charged by bus stop.
async function transportHeadIds(schoolId, sessionId) {
  const [heads, lines] = await Promise.all([
    must(await supabase.from("fee_heads").select("id, name").eq("school_id", schoolId)),
    must(await supabase.from("fee_schedule").select("head_id").eq("session_id", sessionId).not("stop_id", "is", null)),
  ]);
  return [...new Set([...heads.filter((h) => /transport|\bbus\b|\bvan\b|conveyance/i.test(h.name)).map((h) => h.id), ...lines.map((l) => l.head_id)])];
}

// Open transport dues for a session (the Fees overview's Transport figures).
export async function transportBalances(schoolId, sessionId) {
  const ids = await transportHeadIds(schoolId, sessionId);
  if (!ids.length) return [];
  return all(() =>
    supabase
      .from("fee_invoice_balances")
      .select("id, student_id, balance, due_date, label")
      .eq("session_id", sessionId)
      .in("head_id", ids)
      .gt("balance", 0)
      .order("due_date")
      .order("id")
  );
}

// Which months each student still owes on the fee (everything but
// transport), due by today: Map(student_id -> ["Apr 2026", "May 2026"…]).
// For the Fees overview's pending-fees download.
export async function feePendingMonths(schoolId, sessionId) {
  const [ids, rows] = await Promise.all([
    transportHeadIds(schoolId, sessionId),
    all(() =>
      supabase
        .from("fee_invoice_balances")
        .select("id, student_id, head_id, label, due_date")
        .eq("school_id", schoolId)
        .eq("session_id", sessionId)
        .gt("balance", 0.009)
        .order("due_date")
        .order("id")
    ),
  ]);
  const skip = new Set(ids);
  const now = new Date();
  const today = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}-${String(now.getDate()).padStart(2, "0")}`;
  const NAMES = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const out = new Map();
  for (const r of rows) {
    if (skip.has(r.head_id) || (r.due_date && r.due_date > today)) continue;
    // One entry per month (a month may have several fees); a due without a
    // date goes by its own label
    const name = r.due_date ? `${NAMES[Number(r.due_date.slice(5, 7)) - 1]} ${r.due_date.slice(0, 4)}` : r.label;
    const list = out.get(r.student_id) ?? [];
    if (name && !list.includes(name)) list.push(name);
    out.set(r.student_id, list);
  }
  return out;
}

// Students list "Fee due this month": what's still unpaid on dues whose due
// date falls in `month` ("YYYY-MM"), in this session. Arrears from earlier
// months aren't counted. Returns Map(student_id -> amount). Fee readers
// only (fee_invoices' access rules apply through the view).
export async function monthDues(schoolId, sessionId, month) {
  const [y, m] = month.split("-").map(Number);
  const last = new Date(y, m, 0).getDate();
  const rows = await all(() =>
    supabase
      .from("fee_invoice_balances")
      .select("id, student_id, balance")
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .gte("due_date", `${month}-01`)
      .lte("due_date", `${month}-${String(last).padStart(2, "0")}`)
      .gt("balance", 0.009)
      .order("id")
  );
  const due = new Map();
  for (const r of rows) due.set(r.student_id, (due.get(r.student_id) ?? 0) + Number(r.balance));
  return due;
}

// Payments dated today (Home's Today's collection), cancelled ones too.
export async function paymentsOn(schoolId, day) {
  return must(
    await supabase
      .from("fee_payments")
      .select("id, amount, method, collected_by, received_by, status, created_at")
      .eq("school_id", schoolId)
      .eq("paid_on", day)
      .limit(2000)
  );
}

// The owner's payment log: payments received and cancelled, newest first.
export async function listPaymentLog(schoolId, { from = 0, size = 100 } = {}) {
  return must(
    await supabase
      .from("fee_payment_log")
      .select("*, student:students(name, admission_no)")
      .eq("school_id", schoolId)
      .order("at", { ascending: false })
      .range(from, from + size - 1)
  );
}

// A concession needs a remark (the database refuses one without:
// "concession-reason"); it records who gave it and when.
export async function setConcession(invoiceId, amount, reason) {
  must(
    await supabase
      .from("fee_invoices")
      .update({ concession: Number(amount) || 0, concession_reason: reason?.trim() || null })
      .eq("id", invoiceId)
  );
}

// Money received but not set against any due (paid before the dues were
// made, or more than was due) goes to the open dues, oldest first.
// Returns how much was used.
export async function applyFeeCredit(studentId) {
  return Number(must(await supabase.rpc("apply_fee_credit", { p_student: studentId })) ?? 0);
}

// Creates a student's dues for a session from the fee structure (class and
// bus stop), from this month on; dues already there are kept. Returns how
// many were made. New admissions get these by themselves.
export async function makeStudentDues(studentId, sessionId) {
  return must(await supabase.rpc("make_student_dues", { p_student: studentId, p_session: sessionId }));
}

// A student's transport concession for a session: { value, kind, reason },
// or null. kind: "amount" (₹ off each transport due) or "percent".
export async function transportConcession(studentId, sessionId) {
  const { data, error } = await supabase
    .from("student_enrolments")
    .select("transport_concession, transport_concession_kind, transport_concession_reason")
    .eq("student_id", studentId)
    .eq("session_id", sessionId)
    .maybeSingle();
  if (error) throw error;
  return data?.transport_concession ? { value: Number(data.transport_concession), kind: data.transport_concession_kind, reason: data.transport_concession_reason ?? "" } : null;
}

// Sets it (value 0 removes it) and puts it on the unpaid transport dues.
// Errors: "concession-reason" (no remark). Returns how many dues changed.
export async function setTransportConcession(studentId, sessionId, kind, value, reason) {
  return must(
    await supabase.rpc("set_transport_concession", {
      p_student: studentId,
      p_session: sessionId,
      p_kind: kind,
      p_value: Number(value) || 0,
      p_reason: reason?.trim() || null,
    })
  );
}

// Fees > Month-wise dues: what each student still owes on dues due by the
// end of `month` ("YYYY-MM"), arrears and old balances included, split into
// transport and the rest. Returns [{ student_id, tuition, transport }].
export async function duesUpTo(schoolId, sessionId, month) {
  const [y, m] = month.split("-").map(Number);
  const end = `${month}-${String(new Date(y, m, 0).getDate()).padStart(2, "0")}`;
  const [heads, stopLines, rows] = await Promise.all([
    must(await supabase.from("fee_heads").select("id, name").eq("school_id", schoolId)),
    must(await supabase.from("fee_schedule").select("head_id").eq("session_id", sessionId).not("stop_id", "is", null)),
    all(() =>
      supabase
        .from("fee_invoice_balances")
        .select("id, student_id, head_id, balance")
        .eq("school_id", schoolId)
        .eq("session_id", sessionId)
        .or(`due_date.is.null,due_date.lte.${end}`)
        .gt("balance", 0.009)
        .order("id")
    ),
  ]);
  const transport = new Set([...heads.filter((h) => /transport|\bbus\b|\bvan\b|conveyance/i.test(h.name)).map((h) => h.id), ...stopLines.map((l) => l.head_id)]);
  const by = new Map();
  for (const r of rows) {
    if (!by.has(r.student_id)) by.set(r.student_id, { student_id: r.student_id, tuition: 0, transport: 0 });
    by.get(r.student_id)[transport.has(r.head_id) ? "transport" : "tuition"] += Number(r.balance);
  }
  return [...by.values()];
}

// ------------------------------------------------------------- siblings ---

export async function listSiblings(studentId) {
  return must(await supabase.rpc("student_siblings", { p_student: studentId })).map((r) => (typeof r === "string" ? r : r.student_siblings));
}

export async function linkSibling(studentId, otherId) {
  must(await supabase.rpc("link_sibling", { p_student: studentId, p_other: otherId }));
}

export async function unlinkSibling(studentId) {
  must(await supabase.rpc("unlink_sibling", { p_student: studentId }));
}

// Every concession in a session, with its remark (Fees > Class-wise).
export async function sessionConcessions(sessionId) {
  return all(() =>
    supabase
      .from("fee_invoices")
      .select("id, student_id, label, period, concession, concession_reason, concession_by, concession_at, head:fee_heads(name)")
      .eq("session_id", sessionId)
      .gt("concession", 0)
      .order("concession_at", { ascending: false, nullsFirst: false })
      .order("id")
  );
}

// Opening balances from the old fee system: one due per fee head per
// student (period "opening"); re-importing updates the amounts.
export async function importOpeningBalances(schoolId, sessionId, rows) {
  const heads = await listFeeHeads(schoolId);
  const headId = new Map();
  for (const name of [...new Set(rows.map((r) => r.head))]) headId.set(name, (await ensureFeeHead(schoolId, name, heads)).id);
  const today = new Date().toISOString().slice(0, 10);
  const records = rows.map((r) => ({
    school_id: schoolId,
    session_id: sessionId,
    student_id: r.student_id,
    head_id: headId.get(r.head),
    period: "opening",
    label: "Opening balance",
    amount: r.amount,
    due_date: today,
  }));
  for (let i = 0; i < records.length; i += 500) {
    must(
      await supabase
        .from("fee_invoices")
        .upsert(records.slice(i, i + 500), { onConflict: "student_id,session_id,head_id,period" })
    );
  }
  return records.length;
}

// -------------------------------------------------------------- requests ---

export async function answerRequest(id, status, response, me) {
  must(
    await supabase
      .from("parent_requests")
      .update({ status, response: response?.trim() || null, handled_by: me, handled_at: new Date().toISOString() })
      .eq("id", id)
  );
}

// ---------------------------------------------------------------- inbox ---

// One conversation per child: messages and leave/certificate requests,
// oldest first. Works for staff and parents (each sees what RLS allows).
export async function loadThread(studentId) {
  const [m, r] = await Promise.all([
    supabase.from("messages").select("*").eq("student_id", studentId).order("created_at", { ascending: false }).limit(300),
    supabase.from("parent_requests").select("*").eq("student_id", studentId).order("created_at", { ascending: false }).limit(100),
  ]);
  return [...must(m).map((x) => ({ ...x, type: "message" })), ...must(r).map((x) => ({ ...x, type: "request" }))].sort((a, b) =>
    a.created_at.localeCompare(b.created_at)
  );
}

// Owners and admins: one message to many students' conversations. The parents
// are told once, by the server, so closing the page can't cut it short.
export async function sendBulkMessage(schoolId, studentIds, body) {
  const batch = must(await supabase.rpc("send_bulk_message", { p_school: schoolId, p_students: studentIds, p_body: body }));
  announceBatch(batch);
  return batch;
}

// The AI staff: who there is to hire, who works here and what they have ready;
// doing one job once approved; hiring, naming and letting go (owner only).
export const aiEmployeeJobs = async (schoolId) => must(await supabase.rpc("ai_employee_jobs", { p_school: schoolId }));
// One of them: since when, this month, and what was done with what came of it
export const aiHistory = async (schoolId, role) => must(await supabase.rpc("ai_history", { p_school: schoolId, p_role: role }));
export async function runAiJob(schoolId, job, ids, body, whatsapp = false) {
  const r = must(await supabase.rpc(whatsapp ? "wa_job" : "ai_staff_run", { p_school: schoolId, p_job: job, p_ids: ids, p_body: body ?? null }));
  if (r.batch) announceBatch(r.batch);
  return r;
}
// The jobs they may do by themselves, and how each is set (data/autos.js)
export const aiAutos = async (schoolId) => must(await supabase.rpc("ai_auto_list", { p_school: schoolId }));
export const setAuto = async (schoolId, a) =>
  must(await supabase.rpc("ai_auto_set", { p_school: schoolId, p_job: a.job, p_on: a.on, p_at: a.at, p_after: a.after, p_every: a.every, p_whatsapp: a.whatsapp, p_body: a.body }));
// What each of them has to tell: figures, drawings and lists (role: only theirs)
export const aiBrief = async (schoolId, role) => must(await supabase.rpc("ai_brief", { p_school: schoolId, p_role: role ?? null }));
// UPI payments to check, with what is odd about each
export const aiUpi = async (schoolId) => must(await supabase.rpc("ai_upi", { p_school: schoolId }));
// Today's lessons without their teacher and who is free; who is away; who takes them
export const aiCover = async (schoolId) => must(await supabase.rpc("ai_cover", { p_school: schoolId }));
export const setAway = async (schoolId, email, away) => must(await supabase.rpc("ai_away_set", { p_school: schoolId, p_email: email, p_away: away }));
export const setCover = async (schoolId, covers, whatsapp = false) => must(await supabase.rpc(whatsapp ? "wa_cover" : "ai_cover_set", { p_school: schoolId, p_covers: covers }));
// How a call from their list went: good, later, missed or no
export const callDone = async (schoolId, job, person, result) => must(await supabase.rpc("ai_call_done", { p_school: schoolId, p_job: job, p_person: person, p_result: result }));
export const addCanvassList = async (schoolId, rows) => must(await supabase.rpc("add_canvass_list", { p_school: schoolId, p_rows: rows }));
// The school's own email address, what came to it for whom, and one email
export const schoolMail = async (schoolId) => must(await supabase.rpc("ai_mail", { p_school: schoolId }));
export const moveMail = async (id, to) => must(await supabase.rpc("ai_mail_move", { p_id: id, p_to: to }));
export const mailAddress = async (schoolId, what) => must(await supabase.rpc("ai_mail_address", { p_school: schoolId, p_do: what }));
export async function readMail(id) {
  const m = must(await supabase.rpc("ai_mail_read", { p_id: id }));
  if (!m.files.length) return m;
  const links = must(await supabase.storage.from("school-mail").createSignedUrls(m.files.map((f) => f.path), 60 * 30));
  return { ...m, files: m.files.map((f, i) => ({ ...f, url: links[i].signedUrl })) };
}
// The school's WhatsApp: who waits for an answer, one chat, and answering it.
// last: the newest message that was seen, so nobody answers past another.
export const schoolChats = async (schoolId) => must(await supabase.rpc("wa_box", { p_school: schoolId }));
export async function readChat(id) {
  const c = must(await supabase.rpc("wa_chat", { p_id: id }));
  const files = c.messages.filter((m) => m.file);
  if (!files.length) return c;
  const { data } = await supabase.storage.from("school-whatsapp").createSignedUrls(files.map((m) => m.file.path), 60 * 60);
  const url = new Map((data ?? []).map((l) => [l.path, l.signedUrl]));
  return { ...c, messages: c.messages.map((m) => (m.file ? { ...m, url: url.get(m.file.path) } : m)) };
}
// How many wait and who wrote last, or null while the school has no number
export const waNews = async (schoolId) => must(await supabase.rpc("wa_news", { p_school: schoolId }));
// file: { name, path }, added with addChatFile
export const replyChat = async (id, last, body, file = null) => must(await supabase.rpc("wa_reply", { p_id: id, p_last: last, p_body: body, ...(file ? { p_file: file } : {}) }));
// What a payment QR and receipts for this family need; null without access to fees
export const chatPapers = async (id) => must(await supabase.rpc("wa_papers", { p_id: id }));
export async function addChatFile(schoolId, chatId, blob) {
  const path = `${schoolId}/${chatId}/out-${crypto.randomUUID()}.${{ "image/jpeg": "jpg", "image/png": "png", "application/pdf": "pdf" }[blob.type]}`;
  must(await supabase.storage.from("school-whatsapp").upload(path, blob, { contentType: blob.type }));
  return path;
}
// The morning brief on the caller's own WhatsApp: what to send to get it, and the end of it
export const askBrief = async (schoolId) => must(await supabase.rpc("wa_brief_ask", { p_school: schoolId }));
export const endBrief = async (schoolId) => must(await supabase.rpc("wa_brief_off", { p_school: schoolId }));
export const chatDone = async (id, last) => must(await supabase.rpc("wa_done", { p_id: id, p_last: last }));
export const moveChat = async (id, role) => must(await supabase.rpc("wa_move", { p_id: id, p_role: role }));
export const saveSchoolPaper = async (schoolId, { id, name, until }) =>
  must(await (id ? supabase.from("school_papers").update({ name, until }).eq("id", id) : supabase.from("school_papers").insert({ school_id: schoolId, name, until })));
export const removeSchoolPaper = async (id) => must(await supabase.from("school_papers").delete().eq("id", id));
export const hireAi = async (schoolId, role, name, price) => must(await supabase.rpc("ai_hire", { p_school: schoolId, p_role: role, p_name: name, p_price: price }));
export const nameAi = async (schoolId, role, name) => must(await supabase.rpc("ai_rename", { p_school: schoolId, p_role: role, p_name: name }));
export const letGoAi = async (schoolId, role) => must(await supabase.rpc("ai_let_go", { p_school: schoolId, p_role: role }));
// Godview admins: everyone asked for or at work, and switching one on or off
export const adminAiStaff = async () => must(await supabase.rpc("admin_ai_staff"));
// Godview admins: the schools' WhatsApp numbers
export const adminWa = async () => must(await supabase.rpc("admin_wa"));
export const adminWaSet = async (schoolId, { id, account, number }, on) => must(await supabase.rpc("admin_wa_set", { p_school: schoolId, p_id: id, p_account: account, p_number: number, p_on: on }));
export const adminAiSet = async (schoolId, role, on) => must(await supabase.rpc("admin_ai_set", { p_school: schoolId, p_role: role, p_on: on }));

export async function sendMessage(studentId, body) {
  const saved = must(await supabase.rpc("send_message", { student: studentId, p_body: body }));
  announceMessage(saved.id); // notify the other side, without waiting
  return { ...saved, type: "message" };
}

export async function markThreadRead(studentId) {
  must(await supabase.rpc("mark_thread_read", { student: studentId }));
}

// Staff: every conversation they can see, newest first, with unread parent
// messages and open requests.
export async function staffInbox(schoolId) {
  return must(await supabase.rpc("staff_inbox", { school: schoolId }));
}

// --------------------------------------------------------------- parents ---

export async function listGuardians(studentId) {
  return must(
    await supabase
      .from("guardian_students")
      .select("relation, source, removed, guardian:guardians(id, name, phone)")
      .eq("student_id", studentId)
      .eq("removed", false)
  );
}

export async function addGuardian(studentId, { phone, name, relation }) {
  must(
    await supabase.rpc("add_guardian", { p_student: studentId, p_phone: phone, p_name: name || null, p_relation: relation })
  );
}

// New one-time app login codes for the parents of these students (or just
// the parent with this phone): [{ phone, names, students, code }]. Each code works
// once, for 14 days, and replaces any unused one sent to that number.
export async function parentLoginCodes(studentIds, phone = null) {
  return must(await supabase.rpc("parent_login_codes", { p_students: studentIds, p_phone: phone })) ?? [];
}

// The WhatsApp words that go with a login code.
export const loginCodeText = (code) =>
  `Your Godview parent login: open godview.in or the Godview app, tap “I’m a parent”, and log in with this mobile number and the code ${code}. It works once, in the next 14 days. Then choose your own password.`;

export async function removeGuardianLink(guardianId, studentId) {
  must(
    await supabase.from("guardian_students").update({ removed: true }).eq("guardian_id", guardianId).eq("student_id", studentId)
  );
}

// ------------------------------------------------------------ note sharing ---

// --------------------------------------------- grades & instalment types ---

export async function listGrades(schoolId) {
  return must(await supabase.from("school_grades").select("*").eq("school_id", schoolId).order("sort").order("code"));
}

export async function addGrade(schoolId, label, sort, code) {
  const name = label.trim();
  return must(
    await supabase
      .from("school_grades")
      .insert({ school_id: schoolId, code: (code ?? name).trim(), label: name, sort })
      .select()
      .single()
  );
}

export async function updateGrade(id, fields) {
  return must(await supabase.from("school_grades").update(fields).eq("id", id).select().single());
}

export async function listPlans(schoolId) {
  return must(await supabase.from("fee_plans").select("*").eq("school_id", schoolId).order("sort").order("name"));
}

export async function addPlan(schoolId, { name, months, due_day }) {
  return must(
    await supabase
      .from("fee_plans")
      .insert({ school_id: schoolId, name: name.trim(), months, due_day: Number(due_day) || 10, sort: 10 })
      .select()
      .single()
  );
}

// A student's own payment plan for a session (null: as the fee structure).
export async function studentFeePlan(studentId, sessionId) {
  const rows = must(await supabase.from("student_enrolments").select("fee_plan_id").eq("student_id", studentId).eq("session_id", sessionId).limit(1));
  return rows[0]?.fee_plan_id ?? null;
}

// Sets it; dues already made for recurring fees are regrouped into the new
// plan (paid ones and concessions stay; the year's total doesn't change).
export async function setStudentFeePlan(studentId, sessionId, planId) {
  return must(await supabase.rpc("set_student_fee_plan", { p_student: studentId, p_session: sessionId, p_plan: planId || null }));
}

// Admins' fee structure changes waiting for the owner (newest first).
export async function listFeeStructureRequests(sessionId) {
  return must(
    await supabase.from("fee_structure_requests").select("*").eq("session_id", sessionId).eq("status", "pending").order("requested_at", { ascending: false })
  );
}

export async function countFeeStructureRequests(schoolId) {
  const { count } = await supabase.from("fee_structure_requests").select("id", { count: "exact", head: true }).eq("school_id", schoolId).eq("status", "pending");
  return count ?? 0;
}

// kind "save": payload is the fee card as saved; "remove": the whole fee.
export async function requestFeeStructureChange(sessionId, headId, kind, name, payload) {
  return must(await supabase.rpc("request_fee_structure_change", { p_session: sessionId, p_head: headId ?? null, p_kind: kind, p_name: name, p_payload: payload ?? {} }));
}

// status: "approved" / "rejected" (owner), "withdrawn" (whoever asked).
export async function decideFeeStructureRequest(id, status, note) {
  must(await supabase.rpc("decide_fee_structure_request", { p_id: id, p_status: status, p_note: note || null }));
}

// Sets one grade's (or one bus stop's) amount and instalment type for a fee
// head (owner only). Clearing the amount removes that line.
export async function setGradeFee(schoolId, sessionId, existing, { grade, headId, amount, planId, streams = null, stopId = null }) {
  const value = Number(amount);
  if (!value) {
    if (existing) must(await supabase.from("fee_schedule").delete().eq("id", existing.id));
    return null;
  }
  if (existing) {
    return must(
      await supabase
        .from("fee_schedule")
        .update({ amount: value, plan_id: planId, frequency: null })
        .eq("id", existing.id)
        .select()
        .single()
    );
  }
  return must(
    await supabase
      .from("fee_schedule")
      .insert({ school_id: schoolId, session_id: sessionId, class: stopId ? null : grade, streams: stopId ? null : streams, stop_id: stopId, head_id: headId, amount: value, plan_id: planId })
      .select()
      .single()
  );
}

export async function feeMonthlyCollection(sessionId) {
  return must(await supabase.rpc("fee_monthly_collection", { session: sessionId }));
}

export async function feeClassSummary(sessionId) {
  return must(await supabase.rpc("fee_class_summary", { session: sessionId }));
}

// Removes a fee from the structure (all grades). The fee name itself is
// kept if dues were already created with it.
export async function removeFeeFromStructure(sessionId, headId) {
  must(await supabase.from("fee_schedule").delete().eq("session_id", sessionId).eq("head_id", headId));
  await supabase.from("fee_heads").delete().eq("id", headId); // fails quietly if dues use it
}

export async function deleteGrade(id) {
  must(await supabase.from("school_grades").delete().eq("id", id));
}

export async function renameFeeHead(id, name) {
  must(await supabase.from("fee_heads").update({ name: name.trim() }).eq("id", id));
}

// ------------------------------------------------------------ transport ---

// Routes with their stops in order.
// ---------------------------------------------------------------- buses ---

export async function listBuses(schoolId) {
  return must(await supabase.from("buses").select("*").eq("school_id", schoolId).order("created_at"));
}

export async function addBus(schoolId, fields) {
  return must(await supabase.from("buses").insert({ ...fields, school_id: schoolId }).select().single());
}

export async function updateBus(id, fields) {
  return must(await supabase.from("buses").update(fields).eq("id", id).select().single());
}

export async function deleteBus(id) {
  must(await supabase.from("buses").delete().eq("id", id));
}

// Saves the order of a route's stops (their position in the list).
export async function reorderStops(stops) {
  await Promise.all(stops.map((s, i) => (s.sort === i + 1 ? null : updateStop(s.id, { sort: i + 1 }))));
}

export async function listRoutes(schoolId) {
  const rows = must(
    await supabase.from("bus_routes").select("*, stops:bus_stops(*)").eq("school_id", schoolId).order("sort").order("name")
  );
  return rows.map((r) => ({ ...r, stops: [...(r.stops ?? [])].sort((a, b) => a.sort - b.sort || a.created_at.localeCompare(b.created_at)) }));
}

export async function addRoute(schoolId, name, sort) {
  return must(await supabase.from("bus_routes").insert({ school_id: schoolId, name: name.trim(), sort }).select().single());
}

export async function updateRoute(id, fields) {
  must(await supabase.from("bus_routes").update(fields).eq("id", id));
}

export async function deleteRoute(id) {
  must(await supabase.from("bus_routes").delete().eq("id", id));
}

export async function addStop(schoolId, routeId, { name, address, place_id, lat, lng }, sort) {
  return must(
    await supabase
      .from("bus_stops")
      .insert({ school_id: schoolId, route_id: routeId, name: name.trim(), address, place_id, lat, lng, sort })
      .select()
      .single()
  );
}

export async function updateStop(id, fields) {
  must(await supabase.from("bus_stops").update(fields).eq("id", id));
}

// Puts several students on one bus stop at once. Returns the fields to
// show on each student.
export async function putOnStop(schoolId, studentIds, route, stop) {
  const fields = { uses_bus: true, bus_stop_id: stop.id, transport_route: route.name, pickup_point: stop.name };
  const { private: priv } = splitFields(fields);
  await savePrivate(
    schoolId,
    studentIds.map((id) => ({ student_id: id, school_id: schoolId, ...priv }))
  );
  return fields;
}

export async function deleteStop(id) {
  must(await supabase.from("bus_stops").delete().eq("id", id));
}

// ---------------------------------------------------- villages (areas) ---

export async function listAreas(schoolId) {
  return must(await supabase.from("school_areas").select("*").eq("school_id", schoolId).order("name"));
}

export async function addAreas(schoolId, rows) {
  if (!rows.length) return [];
  return must(
    await supabase
      .from("school_areas")
      .insert(rows.map((r) => ({ school_id: schoolId, name: r.name, aliases: r.aliases ?? [], lat: r.lat ?? null, lng: r.lng ?? null, source: r.source ?? null })))
      .select()
  );
}

export async function updateArea(id, fields) {
  must(await supabase.from("school_areas").update(fields).eq("id", id));
}

export async function deleteArea(id) {
  must(await supabase.from("school_areas").delete().eq("id", id));
}

// Folds `from` into `into`: its spellings and any students set to it.
export async function mergeAreas(into, from) {
  const aliases = [...new Set([...(into.aliases ?? []), ...(from.aliases ?? [])])].slice(0, 50);
  must(await supabase.from("school_areas").update({ aliases }).eq("id", into.id));
  must(await supabase.from("student_private").update({ area_id: into.id }).eq("area_id", from.id));
  must(await supabase.from("school_areas").delete().eq("id", from.id));
}

export async function setSchoolLocation(schoolId, lat, lng) {
  must(await supabase.rpc("set_school_location", { school: schoolId, lat, lng }));
}

// --------------------------------------------------------------- parents ---
// Parents sign in with their mobile number; the database only shows them
// their own children (and only notes the school chose to share).

const toIndian = (ten) => `+91${String(ten).replace(/\D/g, "").slice(-10)}`;

// The signed-in parent's children with their school, latest class and photo.
export async function parentFamily() {
  // Start with the verified parent's own links, children who have left too.
  // The student query still runs with their normal permissions.
  const ids = must(await supabase.rpc("my_child_ids"));
  if (!ids.length) return [];
  const kids = must(
    await supabase
      .from("students")
      .select("id, name, admission_no, photo_path, school_id, enrolments:student_enrolments(class, section, status, session:academic_sessions(id, name, starts_on, ends_on))")
      .in("id", ids)
      .order("name")
  );
  const schoolIds = [...new Set(kids.map((k) => k.school_id))];
  const fields = "id, name, short_name, plan, logo_path, theme_color, upi_id, upi_name, address, city, state, pincode, phone, phone_2, email, website, office_hours, lat, lng";
  let schools = [];
  if (schoolIds.length) {
    const read = (columns) => supabase.from("schools").select(columns).in("id", schoolIds);
    const result = await read(fields + ", upi_mcc");
    const legacy = result.error?.code === "42703" && result.error.message.includes("upi_mcc");
    schools = must(legacy ? await read(fields) : result);
  }
  const bySchool = new Map(schools.map((s) => [s.id, s]));
  const children = kids.map((k) => {
    // The newest session they're enrolled in.
    const e = [...(k.enrolments ?? [])].sort((a, b) => String(b.session?.name).localeCompare(String(a.session?.name)))[0];
    return { ...k, class: e?.class ?? "", section: e?.section ?? "", session: e?.session ?? null, school: bySchool.get(k.school_id) };
  });
  return withPhotoUrls(children).catch(() => children);
}

export async function parentFees(studentId, schoolId) {
  const [{ dues, payments }, heads] = await Promise.all([
    studentLedger(studentId),
    supabase.from("fee_heads").select("id, name").eq("school_id", schoolId).then(must),
  ]);
  const name = new Map(heads.map((h) => [h.id, h.name]));
  return { dues: dues.map((d) => ({ ...d, head_name: name.get(d.head_id) })), payments };
}

export async function createParentRequest(studentId, { kind, subject, body, leave_from, leave_to, certificate_type }) {
  return must(
    await supabase.rpc("create_request", {
      p_student: studentId,
      p_kind: kind,
      p_subject: subject,
      p_body: body || null,
      p_leave_from: leave_from || null,
      p_leave_to: leave_to || null,
      p_certificate_type: certificate_type || null,
    })
  );
}

export async function cancelParentRequest(id) {
  must(await supabase.rpc("cancel_request", { request: id }));
}

// Red dots: per child and section, how many things are new since the
// parent last looked, and when that was.
export async function parentUnread() {
  return must(await supabase.rpc("parent_unread"));
}

export async function markParentSeen(studentId, section) {
  must(await supabase.rpc("mark_parent_seen", { student: studentId, p_section: section }));
}

// ------------------------------------------------------------- homework ---

// Homework the signed-in staff member can see this session (their classes;
// everything for owners and admins), newest first.
export async function listHomework(schoolId, sessionId) {
  return must(
    await supabase
      .from("homework")
      .select("*, students:homework_students(student_id)")
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .order("created_at", { ascending: false })
      .limit(300)
  );
}

// Sets homework for a class (section null = every section), or only for
// `studentIds` in it.
export async function addHomework(schoolId, sessionId, { klass, section, subject, body, due_date }, studentIds = []) {
  const saved = must(
    await supabase
      .from("homework")
      .insert({ school_id: schoolId, session_id: sessionId, class: klass, section: section || null, subject: subject?.trim() || null, body: body.trim(), due_date: due_date || null })
      .select()
      .single()
  );
  if (studentIds.length) {
    const { error } = await supabase
      .from("homework_students")
      .insert(studentIds.map((id) => ({ homework_id: saved.id, student_id: id, school_id: schoolId })));
    if (error) {
      await supabase.from("homework").delete().eq("id", saved.id); // don't leave it set for the whole class
      throw error;
    }
  }
  return { ...saved, students: studentIds.map((student_id) => ({ student_id })) };
}

export async function deleteHomework(id) {
  must(await supabase.from("homework").delete().eq("id", id));
}

// One child's homework (for their parents, and staff who can see them).
export async function childHomework(studentId) {
  return must(await supabase.rpc("child_homework", { student: studentId }));
}

// ---------------------------------------------------- datesheet & syllabus ---

// The exam schedule the signed-in staff member can see this session.
export async function listDatesheet(schoolId, sessionId) {
  return must(
    await supabase
      .from("datesheets")
      .select("*")
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .order("exam_date", { ascending: true })
      .limit(500)
  );
}

// Adds one exam to the schedule for a class (section null = every section).
export async function addDatesheetEntry(schoolId, sessionId, { klass, section, exam_name, subject, exam_date, start_time, notes }) {
  return must(
    await supabase
      .from("datesheets")
      .insert({
        school_id: schoolId,
        session_id: sessionId,
        class: klass,
        section: section || null,
        exam_name: exam_name.trim(),
        subject: subject.trim(),
        exam_date,
        start_time: start_time?.trim() || null,
        notes: notes?.trim() || null,
      })
      .select()
      .single()
  );
}

export async function deleteDatesheetEntry(id) {
  must(await supabase.from("datesheets").delete().eq("id", id));
}

// One child's exam schedule (for their parents, and staff who can see them).
export async function childDatesheet(studentId) {
  return must(await supabase.rpc("child_datesheet", { student: studentId }));
}

// ------------------------------------------------------------ timetable ---

// Every slot the signed-in staff member can see this session (their classes,
// plus any slot naming them as the teacher). Filtered to a class client-side,
// the same way as the datesheet.
export async function listTimetable(schoolId, sessionId) {
  return must(
    await supabase.from("timetable_slots").select("*").eq("school_id", schoolId).eq("session_id", sessionId).order("day_of_week").order("period_no")
  );
}

// Sets (or clears, when subject is empty) one period for a class or section.
// `section` is always a real string here (possibly "" for a school that
// doesn't split sections), never null — the unique constraint and this
// upsert's conflict target only work when it's never null (Postgres never
// treats two NULLs as conflicting, so a null section would insert a fresh
// duplicate row on every save instead of updating the existing one).
export async function saveTimetableSlot(schoolId, sessionId, { klass, section, day_of_week, period_no, subject, teacher_email }) {
  if (!subject?.trim()) return deleteTimetableSlot(schoolId, sessionId, { klass, section, day_of_week, period_no });
  return must(
    await supabase
      .from("timetable_slots")
      .upsert(
        {
          school_id: schoolId,
          session_id: sessionId,
          class: klass,
          section: section ?? "",
          day_of_week,
          period_no,
          subject: subject.trim(),
          teacher_email: teacher_email || null,
        },
        { onConflict: "school_id,session_id,class,section,day_of_week,period_no" }
      )
      .select()
      .single()
  );
}

export async function deleteTimetableSlot(schoolId, sessionId, { klass, section, day_of_week, period_no }) {
  must(
    await supabase
      .from("timetable_slots")
      .delete()
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .eq("class", klass)
      .eq("day_of_week", day_of_week)
      .eq("period_no", period_no)
      .eq("section", section ?? "")
  );
  return null;
}

// One child's weekly timetable (for their parents, and staff who can see them).
export async function childTimetable(studentId) {
  return must(await supabase.rpc("child_timetable", { student: studentId }));
}

// The syllabus entries the signed-in staff member can see this session.
export async function listSyllabus(schoolId, sessionId) {
  return must(
    await supabase
      .from("syllabus")
      .select("*")
      .eq("school_id", schoolId)
      .eq("session_id", sessionId)
      .order("created_at", { ascending: false })
      .limit(500)
  );
}

// Sets one unit of a subject's syllabus for a class (section null = every
// section).
export async function addSyllabusEntry(schoolId, sessionId, { klass, section, subject, unit, chapter, body }) {
  return must(
    await supabase
      .from("syllabus")
      .insert({
        school_id: schoolId,
        session_id: sessionId,
        class: klass,
        section: section || null,
        subject: subject.trim(),
        unit: unit?.trim() || null,
        chapter: chapter?.trim() || null,
        body: body.trim(),
      })
      .select()
      .single()
  );
}

export async function deleteSyllabusEntry(id) {
  must(await supabase.from("syllabus").delete().eq("id", id));
}

// One child's syllabus (for their parents, and staff who can see them).
export async function childSyllabus(studentId) {
  return must(await supabase.rpc("child_syllabus", { student: studentId }));
}

// ----------------------------------------------------------- attendance ---

// Marks already saved for a day (the caller's students only).
export async function monthlyAttendance(sessionId, month) {
  const [year, m] = month.split("-").map(Number);
  const next = new Date(Date.UTC(year, m, 1)).toISOString().slice(0, 10);
  return all(() => supabase.from("attendance").select("student_id,day,status").eq("session_id", sessionId)
    .gte("day", month + "-01").lt("day", next).order("day").order("student_id"));
}

export async function loadAttendance(sessionId, day) {
  return all(() => supabase.from("attendance").select("student_id, status, marked_by, marked_at").eq("session_id", sessionId).eq("day", day));
}

// rows: [{ student_id, status }]; replaces any earlier mark for the day.
export async function saveAttendance(schoolId, sessionId, day, rows) {
  if (!rows.length) return;
  must(
    await supabase
      .from("attendance")
      .upsert(rows.map((r) => ({ ...r, day, school_id: schoolId, session_id: sessionId })), { onConflict: "student_id,day" })
  );
}

// Students with an approved leave request covering the day.
export async function leaveOn(sessionId, day) {
  return (must(await supabase.rpc("leave_on", { session: sessionId, p_day: day })) ?? []).map((r) => r.student_id);
}

// Owners/admins: each class's marks for the day.
export async function attendanceOverview(sessionId, day) {
  return must(await supabase.rpc("attendance_overview", { session: sessionId, p_day: day }));
}

// One student's marks for the month containing `day`.
// Same student and day asked twice at once (header and details): one request.
const monthAsk = new Map();
export function attendanceMonth(studentId, day) {
  const key = `${studentId}:${day}`;
  if (!monthAsk.has(key)) {
    const request = attendanceMonthFresh(studentId, day);
    monthAsk.set(key, request);
    const clear = () => {
      if (monthAsk.get(key) === request) monthAsk.delete(key);
    };
    request.catch(clear);
    setTimeout(clear, 15000);
  }
  return monthAsk.get(key);
}

async function attendanceMonthFresh(studentId, day) {
  return must(await supabase.rpc("attendance_month", { student: studentId, month: day }));
}

// Parent login with mobile + password. Parents who set their own password
// sign in with it directly. Otherwise it's a one-time login code from the
// school (parentLoginCodes), checked by the parent-password-login function,
// which locks a number after 5 wrong tries and hands back a one-time key to
// sign in with. Throws Error("wrong" | "locked" | "custom" | "error").
export async function parentPasswordLogin(ten, password) {
  const phone = toIndian(ten);
  const direct = await supabase.auth.signInWithPassword({ phone, password });
  if (!direct.error) return;
  const { data, error } = await supabase.functions.invoke("parent-password-login", { body: { phone, password } });
  if (error || !data) throw new Error("error");
  if (data.result !== "ok") throw new Error(data.result);
  const { error: e } = await supabase.auth.signInWithPassword({ phone: data.phone, password: data.key });
  if (e) throw new Error("error");
}

// Whether the signed-in parent has chosen their own password yet.
export async function parentHasOwnPassword() {
  const { data } = await supabase.auth.getUser();
  return data?.user?.user_metadata?.custom_password === true;
}

// A parent chooses their own password (after which login codes from the
// school stop working for them).
export async function setParentPassword(password) {
  const { error } = await supabase.auth.updateUser({ password, data: { custom_password: true } });
  if (error) throw error;
}

// ---------------------------------------------------------- noticeboard ---

// The school's notices, pinned first then newest. Staff see all of them;
// parents only those meant for them (the database decides).
export async function listNotices(schoolId) {
  return must(
    await supabase
      .from("notices")
      .select("*")
      .eq("school_id", schoolId)
      .order("pinned", { ascending: false })
      .order("created_at", { ascending: false })
      .limit(100)
  );
}

export async function postNotice(schoolId, { title, body, for_parents, event_on = null, image_path = null, category = null, letterhead = false, signed_by = null }) {
  const saved = must(
    await supabase
      .from("notices")
      .insert({ school_id: schoolId, title: title.trim(), body: body.trim(), for_parents, letterhead, signed_by: letterhead ? signed_by?.trim() || "Principal" : null, event_on: event_on || null, image_path, category: category || null })
      .select()
      .single()
  );
  announceNotice(saved.id); // notify the school, without waiting
  return saved;
}

// A notice's picture: at most 1600 px on the long side, WebP (JPEG where
// WebP can't be made), in the school's folder. Returns its path.
const NOTICE_IMAGES = "notice-images";
export async function uploadNoticeImage(schoolId, file) {
  if (!file.type.startsWith("image/")) throw new Error("not-an-image");
  const bitmap = await createImageBitmap(file, { imageOrientation: "from-image" }).catch(() => createImageBitmap(file));
  const scale = Math.min(1, 1600 / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bitmap.width * scale);
  canvas.height = Math.round(bitmap.height * scale);
  canvas.getContext("2d").drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  bitmap.close();
  const encode = (type, q) => new Promise((resolve) => canvas.toBlob(resolve, type, q));
  const webp = await encode("image/webp", 0.8);
  const blob = webp?.type === "image/webp" ? webp : await encode("image/jpeg", 0.82);
  const path = `${schoolId}/${crypto.randomUUID()}.${blob.type === "image/webp" ? "webp" : "jpg"}`;
  const { error } = await supabase.storage.from(NOTICE_IMAGES).upload(path, blob, { contentType: blob.type });
  if (error) throw error;
  return path;
}

// Pictures go 30 days after posting (the notice stays). Staff call this
// once a visit: the database takes the expired ones off their notices and
// the files are deleted here.
export const NOTICE_IMAGE_DAYS = 30;
const tidied = new Set();
export async function clearExpiredNoticeImages(schoolId) {
  if (tidied.has(schoolId)) return;
  tidied.add(schoolId);
  const { data } = await supabase.rpc("take_expired_notice_images", { school: schoolId });
  const paths = (data ?? []).map((r) => (typeof r === "string" ? r : r.take_expired_notice_images)).filter(Boolean);
  if (paths.length) await supabase.storage.from(NOTICE_IMAGES).remove(paths);
}

export async function removeNoticeImage(path) {
  if (path) await supabase.storage.from(NOTICE_IMAGES).remove([path]); // best effort
}

// Links to notice pictures (private bucket), remembered for the session.
const noticeLinks = new Map();
export async function noticeImageUrls(paths) {
  const missing = [...new Set(paths.filter((p) => p && !noticeLinks.has(p)))];
  if (missing.length) {
    const { data } = await supabase.storage.from(NOTICE_IMAGES).createSignedUrls(missing, 60 * 60 * 24);
    (data ?? []).forEach((d) => d.signedUrl && noticeLinks.set(d.path, d.signedUrl));
  }
  return new Map(paths.filter((p) => noticeLinks.has(p)).map((p) => [p, noticeLinks.get(p)]));
}

export async function updateNotice(id, changes) {
  return must(await supabase.from("notices").update(changes).eq("id", id).select().single());
}

export async function deleteNotice(notice) {
  must(await supabase.from("notices").delete().eq("id", notice.id));
  await removeNoticeImage(notice.image_path);
}

// ------------------------------------------------------------- calendar ---

// The school's calendar from a year back to a year ahead. Staff see every
// entry; parents only those meant for them (the database decides).
export async function listCalendar(schoolId) {
  const d = new Date();
  const from = `${d.getFullYear() - 1}-01-01`;
  const to = `${d.getFullYear() + 1}-12-31`;
  return must(
    await supabase
      .from("calendar_events")
      .select("*")
      .eq("school_id", schoolId)
      .gte("starts_on", from)
      .lte("starts_on", to)
      .order("starts_on")
      .limit(1000)
  );
}

const calendarRow = ({ title, kind, starts_on, ends_on, note, for_parents }) => ({
  title: title.trim(),
  kind,
  starts_on,
  ends_on: ends_on && ends_on !== starts_on ? ends_on : null,
  note: (note ?? "").trim(),
  for_parents,
});

export async function addCalendarEvent(schoolId, entry) {
  return must(await supabase.from("calendar_events").insert({ school_id: schoolId, ...calendarRow(entry) }).select().single());
}

export async function updateCalendarEvent(id, entry) {
  return must(await supabase.from("calendar_events").update(calendarRow(entry)).eq("id", id).select().single());
}

export async function deleteCalendarEvent(id) {
  must(await supabase.from("calendar_events").delete().eq("id", id));
}

// ------------------------------------------------------ deleting people ---

// What deleting a student or staff profile would remove (owner only; null
// otherwise). kind: "students" | "employees".
export async function deletePreview(kind, id) {
  return must(await supabase.rpc("delete_preview", { p_kind: kind === "students" ? "student" : "employee", p_id: id }));
}

// Deletes the profile for good (owner only), and its photo. Throws with
// .hint "has-payments" (students with receipts), "is-self" or "is-owner".
export async function deletePerson(kind, person) {
  const { error } = await supabase.rpc(kind === "students" ? "delete_student" : "delete_employee", { p_id: person.id });
  if (error) throw error;
  if (person.photo_path) await supabase.storage.from(BUCKET).remove([person.photo_path]); // best effort
}

// A student who has left: kept with every record, off the lists.
// onDate: the day they left, if it wasn't today.
export async function markStudentLeft(id, sessionId, onDate = null) {
  const today = onDate ?? new Date().toISOString().slice(0, 10);
  must(await supabase.from("students").update({ status: "left", left_on: today }).eq("id", id));
  if (sessionId) must(await supabase.from("student_enrolments").update({ status: "left" }).eq("student_id", id).eq("session_id", sessionId));
  return { status: "left", left_as_of: today };
}

// ---------------------------------------------------------- AI insights ---

// The latest saved analysis for a section, and how many were run this
// month (owners and admins).
export async function latestInsight(schoolId, section = "fees") {
  const monthStart = new Date();
  monthStart.setUTCDate(1);
  monthStart.setUTCHours(0, 0, 0, 0);
  const [latest, month] = await Promise.all([
    supabase.from("ai_insights").select("*").eq("school_id", schoolId).eq("section", section).order("created_at", { ascending: false }).limit(1),
    supabase.from("ai_insights").select("id", { count: "exact", head: true }).eq("school_id", schoolId).eq("section", section).gte("created_at", monthStart.toISOString()),
  ]);
  if (latest.error) throw latest.error;
  return { insight: latest.data?.[0] ?? null, used: month.count ?? 0 };
}

// The daily refresh (Premium): a new analysis, or the last one if it's
// from the last day. Throws { code } on "premium", "limit", "busy" or
// "ai_failed".
export async function runInsight(schoolId, section = "fees") {
  const { data, error } = await supabase.functions.invoke("ai-insights", { body: { school_id: schoolId, section } });
  if (error) {
    const body = await error.context?.json?.().catch(() => null);
    const e = new Error(body?.error || "ai_failed");
    e.code = body?.error || "ai_failed";
    throw e;
  }
  return data;
}

// ------------------------------------------------------- the assistant ---

// One question to Demi, the assistant (Premium; staff and parents).
// Demi's voice: one line as an MP3 (Blob), said in a mood
// (pleased | concerned | sorry). Throws when the voice is off or the
// month's free allowance is used up; the caller uses the device voice.
export async function assistantVoice(schoolId, text, mood = "") {
  const { data, error } = await supabase.functions.invoke("voice", { body: { school_id: schoolId, text, mood, voice: "demi" } });
  if (error || !(data instanceof Blob) || !data.size) throw error || new Error("voice");
  return data;
}

// body: { message, history, page, facts, name, pages, forms, cards, card },
// and student_id from a parent: the child they have open. Returns { say, mood,
// action: { type, target } }, with student_id: the child the answer is about. Throws { code } like runInsight.
export async function askConcierge(schoolId, body) {
  const { data, error } = await supabase.functions.invoke("concierge", { body: { school_id: schoolId, ...body } });
  if (error) {
    const reply = await error.context?.json?.().catch(() => null);
    const e = new Error(reply?.error || "ai_failed");
    e.code = reply?.error || "ai_failed";
    throw e;
  }
  return data;
}

// ------------------------------------------------------------- admissions ---
// A child's way in: enquiry, registered, admitted (or lost). See AdmissionsPage.

export async function listAdmissions(schoolId) {
  return all(() => supabase.from("admissions").select("*").eq("school_id", schoolId).order("created_at", { ascending: false }).order("id"));
}

export async function addEnquiry(schoolId, fields) {
  return must(await supabase.from("admissions").insert({ ...fields, school_id: schoolId }).select().single());
}

export async function updateAdmission(id, fields) {
  return must(await supabase.from("admissions").update(fields).eq("id", id).select().single());
}

// Gives it a registration number and, with a fee, a receipt number.
export async function registerAdmission(id, { fee = 0, method = null, reference = null, paid_on = null }) {
  return must(await supabase.rpc("register_admission", { p_id: id, p_fee: fee, p_method: method, p_reference: reference, p_paid_on: paid_on }));
}

// Once the student exists (same id): marks it admitted, and turns a fee the
// school counts towards fees into a payment.
export async function finishAdmission(id) {
  return must(await supabase.rpc("finish_admission", { p_id: id }));
}

export async function admissionStudentExists(id) {
  return Boolean(must(await supabase.from("students").select("id").eq("id", id).maybeSingle()));
}

// Takes its documents too: nobody admitted, so nothing else needs them.
export async function deleteAdmission(a) {
  const paths = [a.aadhaar_doc_path, a.birth_cert_path, a.transfer_cert_path].filter(Boolean);
  if (paths.length) await supabase.storage.from(STUDENT_DOCS_BUCKET).remove(paths);
  must(await supabase.from("admissions").delete().eq("id", a.id));
}

export async function saveAdmissionSettings(schoolId, { mode, fee, test }) {
  return must(await supabase.rpc("set_admission_settings", { p_school: schoolId, p_mode: mode, p_fee: fee, p_test: test }));
}

// seats: { grade code: number or "" }
export async function saveGradeSeats(schoolId, seats) {
  must(await supabase.rpc("set_grade_seats", { p_school: schoolId, p_seats: seats }));
}

// How many active students each class has in a session, for "seats left".
export async function seatsTaken(sessionId) {
  const rows = await all(() => supabase.from("student_enrolments").select("class, student_id, student:students!inner(status)").eq("session_id", sessionId).eq("student.status", "active").order("student_id"));
  const taken = new Map();
  for (const r of rows) taken.set(r.class, (taken.get(r.class) ?? 0) + 1);
  return taken;
}

// Open enquiries and registrations with a follow-up due, for Home.
export async function admissionFollowUpsDue(schoolId, today) {
  const { count, error } = await supabase.from("admissions").select("id", { count: "exact", head: true }).eq("school_id", schoolId).in("stage", ["enquiry", "registered"]).lte("follow_up", today);
  if (error) throw error;
  return count ?? 0;
}

// ------------------------------------------------------------ certificates ---
// A student's certificates, newest first. See CertificatesTab.

export async function listCertificates(studentId) {
  return must(await supabase.from("student_certificates").select("*").eq("student_id", studentId).order("created_at", { ascending: false }));
}

// The whole school's register, newest first.
export async function listSchoolCertificates(schoolId) {
  return all(() => supabase.from("student_certificates").select("*").eq("school_id", schoolId).order("created_at", { ascending: false }).order("id"));
}

// Gives it the next serial number. A no dues certificate is refused while
// anything is due.
export async function issueCertificate(studentId, kind, details, issuedOn) {
  return must(await supabase.rpc("issue_certificate", { p_student: studentId, p_kind: kind, p_details: details, p_issued_on: issuedOn }));
}

export async function cancelCertificate(id, reason) {
  return must(await supabase.rpc("cancel_certificate", { p_id: id, p_reason: reason }));
}

// Days marked for a student in a session, and how many of them present.
export async function attendanceTotals(studentId, sessionId) {
  const rows = await all(() => supabase.from("attendance").select("status, day").eq("student_id", studentId).eq("session_id", sessionId).order("day"));
  return { working: rows.length, present: rows.filter((r) => r.status === "present" || r.status === "late").length };
}

// What a student still owed from before this session (their old fee system,
// or last year), as one due per fee type, payable now. Setting it again for
// the same fee type replaces the amount.
// dueDate: the session's first day, so a payment clears it before this year's months.
export async function setEarlierPending(schoolId, sessionId, studentId, headId, amount, label, dueDate) {
  return must(
    await supabase
      .from("fee_invoices")
      .upsert(
        { school_id: schoolId, session_id: sessionId, student_id: studentId, head_id: headId, period: "opening", label, amount, due_date: dueDate || new Date().toISOString().slice(0, 10) },
        { onConflict: "student_id,session_id,head_id,period" }
      )
      .select()
      .single()
  );
}

// A one-off charge on one student (a lost ID card, a trip). It goes under
// a "Miscellaneous" fee type the database makes the first time.
export async function addMiscCharge(studentId, sessionId, amount, label) {
  return must(await supabase.rpc("add_misc_charge", { p_student: studentId, p_session: sessionId, p_amount: Number(amount), p_label: label.trim() }));
}

// Takes back a charge nothing has been paid against.
export async function removeDue(invoiceId) {
  must(await supabase.from("fee_invoices").delete().eq("id", invoiceId));
}

// ------------------------------------------------------- staff check-in ---

// Is check-in on for this school, and today's check-in/out for me.
export async function checkinToday(schoolId) {
  return must(await supabase.rpc("checkin_today", { p_school: schoolId }));
}

// action "in" or "out", from where the phone is. The database checks the
// distance; errors come back as their message (off, rough, too-far,
// already-in, not-in) with the metres in `details`.
export async function staffCheck(schoolId, action, { lat, lng, accuracy }) {
  return must(await supabase.rpc("staff_check", { p_school: schoolId, p_action: action, p_lat: lat, p_lng: lng, p_accuracy: accuracy }));
}

// Everyone who signs in (not owners) with their check-ins from..to (dates).
export async function checkinRegister(schoolId, from, to) {
  return must(await supabase.rpc("staff_checkin_register", { p_school: schoolId, p_from: from, p_to: to })) ?? [];
}

export async function setCheckinSettings(schoolId, { enabled, radius, lateAfter }) {
  must(await supabase.rpc("set_checkin_settings", { p_school: schoolId, p_enabled: enabled, p_radius: radius, p_late_after: lateAfter || null }));
}

export async function checkinSettings(schoolId) {
  return must(await supabase.from("schools").select("checkin_enabled, checkin_radius_m, checkin_late_after, lat, lng").eq("id", schoolId).single());
}

// ------------------------------------------------- Home's own cards ---

// One row for each day a student was marked absent.
export async function absencesSince(sessionId, from) {
  return all(() => supabase.from("attendance").select("student_id, day").eq("session_id", sessionId).eq("status", "absent").gte("day", from).order("day").order("student_id"));
}

// How many marks there are between two days, and how many of them are away.
export async function attendanceShare(sessionId, from, to) {
  const count = async (statuses) => {
    let q = supabase.from("attendance").select("student_id", { count: "exact", head: true }).eq("session_id", sessionId).gte("day", from).lte("day", to);
    if (statuses) q = q.in("status", statuses);
    const { count: n, error } = await q;
    if (error) throw error;
    return n ?? 0;
  };
  const [marked, away] = await Promise.all([count(), count(["absent", "leave"])]);
  return { marked, away };
}

export async function latestPaymentRows(schoolId) {
  return must(
    await supabase
      .from("fee_payments")
      .select("id, amount, student:students(name)")
      .eq("school_id", schoolId)
      .eq("status", "success")
      .order("created_at", { ascending: false })
      .limit(4)
  );
}

export async function childRequests(studentId) {
  return must(await supabase.from("parent_requests").select("id, kind, subject, status, created_at").eq("student_id", studentId).order("created_at", { ascending: false }).limit(10));
}

export async function familyDues(studentIds) {
  return all(() => supabase.from("fee_invoice_balances").select("id, student_id, balance, due_date").in("student_id", studentIds).gt("balance", 0.009).order("id"));
}

export async function upcomingDues(sessionId, after, until) {
  return all(() => supabase.from("fee_invoice_balances").select("id, student_id, balance, due_date").eq("session_id", sessionId).gt("balance", 0.009).gt("due_date", after).lte("due_date", until).order("id"));
}

export async function cancelledPaymentRows(schoolId, since) {
  return must(await supabase.from("fee_payments").select("id, amount, cancel_reason, student:students(name)").eq("school_id", schoolId).eq("status", "cancelled").gte("cancelled_at", since).order("cancelled_at", { ascending: false }));
}

export async function concessionRows(sessionId) {
  return all(() => supabase.from("fee_invoices").select("id, student_id, concession, head:fee_heads(name)").eq("session_id", sessionId).gt("concession", 0).order("id"));
}

export async function childReceipts(studentId) {
  return must(await supabase.from("fee_payments").select("id, amount, paid_on").eq("student_id", studentId).eq("status", "success").order("paid_on", { ascending: false }).order("created_at", { ascending: false }).limit(6));
}

export async function childBusRow(studentId) {
  return must(await supabase.rpc("child_bus", { p_student: studentId }))?.[0] ?? null;
}

export async function mySchools() {
  return must(await supabase.rpc("my_schools_overview")) ?? [];
}

export async function syllabusProgress(sessionId) {
  return must(await supabase.rpc("syllabus_progress", { p_session: sessionId })) ?? [];
}

// Marks a unit done (or not); gives back the day, or null.
export async function setSyllabusDone(id, done) {
  return must(await supabase.rpc("set_syllabus_done", { p_id: id, p_done: done }));
}

// ------------------------------------------------- homework handed in ---

export async function listHandIns(homeworkIds) {
  if (!homeworkIds.length) return [];
  const out = [];
  for (let i = 0; i < homeworkIds.length; i += 100) {
    const some = homeworkIds.slice(i, i + 100);
    out.push(...(await all(() => supabase.from("homework_handins").select("homework_id, student_id, late").in("homework_id", some).order("homework_id").order("student_id"))));
  }
  return out;
}

// state: "in", "late", or null for not yet.
export async function setHandIn(schoolId, homeworkId, studentId, state, me) {
  if (!state) return must(await supabase.from("homework_handins").delete().eq("homework_id", homeworkId).eq("student_id", studentId));
  return must(
    await supabase
      .from("homework_handins")
      .upsert({ school_id: schoolId, homework_id: homeworkId, student_id: studentId, late: state === "late", marked_by: me.toLowerCase() }, { onConflict: "homework_id,student_id" })
  );
}

// ------------------------------------------------------- achievements ---

export async function listAwards({ schoolId, studentId, since }) {
  let q = supabase.from("student_achievements").select("*").order("won_on", { ascending: false }).order("created_at", { ascending: false }).limit(500);
  if (schoolId) q = q.eq("school_id", schoolId);
  if (studentId) q = q.eq("student_id", studentId);
  if (since) q = q.gte("won_on", since);
  return must(await q);
}

export async function addAward(schoolId, studentId, { title, category, won_on }) {
  return must(await supabase.from("student_achievements").insert({ school_id: schoolId, student_id: studentId, title: title.trim(), category, won_on }).select().single());
}

export async function deleteAward(id) {
  must(await supabase.from("student_achievements").delete().eq("id", id));
}

// ----------------------------------------------------------- visitors ---

// Everyone since a time, and anyone still signed in from before it.
export async function listVisitors(schoolId, since) {
  return must(await supabase.from("visitors").select("*").eq("school_id", schoolId).or(`in_at.gte.${since},out_at.is.null`).order("in_at", { ascending: false }).limit(500));
}

export async function addVisitor(schoolId, { name, phone, purpose, meeting }) {
  return must(await supabase.from("visitors").insert({ school_id: schoolId, name: name.trim(), phone: phone.trim() || null, purpose, meeting: meeting.trim() || null }).select().single());
}

export async function signOutVisitor(id) {
  return must(await supabase.from("visitors").update({ out_at: new Date().toISOString() }).eq("id", id).select().single());
}

export async function deleteVisitor(id) {
  must(await supabase.from("visitors").delete().eq("id", id));
}
