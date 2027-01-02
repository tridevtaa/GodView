import { Photo, initials } from "./PersonCard.jsx";

// What's drawn under a card's words. A handful of quiet drawings, so Home
// reads as one: people are faces, days are slim bars, parts of a whole are one
// line, and the rest is a name and its figure. data/cardLooks.json says what a
// card is about (the app draws the same table in
// mobile/lib/widgets/card_shapes.dart). Null when there's nothing to draw.
//
// open: what a line does when tapped ({ href } or { onClick }), if anything.
// people: id to student, for their photo and class.
const SHARES = new Set(["books", "compare", "beads", "fill", "goals", "podium"]);

export default function CardShape({ shape, fact, open = () => null, people }) {
  const { rows = [], art } = fact;
  const wide = (v) => ({ width: `${Math.max(0, Math.min(1, v)) * 100}%` });

  if (rows.length && shape === "faces") {
    return <span className="cs-faces">{rows.map((r, i) => <Face key={r.key} r={r} i={i} to={open(r)} person={people?.get(r.student)} />)}</span>;
  }
  if (rows.length && shape === "leaf") {
    return (
      <span className="cs-dates">
        {rows.map((r) => {
          const [day, month] = String(r.value).split(" ");
          const [what, sub] = r.label.split(" · ");
          return <Line key={r.key} to={open(r)}><strong>{day}<em>{month}</em></strong><span className="cs-who"><b>{what}</b>{sub && <span>{sub}</span>}</span></Line>;
        })}
      </span>
    );
  }

  // Parts of a whole: one line, and each part's figure under it (with its
  // colour, when the figure on top is one of the parts)
  const split = art?.kind === "split" && art.parts.filter(([k]) => k > 0);
  if (split?.length && ["split", "swing", "tiles"].includes(shape)) {
    return (
      <>
        <span className="cs-split">{split.map(([k, t], i) => <i key={i} className={`t-${t}`} style={{ flexGrow: k }} />)}</span>
        {rows.length > 0 && <span className="cs-cols">{rows.map((r) => <span key={r.key}><b>{r.value}</b><span>{rows.length < split.length && <i className={`t-${r.tone}`} />}{r.label.replace(" or inactive", "")}</span></span>)}</span>}
      </>
    );
  }

  // How far along each one is
  const shares = rows.filter((r) => r.share != null);
  // (the same full line under each says nothing: just their figures then)
  if (shares.length && (SHARES.has(shape) || (shape === "bars" && !art?.labels)) && (shape === "goals" || shares.some((r) => r.share < 1))) {
    const list = shape === "compare" && art?.kind === "ring" && shares.length < 2 ? [{ key: "now", label: "Last 30 days", value: fact.value, share: art.share }, ...shares] : shares;
    return (
      <span className={`cs-shares${shape === "goals" ? " is-goals" : ""}`}>
        {list.map((r) => <Line key={r.key} to={open(r)}><span><b>{r.label}</b><em>{r.value}</em></span><span className="cs-bar"><i style={wide(r.share)} /></span></Line>)}
      </span>
    );
  }
  if (shape === "dots" || shape === "chairs") {
    const m = /^(\d+) of (\d+)/.exec(`${fact.value} ${fact.text}`);
    return m && Number(m[2]) ? <span className="cs-bar"><i style={wide(Number(m[1]) / Number(m[2]))} /></span> : null;
  }

  // Days, or anything else counted side by side
  if (art?.kind === "bars" && art.labels && (shape === "bars" || shape === "coins")) {
    const top = Math.max(...art.values) || 1;
    return (
      <span className="cs-bars">
        {art.values.map((v, i) => (
          <span key={i} className={i === art.on ? "is-on" : ""}>
            <i style={{ "--h": v > 0 ? Math.max(0.12, v / top) : 0 }} />
            <em>{art.labels[i]}</em>
          </span>
        ))}
      </span>
    );
  }
  if (shape === "heat" && art?.kind === "heat") {
    const top = Math.max(1, ...art.values);
    // The whole month, the days to come still empty
    const now = new Date();
    const days = Math.max(art.values.length, new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate());
    return <span className="cs-heat">{Array.from({ length: days }, (_, i) => art.values[i] ?? 0).map((v, i) => <i key={i} style={v > 0 ? { background: "var(--main)", opacity: 0.25 + 0.75 * (v / top) } : undefined} />)}</span>;
  }
  if (shape === "route" && art?.kind === "steps" && art.total > 1) {
    return <span className="cs-steps">{Array.from({ length: art.total }, (_, i) => <i key={i} className={i < art.on ? "is-on" : ""} />)}</span>;
  }
  if (!rows.length) return null;
  return <span className="cs-lines">{rows.map((r) => <Line key={r.key} to={open(r)}><b>{r.label}</b><span>{r.value}</span></Line>)}</span>;
}

// A line that opens something is a link or a button; the rest are just words.
function Line({ to, children, ...rest }) {
  if (to?.href) return <a href={to.href} {...rest}>{children}</a>;
  if (to?.onClick) return <button type="button" onClick={to.onClick} {...rest}>{children}</button>;
  return <span {...rest}>{children}</span>;
}

const TITLE = /^(mr|mrs|ms|miss|dr|er|smt|shri)\.?$/i;
function Face({ r, i, to, person }) {
  // "Asha: Relay" is Asha, for the relay; "Asha(13)" is Asha
  const [name, ...what] = r.label.split(": ");
  const words = name.replace(/\(.*$/, "").trim().split(/\s+/);
  const short = words.length > 1 && TITLE.test(words[0]) ? `${words[0]} ${words[1]}` : words[0];
  const sub = what.length ? what.join(": ") : r.value !== "" ? r.value : person?.klass?.replace(/^(Grade|Class) /, "") ?? "";
  return (
    <Line className="cs-face" to={to} title={name} aria-label={r.phone ? `Call ${name}` : `${name}${sub ? `, ${sub}` : ""}`}>
      {person ? <Photo person={person} className="cs-photo" /> : <span className={`cs-photo is-${i % 3}`}>{initials(name)}</span>}
      <span className="cs-who"><b>{short}</b>{sub !== "" && <span>{sub}</span>}</span>
    </Line>
  );
}
