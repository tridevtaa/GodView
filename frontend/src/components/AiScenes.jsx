// The drawings the AI staff tell their day with (data/aiStory.js says which),
// each of something from their own work, 320 by 190. Every piece has its place
// in the order it appears (--i), used only while a story plays (.is-live).
// The app draws the same ones in mobile/lib/widgets/ai_scenes.dart.
const BLUE = "#3d7fd6";
const PALE = "#e6edf7";
const INK = "#1e293b";
const SOFT = "#8a93a3";
const AMBER = "#f0a02b";
const range = (n) => Array.from({ length: n }, (_, i) => i);
const at = (i) => ({ className: "sc", style: { "--i": i } });
const letter = (day) => new Date(`${day}T00:00`).toLocaleDateString("en-IN", { weekday: "narrow" });
const Word = ({ x, y, children, ...rest }) => (
  <text x={x} y={y} fill={SOFT} fontSize="11.5" fontWeight="500" textAnchor="middle" {...rest}>
    {children}
  </text>
);

// Messages on a wall: answered ones ticked, the others still open
function Chats({ open }) {
  const all = 20;
  const done = all - Math.min(all, Math.ceil(open));
  return range(all).map((i) => {
    const ok = i < done;
    return (
      <g key={i} transform={`translate(${25 + (i % 5) * 56} ${12 + Math.floor(i / 5) * 44})`}>
        <g {...at(i)}>
          <path d="M8 0h30a8 8 0 0 1 8 8v12a8 8 0 0 1-8 8H18l-9 7v-7H8a8 8 0 0 1-8-8V8a8 8 0 0 1 8-8Z" fill={ok ? BLUE : "#fff6e6"} stroke={ok ? "none" : AMBER} strokeWidth="1.6" />
          {ok ? <path d="m16 14 5 5 9-10" fill="none" stroke="#fff" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" /> : [14, 23, 32].map((x) => <circle key={x} cx={x} cy="14" r="2.3" fill={AMBER} />)}
        </g>
      </g>
    );
  });
}

// A classroom from the front: the empty places are those who are away
function Desks({ away }) {
  const gone = new Set([11, 3, 17, 8, 20, 5, 14, 1, 22, 9, 18, 6].slice(0, Math.min(12, away)));
  return range(24).map((i) => (
    <g key={i} transform={`translate(${20 + (i % 8) * 36} ${14 + Math.floor(i / 8) * 60})`}>
      <g {...at(i)}>
        {gone.has(i) ? <circle cx="14" cy="11" r="9" fill="none" stroke={AMBER} strokeWidth="1.8" strokeDasharray="3.5 3.5" /> : <path d="M14 1a9 9 0 0 1 9 9v0a9 9 0 0 1-18 0 9 9 0 0 1 9-9ZM2 34c0-9 5-13 12-13s12 4 12 13Z" fill={BLUE} />}
        <rect x="-1" y="30" width="30" height="8" rx="3" fill={gone.has(i) ? "#fbe3bb" : "#c9d6ea"} />
      </g>
    </g>
  ));
}

// A week of coins, a pile for each day
function Coins({ week }) {
  const top = Math.max(1, ...week.map((d) => Number(d.n)));
  return week.map((d, x) => {
    const high = Number(d.n) > 0 ? Math.max(1, Math.round((12 * d.n) / top)) : 0;
    return (
      <g key={d.day} transform={`translate(${34 + x * 42} 0)`}>
        <ellipse cx="0" cy="161" rx="17" ry="5" fill={PALE} />
        {range(high).map((i) => (
          <g key={i} {...at(x * 2 + i)}>
            <path d={`M-16 ${150 - i * 11}v7a16 5.5 0 0 0 32 0v-7Z`} fill="#dd962a" />
            <ellipse cx="0" cy={150 - i * 11} rx="16" ry="5.5" fill="#f8c64e" />
            <ellipse cx="0" cy={150 - i * 11} rx="10.5" ry="3.3" fill="none" stroke="#e2a233" strokeWidth="1.2" />
          </g>
        ))}
        <Word x="0" y="184" fill={x === 5 ? INK : SOFT} fontWeight={x === 5 ? 700 : 500}>
          {letter(d.day)}
        </Word>
      </g>
    );
  });
}

// Homes at night: a window is lit for the families with nothing overdue
function Windows({ lit }) {
  const on = lit < 1 ? Math.min(61, Math.round(62 * lit)) : 62;
  // Dark ones spread about rather than in a block
  const order = range(62).sort((a, b) => ((a * 37 + 11) % 67) - ((b * 37 + 11) % 67));
  const bright = new Set(order.slice(0, on));
  return (
    <>
      <rect x="8" y="4" width="304" height="176" rx="18" fill="#18233b" />
      <circle cx="284" cy="30" r="11" fill="#f4e3b0" />
      <circle cx="279" cy="27" r="10" fill="#18233b" />
      {[
        [26, 62, 4],
        [104, 34, 6],
        [216, 52, 4],
      ].map(([x, y, w], b) => (
        <rect key={b} x={x} y={y} width={w * 17 + 8} height={180 - y} rx="5" fill={["#2c3a5a", "#33446b", "#2c3a5a"][b]} />
      ))}
      {range(62).map((i) => {
        const [x, y, w, from] = i < 16 ? [32, 70, 4, 0] : i < 46 ? [110, 43, 6, 16] : [222, 60, 4, 46];
        const k = i - from;
        return <rect key={i} {...at(bright.has(i) ? 4 + (i % 16) : 0)} x={x + (k % w) * 17} y={y + Math.floor(k / w) * 26} width="11" height="15" rx="2" fill={bright.has(i) ? "#ffd56b" : "#1c2741"} />;
      })}
    </>
  );
}

// Everyone along the time they came, and the line they should have come by
function Arrivals({ came, late }) {
  const first = Math.min(...came, late - 15);
  const last = Math.max(...came, late + 15);
  const x = (m) => 18 + (284 * (m - first)) / (last - first);
  const hour = (m) => `${Math.floor(m / 60) % 12 || 12}:${String(m % 60).padStart(2, "0")}`;
  const piles = {};
  const r = came.length > 40 ? 5 : 7;
  return (
    <>
      <rect x={x(late)} y="6" width={320 - x(late)} height="150" rx="10" fill="#fdf3e0" />
      <rect x="0" y="156" width="320" height="6" rx="3" fill={PALE} />
      {[...came].sort((a, b) => a - b).slice(0, 80).map((m, i) => {
        const on = m <= late;
        // The pile never stands across the line
        const pile = Math.round((x(m) - x(late) - r) / (2 * r + 2)) * (2 * r + 2);
        const px = Math.max(r, Math.min(320 - r, x(late) + (on ? Math.min(pile, -2 * r - 2) + r : Math.max(pile, 0) + r + 2)));
        const up = (piles[px] = (piles[px] ?? -1) + 1);
        return <circle key={i} {...at(i)} cx={px} cy={156 - r - 1 - up * (2 * r + 1.5)} r={r} fill={on ? BLUE : AMBER} />;
      })}
      <path d={`M${x(late)} 6V162`} stroke={INK} strokeWidth="2.5" strokeLinecap="round" />
      <Word x={x(late)} y="181" fill={INK} fontWeight="700">
        {hour(late)}
      </Word>
      {x(late) > 60 && <Word x="2" y="181" textAnchor="start">{hour(first)}</Word>}
      {x(late) < 260 && <Word x="318" y="181" textAnchor="end">{hour(last)}</Word>}
    </>
  );
}

// Files on two shelves: outlines are the ones still missing
function Shelf({ lit }) {
  const on = Math.min(lit < 1 ? 27 : 28, Math.round(28 * lit));
  return (
    <>
      {[88, 180].map((y) => (
        <rect key={y} x="14" y={y} width="292" height="7" rx="3.5" fill="#cfd8e6" />
      ))}
      {range(28).map((i) => {
        const high = 54 + ((i * 7) % 5) * 5;
        const base = i < 14 ? 87 : 179;
        const has = i < on;
        return (
          <g key={i} {...at(i * 0.7)}>
            <rect x={22.5 + (i % 14) * 20} y={base - high} width="15" height={high} rx="3.5" fill={has ? [BLUE, "#6ea3e6", "#2b61ad", "#9cc0ef"][(i * 3) % 4] : "#fff"} stroke={has ? "none" : "#c2cbd8"} strokeWidth="1.4" strokeDasharray={has ? "" : "3.5 3"} />
            {has && <rect x={26 + (i % 14) * 20} y={base - high + 10} width="8" height="12" rx="1.5" fill="#fff" opacity="0.85" />}
          </g>
        );
      })}
    </>
  );
}

// Families on their way to the school's gate
function Door({ n }) {
  return (
    <>
      <rect x="0" y="158" width="320" height="6" rx="3" fill={PALE} />
      <path d="M214 158V74l46-34 46 34v84Z" fill="#cfdcf0" />
      <path d="M206 78 260 36l54 42" fill="none" stroke={BLUE} strokeWidth="8" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M244 158v-40a16 16 0 0 1 32 0v40Z" fill={INK} />
      <circle cx="260" cy="78" r="10" fill="#fff" />
      <path d="M260 72v6l4 3" fill="none" stroke={INK} strokeWidth="2" strokeLinecap="round" />
      {range(Math.min(6, n)).map((i) => (
        <g key={i} transform={`translate(${188 - i * 34} 0)`}>
          <g {...at(3 + i * 2)}>
            <circle cx="0" cy="108" r="8" fill={i % 2 ? "#6ea3e6" : BLUE} />
            <path d="M-9 158v-27a9 11 0 0 1 18 0v27Z" fill={i % 2 ? "#6ea3e6" : BLUE} />
            <circle cx="-13" cy="131" r="5.5" fill={AMBER} />
            <path d="M-19 158v-13a6 7 0 0 1 12 0v13Z" fill={AMBER} />
          </g>
        </g>
      ))}
    </>
  );
}

// A row of chairs for each class, the emptiest first
function Seats({ classes }) {
  const rows = [...classes].sort((a, b) => a.n / a.of - b.n / b.of).slice(0, 5);
  const gap = 180 / rows.length;
  return rows.map((c, y) => {
    const on = c.n >= c.of ? 11 : Math.min(10, Math.round((11 * c.n) / c.of));
    return (
      <g key={c.name} transform={`translate(0 ${5 + y * gap + gap / 2})`}>
        <Word x="8" y="4" textAnchor="start" fill={INK}>
          {c.name.length > 11 ? `${c.name.slice(0, 10)}…` : c.name}
        </Word>
        {range(11).map((i) => (
          <g key={i} {...at(y * 3 + i)}>
            <path d={`M${84 + i * 16.5} -10h9a2 2 0 0 1 2 2v9h-13v-9a2 2 0 0 1 2-2Zm-3 13h15v3.5h-2v5h-2.5v-5h-6v5h-2.5v-5h-2Z`} fill={i < on ? BLUE : "#d3deee"} />
          </g>
        ))}
        <Word x="314" y="4" textAnchor="end">
          {c.n}/{c.of}
        </Word>
      </g>
    );
  });
}

// From the exam before to the last one, a line for each child
function Falls({ falls }) {
  const top = Math.max(...falls.map((f) => f.was));
  const low = Math.min(...falls.map((f) => f.now));
  const y = (v) => 18 + (150 * (top - v)) / Math.max(1, top - low);
  // Names keep clear of each other
  const ends = [...falls].sort((a, b) => b.now - a.now).map((f) => ({ ...f, y: y(f.now) }));
  ends.forEach((e, i) => i && (e.y = Math.max(e.y, ends[i - 1].y + 17)));
  const over = Math.max(0, (ends.at(-1)?.y ?? 0) - 178);
  return ends.map((f, i) => (
    <g key={f.name + i} {...at(i * 3)}>
      <path d={`M46 ${y(f.was)}C110 ${y(f.was)} 120 ${y(f.now)} 178 ${y(f.now)}`} fill="none" stroke={i % 2 ? "#6ea3e6" : BLUE} strokeWidth="3.5" strokeLinecap="round" />
      <circle cx="46" cy={y(f.was)} r="5" fill="#fff" stroke={i % 2 ? "#6ea3e6" : BLUE} strokeWidth="3" />
      <circle cx="178" cy={y(f.now)} r="6" fill={AMBER} />
      <Word x="34" y={y(f.was) + 4} textAnchor="end">
        {ends.findIndex((e) => Math.abs(y(e.was) - y(f.was)) < 13) === i ? f.was : ""}
      </Word>
      <Word x="194" y={f.y - over * (i / Math.max(1, ends.length - 1)) + 4} textAnchor="start" fill={INK}>
        <tspan fontWeight="700">{f.now}%</tspan> {f.name.length > 15 ? `${f.name.slice(0, 14)}…` : f.name}
      </Word>
    </g>
  ));
}

// The class register: a column for each day, filled as far as the class was
function Register({ days }) {
  const w = 300 / days.length;
  return days.map((d, x) => {
    const on = Math.round((10 * d.n) / Math.max(1, d.of));
    const last = x === days.length - 1;
    return (
      <g key={d.day} transform={`translate(${10 + x * w + (w - 34) / 2} 0)`}>
        {range(10).map((i) => (
          <g key={i} {...at(x * 2 + i)}>
            <rect x="0" y={148 - i * 15.5} width="34" height="12" rx="4" fill={i < on ? (last ? BLUE : "#a9c5ec") : "#eef1f5"} />
          </g>
        ))}
        <Word x="17" y="180" fill={last ? INK : SOFT} fontWeight={last ? 700 : 500}>
          {letter(d.day)}
        </Word>
      </g>
    );
  });
}

// A road with a sign for each paper, in the order they run out
function Road({ ends }) {
  const w = 320 / ends.length;
  const today = new Date().setHours(0, 0, 0, 0);
  const lines = (name) => {
    const out = [""];
    for (const word of name.split(" ")) {
      if (out.at(-1) && `${out.at(-1)} ${word}`.length > 12) out.push(word);
      else out[out.length - 1] = `${out.at(-1)} ${word}`.trim();
    }
    return out.slice(0, 2);
  };
  return (
    <>
      <rect x="0" y="146" width="320" height="34" rx="10" fill="#38445a" />
      <path d="M10 163H310" stroke="#fff" strokeWidth="3" strokeDasharray="16 13" strokeLinecap="round" />
      {ends.map((e, i) => {
        const left = Math.round((new Date(`${e.on}T00:00`) - today) / 864e5);
        const color = left < 0 ? "#d4513b" : left <= 30 ? AMBER : BLUE;
        const words = [...lines(e.what ?? e.name)];
        return (
          <g key={i} transform={`translate(${w * (i + 0.5)} 0)`}>
            <g {...at(2 + i * 4)}>
              <rect x="-2.5" y="86" width="5" height="64" rx="2.5" fill="#9aa5b6" />
              <rect x={-Math.min(38, w / 2 - 3)} y="14" width={Math.min(76, w - 6)} height="76" rx="12" fill={color} />
              <text textAnchor="middle" fill="#fff" fontSize="19" fontWeight="700" y="42">
                {left < 0 ? "Ended" : left}
              </text>
              <text textAnchor="middle" fill="#fff" fontSize="9.5" fontWeight="600" y={left < 0 ? 55 : 54}>
                {left < 0 ? "" : left === 1 ? "day" : "days"}
              </text>
              {words.map((t, k) => (
                <text key={t} textAnchor="middle" fill="#fff" fontSize="9.5" fontWeight="600" y={(words.length > 1 ? 68 : 74) + k * 12}>
                  {t}
                </text>
              ))}
              {e.what && <Word x="0" y="106" stroke="#fff" strokeWidth="4" paintOrder="stroke" fill={INK}>{e.name}</Word>}
            </g>
          </g>
        );
      })}
    </>
  );
}

// The buses as one, from above, its seats filling up
function Bus({ lit }) {
  const on = Math.min(48, Math.round(48 * lit));
  return (
    <>
      {[62, 246].map((x) => [24, 160].map((y) => <rect key={`${x}${y}`} x={x - 16} y={y} width="32" height="10" rx="5" fill={INK} />))}
      <rect x="4" y="29" width="312" height="136" rx="26" fill="#f7c443" />
      <rect x="13" y="38" width="294" height="118" rx="18" fill="#fffaf0" />
      <path d="M288 46q11 8 11 26v50q0 18-11 26Z" fill="#bcd7f2" />
      <circle cx="273" cy="68" r="8" fill="none" stroke={INK} strokeWidth="3" />
      {range(48).map((i) => {
        const col = Math.floor(i / 4);
        const row = i % 4;
        return (
          <g key={i} {...at(col * 1.6 + row * 0.4)}>
            <rect x={22 + col * 19.5} y={46 + row * 23 + (row > 1 ? 12 : 0)} width="15" height="18" rx="5" fill={i < on ? BLUE : "#dfe6f0"} />
          </g>
        );
      })}
      {lit > 1 && range(Math.min(12, Math.ceil(48 * (lit - 1)))).map((i) => <circle key={i} {...at(20 + i)} cx={30 + i * 19.5} cy="97" r="4.5" fill={AMBER} />)}
    </>
  );
}

// The funnel, a step for each stage a family reaches
function Funnel({ steps }) {
  const top = Math.max(1, steps[0][1]);
  const wide = steps.map(([, n]) => 44 + 146 * Math.sqrt(n / top));
  return steps.map(([name, n], i) => {
    const a = wide[i] / 2;
    const b = (wide[i + 1] ?? wide[i] * 0.86) / 2;
    const y = 4 + i * 46;
    return (
      <g key={name} {...at(i * 4)}>
        <path d={`M${104 - a} ${y + 6}q0-6 6-6h${2 * a - 12}q6 0 6 6L${104 + b} ${y + 36}q-1 6-7 6h${-(2 * b - 14)}q-6 0-7-6Z`} fill={["#a9c8f0", "#6ea3e6", BLUE, "#2a5ca6"][i]} />
        <text x="104" y={y + 27} textAnchor="middle" fill={i ? "#fff" : INK} fontSize="15" fontWeight="700">
          {n.toLocaleString("en-IN")}
        </text>
        <Word x="222" y={y + 26} textAnchor="start" fill={INK} fontSize="13.5">
          {name}
        </Word>
      </g>
    );
  });
}

const SCENES = { chats: Chats, desks: Desks, coins: Coins, windows: Windows, arrivals: Arrivals, shelf: Shelf, door: Door, seats: Seats, falls: Falls, register: Register, road: Road, bus: Bus, funnel: Funnel };

export default function Scene({ slide, live }) {
  const Draw = SCENES[slide.scene];
  return (
    <svg className={`ai-scene${live ? " is-live" : ""}`} viewBox="0 0 320 190" aria-hidden="true">
      <Draw {...slide.data} />
    </svg>
  );
}
