// The AI staff's words: the seven roles and their jobs. Who can be hired, the
// prices and who each job is for are decided in the database
// (supabase/migrations/20261231090000_ai_staff.sql); the app has the same
// words in mobile/lib/data/ai_employee.dart.
const n = (x) => Number(x).toLocaleString("en-IN");
const some = (x, one, many) => `${n(x)} ${Number(x) === 1 ? one : many}`;
const s = (one, many) => (j) => some(j.count, one, many);
const families = (c) => some(c, "family", "families");

export const aiName = (school) => school.ai_name || "AI staff";
export const monthly = (price) => `₹${n(price)}/month`;

// does: their two jobs, as the hiring list says them
export const AI_ROLES = {
  receptionist: { title: "Receptionist", pic: "woman", does: ["Asks why a child is away", "Signs out forgotten visitors"] },
  accountant: { title: "Accountant", pic: "rupee", does: ["Reminds about overdue fees", "Says when fees are due soon"] },
  hr: { title: "HR manager", pic: "staff-checkin", does: ["Notices who hasn’t checked in", "Wishes staff on their birthday"] },
  admissions: { title: "Admissions officer", pic: "admission", does: ["Follows up enquiries on WhatsApp", "Welcomes new families"] },
  academic: { title: "Academic coordinator", pic: "books", does: ["Chases unmarked attendance", "Chases missing homework"] },
  exam: { title: "Exam coordinator", pic: "datesheet", does: ["Reminds families before exams", "Chases marks not entered"] },
  relations: { title: "Parent relations officer", pic: "speech-balloon", does: ["Wishes children on their birthday", "Chases replies parents wait for"] },
};

const thanks = (school) => `\n\nThank you,\n${school}`;
export const AI_JOBS = {
  absent: {
    title: "Ask why they’re away",
    pic: "speech-balloon",
    line: s("child is absent with no word from home", "children are absent with no word from home"),
    done: (c) => `Asked ${families(c)} about an absence`,
    body: (school) => `Dear parent, your child was marked absent today. Please reply here with the reason, so we can note it.${thanks(school)}`,
  },
  visitors: {
    title: "Sign out visitors",
    pic: "id-card",
    line: s("visitor never signed out", "visitors never signed out"),
    done: (c) => `Signed out ${some(c, "visitor", "visitors")}`,
  },
  fees: {
    title: "Overdue fees",
    pic: "rupee",
    line: (j) => `${some(j.count, "student", "students")} · ₹${n(j.rupees)}`,
    done: (c) => `Fee reminder to ${families(c)}`,
    body: (school) => `Dear parent, a gentle reminder that some school fees are overdue. You can see the amount and pay under Fees in the app. If you have already paid, please ignore this message.${thanks(school)}`,
  },
  due: {
    title: "Fees due soon",
    pic: "calendar",
    line: (j) => `${some(j.count, "student", "students")} in the next 5 days · ₹${n(j.rupees)}`,
    done: (c) => `Told ${families(c)} fees are due soon`,
    body: (school) => `Dear parent, the next school fee is due in a few days. You can see the amount and pay under Fees in the app.${thanks(school)}`,
  },
  checkin: {
    title: "Not checked in",
    pic: "staff-checkin",
    line: s("staff member hasn’t checked in today", "staff haven’t checked in today"),
    done: (c) => `Check-in reminder to ${n(c)} staff`,
  },
  wishes: {
    title: "Staff birthdays",
    pic: "cake",
    line: s("staff birthday today", "staff birthdays today"),
    done: (c) => `Birthday wishes to ${n(c)} staff`,
  },
  enquiries: {
    title: "Enquiries to follow up",
    pic: "telephone",
    line: s("family is waiting to hear from you", "families are waiting to hear from you"),
    done: (c) => `Followed up ${some(c, "enquiry", "enquiries")}`,
    body: (school) => `Hello, this is ${school}. Thank you for asking about admission. Would you like to visit the school, or do you have any questions?`,
  },
  welcome: {
    title: "Welcome new families",
    pic: "backpack",
    line: s("child joined this week", "children joined this week"),
    done: (c) => `Welcomed ${families(c)}`,
    body: (school) => `Dear parent, welcome to ${school}! Attendance, homework and fees are all in this app, and you can write to us here any time.`,
  },
  attendance: {
    title: "Attendance not marked",
    pic: "attendance",
    line: s("class teacher to remind", "class teachers to remind"),
    done: (c) => `Attendance reminder to ${some(c, "teacher", "teachers")}`,
  },
  homework: {
    title: "No homework yet",
    pic: "books",
    line: s("class teacher to remind", "class teachers to remind"),
    done: (c) => `Homework reminder to ${some(c, "teacher", "teachers")}`,
  },
  exams: {
    title: "Exams coming up",
    pic: "datesheet",
    line: s("student has an exam in the next 3 days", "students have an exam in the next 3 days"),
    done: (c) => `Exam reminder to ${families(c)}`,
    body: (school) => `Dear parent, your child has an exam in the next few days. The dates and subjects are in the datesheet in the app. We wish them all the best!${thanks(school)}`,
  },
  marks: {
    title: "Marks not entered",
    pic: "results",
    line: s("class teacher to remind", "class teachers to remind"),
    done: (c) => `Marks reminder to ${some(c, "teacher", "teachers")}`,
  },
  birthdays: {
    title: "Birthday wishes",
    pic: "cake",
    line: s("child’s birthday is today", "children’s birthdays are today"),
    done: (c) => `Birthday wishes to ${families(c)}`,
    body: (school) => `Happy birthday to your child! Everyone at ${school} wishes them a wonderful year ahead.`,
  },
  replies: {
    title: "Parents waiting for a reply",
    pic: "speech-balloon",
    line: s("class teacher to remind", "class teachers to remind"),
    done: (c) => `Reply reminder to ${some(c, "teacher", "teachers")}`,
  },
};

// What the last button says, by who the job reaches
export const approveWords = (kind, count) =>
  ({ parents: `Approve and send to ${n(count)}`, staff: `Approve and notify ${n(count)}`, visitors: `Sign out ${n(count)}`, families: `Mark ${n(count)} as contacted` })[kind];

// What the owner may call them, as the database checks it: 2 to 20 characters,
// no digits or symbols.
export const cleanName = (v) => v.trim().replace(/\s+/g, " ");
export const goodName = (v) => /^[^\p{Cc}\d<>@/:]{2,20}$/u.test(cleanName(v));
