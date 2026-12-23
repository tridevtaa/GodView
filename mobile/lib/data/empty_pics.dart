import 'dart:ui' show Color;

// How a card or page with nothing to show looks: words to match, its picture
// (assets/icons), the scene behind it (assets/scenes) and the scene's tint. The
// first match wins. The same as the website's (frontend/src/data/emptyPics.json);
// scenes are drawn as SVGs there (frontend/public/scenes) and saved here as webp.
typedef EmptyLook = (String, String, String, Color);
const emptyLooks = <EmptyLook>[
  (r'birthday', 'cake', 'confetti', Color(0xFFFDE4EF)),
  (r'no one by that name|matching|matches|no one found', 'magnifier', 'lens', Color(0xFFE3EDFB)),
  (r'support', 'backpack', 'heart', Color(0xFFFDE4EC)),
  (r'certificate', 'certificate', 'ribbons', Color(0xFFEDE6FD)),
  (r'award', 'certificate', 'burst', Color(0xFFFDEFC9)),
  (r'homework due tomorrow', 'memo', 'ruled', Color(0xFFFBF3D3)),
  (r'homework', 'pencil', 'scribble', Color(0xFFFDEBD8)),
  (r'syllabus', 'syllabus', 'ladder', Color(0xFFE0F4E8)),
  (r'transport fee', 'school-bus', 'coins', Color(0xFFFDF0CD)),
  (r'buses and routes|routes?\b', 'school-bus', 'route', Color(0xFFDDF3EA)),
  (r'use the school bus', 'backpack', 'hills', Color(0xFFDCF2E4)),
  (r'transport|bus', 'school-bus', 'road', Color(0xFFDCEBFD)),
  (r'closed today|sunday', 'house', 'hills', Color(0xFFDCF2E4)),
  (r'holiday', 'sun', 'rays', Color(0xFFFFF0C4)),
  (r'closed|no school', 'sun', 'beach', Color(0xFFD8F1F3)),
  (r'concession', 'label', 'percent', Color(0xFFFBE3EE)),
  (r'upi', 'mobile-phone', 'qr', Color(0xFFE8E3FD)),
  (r'family', 'house', 'coins', Color(0xFFFDF0CD)),
  (r'cancelled', 'trash-bin', 'bills', Color(0xFFDFF3E6)),
  (r'over 30 days|overdue', 'rupee', 'clock', Color(0xFFFDEBD3)),
  (r'fees? due', 'rupee', 'days', Color(0xFFFDE8E4)),
  (r'class fees', 'rupee', 'tiles', Color(0xFFFBEECB)),
  (r'this month|last 7 days', 'rupee', 'bars', Color(0xFFE4EBFD)),
  (r'payments yet|payments? found', 'rupee', 'bills', Color(0xFFDFF3E6)),
  (r'fee|payment|paid', 'rupee', 'rings', Color(0xFFFDF3D6)),
  (r'callback', 'telephone', 'waves', Color(0xFFFDE2DD)),
  (r'admission test', 'pencil', 'omr', Color(0xFFE9E5FC)),
  (r'admissions', 'graduation-cap', 'growth', Color(0xFFDCF3E4)),
  (r'enquir|admission', 'admission', 'questions', Color(0xFFDCF1F2)),
  (r'seat', 'student', 'seats', Color(0xFFE2ECFD)),
  (r'datesheet|exams? coming|\btest', 'datesheet', 'clock', Color(0xFFFDEBD3)),
  (r'marks are', 'results', 'stars', Color(0xFFFDF0CF)),
  (r'subject', 'books', 'shapes', Color(0xFFE6ECFD)),
  (r'spread', 'results', 'curve', Color(0xFFEBE5FD)),
  (r'compare', 'results', 'lines', Color(0xFFE2EDFD)),
  (r'result', 'results', 'bars', Color(0xFFE4EBFD)),
  (r'visitor', 'door', 'steps', Color(0xFFF8E9D9)),
  (r'joined or left', 'org-chart', 'inout', Color(0xFFE3F3E8)),
  (r'timetable|period', 'timetable', 'blocks', Color(0xFFEBE8FB)),
  (r'\blate\b', 'staff-checkin', 'clock', Color(0xFFFDEBD3)),
  (r'check-in|check in|staff', 'staff-checkin', 'radar', Color(0xFFDFEAFD)),
  (r'often absent', 'attendance', 'stars', Color(0xFFFDF0CF)),
  (r'absent today', 'backpack', 'squares', Color(0xFFE0F4E6)),
  (r'absences', 'attendance', 'days', Color(0xFFFDE8E4)),
  (r'last 30 days', 'attendance', 'lines', Color(0xFFE2EDFD)),
  (r'absen|attendance', 'attendance', 'squares', Color(0xFFE0F4E6)),
  (r'notice', 'loudspeaker', 'bolts', Color(0xFFFDEACB)),
  (r'conversation|message', 'speech-balloon', 'bubbles', Color(0xFFE0ECFD)),
  (r'request', 'paper-plane', 'trail', Color(0xFFDFECFD)),
  (r'approval|document', 'id-card', 'papers', Color(0xFFE4EEFB)),
  (r'track', 'flag', 'contour', Color(0xFFDEF3EC)),
  (r'class', 'teacher', 'chalk', Color(0xFFE6EFE9)),
  (r'tomorrow', 'calendar', 'night', Color(0xFFE6E2FB)),
  (r'calendar|coming up|this day|this month', 'calendar', 'days', Color(0xFFFDE8E4)),
  (r'student', 'student', 'shapes', Color(0xFFE6ECFD)),
  (r'', 'school', 'skyline', Color(0xFFE2ECFB)),
];

EmptyLook emptyLook(String words) {
  final w = words.toLowerCase();
  return emptyLooks.firstWhere((look) => RegExp(look.$1).hasMatch(w));
}

// The look that goes with a picture, where a screen picks the picture itself.
EmptyLook lookOf(String pic) => emptyLooks.firstWhere((look) => look.$2 == pic, orElse: () => emptyLooks.last);
