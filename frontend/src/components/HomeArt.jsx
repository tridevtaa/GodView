// The small chart on each of Home's cards (data/homeFacts.js says which).
// Decoration for what the words already say, so screen readers skip it.
export default function HomeArt({ art }) {
  if (!art) return null;
  if (art.kind === "ring" || art.kind === "done") {
    const done = art.kind === "done";
    const share = done ? 1 : Math.max(0, Math.min(1, art.share));
    const c = 2 * Math.PI * 19;
    return (
      <svg className={`ha-ring t-${done ? "good" : art.tone}`} viewBox="0 0 46 46" width={46} height={46} aria-hidden="true">
        <circle cx="23" cy="23" r="19" className="ha-track" />
        {share > 0 && <circle cx="23" cy="23" r="19" className="ha-fill" strokeDasharray={`${c * share} ${c}`} transform="rotate(-90 23 23)" />}
        {!done && share > .04 && share < .96 && (
          <circle className="ha-end" cx={23 + 19 * Math.sin(2 * Math.PI * share)} cy={23 - 19 * Math.cos(2 * Math.PI * share)} r={2.9} />
        )}
        {done && <path d="M15.5 23.5l5 5 10-10.5" className="ha-tick" />}
      </svg>
    );
  }
  if (art.kind === "split") {
    return (
      <span className="ha-split" aria-hidden="true">
        {art.parts.map(([n, tone], i) => n > 0 && <i key={i} className={`t-${tone}`} style={{ flexGrow: n }} />)}
      </span>
    );
  }
  if (art.kind === "steps") {
    return (
      <span className="ha-steps" aria-hidden="true">
        {Array.from({ length: Math.min(12, art.total) }, (_, i) => <i key={i} className={i < art.on ? "is-on" : ""} />)}
      </span>
    );
  }
  const top = Math.max(1, ...art.values);
  if (art.kind === "heat") {
    // The month, Monday first: the more, the darker
    return (
      <span className="ha-heat" aria-hidden="true">
        {art.values.map((v, i) => (
          <i key={i} className={v ? "" : "is-zero"} style={{ gridColumnStart: i ? undefined : art.lead + 1, opacity: v ? 0.25 + 0.75 * (v / top) : undefined }} />
        ))}
      </span>
    );
  }
  return (
    <span className="ha-bars" aria-hidden="true">
      {art.values.map((v, i) => (
        <span key={i} className={i === art.on ? "is-on" : ""}>
          <i style={{ height: 4 + (36 * v) / top }} className={v ? "" : "is-zero"} />
          {art.labels?.[i]}
        </span>
      ))}
    </span>
  );
}

export const beside = (art) => art?.kind === "ring" || art?.kind === "done";
