// Every screen and how to get there, for the top bar's panels, the More sheet
// (phones) and the common search. Pages have no tabs of their own: these are
// the way to each screen.

// A screen that's a tab: [page, tab]. Anything else here is a page of its own,
// opening on its first tab.
export const SCREEN_AT = {
  academics: ["homework"],
  planner: ["calendar"],
  attendance: ["homework", "attendance"],
  homework: ["homework", "homework"],
  syllabus: ["homework", "syllabus"],
  marks: ["homework", "results"],
  collection: ["fees", "collection"],
  "class-report": ["fees", "class"],
  "dues-report": ["fees", "dues"],
  structure: ["fees", "structure"],
  "payment-log": ["fees", "log"],
  calendar: ["calendar", "calendar"],
  datesheet: ["calendar", "datesheet"],
  timetable: ["calendar", "timetable"],
  notices: ["calendar", "notices"],
  access: ["employees", "access"],
  people: ["employees", "people"],
  "org-chart": ["employees", "people"],
  "staff-attendance": ["employees", "checkins"],
  unread: ["requests", "unread"],
  "open-requests": ["requests", "requests"],
};

// The top bar section a page lights up
export const SECTION_OF = { homework: "academics", calendar: "planner", admissions: "office", certificates: "office", visitors: "office", "ai-employee": "employees" };

// section: which top bar section it's under, for the More sheet's groups
// computerOnly: an owner or admin on a phone, without the reports and fee
// structure (App.jsx)
// seesX: role permissions for each area (data/permissions.js); left out,
// they follow the role as before.
export function listScreens({ isAdmin, isOwner, leads, classroom = true, seesAttendance, canWrite, reviewsResults = false, computerOnly = false, pendingCount = 0, chatCount = 0, seesFees = isAdmin, seesAdmissions = leads, seesCertificates = isAdmin, seesTransport = isAdmin, seesStaff = leads, seesNotices = true, editsFees = false, structureCount = 0, employee = null }) {
  // classroom: parent chats and classroom screens (homework, syllabus,
  // datesheet, timetable); not for accountants or academic heads.
  // reviewsResults: every class's results, read-only (ResultsReview).
  // employee: the AI staff, for the people who run the school.
  return [
    { key: "home", label: "Home", icon: "home", words: "dashboard" },
    { key: "students", label: "Students", icon: "scholar", words: "active inactive" },
    ...(classroom ? [{ key: "requests", label: "Inbox", icon: "plane", words: "messages parents chat" }] : []),
    ...(seesAdmissions ? [{ key: "admissions", label: "Admissions", icon: "newAdmission", section: "office", words: "enquiry enquiries registration register new applicant" }] : []),
    ...(seesAdmissions ? [{ key: "visitors", label: "Visitors", icon: "idcard", section: "office", words: "front desk register gate sign in" }] : []),
    ...(seesCertificates ? [{ key: "certificates", label: "Certificates", icon: "certificate", section: "office", words: "bona fide slc tc transfer leaving no dues character fee paid date of birth register" }] : []),
    ...(seesFees
      ? [
          { key: "fees", label: "Fees", icon: "rupee", section: "fees", words: "dues overdue pending overview" },
          ...(computerOnly
            ? []
            : [
                { key: "collection", label: "Collection report", icon: "chart", section: "fees", words: "fee collected payments modes cash" },
                { key: "class-report", label: "Class-wise report", icon: "table", section: "fees", words: "fee dues concession collected" },
                { key: "dues-report", label: "Month-wise dues", icon: "file", section: "fees", words: "fee dues pending defaulters month tuition transport download list father contact" },
              ]),
        ]
      : []),
    // Fee structure: the owner, and admins who can edit fees (their changes
    // wait for the owner). count: changes waiting for the owner.
    ...((isOwner || editsFees) && !computerOnly
      ? [{ key: "structure", label: "Fee structure", icon: "settings", section: "fees", words: "heads plans approval", count: isOwner ? structureCount : 0 }]
      : []),
    ...(isOwner && !computerOnly
      ? [
          { key: "payment-log", label: "Payment log", icon: "file", section: "fees", words: "audit who collected cancelled device ip receipt history" },
        ]
      : []),
    ...(seesAttendance ? [{ key: "attendance", label: "Attendance", icon: "register", section: "academics", words: "register present absent" }] : []),
    ...(classroom
      ? [
          { key: "homework", label: "Homework", icon: "book", section: "academics" },
          { key: "syllabus", label: "Syllabus", icon: "academics", section: "academics" },
        ]
      : []),
    ...(canWrite || reviewsResults ? [{ key: "marks", label: "Results", icon: "chart", section: "academics", words: "marks exam test" }] : []),
    { key: "calendar", label: "Calendar", icon: "calendar", section: "planner", words: "planner holidays events" },
    ...(classroom
      ? [
          { key: "datesheet", label: "Datesheet", icon: "exam", section: "planner", words: "planner exams" },
          { key: "timetable", label: "Timetable", icon: "table", section: "planner", words: "planner periods schedule" },
        ]
      : []),
    ...(seesNotices ? [{ key: "notices", label: "Notices", icon: "notice", section: "planner", words: "noticeboard circulars news achievements wins awards" }] : []),
    ...(classroom
      ? [
          { key: "unread", label: "Unread", icon: "mail", section: "requests", words: "messages" },
          { key: "open-requests", label: "Requests", icon: "plane", section: "requests", words: "leave parents" },
        ]
      : []),
    ...(seesStaff ? [{ key: "employees", label: "Staff", icon: "teacher", section: "school", words: "teachers employees" }] : []),
    ...(seesStaff ? [{ key: "staff-attendance", label: "Staff attendance", icon: "register", section: "school", words: "check in check out late present teachers staff" }] : []),
    ...(seesStaff ? [{ key: "org-chart", label: "Org chart", icon: "users", section: "school", words: "staff hierarchy" }] : []),
    ...(isOwner ? [{ key: "access", label: "App access", icon: "lock", section: "school", words: "staff login invite", count: pendingCount }] : []),
    ...(employee ? [{ key: "ai-employee", label: "AI staff", icon: "users", section: "school", words: "ai staff employee hire receptionist accountant hr reminders approve whatsapp automations automatic", count: chatCount }] : []),
    ...(seesTransport ? [{ key: "transport", label: "Transport", icon: "bus", section: "school", words: "bus routes map stops" }] : []),
  ];
}

export const SECTION_LABEL = { students: "Students", office: "Office", academics: "Academics", fees: "Fees", planner: "Planner", requests: "Inbox", school: "School" };
