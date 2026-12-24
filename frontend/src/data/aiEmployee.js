// The words for the AI employee's jobs. What each one covers is decided in the
// database (supabase/migrations/20261231080000_ai_employee.sql); the app has
// the same list in mobile/lib/data/ai_employee.dart.
const n = (x) => Number(x).toLocaleString("en-IN");
const some = (x, one, many) => `${n(x)} ${Number(x) === 1 ? one : many}`;

export const aiName = (school) => school.ai_name || "AI employee";

export const AI_JOBS = {
  fees: {
    title: "Fee reminders",
    pic: "rupee",
    line: (j) => `${some(j.count, "student’s fees are", "students’ fees are")} overdue · ₹${n(j.rupees)}`,
    done: (c) => `Fee reminder to ${some(c, "family", "families")}`,
    body: (school) => `Dear parent, a gentle reminder that some school fees are overdue. You can see the amount and pay under Fees in the app. If you have already paid, please ignore this message.\n\nThank you,\n${school}`,
  },
  absent: {
    title: "Ask why they’re away",
    pic: "speech-balloon",
    line: (j) => `${some(j.count, "child is", "children are")} absent with no word from home`,
    done: (c) => `Asked ${some(c, "family", "families")} about an absence`,
    body: (school) => `Dear parent, your child was marked absent today. Please reply here with the reason, so we can note it.\n\nThank you,\n${school}`,
  },
  attendance: {
    title: "Attendance reminders",
    pic: "attendance",
    line: (j) => `${some(j.count, "class isn’t", "classes aren’t")} marked yet`,
    done: (c) => `Attendance reminder for ${some(c, "class", "classes")}`,
  },
};

// What the owner may call her, as the database checks it: 2 to 20 characters,
// no digits or symbols.
export const cleanName = (s) => s.trim().replace(/\s+/g, " ");
export const goodName = (s) => /^[^\p{Cc}\d<>@/:]{2,20}$/u.test(cleanName(s));
