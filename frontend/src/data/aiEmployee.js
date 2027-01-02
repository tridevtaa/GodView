// The AI staff's words: the eight roles and their jobs. Who can be hired, the
// prices and who each job is for are decided in the database
// (supabase/migrations/20261231100000_ai_roles.sql); the app has the same
// words in mobile/lib/data/ai_employee.dart.
const n = (x) => Number(x).toLocaleString("en-IN");
const some = (x, one, many) => `${n(x)} ${Number(x) === 1 ? one : many}`;
const s = (one, many) => (j) => some(j.count, one, many);
const families = (c) => some(c, "family", "families");

export const monthly = (price) => `₹${n(price)}/month`;

// about: the one line under their title. does: their jobs, as their page says
// them. Their portraits are /staff/<role>* (docs/ai-staff-portraits.md); the
// receptionist has Goddess's clips.
export const AI_ROLES = {
  receptionist: {
    title: "Receptionist",
    about: "Looks after parents and visitors",
    does: {
      absent: "Asks why a child is away",
      away: "Lists who to call after 3 days away",
      replies: "Chases replies parents wait for",
      visitors: "Signs out forgotten visitors",
      birthdays: "Wishes children on their birthday",
      report: "Reports how fast parents get an answer",
    },
  },
  accountant: {
    title: "Accountant",
    about: "Gets fees paid on time",
    does: {
      upi: "Checks UPI payments parents report",
      fees: "Reminds about overdue fees",
      owed: "Lists who to call about old dues",
      due: "Says when fees are due soon",
      mail: "Collects statements and bills from email",
      report: "Reports what came in and what is due",
    },
  },
  hr: {
    title: "HR manager",
    about: "Looks after your staff",
    does: {
      cover: "Finds cover when a teacher is away",
      checkin: "Notices who hasn’t checked in",
      details: "Finds gaps in staff records",
      wishes: "Wishes staff on their birthday",
      report: "Reports who comes on time",
    },
  },
  admissions: {
    title: "Admissions officer",
    about: "Turns enquiries into admissions",
    does: {
      enquiries: "Follows up enquiries on WhatsApp",
      tests: "Reminds families before a test",
      forms: "Asks for missing admission papers",
      welcome: "Welcomes new families",
      report: "Reports seats filled and left",
    },
  },
  academic: {
    title: "Academics head",
    about: "Keeps exams and classwork on track",
    does: {
      exams: "Reminds families before exams",
      low: "Warns families below 75% attendance",
      fell: "Spots children whose marks fell",
      marks: "Chases marks not entered",
      attendance: "Chases unmarked attendance",
      homework: "Chases missing homework",
      report: "Reports attendance and homework",
    },
  },
  transport: {
    title: "Transport head",
    about: "Keeps buses and stops in order",
    does: {
      papers: "Warns before bus papers run out",
      stops: "Finds bus children with no stop",
      report: "Reports how full the buses are",
    },
  },
  sales: {
    title: "Sales & canvassing",
    about: "Brings in new families",
    does: {
      calls: "Lists new parents to call",
      canvass: "Follows up your canvassing list",
      winback: "Wins back enquiries that went quiet",
      referrals: "Asks happy parents to recommend you",
      funnel: "Builds your admissions funnel",
      leads: "Reports new positive leads",
    },
  },
  // pic: until there is a portrait
  office: {
    title: "Admin head",
    about: "Keeps the paperwork in order",
    pic: "certificate",
    does: {
      docs: "Finds missing student documents",
      renew: "Warns before school papers run out",
      cbse: "Checks CBSE for new circulars",
      mail: "Reads notices in the school’s email",
      report: "Reports what is still missing",
    },
  },
};

// What they watch rather than get ready: on their page as a report
export const AI_WATCH = {
  report: { pic: "results" },
  funnel: { pic: "results" },
  leads: { pic: "flag" },
  renew: { pic: "certificate" },
  cbse: { pic: "loudspeaker" },
  mail: { pic: "email" },
};

