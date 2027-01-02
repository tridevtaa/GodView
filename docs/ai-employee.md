# AI staff

Eight roles an owner can hire, each with a monthly price and jobs of their
own. They get the work ready; a person approves it. Nothing goes out by itself
unless an owner or admin has turned on its automation.

| Role | Monthly | Gets ready | Report |
| --- | --- | --- | --- |
| Receptionist | ₹2,000 | Asking why a child is away; who to call after 3 days away; class teachers who left a parent waiting a day; visitors still in after 4 hours; birthday wishes | Parents answered within a day, visitors |
| Accountant | ₹3,000 | Reminders over 15 days late; who to call about dues over 60 days old; notes that fees are due within 5 days | Collected, overdue, families all clear |
| HR manager | ₹3,000 | Staff not checked in; staff with no phone, date of birth or emergency contact on record; staff birthdays | Check-ins on time, records complete |
| Admissions officer | ₹3,000 | Enquiries due a follow-up; tests in the next 2 days; registered children with papers missing; a welcome | Enquiries, admitted, seats filled |
| Academics head (`academic`) | ₹2,500 | Notes before exams; families below 75% attendance over 60 days; marks, attendance and homework not done | Attendance, classes with homework |
| Transport head | ₹2,500 | Bus papers ending within 30 days; bus children with no stop | Bus seats taken, stops, papers in order |
| Sales & canvassing | ₹2,000 | New parents to call; the canvassing list; enquiries gone quiet; asking settled families to recommend the school | Admissions funnel over a year, positive leads |
| Admin head (`office`) | ₹2,500 | Children with no birth certificate or Aadhaar on record | Documents complete, school papers and when they end, new CBSE circulars |

## The first screen

One decision at a time (`AiDesk.jsx`, `aiDesk.js`, `ai_desk.dart`): who waits on
WhatsApp, automations that failed, work to approve, then the school's email. A
WhatsApp answer in plain words is edited and sent there; one with a file, or
where the parent has written again, opens the chat. Everything else opens the
same list as before, so nothing is approved without it. Skip only moves on.

Team activity beside it shows a figure from `ai_brief` for each of them, or the
next job that goes by itself. These are how the school stands, not how far a task
has got: nothing reports that. Today's brief plays from there. Team holds the
cards, hiring and each one's page; Connections holds WhatsApp and the school's
email.

The wide pictures are `<role>-desk.webp` (`frontend/public/staff/` and
`mobile/assets/employee/`), for the roles in `wide`; the others use their
portrait.

## Automations

Under AI staff, owners and admins can let a job go by itself: when, for fees how
many days late (or before) and how often, on WhatsApp too, and the words
(`ai_auto`, `ai_auto_list`, `ai_auto_set`). All are off to begin with. Which jobs
can, and the times to choose from, are in `ai_auto_jobs`; calls, UPI payments,
cover, falling marks, bus papers and enquiries always wait for a person.

- `ai_auto_tick` runs every ten minutes and sends what is due, once a day, in
  the two hours after the time chosen. Nobody to write to yet: it looks again.
- It acts as the person who turned it on, with their access at that moment, or
  as the owner once they have left.
- A job that goes by itself isn't listed as waiting. If it fails, it is, and the
  list says the last one didn't go out.
- While fees or absences go by themselves, the fixed app notes about them (fees
  on Mondays, absences at 11) skip that school.
- WhatsApp joins in once Meta has approved the words.

## Calls

The AI staff phone nobody. They list who to call, at most 25 a day for each
job, with what to say; someone taps the number and then how it went
(`ai_calls`, `ai_call_done`). Interested: a follow-up in two days. Said no: the
enquiry is closed, and never written to again by the win-back. Later or no
answer: back the next day, three unanswered tries at most. A canvassing list
(Excel or pasted on the website, pasted in the app) becomes enquiries from
"Canvassing"; numbers already known are left out (`add_canvass_list`).

## CBSE

The database fetches CBSE's own two pages at 7 am and 3 pm (`cbse_ask`,
`cbse_read`) and keeps titles, dates and links. If CBSE changes its pages, the
list stops growing and nothing else breaks: fix `cbse_keep`.

## Email

The Admin head and the Accountant also get what the school forwards from its
email: docs/school-email.md.

## Hiring

The owner names the receptionist the first time they open Home. Under Team,
everyone is a card that opens that role's page, where Hire only asks: Godview
admins get a notification, collect the payment outside the app, and press "Paid, start" on godview.in/admin. The price
agreed is kept with the hire, so changing the list later doesn't change it.
Letting someone go stops them the same day and tells the admins. They only work
at Premium schools.

To change a price: `update public.ai_roles set price = ... where role = ...`.

## Who sees what

Owner, admins and the principal, in More on phones and with its own button in
the bar on computers. Only the owner hires, names and lets go. Messages to parents need an
owner or admin; the principal approves the reminders to teachers.

## Their pages

The portrait, their tasks (work waiting for approval first, with Review), the
price, and a history: every approved job with who it was for and what came of
it. That part is counted from the school's own records (`ai_history`): parents
who replied within 7 days, fees paid within 30, enquiries registered since,
staff who checked in after the reminder. It shows only what really happened;
the AI staff don't phone anyone or add registrations themselves.

## Where things are

The rules: `supabase/migrations/20261231090000_ai_staff.sql`, and
`20261231100000_ai_roles.sql`, `20261231110000_ai_history.sql` and
`20261231130000_ai_duties.sql` (`ai_jobs` lists the jobs, `ai_found` decides who
each is about, `ai_report` counts). The words:
`frontend/src/data/aiEmployee.js` and `mobile/lib/data/ai_employee.dart`.
Notifications go through `push-message` (`{ nudge }`, `{ hire }`).

Titles always say "AI", so nobody takes them for a person. The receptionist's
films are in `frontend/public/concierge/`; the others' are in
`frontend/public/staff/` (docs/ai-staff-portraits.md). Demi still answers
questions (docs/demi.md).
