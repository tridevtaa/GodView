import { useEffect, useRef } from "react";

// The AI employee's small portrait: mostly still, and every so often she
// tilts her head and looks away in thought (cut from /concierge/think.mp4).
// Nothing is downloaded until her first move; with reduced motion, or if the
// phone refuses to play it, she just stays still.
const REST_MS = 14000;

export default function EmployeeFace({ wait = 900 }) {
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
  return <video ref={video} className="ai-face" src="/concierge/face.mp4" poster="/concierge/face.jpg" muted playsInline preload="none" aria-hidden="true" />;
}

// All of them in turn, one face fading into the next: the way in to the AI staff
export function TeamFace() {
  const video = useRef(null);
  useEffect(() => {
    if (!window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) video.current.play().catch(() => {});
  }, []);
  return <video ref={video} className="ai-face" src="/staff/team.mp4" poster="/staff/team.jpg" loop muted playsInline preload="none" aria-hidden="true" />;
}
