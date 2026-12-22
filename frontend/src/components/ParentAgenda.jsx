import { useState } from "react";
import { parentAgenda } from "../data/parentHome.js";

export default function ParentAgenda({ today, homework, exams, upcoming, onGo, children }) {
  const [expanded, setExpanded] = useState(false);
  const items = parentAgenda(today, homework, exams, upcoming);
  if (!items.length) return children;
  return (
    <section className="pa-card pa-agenda" aria-label="Coming up">
      <header>
        <h2 className="pa-h2">Coming up</h2>
        <button type="button" onClick={() => onGo("calendar")}>Calendar</button>
      </header>
      {items.slice(0, expanded ? items.length : 3).map(({ date, label, title, tab }, i) => (
        <button type="button" key={i} className="pa-agenda-row" data-tab={tab} onClick={() => onGo(tab)}>
          <time dateTime={date}>{date === today ? "Today" : new Date(`${date}T12:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" })}</time>
          <span><strong>{title}</strong><small>{label}</small></span>
          <span aria-hidden="true">›</span>
        </button>
      ))}
      {items.length > 3 && (
        <button type="button" className="pa-agenda-more" aria-expanded={expanded} onClick={() => setExpanded(!expanded)}>
          {expanded ? "Show less" : `Show all ${items.length}`}
        </button>
      )}
    </section>
  );
}
