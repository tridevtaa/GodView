# AI staff

Seven roles an owner can hire, each with a monthly price and jobs of their
own. They get the work ready; a person approves it. Nothing goes out by itself.

| Role | Monthly | Gets ready |
| --- | --- | --- |
| Receptionist | ₹2,000 | Asking parents why a child is away; signing out visitors still in after 4 hours; class teachers who left a parent waiting a day; birthday wishes to children |
| Accountant | ₹3,000 | Reminders for fees over 15 days late; notes that fees are due within 5 days |
| HR manager | ₹3,000 | Reminders to staff not checked in (when check-in is on); staff birthday wishes |
| Admissions officer | ₹3,000 | Enquiries whose follow-up date has come, on WhatsApp; a welcome to new families |
| Exam coordinator (`academic`) | ₹2,500 | Notes to parents 3 days before exams; class teachers with marks missing, attendance unmarked after 9 am, or no homework set after 1 pm |
| Transport head | ₹2,500 | Drivers, on WhatsApp, when bus papers have ended or end within 30 days; parents of bus children with no stop |
| Sales & canvassing | ₹2,000 | Enquiries gone quiet or lost, on WhatsApp, every 60 days for a year; asking settled families with nothing overdue to recommend the school, every 120 days |

## Hiring

The owner names the receptionist the first time they open Home, then sees
everyone as a card. A card opens that role's page, where Hire only asks: Godview admins get a notification, collect the
payment outside the app, and press "Paid, start" on godview.in/admin. The price
agreed is kept with the hire, so changing the list later doesn't change it.
Letting someone go stops them the same day and tells the admins. They only work
at Premium schools.

To change a price: `update public.ai_roles set price = ... where role = ...`.

## Who sees what

Owner, admins and the principal, in More on phones and the Staff panel on
computers. Only the owner hires, names and lets go. Messages to parents need an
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
`20261231100000_ai_roles.sql` (`ai_jobs` lists the jobs, `ai_found` decides who
each is about), and `20261231110000_ai_history.sql`. The words:
`frontend/src/data/aiEmployee.js` and `mobile/lib/data/ai_employee.dart`.
Notifications go through `push-message` (`{ nudge }`, `{ hire }`).

Titles always say "AI", so nobody takes them for a person. The receptionist's
films are in `frontend/public/concierge/`; the others show a picture of their
work until they have portraits (docs/ai-staff-portraits.md). Demi still answers
questions (docs/demi.md).