// What Gmail is asked to forward to begin with; braces mean "any of these"
export const MAIL_SEARCH = "{from:gov.in from:nic.in subject:statement}";

export const CALL_RESULTS = { good: "Interested", later: "Later", missed: "No answer", no: "Said no" };
const ALL = ["good", "later", "missed", "no"];

const thanks = (school) => `\n\nThank you,\n${school}`;
export const AI_JOBS = {
  // Calls: someone here phones them. say: the words to start with; good: what
  // a call that went well is called
  calls: {
    title: "New parents to call",
    pic: "telephone",
    line: s("family to call today", "families to call today"),
    done: (c) => `Called ${families(c)}`,
    say: (school) => `Hello, this is ${school}. You asked about admission. Can I answer any questions, or book a visit for you?`,
    results: ALL,
  },
  canvass: {
    title: "Your canvassing list",
    pic: "memo",
    line: s("family to call today", "families to call today"),
    done: (c) => `Called ${families(c)} from your list`,
    say: (school) => `Hello, this is ${school}. Admissions are open for the new session. Are you looking for a school for your child?`,
    results: ALL,
  },
  owed: {
    title: "Old dues to call about",
    pic: "telephone",
    line: (j) => `${families(j.count)} to call · ₹${n(j.rupees)}`,
    done: (c) => `Called ${families(c)} about old dues`,
    say: (school) => `Hello, this is ${school}. Some school fees have been due for over two months. When would it suit you to pay?`,
    results: ALL.slice(0, 3),
    good: "Will pay",
  },
  away: {
    title: "Away for 3 days",
    pic: "telephone",
    line: s("family to call today", "families to call today"),
    done: (c) => `Called ${families(c)} about a long absence`,
    say: (school) => `Hello, this is ${school}. Your child has been away for three days. Is everything all right?`,
    results: ALL.slice(0, 3),
    good: "Spoke to them",
  },
  // Each one decided on its own (AiCheck.jsx)
  upi: {
    title: "UPI payments to check",
    pic: "rupee",
    line: (j) => `${some(j.count, "payment", "payments")} · ₹${n(j.rupees)}`,
    done: (c) => `Checked ${some(c, "UPI payment", "UPI payments")}`,
    by: "decided",
  },
  cover: {
    title: "Lessons without a teacher",
    pic: "teacher",
    line: s("lesson today needs someone", "lessons today need someone"),
    done: (c) => `Found cover for ${some(c, "lesson", "lessons")}`,
  },
  fell: {
    title: "Marks that fell",
    pic: "results",
    line: s("child is down 10 points", "children are down 10 points"),
    done: (c) => `Wrote to ${families(c)} about marks`,
    body: (school) => `Dear parent, your child’s marks came down in the last exam. You can see them under Results in the app. Please talk to them about it, and write to us here if something is making school hard. We will help them catch up.${thanks(school)}`,
  },
  low: {
    title: "Attendance below 75%",
    pic: "attendance",
    line: s("child is below 75%", "children are below 75%"),
    done: (c) => `Attendance warning to ${families(c)}`,
    body: (school) => `Dear parent, your child’s attendance over the last two months is below 75%, which the board asks for in the exam classes. Please help them come every day, and tell us here if something is stopping them.${thanks(school)}`,
  },
  details: {
    title: "Gaps in staff records",
    pic: "id-card",
    line: s("staff member to remind", "staff to remind"),
    done: (c) => `Asked ${n(c)} staff for their details`,
  },
  tests: {
    title: "Tests coming up",
    pic: "pencil",
    line: s("child has a test in the next 2 days", "children have a test in the next 2 days"),
    done: (c) => `Test reminder to ${families(c)}`,
    body: (school) => `Hello, this is ${school}. A reminder that your child’s admission test is in the next two days. Please come 15 minutes early.`,
  },
  forms: {
    title: "Admission papers missing",
    pic: "certificate",
    line: s("registered child has papers missing", "registered children have papers missing"),
    done: (c) => `Asked ${families(c)} for admission papers`,
    body: (school) => `Hello, this is ${school}. To finish your child’s admission we still need some papers, such as the birth certificate or Aadhaar card. Please send or bring a copy.`,
  },
  docs: {
    title: "Student documents missing",
    pic: "certificate",
    line: s("child has documents missing", "children have documents missing"),
    done: (c) => `Asked ${families(c)} for documents`,
    body: (school) => `Dear parent, our records are missing a document for your child, such as the birth certificate or Aadhaar card. Please send a copy to the school office this week.${thanks(school)}`,
  },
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
  papers: {
    title: "Bus papers running out",
    pic: "school-bus",
    line: s("bus has papers ending within 30 days", "buses have papers ending within 30 days"),
    done: (c) => `Told ${some(c, "driver", "drivers")} about bus papers`,
    body: (school) => `Hello, this is ${school}. Some papers for your bus have ended or are about to. Please bring them to the office so we can renew them.`,
  },
  stops: {
    title: "No bus stop yet",
    pic: "house",
    line: s("child takes the bus but has no stop", "children take the bus but have no stop"),
    done: (c) => `Asked ${families(c)} for their bus stop`,
    body: (school) => `Dear parent, your child takes the school bus, but we don’t have their pick-up point yet. Please reply here with the stop nearest your home.${thanks(school)}`,
  },
  winback: {
    title: "Win back old enquiries",
    pic: "telephone",
    line: s("family asked and then went quiet", "families asked and then went quiet"),
    done: (c) => `Wrote again to ${families(c)}`,
    body: (school) => `Hello, this is ${school}. You asked us about admission some time ago. If you are still looking for a school, we would love to show you around. Would a visit this week suit you?`,
  },
  referrals: {
    title: "Ask for recommendations",
    pic: "loudspeaker",
    line: s("happy family to ask", "happy families to ask"),
    done: (c) => `Asked ${families(c)} to recommend the school`,
    body: (school) => `Dear parent, thank you for being part of ${school}. If friends or neighbours are looking for a school for their child, please tell them about us, or share their number here and we will call them.${thanks(school)}`,
  },
};

