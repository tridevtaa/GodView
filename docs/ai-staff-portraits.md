# Portraits for the AI staff

Made in Google Flow with the prompts in the clip studio
(`node ~/Desktop/GodView-clips/staff-studio/server.mjs`, http://localhost:5181):
a still, then up to four clips that start and end on it. The studio checks them,
cuts the round face and saves everything in `~/Desktop/GodView-clips/STAFF-WORK`.
There they are at work, in clothes for the job, in an Indian school; the seated
ones before are in `STAFF`, and used for whoever isn't redone yet. Wide pictures
(16:9) show only their middle on the cards; the ones with other people in front
are tall (9:16), which the studio cuts to the card's 4:5.

To bring them in, from the repo's folder:

```
node ~/Desktop/GodView-clips/staff-studio/to-site.mjs .
```

It copies the stills and faces to the website and the app, and the clips to
`frontend/public/staff/`: `<role>.mp4`, `<role>-2.mp4` and so on, each with a
small `-card.mp4` of its middle, and `clips.json` with how many each role has
and a version (`v`), so a changed film isn't taken from a phone's memory.
`team.mjs` remakes the menu's small film.
The website and the app read that list, so new clips need no new app; a new
still does. Apps before 2.1.0+19 don't know the version and show a
changed film only after a while.

| Name | Role |
| --- | --- |
| Arjun | accountant |
| Meera | hr |
| Kavya | admissions |
| Ira | academic |
| Dev | transport |
| Riya | sales |
| Rohan | office |

They play in a changing order, never the same one twice running, and each person
starts at another moment, so nobody moves in unison. The receptionist has
Goddess's clips (`frontend/public/concierge/`).

A role without a portrait yet shows a picture instead: `pic` in `AI_ROLES`
(`aiEmployee.js`) and `aiRoles` (`ai_employee.dart`). Take it out once the still
is in, and make a new app.
