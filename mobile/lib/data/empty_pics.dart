// The picture (assets/icons) for words that say there's nothing to show. The
// first match wins. The same list as the website's (frontend/src/data/emptyPics.js).
const _pics = [
  (r'birthday', 'cake'),
  (r'no one by that name|matching|matches|no one found', 'magnifier'),
  (r'certificate', 'certificate'),
  (r'award', 'certificate'),
  (r'homework', 'memo'),
  (r'syllabus', 'syllabus'),
  (r'transport|bus', 'school-bus'),
  (r'holiday|closed|no school|sunday', 'sun'),
  (r'concession', 'label'),
  (r'upi', 'mobile-phone'),
  (r'fee|payment|paid', 'rupee'),
  (r'callback', 'telephone'),
  (r'admission|seat', 'admission'),
  (r'datesheet|exams? coming|test', 'datesheet'),
  (r'result|marks are|compare', 'results'),
  (r'support', 'backpack'),
  (r'visitor|joined or left', 'door'),
  (r'timetable|period', 'timetable'),
  (r'check-in|check in|late in|staff', 'staff-checkin'),
  (r'absen|attendance', 'attendance'),
  (r'notice', 'loudspeaker'),
  (r'conversation|message', 'speech-balloon'),
  (r'request', 'paper-plane'),
  (r'approval|document', 'id-card'),
  (r'track', 'flag'),
  (r'class', 'teacher'),
  (r'calendar|tomorrow|coming up|this day|this month', 'calendar'),
  (r'student', 'student'),
];

String emptyPic(String words) {
  final w = words.toLowerCase();
  for (final (match, pic) in _pics) {
    if (RegExp(match).hasMatch(w)) return pic;
  }
  return 'school';
}
