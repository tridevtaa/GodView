import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { COVERED } from "../pwa/demiSwipe.js";
import { QUIET_MS, SHEET, SIZE, cellOf, frameAt, leaveAt, newPeek } from "../data/demiPeek.js";

// Phones: left alone on Home, Demi leans in from the left edge every half
// minute, looks round, waves and ducks away. A tap opens the assistant; a
// touch anywhere else sends Demi off and starts the wait again.
export default function DemiPeek({ onAsk }) {
  const [peek, setPeek] = useState(null);
  const since = useRef(0); // the last touch, or when Demi last came

  useEffect(() => {
    let timer;
    let gone = false;
    const wait = () => {
      clearTimeout(timer);
      if (!peek) timer = setTimeout(go, Math.max(0, since.current + QUIET_MS - Date.now()));
    };
    const alive = () => {
      since.current = Date.now();
      wait();
    };
    const go = async () => {
      // Not over something open or half typed
      const busy = () => document.hidden || document.activeElement?.matches("input, textarea, select") || document.querySelector(COVERED);
      const from = since.current;
      const img = new Image();
      img.src = SHEET;
      await img.decode().catch(() => {});
      if (gone || since.current !== from) return;
      if (busy() || !img.naturalWidth) return alive();
      since.current = Date.now();
      setPeek(newPeek(window.innerHeight));
    };
    if (since.current) wait();
    else alive();
    const signs = ["scroll", "touchstart", "touchmove", "pointerdown", "keydown"];
    signs.forEach((s) => window.addEventListener(s, alive, { passive: true, capture: true }));
    document.addEventListener("visibilitychange", alive);
    return () => {
      gone = true;
      clearTimeout(timer);
      signs.forEach((s) => window.removeEventListener(s, alive, { capture: true }));
      document.removeEventListener("visibilitychange", alive);
    };
  }, [peek]);

  if (!peek) return null;
  return createPortal(<Peeking peek={peek} onAsk={onAsk} onDone={() => setPeek(null)} />, document.body);
}

function Peeking({ peek, onAsk, onDone }) {
  const demi = useRef(null);
  const done = useRef(onDone);
  done.current = onDone;
  useEffect(() => {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const el = demi.current;
    let frame;
    let began;
    let left = null; // when a touch elsewhere sent Demi off
    const draw = (now) => {
      began ??= now;
      const p = frameAt(peek, now - began, { left, still });
      if (!p) return done.current();
      const [col, row] = cellOf(p.frame);
      el.style.backgroundPosition = `${-col * SIZE.width}px ${-row * SIZE.height}px`;
      el.style.transform = `translate3d(${p.x}px, 0, 0)`;
      el.style.visibility = "visible";
      frame = requestAnimationFrame(draw);
    };
    frame = requestAnimationFrame(draw);
    const off = (e) => {
      if (left !== null || (e.target instanceof Node && el.contains(e.target))) return;
      left = leaveAt(peek, performance.now() - (began ?? performance.now()));
    };
    const signs = ["touchstart", "scroll", "keydown", "resize"];
    signs.forEach((s) => window.addEventListener(s, off, { passive: true, capture: true }));
    return () => {
      cancelAnimationFrame(frame);
      signs.forEach((s) => window.removeEventListener(s, off, { capture: true }));
    };
  }, [peek]);
  return (
    <button
      ref={demi}
      type="button"
      className="demi-peek"
      aria-label="Ask Demi"
      tabIndex={-1}
      onClick={() => {
        onDone();
        onAsk();
      }}
      style={{ top: peek.top, width: SIZE.width, height: SIZE.height, backgroundImage: `url(${SHEET})`, backgroundSize: `${SIZE.width * 10}px ${SIZE.height * 8}px` }}
    />
  );
}
