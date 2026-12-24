# AI staff

Seven roles an owner can hire, each with a monthly price and two jobs of their
own. They get the work ready; a person approves it. Nothing goes out by itself.

| Role | Monthly | Gets ready |
| --- | --- | --- |
| Receptionist | ₹2,000 | Asking parents why a child is away; signing out visitors still in after 4 hours |
| Accountant | ₹3,000 | Reminders for fees over 15 days late; notes that fees are due within 5 days |
| HR manager | ₹3,000 | Reminders to staff not checked in (when check-in is on); staff birthday wishes |
| Admissions officer | ₹3,000 | Enquiries whose follow-up date has come, on WhatsApp; a welcome to new families |
| Academic coordinator | ₹2,500 | Class teachers with attendance unmarked after 9 am, or no homework set after 1 pm |
| Exam coordinator | ₹2,500 | Notes to parents 3 days before exams; class teachers whose marks are missing |
| Parent relations officer | ₹2,000 | Birthday wishes to children; class teachers who left a parent waiting a day |

## Hiring

The owner names the receptionist the first time they open Home, then sees the
seven. Tapping Hire only asks: Godview admins get a notification, collect the
payment outside the app, and press "Paid, start" on godview.in/admin. The price
agreed is kept with the hire, so changing the list later doesn't change it.
Letting someone go stops them the same day and tells the admins. They only work
at Premium schools.

To change a price: `update public.ai_roles set price = ... where role = ...`.

## Who sees what

Owner, admins and the principal, in More on phones and the Staff panel on
computers. Only the owner hires, names and lets go. Messages to parents need an
owner or admin; the principal approves the reminders to teachers.

## Where things are

The rules: `supabase/migrations/20261231090000_ai_staff.sql` (`ai_jobs` lists
the jobs, `ai_found` decides who each is about). The words:
`frontend/src/data/aiEmployee.js` and `mobile/lib/data/ai_employee.dart`.
Notifications go through `push-message` (`{ nudge }`, `{ hire }`).

Titles always say "AI", so nobody takes them for a person. The receptionist's
films are in `frontend/public/concierge/`; the others show a picture of their
work until they have portraits (docs/ai-staff-portraits.md). Demi still answers
questions (docs/demi.md).
