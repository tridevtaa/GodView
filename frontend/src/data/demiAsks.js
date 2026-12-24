// A few things to tap instead of typing, for each kind of person Demi speaks
// with (mobile/lib/data/demi_asks.dart has the same). Owners, admins and
// principals get their report cards instead.
const ASKS = {
  parent: ["How much fee is due?", "What’s the homework?", "When is the next exam?", "How’s attendance this month?"],
  teacher: ["What’s my day like?", "Who’s absent today?", "Which parents are waiting?", "Any birthdays this week?"],
  accountant: ["How much came in today?", "Who owes the most?", "How much is due now?", "Which class owes most?"],
  academic_head: ["How are the results so far?", "Which class needs help?", "What’s coming up?", "Any new notices?"],
  receptionist: ["Who should I call today?", "How many enquiries are open?", "Any birthdays this week?", "What’s coming up?"],
};
export const demiAsks = (role) => ASKS[role] ?? [];