// Emails dealt with, in the history
const mailDone = (done) => ({ pic: "email", done: () => done, by: "done" });
Object.assign(AI_JOBS, {
  notice: mailDone("Dealt with a notice"),
  statement: mailDone("Dealt with a bank statement"),
  accounts: mailDone("Dealt with an email"),
  other: mailDone("Dealt with an email"),
  chat: { pic: "speech-balloon", done: (c) => `Answered ${families(c)} on WhatsApp`, by: "sent" },
});

// WhatsApp: how long ago, and what became of an answer
export function sinceText(at, now = Date.now()) {
  const min = Math.max(0, Math.floor((now - new Date(at)) / 6e4));
  return min < 1 ? "Just now" : min < 60 ? `${min} min ago` : min < 1440 ? some(Math.floor(min / 60), "hour ago", "hours ago") : some(Math.floor(min / 1440), "day ago", "days ago");
}
export const chatState = (state) => ({ queued: "sending", sending: "sending", sent: "sent", delivered: "delivered", read: "read" })[state] ?? "";
// A reminder in the words WhatsApp approved, as the first person will get it
export const waWords = (words, person) =>
  words
    .replace("{{child}}", person?.name ?? "your child")
    .replace("{{amount}}", n(Math.round(person?.rupees ?? 0)))
    .replace("{{teacher}}", person?.name?.split(" ")[0] ?? "there")
    .replace("{{what}}", person?.sub ?? "");

// What came of a job, once something did
export const cameOf = ({ job, good, rupees }) =>
  !good
    ? ""
    : AI_JOBS[job].results
    ? `${n(good)} ${{ owed: "will pay", away: "spoken to" }[job] ?? "interested"}`
    : ["fees", "due"].includes(job)
      ? `${n(good)} paid since, ₹${n(rupees)}`
      : job === "upi"
        ? `${n(good)} confirmed`
      : ["enquiries", "winback", "forms", "tests"].includes(job)
        ? `${n(good)} registered since`
        : job === "checkin"
          ? `${n(good)} checked in after`
          : `${n(good)} replied`;

