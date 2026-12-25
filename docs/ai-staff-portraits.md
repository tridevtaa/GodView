# Portraits for the AI staff

Made in Google Flow with the prompts in the clip studio
(`node ~/Desktop/GodView-clips/staff-studio/server.mjs`, http://localhost:5181):
a still, then up to four clips that start and end on it. The studio checks them,
cuts the round face and saves everything in `~/Desktop/GodView-clips/STAFF`.

To bring them in, from the repo's folder:

```
node ~/Desktop/GodView-clips/staff-studio/to-site.mjs .
```

It copies the stills and faces to the website and the app, and the clips to
`frontend/public/staff/`: `<role>.mp4`, `<role>-2.mp4` and so on, each with a
small `-card.mp4` of its middle, and `clips.json` with how many each role has.
The website and the app read that list, so new clips need no new app; a new
still does. The app keeps the films it has played, so a changed film shows on
phones only after a while.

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
