import { AbsoluteFill, useCurrentFrame } from "remotion";
import { GRADIENT, fontFamily } from "../theme.js";
import { useLayout } from "../ui.jsx";
import { Bus } from "@phosphor-icons/react";
import { AT_MARK, HERO, PILL, clamp01, glyphW, inOut, linkTimes, meetOf, pivot, wordW } from "./links.js";
import { INK } from "./look.jsx";
import { CAM, LINK } from "./timeline.mjs";

const lerp = (a, b, k) => a + (b - a) * k;

// The word that carries one scene into the next. It is drawn at its real size on every
// frame, so it stays sharp however close the camera gets. It rides the camera in on the
// first scene's word, sits alone in the middle while it changes letter by letter (and
// colour, and grows a pill) into its match, then rides the next scene's camera out and
// settles exactly onto the real word, which takes over.
export function Hero() {
  const frame = useCurrentFrame();
  const { tall } = useLayout();
  const lay = tall ? "tall" : "wide";
  const name = LINK.word.find((n) => {
    const t = linkTimes(n);
    return frame >= t.pushAt && frame <= t.endAt;
  });
  if (!name || !AT_MARK[name]) return null;

  const t = linkTimes(name);
  const { from, to } = HERO[name];
  const A = AT_MARK[name].out[lay];
  const B = AT_MARK[name].in[lay];
  const [mx, my, mw] = meetOf(name, lay);
  // Font size (px) of each end at camera scale 1, from its measured width.
  const FA = A[2] / wordW(from);
  const FB = B[2] / wordW(to);
  const SA = mw / A[2];
  const SB = mw / B[2];

  let x, y, font, m, opacity;
  if (frame <= t.holdAt) {
    const u = inOut(clamp01((frame - t.pushAt) / CAM.push));
    const s = Math.pow(SA, u);
    const [px, py] = pivot([A[0], A[1]], [mx, my], SA);
    [x, y] = [px + (A[0] - px) * s, py + (A[1] - py) * s];
    font = FA * s;
    m = -1;
    opacity = clamp01((frame - t.pushAt) / 5);
  } else if (frame <= t.pullAt) {
    const k = inOut(clamp01((frame - t.holdAt) / CAM.fade));
    [x, y] = [mx, my];
    font = Math.exp(lerp(Math.log(FA * SA), Math.log(FB * SB), k));
    m = frame - t.holdAt;
    opacity = 1;
  } else {
    const v = inOut(clamp01((frame - t.pullAt) / CAM.pull));
    const s = Math.pow(SB, 1 - v);
    const [px, py] = pivot([B[0], B[1]], [mx, my], SB);
    [x, y] = [px + (B[0] - px) * s, py + (B[1] - py) * s];
    font = FB * s;
    m = CAM.fade;
    opacity = 1 - clamp01((frame - (t.endAt - 6)) / 6);
  }
  // The pill forms slowly around the word, from the hold until most of the way out.
  const pill = to.pill ? inOut(clamp01((frame - t.holdAt) / (CAM.fade + CAM.pull * 0.7))) : 0;
  // The real words fade out as this one takes over, and back in as it lands.
  const fromShown = frame <= t.holdAt ? 1 - opacity : 0;
  const toShown = frame >= t.pullAt ? 1 - opacity : 0;

  if (from.shape) {
    // The bus marker, drawn at its real size. It hops as it lands in the middle.
    const hop = frame > t.holdAt && frame <= t.pullAt ? Math.sin(((frame - t.holdAt) / CAM.fade) * Math.PI) * 0.08 : 0;
    return (
      <AbsoluteFill style={{ pointerEvents: "none" }}>
        <style>{`${from.el}{opacity:${fromShown} !important}${to.el}{opacity:${toShown} !important}`}</style>
        <div style={{ position: "absolute", left: x, top: y, transform: `translate(-50%,-50%) translateY(${-hop}em)`, fontSize: font, opacity }}>
          <BusMarker />
        </div>
      </AbsoluteFill>
    );
  }

  // Letter slots: each holds the old and the new letter. Letters that change roll over one
  // after another (the old one lifts away as the new one rises in) and the slot eases
  // between their widths; letters that stay only change colour.
  const n = Math.max(from.text.length, to.text.length);
  const stagger = Math.min(1.5, (CAM.fade - 6) / Math.max(1, n - 1));
  const slots = Array.from({ length: n }, (_, i) => {
    const a = from.text[i] ?? "";
    const b = to.text[i] ?? "";
    const k = inOut(clamp01((m - i * stagger) / (CAM.fade - stagger * (n - 1))));
    const wa = a ? glyphW(a) + from.ls : 0;
    const wb = b ? glyphW(b) + to.ls : 0;
    return { a, b, k, w: lerp(wa, wb, k) };
  });
  const total = slots.reduce((s, c) => s + c.w, 0);
  let at = 0;
  const offsets = slots.map((c) => ((at += c.w), at - c.w));

  // One glyph in a slot, in an end's colour (the gradient spans the whole word).
  const glyph = (ch, end, i, alpha, rise = 0) => (
    <span
      key={`${i}${end === to ? "b" : "a"}`}
      style={{
        position: "absolute",
        left: "50%",
        top: 0,
        transform: `translate(-50%, ${rise}em)`,
        opacity: alpha,
        ...(end.gradient
          ? {
              backgroundImage: GRADIENT,
              backgroundSize: `${total}em 100%`,
              backgroundPosition: `${-(offsets[i] + (slots[i].w - glyphW(ch)) / 2)}em 0`,
              WebkitBackgroundClip: "text",
              color: "transparent",
            }
          : { color: end.color }),
      }}
    >
      {ch}
    </span>
  );

  return (
    <AbsoluteFill style={{ pointerEvents: "none" }}>
      <style>{`${from.el}{opacity:${fromShown} !important}${to.el}{opacity:${toShown} !important}`}</style>
      <div
        style={{
          position: "absolute",
          left: x,
          top: y,
          transform: "translate(-50%,-50%)",
          display: "flex",
          padding: `${PILL.y * pill}em ${PILL.x * pill}em`,
          fontFamily,
          fontSize: font,
          fontWeight: 600,
          lineHeight: 1.22,
          whiteSpace: "nowrap",
          opacity,
        }}
      >
        {pill > 0 && <div style={{ position: "absolute", inset: 0, borderRadius: 999, background: to.pill, opacity: pill, transform: `scale(${0.9 + 0.1 * pill})` }} />}
        {slots.map((c, i) => {
          const { a, b, k } = c;
          const kept = a === b;
          const paint = !from.gradient && !to.gradient && from.color === to.color;
          return (
            <span key={i} style={{ position: "relative", display: "inline-block", width: `${c.w}em`, height: "1.22em" }}>
              {kept
                ? paint
                  ? glyph(b, to, i, 1)
                  : [glyph(a, from, i, 1 - k), glyph(b, to, i, k)]
                : [
                    a && glyph(a, from, i, clamp01(1 - 1.6 * k), -0.32 * k),
                    b && glyph(b, to, i, clamp01(1.6 * k - 0.6), 0.32 * (1 - k)),
                  ]}
            </span>
          );
        })}
      </div>
    </AbsoluteFill>
  );
}

// The bus as it shows on the map and on the parent's phone, sized by the font size (1em).
export function BusMarker() {
  return (
    <span style={{ display: "grid", placeItems: "center", width: "1em", height: "1em", borderRadius: 999, background: "#fff", color: INK, boxShadow: "0 0 0 0.058em #f5b83d, 0 0.19em 0.42em -0.15em rgba(245,184,61,.9)" }}>
      <Bus size="0.54em" weight="fill" />
    </span>
  );
}