// The month in up to three figures: [figure, words]
export const monthFigures = (m) =>
  [
    [m.called, m.called === 1 ? "call made" : "calls made"],
    [m.keen, "interested"],
    [m.done, m.done === 1 ? "task done" : "tasks done"],
    [m.paid, "paid after reminders", "₹"],
    [m.people, m.people === 1 ? "person reached" : "people reached"],
    [m.registered, "registered since"],
    [m.replied, m.replied === 1 ? "parent replied" : "parents replied"],
    [m.arrived, "checked in after"],
  ]
    .filter(([x]) => Number(x) > 0)
    .slice(0, 3)
    .map(([x, words, sign = ""]) => [sign + n(x), words]);

// Which of their clips plays next: any but the one that just did
export const nextClip = (now, count, random = Math.random) => {
  if (count < 2) return 1;
  const pick = 1 + Math.floor(random() * (now ? count - 1 : count));
  return now && pick >= now ? pick + 1 : pick;
};

// What the last button says, by who the job reaches
export const approveWords = (kind, count) =>
  ({ parents: `Approve and send to ${n(count)}`, staff: `Approve and notify ${n(count)}`, visitors: `Sign out ${n(count)}`, families: `Mark ${n(count)} as contacted` })[kind];

// What the owner may call them, as the database checks it: 2 to 20 characters,
// no digits or symbols.
export const cleanName = (v) => v.trim().replace(/\s+/g, " ");
export const goodName = (v) => /^[^\p{Cc}\d<>@/:]{2,20}$/u.test(cleanName(v));

// A canvassing list, pasted (one family on each line) or as a sheet's rows: the
// number wherever it stands, the first words as the name, a class if there is
// one. bad: lines with words but no number; a heading isn't counted.
const PHONE = /^(?:\+?91|0)?([6-9]\d{9})$/;
const CLASS = /^(pre[- ]?(nursery|school|primary)|play[- ]?(group|school|way)?|nursery|nur|l\.?k\.?g\.?|u\.?k\.?g\.?|kg ?[12]?|prep|(class|grade|std)\b.*|(\d{1,2}|[ivx]{1,4}) ?(st|nd|rd|th)?)$/i;
export function canvassRows(list) {
  const lines = typeof list === "string" ? list.split(/\r?\n/).map((l) => l.split(/[,;\t|]/)) : list;
  const rows = [];
  let bad = 0;
  lines.forEach((cells, at) => {
    const words = (cells ?? []).map((c) => String(c ?? "").trim()).filter(Boolean);
    if (!words.length) return;
    let phone;
    const rest = [];
    for (const w of words) {
      // "Sunita 98765 43210" without a comma too
      const m = PHONE.exec(w.replace(/[\s().-]/g, "")) ?? null;
      const inside = m ? null : /(?:\+?91[\s-]*|0)?([6-9](?:[\s-]?\d){9})(?!\d)/.exec(w);
      if (!phone && m) phone = m[1];
      else if (!phone && inside) {
        phone = inside[1].replace(/\D/g, "");
        rest.push(...w.replace(inside[0], "|").split("|").map((x) => x.trim()).filter(Boolean));
      } else rest.push(w);
    }
    if (!phone) return void (at > 0 && bad++);
    const nameAt = rest.findIndex((w) => !CLASS.test(w) && /\p{L}{2}/u.test(w));
    const name = rest[nameAt];
    // A bare number before the name counts the rows
    const cls = rest.find((w, i) => CLASS.test(w) && (i > nameAt || !/^\d+$/.test(w)));
    rows.push({ name: name ?? "", phone, class: cls ?? "" });
  });
  return { rows, bad };
}
