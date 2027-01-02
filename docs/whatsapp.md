# WhatsApp for the AI staff

One WhatsApp number per school (Premium). Reminders go out from it signed by
role ("Arjun, Accounts"), replies come back to the right AI employee, and the
answer they get ready is only sent once staff approve it.

| To | What | How it goes out |
| --- | --- | --- |
| Parents, admission families | absences, fees, exams, low attendance, bus stops, documents, tests | "On WhatsApp too" when the job is approved (`wa_job`) |
| Teachers and other staff | extra classes, check-in, missing details, attendance, homework, marks, replies | the same switch (`wa_job`, `wa_cover`) |
| Owner, admins, principal | the morning brief, with payments to check | 8 am on school days, to those who asked for it (`wa_brief`) |

## Setting it up with Meta (once)

1. A Meta business account, verified with the school's (or Godview's)
   registration papers, and in it an app with WhatsApp added.
2. A system user with full access to the app, the WhatsApp account and the
   Messaging account. Its token needs `business_management`,
   `whatsapp_business_management` and `whatsapp_business_messaging`.
3. Supabase secrets: `WHATSAPP_TOKEN` (that token), `WHATSAPP_APP_SECRET` (the
   app's), `WHATSAPP_VERIFY_TOKEN` (any long random text).
4. In the app's WhatsApp settings, the webhook:
   `https://zvnsbuviuogrnquwkbsa.supabase.co/functions/v1/whatsapp`, with the
   verify token, subscribed to `messages` and `message_template_status_update`.
5. A way to pay in WhatsApp Manager: Meta charges the account for messages.

## A school's number

1. A number that isn't on WhatsApp (delete the account there first) and can get
   a code by SMS or call. Add and verify it in WhatsApp Manager. The name shown
   must belong to the business.
2. Godview admin, the school, WhatsApp: the number, its Phone number ID and the
   WhatsApp account ID, then Connect. This registers it and asks Meta for the
   reminders' wording. Approval is Meta's; each reminder can go out on WhatsApp
   once its wording is approved.

More than one number per school fits the tables; the screens show one.

## How it works

- `whatsapp` (Supabase function) takes what Meta sends, signed with the app
  secret. Repeats are ignored. Photos and files go to the private
  `school-whatsapp` bucket.
- `_shared/whatsapp.js` decides whose a message is, as with school emails:
  words first, then Groq, then Claude. Unsure means it waits to be sorted.
- The draft uses only facts about that family's own children (`wa_facts`), and
  fees only for the accountant. A number or link that isn't in the facts means
  no draft.
- WhatsApp lets anyone answer for 24 hours after a family writes. After that,
  call them; only approved reminders can go out.
- Within those 24 hours a picture or PDF can go with the answer: a QR to pay with
  (the school's UPI ID, what is due and the fee note filled in), a receipt, or
  any photo; PDFs from the website only. The accountant's draft may come with a
  QR or receipt (`wa_chats.offer`), chosen from what `wa_kit` says is there.
  Staff see it, and can take it off, before it goes.
- The QR and receipt are drawn on the device (`waDraw.js`, `wa_papers.dart`; keep
  the two alike), only for those who may see fees (`wa_papers`). Files go up to
  `<school>/<chat>/out-<uuid>` and Meta gets a link that lasts an hour. What was
  never sent is removed after a day.
- "STOP" ends reminders to that number, "START" brings them back.
- `wa_reply` refuses if something new came in meanwhile. A message whose end
  nobody knows is marked failed, never sent twice.
- Staff are reached on the phone number in their team details, or in their
  employee record. Those without one are marked before the job is approved, and
  still get the notification in the app.
- The morning brief is asked for under AI staff: Godview shows a ready message
  with a code, and it must come from their own phone within an hour. Each person
  gets only what their access allows (`brief_for`), and nobody else who answers
  the chat is shown it. STOP, or Stop it under AI staff, ends it.
- Who sees them: `may_see_wa`. Only owners and admins see the unsorted ones.
- Chats are deleted after a quiet year, with their files.

## Changing it

- Function: `npx supabase functions deploy whatsapp --yes`.
- A reminder's words: change the row in `wa_templates` and add one to its
  version. Until Meta approves the new words, that reminder only goes to the app.
