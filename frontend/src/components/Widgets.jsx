import { CountUp } from "./StatCards.jsx";
import Icon from "./Icon.jsx";
import { TrendPanel, TrendStat } from "./HomeTrend.jsx";

// Home widgets, for the staff and parent Homes (styles: .hw in App.css).

// Home's tiles by what matters now: anything urgent first, then anything
// waiting or new in the last day (fresh: when its latest update was), then
// the rest as they were. Those are big; the rest stay small. With an odd
// count the last tile widens to fill.
export function arrangeTiles(raw) {
  const dayAgo = Date.now() - 864e5;
  const weight = (t) => (t.urgent ? 3 : t.badge > 0 || t.hot ? 2 : t.fresh && new Date(t.fresh) > dayAgo ? 1 : 0);
  const tiles = raw
    .map((t, i) => ({ ...t, i, w: weight(t) }))
    .sort((a, b) => b.w - a.w || a.i - b.i)
    .map(({ fresh, i, w, ...t }) => ({ ...t, big: w >= 1 }));
  let spans = tiles.reduce((n, t) => n + (t.big ? 2 : 1), 0);
  if (spans % 2) {
    // Big tiles sort first, so the last one is small
    tiles[tiles.length - 1].big = true;
    spans += 1;
  }
  return { tiles, spans };
}

// The card at the top of Home: the one thing this person should do next
// (attendance for class teachers, pending fees for the office, homework or
// fees for parents). Navy for everyone, like the landing page; tone only
// colours the status chip, and the card softly pulses when urgent.
// label: small words above the big title. status: a short chip in the
// tone's colour. pct: a thin bar under the text. cta: the button's words.
export function PriorityCard({ tone, urgent = false, label = "", title, status = "", sub, pct = null, cta, onClick, trend = null }) {
  const long = typeof title === "string" && title.length > 8;
  const head = (
    <>
      <span className="home-att-top">
        <span className="home-att-main">
          <strong className={`home-att-title${long ? " is-long" : ""}`}>{title}</strong>
          {label && <span className="home-att-label">{label}</span>}
        </span>
        {(status || sub || pct !== null) && (
          <span className="home-att-more">
            {(status || sub) && (
              <span className="home-att-line">
                {status && <span className={`home-att-status t-${tone}`}>{status}</span>}
                {sub && <span className="home-att-sub">{sub}</span>}
              </span>
            )}
            {pct !== null && (
              <span className="home-att-bar">
                <span className="home-att-bar-fill" style={{ width: `${pct}%` }} />
              </span>
            )}
          </span>
        )}
        <TrendStat trend={trend} />
      </span>
      {cta && (
        <button type="button" className="home-att-cta" onClick={onClick}>
          {cta}
          <Icon name="arrowRight" size={14} />
        </button>
      )}
    </>
  );
  // The number on the left, what it means on the right, the button wide under
  // both. With a trend (computers only): the chart in one half; the number and how
  // it's going side by side in the other, with the button under them.
  return (
    <div className={`home-att${label ? " has-label" : ""}${urgent ? " is-urgent" : ""}${trend ? " has-trend" : ""}`}>
      <div className="home-att-split">
        <div className="home-att-head">{head}</div>
        {trend && <TrendPanel trend={trend} />}
      </div>
    </div>
  );
}

