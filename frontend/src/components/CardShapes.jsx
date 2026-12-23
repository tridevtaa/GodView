import { Photo, initials } from "./PersonCard.jsx";
import { picUrl } from "../data/icons.js";

// A fact's lines and chart, drawn in the shape that suits what the card is
// about: seats as chairs, payments as receipts, people as faces. The shape
// comes from data/cardLooks.json; the app has the same ones
// (mobile/lib/widgets/card_shapes.dart). Null when there's nothing to draw.
//
// open: what a line does when tapped ({ href } or { onClick }), if anything.
// people: id to student, for their photo and class.
export default function CardShape({ shape, fact, open = () => null, people }) {
  const { rows = [], art } = fact;
  const shares = rows.filter((r) => r.share != null);
  const pct = (v) => ({ width: `${Math.max(0, Math.min(1, v)) * 100}%` });
  const tone = (r) => `t-${r.tone ?? "brand"}`;
  const line = (r, className, inside) => <Line key={r.key} className={className} to={open(r)}>{inside}</Line>;
  const block = (r, top, under, more = "") => line(r, `cs-block ${more}`, <><b>{top}</b>{under !== "" && <span>{under}</span>}</>);
  const legend = () => (
    <span className="cs-key">
      {rows.map((r) => <span key={r.key} className={tone(r)}><i />{r.label} <b>{r.value}</b></span>)}
    </span>
  );
  const columns = (values, labels, on) => {
    const top = Math.max(values.every((v) => v <= 1) ? 0.01 : 1, ...values);
    return (
      <span className="cs-bars">
        {values.map((v, i) => (
          <span key={i} className={i === on ? "is-on" : ""}>
            <i className={v <= 0 ? "is-zero" : on == null || on === i ? "is-full" : ""} style={{ height: 4 + (34 * v) / top }} />
            <em>{labels[i]}</em>
          </span>
        ))}
      </span>
    );
  };

  if (rows.length) {
    switch (shape) {
      case "faces":
        return (
          <span className="cs-even" style={{ "--min": "100px" }}>
            {rows.map((r, i) => <Face key={r.key} r={r} i={i} to={open(r)} person={people?.get(r.student)} />)}
          </span>
        );
      case "slots":
        return <span className="cs-even is-slots" style={{ "--min": "82px" }}>{rows.map((r) => block(r, r.label.replace(/^\d+\. /, ""), r.value))}</span>;
      case "tiles":
        return <span className="cs-even is-tiles" style={{ "--min": "76px" }}>{rows.map((r) => block(r, r.value, r.label, `is-${r.tone ?? "brand"}`))}</span>;
      case "tags":
        return <span className="cs-even is-tags" style={{ "--min": "88px" }}>{rows.map((r) => block(r, r.value, r.label))}</span>;
      case "slips":
      case "void":
        return (
          <span className={`cs-even is-slips${shape === "void" ? " is-void" : ""}`} style={{ "--min": "96px" }}>
            {rows.map((r) => line(r, "cs-block", <><span>{r.label.split(": ").at(-1)}</span><b>{r.value}</b></>))}
          </span>
        );
      case "notes":
        return <span className="cs-even is-notes" style={{ "--min": "88px" }}>{rows.map((r) => block(r, r.label, r.value))}</span>;
      case "leaf":
        return (
          <span className="cs-even is-leaves" style={{ "--min": "122px" }}>
            {rows.map((r) => {
              const [day, month] = String(r.value).split(" ");
              const [what, sub] = r.label.split(" · ");
              return line(r, "cs-leaf", <><span className="cs-page"><em>{month}</em><strong>{day}</strong></span><span className="cs-who"><b className={sub ? "" : "is-two"}>{what}</b>{sub && <span>{sub}</span>}</span></>);
            })}
          </span>
        );
      case "swing":
        if (rows.length > 1) {
          const top = Math.max(1, Number(rows[0].value) || 0, Number(rows[1].value) || 0);
          return (
            <span className="cs-swing">
              {rows.slice(0, 2).map((r, i) => (
                <span key={r.key}>
                  <i style={{ width: `${Math.max(5, ((Number(r.value) || 0) / top) * 100)}%`, "--t": i ? "#ef7f5a" : "#41a690" }} />
                  <span><b>{r.value}</b> {r.label.split(" ")[0].toLowerCase()}</span>
                </span>
              ))}
            </span>
          );
        }
        break;
      case "funnel":
        return <span className="cs-funnel">{rows.map((r, i) => <span key={r.key} style={{ "--mix": `${(i / rows.length) * 100}%` }}><b>{r.value}</b><span>{r.label}</span></span>)}</span>;
      case "key":
        return legend();
      default:
    }
  }
  if (shares.length) {
    switch (shape) {
      case "podium": {
        const top = Math.max(...shares.map((r) => r.share)) || 1;
        return <span className="cs-podium">{shares.map((r) => <span key={r.key}><span>{r.label}</span><i style={{ height: 24 + 20 * (r.share / top) }}>{r.value}</i></span>)}</span>;
      }
      case "books":
      case "compare": {
        const list = shape === "compare" && art?.kind === "ring" && shares.length < 2 ? [{ key: "now", label: "Last 30 days", value: fact.value, share: art.share }, ...shares] : shares;
        return <span className={`cs-rows is-${shape}`}>{list.map((r) => <span key={r.key}><b>{r.label.replace(/ · (Grade|Class) /, " · ")}</b><span className="cs-bar"><i style={pct(r.share)} /></span><em>{r.value}</em></span>)}</span>;
      }
      case "beads":
        return (
          <span className="cs-rows is-beads">
            {shares.map((r) => {
              const on = Math.round(r.share * 10);
              return <span key={r.key}><b>{r.label}</b><span className="cs-wire">{Array.from({ length: 10 }, (_, i) => <i key={i} className={`${i < on ? "is-on" : ""}${i === on ? " is-gap" : ""}`} />)}</span><em>{r.value}</em></span>;
            })}
          </span>
        );
      case "fill":
        return <span className="cs-fills">{shares.map((r) => <span key={r.key}><i style={pct(Math.max(0.02, r.share))} /><b>{r.label}</b><b>{r.value}</b></span>)}</span>;
      case "goals":
        return (
          <span className="cs-goals">
            {shares.map((r) => line(r, "cs-goal", <><span><b>{r.label}</b><span>{r.value}</span><b>{Math.round(r.share * 100)}%</b></span><span className="cs-bar"><i style={pct(r.share)} /></span></>))}
          </span>
        );
      case "bars":
        if (!art?.labels) return columns(shares.map((r) => r.share), shares.map((r) => `${r.label} ${r.value}`), null);
        break;
      default:
    }
  }
  if (shape === "dots" || shape === "chairs") {
    const m = /^(\d+) of (\d+)/.exec(`${fact.value} ${fact.text}`);
    const [on, all] = m ? [Number(m[1]), Number(m[2])] : [0, 0];
    if (all) {
      const count = Math.min(all, shape === "chairs" ? 32 : 30);
      // Never none when there are some, nor all when there aren't
      const lit = on <= 0 ? 0 : on >= all ? count : Math.min(Math.max(1, count - 1), Math.max(1, Math.round((on / all) * count)));
      return <span className={`cs-${shape}`}>{Array.from({ length: count }, (_, i) => <i key={i} className={i < lit ? "is-on" : ""} />)}</span>;
    }
    return null;
  }
  if (art?.kind === "bars" && art.labels && (shape === "bars" || shape === "coins")) {
    if (shape === "bars") return columns(art.values, art.labels, art.on);
    const top = Math.max(1, ...art.values);
    return (
      <span className="cs-coins">
        {art.values.map((v, i) => (
          <span key={i} className={i === art.on ? "is-on" : ""}>
            <span>{v > 0 ? Array.from({ length: Math.max(1, Math.round((v / top) * 5)) }, (_, k) => <i key={k} />) : <u />}</span>
            <em>{art.labels[i]}</em>
          </span>
        ))}
      </span>
    );
  }
  if (shape === "heat" && art?.kind === "heat") {
    const top = Math.max(1, ...art.values);
    return <span className="cs-heat">{art.values.map((v, i) => <i key={i} style={v > 0 ? { background: "var(--main)", opacity: 0.25 + 0.75 * (v / top) } : undefined} />)}</span>;
  }
  if (shape === "buses" && art?.kind === "buses" && art.total > 0) {
    const count = Math.min(6, art.total);
    const ok = Math.min(count, Math.ceil((art.ok / art.total) * count));
    return <><span className="cs-buses">{Array.from({ length: count }, (_, i) => <img key={i} className={i < ok ? "" : "is-off"} src={picUrl("school-bus")} alt="" width={34} height={34} />)}</span>{legend()}</>;
  }
  if (shape === "route" && art?.kind === "steps" && art.total > 1) {
    return <span className="cs-route" style={{ "--done": Math.max(0, art.on - 1) / (art.total - 1) }}>{Array.from({ length: art.total }, (_, i) => <i key={i} className={i < art.on ? "is-on" : ""} />)}</span>;
  }
  if (shape === "split" && art?.kind === "split" && art.parts.some(([k]) => k > 0)) {
    return <><span className="cs-split">{art.parts.map(([k, t], i) => k > 0 && <i key={i} className={`t-${t}`} style={{ flexGrow: k }} />)}</span>{rows.length > 0 && legend()}</>;
  }
  if (!rows.length) return null;
  return <span className="cs-lines">{rows.map((r) => line(r, "", <><b>{r.label}</b><span>{r.value}</span></>))}</span>;
}

