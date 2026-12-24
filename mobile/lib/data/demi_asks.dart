// A few things to tap instead of typing, for each kind of person Demi speaks
// with (as frontend/src/data/demiAsks.js; owners, admins and principals have
// report cards there, and these here).
const _asks = {
  'parent': ['How much fee is due?', 'What’s the homework?', 'When is the next exam?', 'How’s attendance this month?'],
  'teacher': ['What’s my day like?', 'Who’s absent today?', 'Which parents are waiting?', 'Any birthdays this week?'],
  'accountant': ['How much came in today?', 'Who owes the most?', 'How much is due now?', 'Which class owes most?'],
  'academic_head': ['How are the results so far?', 'Which class needs help?', 'What’s coming up?', 'Any new notices?'],
  'receptionist': ['Who should I call today?', 'How many enquiries are open?', 'Any birthdays this week?', 'What’s coming up?'],
};

List<String> demiAsks(String role, {bool fees = false}) =>
    _asks[role] ?? ['How is attendance today?', if (fees) 'How much fee is due?', if (fees) 'Who owes the most?', 'Any messages waiting?'];
