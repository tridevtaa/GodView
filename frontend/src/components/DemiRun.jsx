import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";

// Left alone for half a minute on Home, Demi hops out of the button in the
// top bar, runs along the top of the main card and the school's film, peeks
// over the far edge, gets a fright and runs home. Once each time the person
// goes quiet, on computers only, and never with reduced motion. A click, a
// key or a scroll sends Demi straight home.
const QUIET_MS = 30000;
const SHEET = "/demi/run.webp"; // GodView-demi/source/run.py draws it
const COLS = 14;
const ROWS = 10;
const CLIPS = { run: [0, 10], jump: [10, 17], peek: [27, 80], bolt: [107, 17], flee: [124, 10] };
const TALL = 68; // a frame on the page
const WIDE = (TALL * 165) / 180;
const FEET = (TALL * 163) / 180; // the shoe further from us; the nearer one laps over the edge
const EDGE = 40; // stays off the cards' round corners
// How far a planted shoe goes back in one frame. Demi moves on by just that
// much, so shoes hold their place on the card instead of sliding.
const STEP = { run: 3.43, flee: 4.09 };

const mix = (a, b, k) => a + (b - a) * k;

// Each leg says where Demi is (feet, in the window) and which frame shows
const along = (clip, y, from, to, fps) => {
  const steps = Math.abs(to - from) / STEP[clip];
  return {
    ms: (steps / fps) * 1000,
    at: (_, ms) => {
      const n = Math.floor((ms / 1000) * fps);
      return { clip, frame: n % CLIPS[clip][1], x: from + Math.sign(to - from) * n * STEP[clip], y };
    },
  };
};

const hop = (clip, a, b, high, air, { crouch = 130, land = 170 } = {}) => ({
  ms: crouch + air + land,
  at: (_, ms) => {
    if (ms < crouch) return { clip, frame: Math.floor((ms / crouch) * 5), x: a.x, y: a.y, size: a.size };
    if (ms >= crouch + air) {
      const k = (ms - crouch - air) / Math.max(1, land);
      return { clip, frame: 11 + Math.min(5, Math.floor(k * 6)), x: b.x, y: b.y, size: b.size };
    }
    const k = (ms - crouch) / air;
    return { clip, frame: 5 + Math.floor(k * 6), x: mix(a.x, b.x, k), y: mix(a.y, b.y, k) - high * 4 * k * (1 - k), size: mix(a.size ?? 1, b.size ?? 1, k) };
  },
});

// Up off the feet for a moment at the fright
const FRIGHT = [2020, 2320];
const peek = (x, y) => ({
  ms: (CLIPS.peek[1] / 24) * 1000,
  at: (_, ms) => {
    const k = (ms - FRIGHT[0]) / (FRIGHT[1] - FRIGHT[0]);
    return { clip: "peek", frame: Math.min(79, Math.floor((ms / 1000) * 24)), x, y: y - (k > 0 && k < 1 ? 10 * Math.sin(Math.PI * k) : 0) };
  },
});

// The way there and back, or null when the page isn't laid out for it: the
// button, the main card's top edge and the film's must all be in view
function plan() {
  const box = (s) => document.querySelector(s)?.getBoundingClientRect();
  const [icon, card, film, bar] = [".topbar .ask-btn", ".hc-main", ".hc-film", ".topbar"].map(box);
  if (!icon?.width || !card?.width || !film?.width) return null;
  if (film.right > card.left || card.top < bar.bottom || card.top > window.innerHeight - 80) return null;
  // Nothing lying over them: a chat, a sheet, a student's page
  const clear = (sel, x, y) => document.elementFromPoint(x, y)?.closest(sel);
  if (!clear(".hc-main", card.left + EDGE, card.top + 8) || !clear(".hc-main", card.right - EDGE, card.top + 8) || !clear(".hc-film", film.left + EDGE, film.top + 8)) return null;
  const size = icon.width / TALL;
  const home = { x: icon.left + icon.width / 2, y: icon.top + icon.height / 2 + (FEET - TALL / 2) * size, size };
  const start = { x: Math.max(card.left + EDGE, Math.min(home.x - 26, card.right - EDGE)), y: card.top };
  const near = { x: card.left + EDGE, y: card.top };
  const far = { x: film.right - EDGE, y: film.top };
  const end = { x: film.left + EDGE - 8, y: film.top };
  return [
    hop("jump", home, start, 34, 520, { crouch: 0 }),
    along("run", card.top, start.x, near.x, 60),
    hop("jump", near, far, 30, 420, { crouch: 110, land: 130 }),
    along("run", film.top, far.x, end.x, 60),
    peek(end.x, end.y),
    along("flee", film.top, end.x, far.x, 110),
    hop("bolt", far, near, 32, 360, { crouch: 80, land: 80 }),
    along("flee", card.top, near.x, start.x, 110),
    hop("bolt", start, home, 30, 420, { crouch: 110, land: 0 }),
  ];
}

