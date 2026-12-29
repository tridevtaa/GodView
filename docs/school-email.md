# School email

A school forwards the emails it chooses to its own Godview address, such as
`mavericks-3f9a1c2e@godview.in`. Each one waits on the page of the AI employee
it's for. People read it and act; nothing is paid, sent or changed by itself.

| Email | Goes to |
| --- | --- |
| CBSE, government offices, affiliation, inspections, certificates | Admin head |
| Bank mail and statements, bills, tax | Accountant |
| Anything else, or their role isn't hired | "To sort", for owners and admins |
| Junk | "To sort", deleted after 7 days |

The Admin head's emails show what to do and by when; one tap adds the day to
the school calendar (staff only). A statement is there to open. Matching it
with payments comes with the statement matching (branch `statement-match`).

## Why forwarding

Reading Gmail through Google needs Google's review and a yearly security
assessment, and would open the whole mailbox. Forwarding needs neither, works
with any email provider, and Godview gets only what the school sends.

## Setting it up (owners and admins, Premium)

AI staff, School email: copy the address into Gmail's forwarding settings, copy
back the code Gmail sends (it shows by itself), then make a filter for what to
forward. "Get a new address" stops the old one at once.

## On the way in

1. Cloudflare Email Routing: `support@` keeps its own rule; the catch-all goes
   to the `godview-mail` worker (`mail/`), which passes the email on. Over
   15 MB and unknown addresses are refused.
2. `mail-in` (Supabase function) keeps it in `school_mail`, files in the
   private `school-mail` bucket. If anything fails, the sender tries again.
3. `_shared/mail.js` decides whose it is. Bank mail never reaches an AI.
   Sign-in codes and password links are never kept. The rest is described by
   Groq, then Claude; without an answer it waits to be sorted.

An email may be a trick. Its words are only shown, never followed; a date is
used only if the email states it; and a sender Cloudflare couldn't confirm
(DMARC) is marked. At most 200 emails a day for each school.

Who sees them: the Accountant's need Fees, the Admin head's need Students, and
only owners and admins see the unsorted ones (`may_see_mail`). Finished emails
are deleted after a year.

## Changing it

- Function: `npx supabase functions deploy mail-in`.
- Worker: `cd mail && npx wrangler deploy`. Its `addresses` hold the catch-all.
- `MAIL_SECRET` is the same in Supabase secrets and in the worker
  (`npx wrangler secret put MAIL_SECRET` in `mail/`). Change both together.
- The service role is given no tables by default here: grant what `mail-in`
  needs in a migration.
