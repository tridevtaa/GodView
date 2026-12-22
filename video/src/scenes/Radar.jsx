import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { Bus, GraduationCap } from "@phosphor-icons/react";
import { C, fontFamily } from "../theme.js";
import { cardStyle, ease, useLayout } from "../ui.jsx";
import { Caption, NightBg } from "../fx.jsx";
import { RADAR } from "../timeline.mjs";

// Made-up villages: [name, students, angle (deg, clockwise from up), distance (0 to 1 of 15 km)].
const VILLAGES = [
  ["Rampur", 64, 300, 0.25],
  ["Moga", 15, 250, 0.38],
  ["Saha", 27, 222, 0.6],
  ["Kalpi", 18, 330, 0.62],
  ["Alipur", 12, 40, 0.5],
  ["Nangal", 5, 355, 0.42],
  ["Khera", 6, 75, 0.78],
  ["Barwala", 9, 115, 0.62],
  ["Bihta", 7, 160, 0.45],
  ["Tandwal", 4, 135, 0.9],
  ["Dheen", 3, 195, 0.88],
  ["Sohana", 2, 290, 0.92],
];
const TIER = [
  [50, C.gold, C.night],
  [20, C.sky, C.night],
  [10, C.brand, "#fff"],
  [5, "#8b93e0", "#fff"],
  [0, C.absent, "#fff"],
];
const RINGS = [
  [5, 1 / 3, 91],
  [10, 2 / 3, 143],
  [15, 1, 161],
];
const SWEEP_AT = RADAR.sweep;
const DEG_PER_FRAME = RADAR.degPerFrame; // one turn every 2 seconds
const ROUTE = ["Dheen", "Saha", "Moga"]; // bus stops, then the school
const ROADS = [
  [[-1.5, 0.9], [-0.7, 0.42], [0, 0], [0.8, -0.45], [1.6, -0.8]],
  [[-0.4, -1.4], [-0.15, -0.6], [0, 0], [0.12, 0.7], [0.05, 1.5]],
  [[-1.6, -0.2], [-0.7, -0.1], [0, 0]],
  [[0, 0], [0.7, 0.25], [1.6, 0.3]],
  [[-0.13, 0.84], [-0.4, 0.45], [-0.36, 0.13], [0, 0]],
];

const polar = (a, d) => [Math.sin((a * Math.PI) / 180) * d, -Math.cos((a * Math.PI) / 180) * d];
const byName = Object.fromEntries(VILLAGES.map((v) => [v[0], v]));

// Point at fraction t along a polyline.
function along(points, t) {
  const segs = points.slice(1).map((p, i) => Math.hypot(p[0] - points[i][0], p[1] - points[i][1]));
  const total = segs.reduce((a, b) => a + b, 0);
  let d = t * total;
  for (let i = 0; i < segs.length; i++) {
    if (d <= segs[i] || i === segs.length - 1) {
      const k = Math.min(1, d / segs[i]);
      return [points[i][0] + (points[i + 1][0] - points[i][0]) * k, points[i][1] + (points[i + 1][1] - points[i][1]) * k];
    }
    d -= segs[i];
  }
  return points[points.length - 1];
}

