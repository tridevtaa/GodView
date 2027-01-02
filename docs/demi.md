# Demi

Demi is GodView's mascot and its assistant: a small blue triangle who answers
questions, by voice or text, at Premium schools. (The landing page still has
its earlier host, with the clips in `frontend/public/concierge/`; installed
apps from before Demi use those too, so keep them.)

## Who can ask what

| Who | What Demi knows |
| --- | --- |
| Parent | Their own children only: fees, attendance, homework, exams, results, timetable, bus, requests, and what the school shares with parents |
| Teacher | Their own classes and day; never fees or admissions |
| Accountant, academic head, receptionist | The areas the owner has switched on for them |
| Owner, admin, principal | The figures on their own screen |

The rules live in the `concierge` function. For parents and for staff other than
owners, admins and principals it reads the facts itself (`facts.ts`) with the
person's own sign-in, so the database's row rules apply; figures sent by the app
are ignored. The owner can switch Demi off for a role or a person in App access.

Limits: 20 questions in 10 minutes; 150 a day for staff, 40 for parents.

## The clips

`frontend/public/demi/`, listed in `clips.json`. Every clip starts and ends in
the same pose, so any clip can follow any other. They are 1200 x 960 over one
flat colour, `#f1eef6`, which is also the page's own colour (`--dm-floor` in
`demi.css`, `_floor` in `demi.dart`): change one and you change all three.

Demi has no arms: the eye looks first, then the tip of the head points.

Demi is built in Blender from scripts kept outside this repo. To change the look
or a move, change the script and render again.

## The voice

The `voice` function, asked with `voice: "demi"`: a young voice at a slightly
quicker pace. `DEMI_VOICE_NAME` (optional secret) picks another. If it is off or
over the free allowance, the phone's or browser's own voice is used, a little
higher.

## The corner on computers

On computers Demi waits in the bottom right corner (`DemiLaunch.jsx`), for staff
and parents. A click opens the chat in a small window above, and the page behind
can still be used. The window is the phone's layout, sized in `demi.css`.

## The peek on phones

On phones (the app, and the website up to 760 px) there is no face in the
header. After 30 seconds on Home without a touch, Demi leans in from the left
edge, and again every 30 seconds for as long as nobody touches the screen, at a
random height; one time in three it is only a quick shy look. Any touch, scroll
or key starts the 30 seconds again. A tap on Demi opens the chat; a touch
anywhere else sends Demi off. "Ask Demi" is always in More for staff
and in the account menu for parents.

The rules are in `frontend/src/data/demiPeek.js` and
`mobile/lib/widgets/demi_peek.dart` (keep the two the same). The frames are one
picture, `peek.webp`, in both, drawn by `peek.py` and put together by
`peek-sheet.mjs` beside Demi's other Blender scripts.
