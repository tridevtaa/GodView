import { useEffect, useRef } from "react";

// Moving between pages is real history, so the phone's back swipe (and the
// browser's Back) goes to the page they were on, not out of Godview.
// page: which page is open, as plain values; restore(page) opens it again.
export function usePageHistory(page, restore) {
  const key = JSON.stringify(page);
  const live = useRef(restore);
  live.current = restore;
  const started = useRef(false);

  useEffect(() => {
    const at = window.history.state;
    const first = !started.current;
    started.current = true;
    if (JSON.stringify(at?.page) === key) return; // came back to it, or a reload
    const now = JSON.parse(key);
    if (first) window.history.replaceState({ ...at, page: now }, "");
    // A student's page and the assistant have an address of their own
    else window.history.pushState({ page: now }, "", /^\/(students\/|avatar)/.test(window.location.pathname) ? "/" : undefined);
  }, [key]);

  useEffect(() => {
    const onPop = (e) => e.state?.page && live.current(e.state.page);
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);
}
