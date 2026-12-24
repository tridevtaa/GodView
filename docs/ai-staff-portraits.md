# Portraits for the AI staff

Made in Google Flow with the prompts in the clip studio
(`node ~/Desktop/GodView-clips/staff-studio/server.mjs`, http://localhost:5181),
which checks each still or video, cuts the round face and saves both in
`~/Desktop/GodView-clips/STAFF`.

| File there | Role | On the site and app |
| --- | --- | --- |
| arjun | accountant | film |
| meera | hr | to come |
| kavya | admissions | to come |
| dev | transport | to come |
| ira | academic | to come |
| riya | sales | to come |

To add one:

1. Copy `<name>.jpg` and `<name>-face.jpg` to `frontend/public/staff/` and
   `mobile/assets/employee/` as `<role>.jpg` and `<role>-face.jpg`, and
   `<name>.mp4`, if there is one, to `frontend/public/staff/<role>.mp4` (the app
   plays it from godview.in).
2. In `frontend/src/data/aiEmployee.js` give the role `portrait: "still"`, or
   `"film"` with a video. In `mobile/lib/data/ai_employee.dart`: `photo: true`,
   and `film: true` with a video.
3. If the face isn't centred, set `focus` in both: with the face at x in the
   studio's `faces.json`, it is (x - 0.225) / 0.55.

Until then a role shows a picture of its work, gently floating. A still drifts
slowly. The receptionist has Goddess's clips (`frontend/public/concierge/`).
