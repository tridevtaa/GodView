import { useEffect } from "react";
import { haptic } from "./haptics.js";

// The Play Store app and the app added to the home screen have no pull to
// refresh of their own (a browser tab does). Pull down at the top of any
// page and let go past the line: the page reloads and stays where it was
// (App.jsx keeps the open page across reloads). Home's pull stays Goddess's
// for those who have her (goddessSwipe.js marks it with .cg-pull).

const FAR = 76; // px of pull (after the drag) that reloads
const START = 8; // px before a pull counts
const DRAG = 0.5; // the circle moves half as far as the finger

const installed = () =>
  Boolean(window.Capacitor?.isNativePlatform?.()) || window.matchMedia?.("(display-mode: standalone)").matches || window.navigator.standalone === true;

const SKIP = 'input, textarea, select, [contenteditable="true"], .leaflet-container, .no-swipe, .cg, .chat, .menu, .fab';
const COVERED = '.modal-backdrop, .modal, [role="dialog"], .menu, .fab.is-open, .cg';

// Something inside that is scrolled down itself
function scrolledInside(el) {
  for (let n = el; n && n !== document.body; n = n.parentElement) {
    const y = getComputedStyle(n).overflowY;
    if ((y === "auto" || y === "scroll") && n.scrollTop > 0) return true;
  }
  return false;
}

export function usePullRefresh() {
  useEffect(() => {
    if (!installed()) return;
    let g = null;
    let dot = null;

    const show = (dy) => {
      if (!dot) {
        dot = document.createElement("div");
        dot.className = "ptr";
        dot.setAttribute("aria-hidden", "true");
        document.body.appendChild(dot);
      }
      const y = Math.min(dy * DRAG, FAR + 24);
      const ready = y >= FAR;
      dot.style.transform = `translate(-50%, ${y - 44}px) rotate(${y * 4}deg)`;
      dot.style.opacity = String(Math.min(1, y / 40));
      dot.classList.toggle("is-ready", ready);
      return ready;
    };
    const drop = () => {
      if (!dot) return;
      const d = dot;
      dot = null;
      d.classList.add("is-gone");
      setTimeout(() => d.remove(), 220);
    };

    const onStart = (e) => {
      g = null;
      if (e.touches.length !== 1 || window.scrollY > 0) return;
      if (document.documentElement.classList.contains("cg-pull")) return;
      if (document.querySelector(COVERED) || e.target.closest?.(SKIP) || scrolledInside(e.target)) return;
      g = { x: e.touches[0].clientX, y: e.touches[0].clientY, pulling: false, ready: false };
    };
    const onMove = (e) => {
      if (!g) return;
      const dx = e.touches[0].clientX - g.x;
      const dy = e.touches[0].clientY - g.y;
      if (!g.pulling) {
        // Up, or more sideways than down (tab swipes): not ours
        if (dy < START || Math.abs(dx) > dy || window.scrollY > 0) {
          if (dy < -START || Math.abs(dx) > START) g = null;
          return;
        }
        g.pulling = true;
      }
      if (e.cancelable) e.preventDefault();
      const ready = show(dy);
      if (ready && !g.ready) haptic("tap");
      g.ready = ready;
    };
    const onEnd = () => {
      if (!g) return;
      const go = g.pulling && g.ready;
      g = null;
      if (!go) return drop();
      dot.classList.add("is-busy");
      dot.style.transform = `translate(-50%, ${FAR - 44}px)`;
      setTimeout(() => window.location.reload(), 120);
    };

    window.addEventListener("touchstart", onStart, { passive: true });
    window.addEventListener("touchmove", onMove, { passive: false });
    window.addEventListener("touchend", onEnd);
    window.addEventListener("touchcancel", onEnd);
    return () => {
      window.removeEventListener("touchstart", onStart);
      window.removeEventListener("touchmove", onMove);
      window.removeEventListener("touchend", onEnd);
      window.removeEventListener("touchcancel", onEnd);
      dot?.remove();
    };
  }, []);
}
