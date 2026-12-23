// The picture (public/icons/godview) for words that say there's nothing to show.
// The first match wins. The same list as the app's (mobile/lib/data/empty_pics.dart).
const PICS = [
  [/birthday/, "cake"],
  [/no one by that name|matching|matches|no one found/, "magnifier"],
  [/certificate/, "certificate"],
  [/award/, "certificate"],
  [/homework/, "memo"],
  [/syllabus/, "syllabus"],
  [/transport|bus/, "school-bus"],
  [/holiday|closed|no school|sunday/, "sun"],
  [/concession/, "label"],
  [/upi/, "mobile-phone"],
  [/fee|payment|paid/, "rupee"],
  [/callback/, "telephone"],
  [/admission|seat/, "admission"],
  [/datesheet|exams? coming|test/, "datesheet"],
  [/result|marks are|compare/, "results"],
  [/support/, "backpack"],
  [/visitor|joined or left/, "door"],
  [/timetable|period/, "timetable"],
  [/check-in|check in|late in|staff/, "staff-checkin"],
  [/absen|attendance/, "attendance"],
  [/notice/, "loudspeaker"],
  [/conversation|message/, "speech-balloon"],
  [/request/, "paper-plane"],
  [/approval|document/, "id-card"],
  [/track/, "flag"],
  [/class/, "teacher"],
  [/calendar|tomorrow|coming up|this day|this month/, "calendar"],
  [/student/, "student"],
];

export const emptyPic = (words) => PICS.find(([match]) => match.test(words.toLowerCase()))?.[1] ?? "school";
