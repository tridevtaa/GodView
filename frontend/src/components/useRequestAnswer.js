import { useEffect, useRef } from "react";
import { myAccessRequests } from "../data/api.js";

const EVERY = 20000;

// While a request to join waits: looks for the owner's answer every so often
// and whenever the page is opened again. onAnswer(request, all) once it's
// anything but waiting (request: undefined if it's gone).
export function useRequestAnswer(id, waiting, onAnswer) {
  const answer = useRef(onAnswer);
  answer.current = onAnswer;
  useEffect(() => {
    if (!waiting) return;
    let busy = false;
    let live = true;
    const look = async () => {
      if (busy || document.hidden) return;
      busy = true;
      try {
        const rows = await myAccessRequests();
        const mine = rows.find((r) => r.id === id);
        if (live && mine?.status !== "pending") answer.current(mine, rows);
      } catch {
        // No internet for a moment: the next look will do
      }
      busy = false;
    };
    look();
    const t = setInterval(look, EVERY);
    document.addEventListener("visibilitychange", look);
    return () => {
      live = false;
      clearInterval(t);
      document.removeEventListener("visibilitychange", look);
    };
  }, [id, waiting]);
}