export function Radar() {
  const frame = useCurrentFrame();
  const { fps, width, height } = useVideoConfig();
  const { tall } = useLayout();
  const cx = width * (tall ? 0.5 : 0.64);
  const cy = height * (tall ? 0.63 : 0.52);
  const R = tall ? 400 : 390;
  const sweep = (frame - SWEEP_AT) * DEG_PER_FRAME;
  const draw = ease(frame, 0, 26);
  const P = ([x, y]) => [cx + x * R, cy + y * R];
  const path = (pts) => pts.map((p, i) => `${i ? "L" : "M"}${P(p).join(" ")}`).join(" ");

  const route = [...ROUTE.map((n) => polar(byName[n][2], byName[n][3])), [0, 0]];
  const busT = ease(frame, RADAR.bus, RADAR.busEnd);
  const [bx, by] = P(along(route, busT));
  const card = spring({ frame: frame - RADAR.card, fps, config: { damping: 12, mass: 0.7 } });
  const saha = P(polar(byName.Saha[2], byName.Saha[3]));

  return (
    <AbsoluteFill style={{ fontFamily, overflow: "hidden" }}>
      <NightBg glow={C.sky} glow2={C.brand} />
      {/* faint map grid */}
      <AbsoluteFill
        style={{
          backgroundImage: "linear-gradient(rgba(116,191,242,.07) 1px, transparent 1px), linear-gradient(90deg, rgba(116,191,242,.07) 1px, transparent 1px)",
          backgroundSize: "60px 60px",
          maskImage: `radial-gradient(circle at ${cx}px ${cy}px, black 0%, transparent 70%)`,
          WebkitMaskImage: `radial-gradient(circle at ${cx}px ${cy}px, black 0%, transparent 70%)`,
        }}
      />
      <svg width={width} height={height} style={{ position: "absolute", inset: 0 }}>
        <defs>
          <filter id="glow">
            <feGaussianBlur stdDeviation="6" result="b" />
            <feMerge>
              <feMergeNode in="b" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>
        </defs>
        {ROADS.map((r, i) => (
          <path key={i} d={path(r)} fill="none" stroke="rgba(116,191,242,.45)" strokeWidth={i < 2 ? 5 : 3} strokeLinecap="round" strokeLinejoin="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} filter="url(#glow)" />
        ))}
        {RINGS.map(([km, f], i) => {
          const p = spring({ frame: frame - 6 - i * 4, fps, config: { damping: 15 } });
          const pulse = ((frame - 6 - i * 4) % 60) / 60;
          return (
            <g key={km}>
              <circle cx={cx} cy={cy} r={f * R * p} fill="none" stroke="rgba(116,191,242,.5)" strokeWidth={2} strokeDasharray="8 10" />
              {frame > 20 && <circle cx={cx} cy={cy} r={f * R * (1 + pulse * 0.08)} fill="none" stroke={C.sky} strokeWidth={2} opacity={0.25 * (1 - pulse)} />}
            </g>
          );
        })}
        {/* bus route: dashed gold line drawn as the bus moves */}
        <path d={path(route)} pathLength={1} fill="none" stroke={C.gold} strokeWidth={5} strokeLinecap="round" strokeLinejoin="round" pathLength={1} strokeDasharray={`${busT} 1`} filter="url(#glow)" />
      </svg>

      {/* radar sweep */}
      {frame >= SWEEP_AT && (
        <div
          style={{
            position: "absolute",
            left: cx - R,
            top: cy - R,
            width: R * 2,
            height: R * 2,
            borderRadius: "50%",
            background: `conic-gradient(from ${sweep - 70}deg, transparent 0deg, rgba(116,191,242,.32) 70deg, transparent 70.5deg)`,
            opacity: ease(frame, SWEEP_AT, SWEEP_AT + 6),
          }}
        />
      )}

      {RINGS.map(([km, f, count], i) => {
        const [lx, ly] = P(polar(140, f));
        const p = ease(frame, 14 + i * 4, 24 + i * 4);
        return (
          <span
            key={km}
            style={{
              position: "absolute",
              left: lx,
              top: ly,
              transform: `translate(-50%,-50%) scale(${p})`,
              padding: "6px 13px",
              borderRadius: 999,
              background: "rgba(7,10,43,.85)",
              border: "1px solid rgba(116,191,242,.4)",
              color: "#fff",
              fontSize: 17,
              fontWeight: 600,
              whiteSpace: "nowrap",
            }}
          >
            <strong style={{ color: C.sky }}>{km} km</strong> {count}
          </span>
        );
      })}

      {VILLAGES.map(([name, n, a, d]) => {
        const at = SWEEP_AT + a / DEG_PER_FRAME;
        const p = spring({ frame: frame - at, fps, config: { damping: 9, mass: 0.5 } });
        const [x, y] = P(polar(a, d));
        const [, bg, ink] = TIER.find(([min]) => n >= min);
        const s = 34 + Math.min(32, Math.sqrt(n) * 3.6);
        const flash = Math.max(0, 1 - (frame - at) / 14);
        return (
          <span
            key={name}
            style={{
              position: "absolute",
              left: x - s / 2,
              top: y - s / 2,
              width: s,
              height: s,
              display: "grid",
              placeItems: "center",
              borderRadius: 999,
              background: bg,
              color: ink,
              fontWeight: 800,
              fontSize: s * 0.38,
              transform: `scale(${p})`,
              boxShadow: `0 0 ${20 + flash * 40}px ${bg}, 0 0 0 3px rgba(255,255,255,.85)`,
            }}
          >
            {n}
          </span>
        );
      })}

      {/* the school */}
      <span
        style={{
          position: "absolute",
          left: cx - 32,
          top: cy - 32,
          width: 64,
          height: 64,
          display: "grid",
          placeItems: "center",
          borderRadius: 20,
          background: C.gold,
          color: C.night,
          transform: `scale(${spring({ frame: frame - 2, fps, config: { damping: 9 } })})`,
          boxShadow: `0 0 ${30 + Math.sin(frame / 5) * 12}px rgba(245,184,61,.8), 0 0 0 3px #fff`,
          zIndex: 2,
        }}
      >
        <GraduationCap size={34} weight="fill" />
      </span>

      {/* the bus */}
      {frame >= RADAR.bus && (
        <span
          style={{
            position: "absolute",
            left: bx - 26,
            top: by - 26,
            width: 52,
            height: 52,
            display: "grid",
            placeItems: "center",
            borderRadius: 999,
            background: "#fff",
            color: C.navy,
            boxShadow: "0 0 30px rgba(245,184,61,.9), 0 0 0 3px " + C.gold,
            transform: `scale(${ease(frame, RADAR.bus, RADAR.bus + 8)})`,
            zIndex: 3,
          }}
        >
          <Bus size={28} weight="fill" />
        </span>
      )}

      <div
        style={{
          ...cardStyle,
          position: "absolute",
          left: tall ? cx + 60 : saha[0] - 380,
          top: tall ? cy - R - 60 : saha[1] + 10,
          padding: "18px 22px",
          borderRadius: 22,
          opacity: Math.min(1, card * 2),
          transform: `translateY(${(1 - card) * 40}px) scale(${0.7 + card * 0.3})`,
          zIndex: 4,
        }}
      >
        <div style={{ fontSize: 23, fontWeight: 800 }}>Saha</div>
        <div style={{ fontSize: 17, color: C.text3, fontWeight: 500, marginBottom: 10 }}>27 students · 19 by bus</div>
        <div style={{ display: "flex", gap: 6 }}>
          {["Grade 2 · 6", "Grade 5 · 4", "KG 1 · 3"].map((c) => (
            <span key={c} style={{ padding: "5px 10px", borderRadius: 999, background: C.brandSoft, color: C.brand, fontSize: 14, fontWeight: 700, whiteSpace: "nowrap" }}>
              {c}
            </span>
          ))}
        </div>
      </div>

      <div style={{ position: "absolute", ...(tall ? { left: 80, top: 220 } : { left: 140, top: "50%", transform: "translateY(-50%)" }) }}>
        <Caption kicker="STUDENT MAP" lines={["Every village.", "Every route."]} size={tall ? 104 : 96} />
      </div>
    </AbsoluteFill>
  );
}
