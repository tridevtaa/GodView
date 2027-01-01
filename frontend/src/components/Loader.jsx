import { useEffect, useRef } from "react";

// While something loads: the Godview logo as a fidget spinner. The eye stays
// still and the triangle gets a flick, blurs round it, glides back into
// place, and the eye blinks. The app draws the same (mobile/lib/widgets/loader.dart).
const LOOP = 2900;
const EYE = 56, MIDDLE = 57.33; // the eye's height and the triangle's middle, on the logo's grid (Logo.jsx)
const RINGS = [[26, "#070f99"], [14, "#fff"], [9, "#74bff2"], [4.5, "#150b14"]];

// How far round (in turns): drawn back a little, then three turns, slowing down
function turned(t) {
  const back = 0.035, pull = Math.min(1, Math.max(0, t / 0.116)), u = Math.min(1, Math.max(0, (t - 0.116) / 0.712));
  return -back * pull * pull * (3 - 2 * pull) + (3 + back) * u * u * (10 - 20 * u + 15 * u * u - 4 * u * u * u);
}

function draw(ctx, t) {
  const triangle = (turn, alpha) => {
    ctx.save();
    ctx.translate(50, MIDDLE);
    ctx.rotate(turn * 2 * Math.PI);
    ctx.translate(-50, -MIDDLE);
    ctx.globalAlpha = alpha;
    ctx.fillStyle = "#74bff2";
    ctx.beginPath();
    ctx.moveTo(50, 0);
    ctx.lineTo(100, 86);
    ctx.lineTo(0, 86);
    ctx.fill();
    ctx.restore();
  };
  // The blur: where it was over the last moments
  const now = turned(t);
  for (let k = 36; k > 0; k--) {
    const was = turned(Math.max(0, t - k * 0.00116));
    if (Math.abs(now - was) > 0.002) triangle(was, 0.08 * (1 - k / 40));
  }
  triangle(now, 1);
  // The blink, once it has stopped: what's inside the blue closes to a line
  const shut = 1 - 0.94 * Math.sin(Math.PI * Math.min(1, Math.max(0, (t - 0.83) / 0.1)));
  for (const [i, [r, color]] of RINGS.entries()) {
    ctx.beginPath();
    ctx.ellipse(50, EYE, r, i ? r * shut : r, 0, 0, 2 * Math.PI);
    ctx.fillStyle = color;
    ctx.fill();
  }
}

// block: centred in a panel, a little smaller
export default function Loader({ block, size = block ? 52 : 72, label = "Loading" }) {
  const canvas = useRef(null);
  useEffect(() => {
    const el = canvas.current, ctx = el.getContext("2d");
    const dots = Math.min(3, window.devicePixelRatio || 1), k = size / 100, side = Math.round(116 * k * dots); // room for the corners all the way round
    el.width = el.height = side;
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let frame, start;
    const step = (now) => {
      start ??= now;
      ctx.setTransform(k * dots, 0, 0, k * dots, 0, 0);
      ctx.clearRect(0, 0, 120, 120);
      ctx.translate(8, 58 - MIDDLE);
      draw(ctx, still ? 0 : ((now - start) % LOOP) / LOOP);
      if (!still) frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => cancelAnimationFrame(frame);
  }, [size]);
  return (
    <span className={block ? "loader loader-block" : "loader"} role="status" aria-label={label}>
      <canvas ref={canvas} style={{ width: size * 1.16, height: size * 1.16 }} />
    </span>
  );
}

// A page that's still on its way
export function LoadingPage(props) {
  return (
    <main {...props} className="auth-screen" aria-busy="true">
      <Loader />
    </main>
  );
}
