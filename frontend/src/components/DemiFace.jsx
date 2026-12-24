import { useEffect, useRef } from "react";

// Demi's small face: still, and every so often a blink and a look around
// (cut from an idle clip). Nothing is downloaded until the first move; with
// reduced motion, or if the phone refuses to play it, it stays still.
const REST_MS = 9000;

export default function DemiFace({ wait = 2500 }) {
  const video = useRef(null);
  useEffect(() => {
    if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return;
    const v = video.current;
    let timer;
    const move = () => {
      if (document.hidden) timer = setTimeout(move, REST_MS);
      else v.play().catch(() => {});
    };
    const rest = () => {
      timer = setTimeout(move, REST_MS);
    };
    v.addEventListener("ended", rest);
    timer = setTimeout(move, wait);
    return () => {
      clearTimeout(timer);
      v.removeEventListener("ended", rest);
      v.pause();
    };
  }, [wait]);
  return <video ref={video} className="demi-face" src="/demi/face.mp4" poster="/demi/face.jpg" muted playsInline preload="none" aria-hidden="true" />;
}
