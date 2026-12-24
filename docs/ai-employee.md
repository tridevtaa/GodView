# The AI employee

Each school has one. The owner names her the first time they open Home ("Later"
asks again after three days), and can change the name on her page. She is the
first row in More on phones, and in the Staff panel on computers, for the owner,
admins and the principal.

She gets work ready; a person approves it. Nothing goes out by itself.

| Job | Who it's for | Not again |
| --- | --- | --- |
| Fee reminders | Parents of students whose fees are over 15 days late, unless a UPI payment waits to be checked | 7 days |
| Ask why they're away | Parents of today's absent children who haven't written in 24 hours | That day |
| Attendance reminders | Class teachers whose class isn't marked after 9 am | 2 hours |

Messages to parents need an owner or admin, as Message parents does, so the
principal only sees attendance reminders. They land in the child's conversation
in the app, from the person who approved them; the words and the list can be
changed first. Her work needs Premium; other schools see how much is waiting,
without names.

The rules are in `supabase/migrations/20261231080000_ai_employee.sql`
(`ai_employee_jobs`, `ai_employee_run`), the words in
`frontend/src/data/aiEmployee.js` and `mobile/lib/data/ai_employee.dart`. The
attendance reminder goes out through the `push-message` function (`{ nudge }`).

Her films are in `frontend/public/concierge/`, shared with the landing page. The
page always says "AI employee", so nobody takes her for a person. Demi still
answers questions (docs/demi.md).
