// What each of the AI staff tells about their work (ai_brief), as slides: a
// drawing of their own (AiScenes.jsx), one sentence with a figure in it, and a
// second line. The app has the same words in mobile/lib/data/ai_story.dart.
const s = (n, one, many) => (Number(n) === 1 ? one : many);
const rupees = (n) => `₹${Number(n).toLocaleString("en-IN")}`;
const some = (n, one, many) => `${Number(n).toLocaleString("en-IN")} ${s(n, one, many)}`;
const share = (f) => Math.floor((100 * f.n) / f.of);

// A date from the database next to today's: "today", "yesterday", "on Monday"
export const whenOf = (day, today = new Date()) => {
  const gone = Math.round((new Date(today).setHours(0, 0, 0, 0) - new Date(`${day}T00:00`)) / 864e5);
  return gone <= 0 ? "today" : gone === 1 ? "yesterday" : `on ${new Date(`${day}T00:00`).toLocaleDateString("en-IN", { weekday: "long" })}`;
};

// say has one {n}; unit: "money" or "%". job: what to offer with it, if it
// waits. The first slide is the one they bring
// to everyone's brief.
const TELLS = {
  receptionist: ({ answered, waiting, wrote, away }) => [
    waiting > 0
      ? { scene: "chats", n: waiting, say: s(waiting, "{n} parent is waiting for an answer", "{n} parents are waiting for an answer"), sub: answered?.of ? `${share(answered)}% hear back within a day` : "", data: { open: waiting }, job: "replies" }
      : answered?.of
        ? { scene: "chats", n: share(answered), unit: "%", say: "{n} of parents hear back within a day", sub: wrote ? `${some(wrote, "family", "families")} wrote yesterday` : "Nobody is waiting", data: { open: 20 * (1 - answered.n / answered.of) } }
        : null,
    away > 0 && { scene: "desks", n: away, say: s(away, "{n} child is away today", "{n} children are away today"), data: { away } },
  ],
  accountant: ({ week, clear, overdue }) => {
    const all = week?.reduce((a, d) => a + Number(d.n), 0) ?? 0;
    const last = Number(week?.[5]?.n ?? 0);
    return [
      all > 0 && { scene: "coins", n: last || all, unit: "money", say: last ? "{n} came in yesterday" : "{n} came in this week", sub: last ? `${rupees(all)} in seven days` : "", data: { week } },
      clear?.of && { scene: "windows", n: share(clear), unit: "%", say: "{n} of families have nothing overdue", sub: overdue?.n > 0 ? `${rupees(overdue.n)} is still to come` : "", data: { lit: clear.n / clear.of } },
    ];
  },
  hr: ({ in: came, late, day, of, records }) => {
    const good = came?.filter((m) => m <= late).length;
    return [
      came?.length && { scene: "arrivals", n: good, say: `{n} of ${came.length} checked in on time ${whenOf(day)}`, sub: of > came.length ? `${some(of - came.length, "person", "people")} didn’t check in` : "", data: { came, late } },
      records?.of && { scene: "shelf", n: records.n, say: `{n} of ${records.of} staff records are complete`, data: { lit: records.n / records.of } },
    ];
  },
  admissions: ({ seats, classes, new: fresh, asked, joined }) => {
    const free = seats?.of ? Math.max(0, seats.of - seats.n) : 0;
    const full = classes?.filter((c) => c.n >= c.of) ?? [];
    return [
      fresh > 0 && { scene: "door", n: fresh, say: s(fresh, "{n} new family asked about admission this week", "{n} new families asked about admission this week"), sub: joined?.n ? `${some(joined.n, "child", "children")} joined this month` : "", data: { n: fresh } },
      seats?.of && { scene: "seats", n: free, say: s(free, "{n} seat is still free", "{n} seats are still free"), sub: full.length ? `${full.slice(0, 2).map((c) => c.name).join(" and ")} ${full.length > 2 ? `and ${full.length - 2} more are` : full.length > 1 ? "are" : "is"} full` : "", data: { classes } },
      !(fresh > 0) && asked?.n > 0 && { scene: "door", n: asked.n, say: s(asked.n, "{n} family asked about admission this month", "{n} families asked about admission this month"), data: { n: asked.n } },
    ];
  },
  academic: ({ days, fell, falls, homework }) => {
    const last = days?.at(-1);
    return [
      fell > 0 && { scene: "falls", n: fell, say: s(fell, "{n} child’s marks fell since the last exam", "{n} children’s marks fell since the last exam"), data: { falls } },
      last?.of && { scene: "register", n: share(last), unit: "%", say: `{n} came to school ${whenOf(last.day)}`, sub: last.of - last.n > 0 ? `${some(last.of - last.n, "child", "children")} missed it` : "Everyone came", data: { days } },
      homework?.of && { scene: "shelf", n: homework.n, say: `{n} of ${homework.of} classes had homework this week`, data: { lit: homework.n / homework.of } },
    ];
  },
  transport: ({ riders, ends, ending, buses, stops }) => [
    ending > 0 && { scene: "road", n: ending, say: s(ending, "{n} bus paper needs renewing", "{n} bus papers need renewing"), sub: buses?.of ? `${buses.n} of ${some(buses.of, "bus", "buses")} in order today` : "", data: { ends: ends.map((e) => ({ on: e.until, name: `Bus ${e.bus}`, what: e.paper })) } },
    riders?.of && { scene: "bus", n: riders.n, say: riders.n > riders.of ? `{n} children for ${riders.of} bus seats` : `{n} of ${riders.of} bus seats are taken`, sub: stops?.of > stops?.n ? `${some(stops.of - stops.n, "child has", "children have")} no stop yet` : "", data: { lit: riders.n / riders.of } },
  ],
  sales: ({ families, keen, registered, admitted, called, leads }) => [
    families?.n > 0 && { scene: "funnel", n: keen.n, say: s(keen.n, `{n} of ${some(families.n, "family", "families")} is interested`, `{n} of ${some(families.n, "family", "families")} are interested`), sub: called ? `${some(called, "call", "calls")} this week` : leads?.length ? some(leads.length, "positive lead", "positive leads") : "", data: { steps: [["Families", families.n], ["Interested", keen.n], ["Registered", registered.n], ["Admitted", admitted.n]] } },
  ],
  office: ({ papers, documents, circulars, fresh, paperFigure }) => [
    papers?.length > 0 && { scene: "road", n: paperFigure.n, say: `{n} of ${some(paperFigure.of, "school paper is", "school papers are")} in order`, sub: fresh ? `${some(fresh, "new circular", "new circulars")} from CBSE this week` : circulars?.length ? "Nothing new from CBSE this week" : "", data: { ends: papers.map((p) => ({ on: p.until, name: p.name })).slice(0, 4) } },
    documents?.of && { scene: "shelf", n: share(documents), unit: "%", say: "{n} of students have their documents in", sub: documents.of > documents.n ? `${some(documents.of - documents.n, "student has", "students have")} something missing` : "", data: { lit: documents.n / documents.of } },
  ],
};

// One of ai_brief's rows as slides
export function slidesOf(row) {
  if (!row?.figures?.length || !TELLS[row.role]) return [];
  const figures = {};
  for (const f of row.figures) if (f?.n != null) figures[f.k] = { n: Number(f.n), of: f.of == null ? undefined : Number(f.of) };
  const { papers: paperFigure, ...rest } = figures;
  return TELLS[row.role]({ ...row, ...rest, paperFigure }).filter(Boolean);
}

export const figureOf = ({ unit }, n) => (unit === "money" ? rupees(Math.round(n)) : Math.round(n).toLocaleString("en-IN") + (unit ?? ""));

// Whether today's has been played on this device
const key = (school, who) => `gv-brief:${school}:${who}`;
const day = () => new Date().toDateString();
export const played = (school, who) => {
  try {
    return localStorage.getItem(key(school, who)) === day();
  } catch {
    return true;
  }
};
export const setPlayed = (school, who) => {
  try {
    localStorage.setItem(key(school, who), day());
  } catch {
    /* private window: the ring stays */
  }
};
