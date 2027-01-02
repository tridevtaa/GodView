import { AI_JOBS, AI_ROLES } from "./aiEmployee.js";
import { ruleOf } from "./autos.js";

// Keys survive reordering, new chats and a partial approval of a group.
export function decisions(jobs, chats, mails, autos, admin) {
  const loose = mails.filter((m) => !m.role && m.kind !== "junk");
  const sort = loose.length || (admin && mails.some((m) => !m.role));
  return [
    ...chats.map((chat) => ({
      id: `chat:${chat.id}`, chat, role: chat.role, pic: "speech-balloon",
      title: `Reply to ${chat.name}`, sub: chat.sub || "WhatsApp", tab: chat.name,
    })),
    ...autos.filter((a) => a.on && a.problem && AI_JOBS[a.job]).map((auto) => ({
      id: `auto:${auto.job}`, auto, role: auto.role, pic: AI_JOBS[auto.job].pic,
      title: AI_JOBS[auto.job].title, tab: AI_JOBS[auto.job].title, sub: "Automation failed",
    })),
    ...jobs.filter((j) => AI_JOBS[j.job]?.title).map((job) => {
      const words = AI_JOBS[job.job], n = job.count;
      const tab = ({
        fees: `${n} reminder${n === 1 ? "" : "s"}`,
        papers: `${n} bus${n === 1 ? "" : "es"}`,
        absent: `${n} absent`,
        enquiries: `${n} ${n === 1 ? "enquiry" : "enquiries"}`,
        upi: `${n} UPI`,
      })[job.job] ?? words.title;
      return {
        id: `job:${job.job}`, job, role: job.role, pic: words.pic, sub: words.line(job), tab,
        title: job.job === "fees" ? `Send ${tab}` : words.title,
      };
    }),
    ...mails.filter((m) => m.role).map((mail) => ({
      id: `mail:${mail.id}`, mail, role: mail.role, pic: "email", title: mail.title, sub: mail.from, tab: mail.from || "Email",
    })),
    ...(sort ? [{ id: "sort", pic: "email", title: loose.length ? "Sort school email" : "Review junk mail", tab: "Sort email", sub: loose.length ? `${loose.length} to sort` : "Junk mail" }] : []),
  ];
}

// School figures from ai_report are coverage, never an estimated runtime.
const measures = {
  receptionist: ["answered", "Replies within a day", "messages"],
  accountant: ["clear", "Families paid up", "families"],
  transport: ["stops", "Bus stops assigned", "riders"],
  academic: ["homework", "Homework this week", "classes"],
  admissions: ["seats", "Seats filled", "seats"],
  hr: ["records", "Staff records complete", "staff"],
  office: ["documents", "Documents complete", "students"],
};

export function activityFor(person, reports, autos, recent) {
  const { role } = person;
  const [key, caption, unit] = measures[role] ?? [];
  const metric = reports?.find((r) => r.role === role)?.figures?.find((f) => key && f?.k === key && f.of > 0 && f.n != null);
  const rules = autos.filter((a) => a.role === role && a.on && AI_JOBS[a.job]);
  const scheduled = rules.find((a) => !a.problem);
  const sending = recent.filter((c) => c.role === role && c.ours && ["sending", "queued"].includes(c.state)).length;
  const title = sending ? "Sending on WhatsApp" : scheduled ? AI_ROLES[role].does[scheduled.job] ?? AI_JOBS[scheduled.job].title : metric ? caption : AI_ROLES[role].about;
  const status = sending ? `${sending} pending` : scheduled ? ruleOf(scheduled) : metric ? "" : "On staff";
  return { person, rules, title, status, metric, caption, unit, sending, scheduled };
}
