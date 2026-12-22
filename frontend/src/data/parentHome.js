export async function familyGrades(kids, listGrades) {
  const schools = [...new Set(kids.map((k) => k.school_id))];
  const grades = new Map(await Promise.all(schools.map(async (id) => {
    const rows = await listGrades(id).catch(() => []);
    return [id, new Map(rows.map((g) => [g.code, g.label]))];
  })));
  return kids.map((kid) => ({
    ...kid,
    gradeLabel: grades.get(kid.school_id).get(kid.class) ?? (/^[0-9]+$/.test(kid.class) ? `Grade ${kid.class}` : kid.class),
  }));
}

export function parentDestination({ thread, notice, go, child }, kids) {
  const id = thread || child;
  if (id && !kids.some((k) => k.id === id)) return null;
  const tab = thread || go === "requests" || go === "messages" ? "inbox" : notice ? "notices" : go === "timetable" ? "datesheet" : go;
  return ["home", "fees", "results", "homework", "datesheet", "inbox", "attendance", "calendar", "notices", "profile"].includes(tab) ? { id, tab } : null;
}

export function parentAgenda(today, homework, exams, upcoming) {
  return [
    ...homework.filter((h) => h.due_date >= today).map((h) => ({
      date: h.due_date, title: h.subject?.trim() || "Assignment", label: "Homework due", tab: "homework",
    })),
    ...exams.filter((e) => e.exam_date >= today).map((e) => ({
      date: e.exam_date, title: e.subject || "Exam", label: e.exam_name?.trim() || "Exam", tab: "datesheet",
    })),
    ...upcoming.filter((e) => e.forParents !== false && (e.end || e.start) >= today).map((e) => ({
      date: e.start < today ? today : e.start, title: e.title, label: e.kind || "Event", tab: e.source === "notice" ? "notices" : "calendar",
    })),
  ].sort((a, b) => a.date.localeCompare(b.date) || a.title.localeCompare(b.title));
}

export function attendanceRate(days) {
  if (!days?.length) return null;
  const present = days.filter((d) => d.status === "late" || d.status === "present").length;
  return Math.round(100 * present / days.length);
}

export function parentMessages(items, query, requestsOnly) {
  const term = query.trim().toLowerCase();
  if (!term && !requestsOnly) return items;
  return items?.filter((row) => (!requestsOnly || row.type === "request") &&
    (!term || ["author_name", "subject", "body", "kind", "status", "certificate_type", "response"]
      .some((field) => String(row[field] ?? "").toLowerCase().includes(term))));
}