// A line that opens something is a link or a button; the rest are just words.
function Line({ to, className, children, ...rest }) {
  if (to?.href) return <a className={className} href={to.href} {...rest}>{children}</a>;
  if (to?.onClick) return <button type="button" className={className} onClick={to.onClick} {...rest}>{children}</button>;
  return <span className={className} {...rest}>{children}</span>;
}

const TITLE = /^(mr|mrs|ms|miss|dr|er|smt|shri)\.?$/i;
function Face({ r, i, to, person }) {
  // "Asha: Relay" is Asha, for the relay
  const [name, ...what] = r.label.split(": ");
  const words = name.trim().split(/\s+/);
  const short = words.length > 1 && TITLE.test(words[0]) ? `${words[0]} ${words[1]}` : words[0];
  const sub = what.length ? what.join(": ") : r.value !== "" ? r.value : person?.klass?.replace(/^(Grade|Class) /, "") ?? "";
  return (
    <Line className="cs-face" to={to} title={name} aria-label={r.phone ? `Call ${name}` : `${name}${sub ? `, ${sub}` : ""}`}>
      {person ? <Photo person={person} className="cs-photo" /> : <span className={`cs-photo is-${i % 3}`}>{initials(name)}</span>}
      <span className="cs-who"><b>{short}</b>{sub !== "" && <span>{sub}</span>}</span>
    </Line>
  );
}
