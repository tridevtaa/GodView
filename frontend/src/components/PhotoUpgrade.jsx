import { useEffect, useRef, useState } from "react";
import { copyHostedPhoto } from "../data/photos.js";
import { isPhone } from "../pwa/install.js";
import { isImageUrl, shownOriginals } from "./PersonCard.jsx";

const AT_ONCE = 2; // gentle, so the device it runs on doesn't feel it

// Students imported from the old ERP keep its full-size photos (1 to 10 MB
// each), which make every list and student page slow to show. Whenever an
// owner or admin has Godview open, this quietly copies each into a small
// photo (about 14 KB) that staff and parents then see everywhere. No
// banner: it picks up where it left off on the next visit, and new imports
// are handled the same way. Data-saver and 2G connections are skipped.
//
// Computers do every photo. Phones only do the ones already on screen: the
// phone has just downloaded those to show them, so the copy costs no extra
// mobile data (see shownOriginals). Scrolling the list does the rest.
export default function PhotoUpgrade({ schoolId, students, onPhoto }) {
  const tried = useRef(new Set()); // students attempted this visit
  const running = useRef(false);
  const [shown, setShown] = useState(0); // phones: bumps as originals finish showing
  const phone = isPhone();
  const waiting = students.filter(
    (s) => !s.photo_path && isImageUrl(s.photo_url) && !tried.current.has(s.id) && (!phone || shownOriginals.has(s.photo_url))
  );

  // Phones: look again a moment after more originals have shown
  useEffect(() => {
    if (!phone) return;
    let t;
    const onShown = () => {
      clearTimeout(t);
      t = setTimeout(() => setShown((n) => n + 1), 1500);
    };
    window.addEventListener("godview:photo-shown", onShown);
    return () => {
      clearTimeout(t);
      window.removeEventListener("godview:photo-shown", onShown);
    };
  }, [phone]);

  useEffect(() => {
    const net = navigator.connection;
    if (!waiting.length || running.current || net?.saveData || /2g/.test(net?.effectiveType ?? "")) return;
    let stopped = false;
    const queue = [...waiting];
    running.current = true;
    const worker = async () => {
      for (let s = queue.shift(); s && !stopped; s = queue.shift()) {
        tried.current.add(s.id);
        try {
          onPhoto(s.id, await copyHostedPhoto(schoolId, "students", s));
        } catch {
          // A broken or non-photo link: the tile shows initials. Retried next visit.
        }
      }
    };
    const t = setTimeout(
      () =>
        Promise.all(Array.from({ length: AT_ONCE }, worker)).finally(() => {
          running.current = false;
          if (!stopped) setShown((n) => n + 1); // any shown meanwhile
        }),
      phone ? 1000 : 3000
    );
    return () => {
      stopped = true;
      clearTimeout(t);
      running.current = false;
    };
  }, [schoolId, waiting.length > 0, shown]); // eslint-disable-line react-hooks/exhaustive-deps

  return null;
}
