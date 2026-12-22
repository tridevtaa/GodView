import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import Icon from "./Icon.jsx";
import { paymentsSince } from "../data/api.js";
import { useFeeSnapshot } from "../data/useFeeSnapshot.js";
import { rupees, rupeesShort } from "../data/money.js";
import { localDay as iso } from "../data/dates.js";

// The bigger top card on Home (computers): under the main number, a smaller
// one with a plain phrase comparing it to last time, and one simple chart.
// Fees collected so far this month (a running total, last month as a
// dashed line).

const n = (v) => Number(v || 0).toLocaleString("en-IN");

// Computers only (the chart needs room; phones keep the slim card).
export function useWide(query = "(min-width: 761px)") {
  const [wide, setWide] = useState(() => typeof window !== "undefined" && window.matchMedia(query).matches);
  useEffect(() => {
    const mq = window.matchMedia(query);
    const on = () => setWide(mq.matches);
    mq.addEventListener("change", on);
    return () => mq.removeEventListener("change", on);
  }, [query]);
  return wide;
}

// "₹2.5 L less than this time last month", "3 more than last week"…
function compare(cur, prev, { fmt = n, than }) {
  if (cur === null || prev === null) return null;
  const diff = cur - prev;
  if (Math.round(diff) === 0) return { dir: "flat", text: `Same as ${than}` };
  return { dir: diff > 0 ? "up" : "down", text: `${fmt(Math.abs(diff))} ${diff > 0 ? "more" : "less"} than ${than}` };
}

// Fees collected so far this month, against last month by the same day.
export function useFeeTrend(schoolId, enabled, feesAt) {
  const now = new Date();
  const from = iso(new Date(now.getFullYear(), now.getMonth() - 1, 1));
  const loadTrend = useCallback(() => paymentsSince(schoolId, from), [schoolId, from]);
  const snapshot = useFeeSnapshot(enabled ? schoolId : null, feesAt, loadTrend);
  if (!enabled) return null;
  if (!snapshot) return { loading: true };
  if (snapshot.failed) return { failed: true };
  const rows = snapshot.value;

  const y = now.getFullYear();
  const m = now.getMonth();
  const length = new Date(y, m + 1, 0).getDate();
  const lastLength = new Date(y, m, 0).getDate();
  const today = now.getDate();
  const daily = Array(length).fill(0);
  const lastDaily = Array(lastLength).fill(0);
  const thisMonth = iso(now).slice(0, 7);
  for (const r of rows) {
    const day = Number(r.paid_on.slice(8, 10)) - 1;
    if (r.paid_on.slice(0, 7) === thisMonth) {
      if (day < today) daily[day] += Number(r.amount);
    } else lastDaily[day] += Number(r.amount);
  }
  const running = (list) => {
    let t = 0;
    return list.map((v) => (t += v));
  };
  const cur = running(daily).slice(0, today);
  const prev = running(lastDaily);
  const collected = cur[today - 1] ?? 0;
  const byDay = Math.min(today, lastLength);
  const lastByNow = prev[byDay - 1] ?? 0;
  const month = (k, opts = { month: "short" }) => new Date(y, m + k, 1).toLocaleDateString("en-IN", opts);

  const methods = new Map();
  for (const row of rows) {
    if (row.paid_on !== iso(now)) continue;
    methods.set(row.method || "other", (methods.get(row.method || "other") || 0) + Number(row.amount));
  }

  return {
    methods: [...methods].sort((a, b) => b[1] - a[1]),
    week: Array.from({ length: 7 }, (_, index) => {
      const date = new Date(y, m, today - 6 + index);
      const values = date.getMonth() === m ? daily : lastDaily;
      return { day: iso(date), amount: values[date.getDate() - 1] ?? 0 };
    }),
    label: "Collected this month",
    value: rupees(collected),
    note: compare(collected, lastByNow, { fmt: rupeesShort, than: "this time last month" }),
    chart: {
      cur,
      prev,
      days: Math.max(length, lastLength),
      curDays: length,
      curName: month(0),
      prevName: month(-1),
      dayName: (i, k) => `${i + 1} ${month(k)}`,
      fmt: rupees,
      axis: rupeesShort,
    },
  };
}

// A clean axis top: 1, 2, 2.5 or 5 times a power of ten, in two steps.
function niceTop(max) {
  if (max <= 0) return 1;
  const pow = 10 ** Math.floor(Math.log10(max));
  return [1, 2, 2.5, 5, 10].find((s) => s * pow * 2 >= max) * pow * 2;
}

function useWidth() {
  const ref = useRef(null);
  const [w, setW] = useState(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const ro = new ResizeObserver(([e]) => setW(Math.round(e.contentRect.width)));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, w];
}

const pathOf = (pts) => pts.map(([x, y], i) => `${i ? "L" : "M"}${x.toFixed(1)},${y.toFixed(1)}`).join(" ");

