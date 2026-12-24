const DAY = 864e5;

// What to tell the parent about UPI payments they've sent in, newest first:
// those the school is checking, those it couldn't find in the last two weeks
// (unless sent again since), and the last one it confirmed, for three days.
// The app has the same (mobile/lib/parent/upi_pay.dart).
export function upiNews(claims, now = Date.now()) {
  const within = (time, days) => now - new Date(time) < days * DAY;
  return {
    checking: claims.filter((c) => c.status === "pending"),
    notFound: claims.filter(
      (c, i) => c.status === "rejected" && within(c.created_at, 14) && !claims.slice(0, i).some((n) => n.status !== "rejected" && Number(n.amount) === Number(c.amount))
    ),
    received: claims.find((c) => c.status === "confirmed" && within(c.decided_at ?? c.created_at, 3)) ?? null,
  };
}
