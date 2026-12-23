import { useEffect, useRef } from "react";

// The school's film, looping without sound. Browsers pause it when the tab is
// hidden, the phone locks or the battery is low, and don't always start it
// again, so it starts itself whenever the page is in view.
export default function SchoolFilm(props) {
  const ref = useRef(null);
  useEffect(() => {
    const keep = () => {
      const v = ref.current;
      if (!v || document.hidden) return;
      if (v.error) v.load();
      if (v.paused) v.play().catch(() => {}); // not allowed yet: the next touch tries again
    };
    const v = ref.current;
    const at = [[v, "pause"], [document, "visibilitychange"], [document, "pointerdown"], [window, "pageshow"], [window, "focus"], [window, "online"]];
    at.forEach(([el, name]) => el.addEventListener(name, keep));
    return () => at.forEach(([el, name]) => el.removeEventListener(name, keep));
  }, []);
  return <video ref={ref} muted loop autoPlay playsInline {...props} />;
}