// Running total: this month solid with a soft fill, last month dashed.
// Each line is named at its end, so there's no legend to decode.
function LineChart({ cur, prev, days, curDays, curName, prevName, dayName, fmt, axis }) {
  const [ref, W] = useWidth();
  const [hover, setHover] = useState(null);
  const H = 168;
  const pad = { t: 14, r: 84, b: 24, l: 50 };
  const top = niceTop(Math.max(1, ...cur, ...prev));
  const x = (i) => pad.l + ((W - pad.l - pad.r) * i) / Math.max(1, days - 1);
  const y = (v) => pad.t + (H - pad.t - pad.b) * (1 - v / top);
  const curPts = cur.map((v, i) => [x(i), y(v)]);
  const prevPts = prev.map((v, i) => [x(i), y(v)]);
  const last = curPts[curPts.length - 1];
  const prevEnd = prevPts[prevPts.length - 1];
  // Dates of this month, which can be shorter than the axis (last month's line)
  const end = curDays - 1;
  const ticks = [0, Math.floor(curDays / 2) - 1, end];

  const onMove = (e) => {
    const box = e.currentTarget.getBoundingClientRect();
    const i = Math.round(((e.clientX - box.left - pad.l) / (W - pad.l - pad.r)) * (days - 1));
    setHover(i >= 0 && i < days ? i : null);
  };

  return (
    <div className="trend-chart" ref={ref}>
      {W > 0 && (
        <svg
          width={W}
          height={H}
          onMouseMove={onMove}
          onMouseLeave={() => setHover(null)}
          role="img"
          aria-label={`${curName} so far ${fmt(cur[cur.length - 1] ?? 0)}; ${prevName} in all ${fmt(prev[prev.length - 1] ?? 0)}`}
        >
          {[0.5, 1].map((t) => (
            <g key={t}>
              <line x1={pad.l} x2={W - pad.r} y1={y(top * t)} y2={y(top * t)} className="trend-grid" />
              <text x={pad.l - 8} y={y(top * t) + 4} className="trend-axis" textAnchor="end">
                {axis(top * t)}
              </text>
            </g>
          ))}
          <line x1={pad.l} x2={W - pad.r} y1={y(0)} y2={y(0)} className="trend-base" />
          {ticks.map((i) => (
            <text key={i} x={x(i)} y={H - 6} className="trend-axis" textAnchor={i === 0 ? "start" : i === end ? "end" : "middle"}>
              {dayName(i, 0)}
            </text>
          ))}

          {prevPts.length > 1 && <path d={pathOf(prevPts)} className="trend-line-prev" />}
          {curPts.length > 0 && <path d={`${pathOf(curPts)} L${last[0]},${y(0)} L${curPts[0][0]},${y(0)} Z`} className="trend-area" />}
          {curPts.length > 1 && <path d={pathOf(curPts)} className="trend-line" />}

          {prevEnd && (
            <text x={prevEnd[0] + 10} y={prevEnd[1] + 4} className="trend-end is-prev">
              {prevName}
            </text>
          )}
          {last && (
            <>
              <circle cx={last[0]} cy={last[1]} r="5" className="trend-dot" />
              {/* Away from last month's name when the two ends meet, clear of the axis */}
              <text x={last[0] + 10} y={last[1] + (prevEnd && last[1] >= prevEnd[1] && y(0) - last[1] > 24 ? 18 : -8)} className="trend-end">
                {curName} so far
              </text>
            </>
          )}

          {hover !== null && <line x1={x(hover)} x2={x(hover)} y1={pad.t} y2={y(0)} className="trend-cross" />}
        </svg>
      )}
      {hover !== null && (
        <div className="trend-tip" style={{ left: Math.min(Math.max(x(hover), 90), W - 90) }}>
          {hover < cur.length && (
            <span>
              {dayName(hover, 0)} <b>{fmt(cur[hover])}</b>
            </span>
          )}
          {hover < prev.length && (
            <span className="is-muted">
              {dayName(hover, -1)} <b>{fmt(prev[hover])}</b>
            </span>
          )}
        </div>
      )}
    </div>
  );
}

// How it's going, beside the card's main number.
export function TrendStat({ trend }) {
  if (!trend) return null;
  if (trend.loading) return <span className="trend-stat is-loading" aria-busy="true" />;
  const { label, value, note, extra } = trend;
  return (
    <span className="trend-stat">
      <span className="trend-label">{label}</span>
      <strong className="trend-value-big">{value}</strong>
      {note && (
        <span className={`trend-note is-${note.dir}`}>
          {note.dir !== "flat" && <Icon name={note.dir === "up" ? "arrowUp" : "arrowDown"} size={13} />}
          {note.text}
        </span>
      )}
      {extra && <span className="trend-extra">{extra}</span>}
    </span>
  );
}

// The chart, on its own.
export function TrendPanel({ trend }) {
  if (!trend) return null;
  if (trend.loading) return <div className="home-trend is-loading" aria-busy="true" />;
  const { chart } = trend;
  return <div className="home-trend"><LineChart {...chart} /></div>;
}