export default function DemiRun() {
  const [out, setOut] = useState(false);
  const went = useRef(false); // until the next sign of life

  // Waiting: only a new sign of life starts the count again, so Demi goes
  // once and not round and round on a screen nobody is at
  useEffect(() => {
    if (out || !window.matchMedia("(min-width: 961px) and (prefers-reduced-motion: no-preference)").matches) return;
    let timer;
    let gone = false;
    const go = async () => {
      const busy = () => document.hidden || document.querySelector('[aria-modal="true"]') || document.activeElement?.matches("input, textarea, select") || !plan();
      if (busy()) return;
      const img = new Image();
      img.src = SHEET;
      await img.decode().catch(() => {});
      if (!gone && img.naturalWidth && !busy()) setOut(true);
    };
    const wait = () => {
      clearTimeout(timer);
      timer = setTimeout(go, QUIET_MS);
    };
    const signs = ["pointermove", "pointerdown", "keydown", "wheel", "scroll", "touchstart"];
    signs.forEach((s) => window.addEventListener(s, wait, { passive: true, capture: true }));
    document.addEventListener("visibilitychange", wait);
    if (!went.current) wait();
    return () => {
      gone = true;
      clearTimeout(timer);
      signs.forEach((s) => window.removeEventListener(s, wait, { capture: true }));
      document.removeEventListener("visibilitychange", wait);
    };
  }, [out]);

  return out ? createPortal(<Dash onHome={() => ((went.current = true), setOut(false))} />, document.body) : null;
}

function Dash({ onHome }) {
  const demi = useRef(null);
  const home = useRef(onHome);
  useEffect(() => {
    const legs = plan();
    const button = document.querySelector(".topbar .ask-btn");
    if (!legs || !button) return home.current();
    button.classList.add("is-out");
    let frame;
    let began;
    const draw = (now) => {
      began ??= now;
      let ms = now - began;
      let i = 0;
      while (i < legs.length && ms >= legs[i].ms) ms -= legs[i++].ms;
      if (i === legs.length) return home.current();
      const p = legs[i].at(ms / legs[i].ms, ms);
      const n = CLIPS[p.clip][0] + Math.max(0, p.frame);
      const s = demi.current.style;
      s.backgroundPosition = `${-(n % COLS) * WIDE}px ${-Math.floor(n / COLS) * TALL}px`;
      s.transform = `translate(${p.x - WIDE / 2}px, ${p.y - FEET}px) scale(${p.size ?? 1})`;
      s.visibility = "visible";
      frame = requestAnimationFrame(draw);
    };
    frame = requestAnimationFrame(draw);
    const stop = () => home.current();
    const stops = ["pointerdown", "keydown", "wheel", "scroll", "resize"];
    stops.forEach((s) => window.addEventListener(s, stop, { passive: true, capture: true }));
    return () => {
      cancelAnimationFrame(frame);
      stops.forEach((s) => window.removeEventListener(s, stop, { capture: true }));
      button.classList.remove("is-out");
    };
  }, []);
  return (
    <i
      ref={demi}
      className="demi-run"
      aria-hidden="true"
      style={{ width: WIDE, height: TALL, backgroundImage: `url(${SHEET})`, backgroundSize: `${COLS * WIDE}px ${ROWS * TALL}px`, transformOrigin: `50% ${FEET}px` }}
    />
  );
}
