# Portraits for the AI staff

Made in Google Flow with the prompts in the clip studio
(`node ~/Desktop/GodView-clips/staff-studio/server.mjs`, http://localhost:5181),
which checks each still or video, cuts the round face and saves both in
`~/Desktop/GodView-clips/STAFF`.

| File there | Role |
| --- | --- |
| arjun | accountant |
| meera | hr |
| kavya | admissions |
| ira | academic |
| dev | transport |
| riya | sales |

To change one, copy over from there, with the role as the name:

- `<name>.jpg` and `<name>-face.jpg` to `frontend/public/staff/` and
  `mobile/assets/employee/`
- `<name>.mp4` to `frontend/public/staff/`, and the middle of it, small, for the
  cards: `ffmpeg -i <name>.mp4 -vf "crop=576:720,scale=480:600" -an -crf 25
  -pix_fmt yuv420p -movflags +faststart <role>-card.mp4`

The app plays both films from godview.in and keeps them, so a changed film needs
a new file name there. The face should be in the middle of the picture. The
receptionist has Goddess's clips (`frontend/public/concierge/`).
