import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { heroUrl, logoUrl, myAccessRequests } from "../data/api.js";
import { joinPhoto } from "../data/photos.js";
import { picUrl } from "../data/icons.js";
import { useDismiss } from "./useDismiss.js";
import Icon from "./Icon.jsx";

const EVERY = 20000;
const STARS = [[8, 12, 2], [21, 5, 1.5], [34, 17, 1.5], [47, 7, 2], [58, 21, 1.5], [68, 9, 2], [77, 25, 1.5], [94, 31, 1.5], [14, 29, 1.5], [41, 28, 1.5]];

// All they see once their documents and details are in: their school at dusk,
// their badge hanging in front of it. It looks for the owner's answer by
// itself. Approved: day breaks, the badge turns green and the app opens.
export default function WaitingScreen({ request, user, onAnswer, onEdit, onSwitch, onSignOut }) {
  const [approved, setApproved] = useState(false);
  const [photo, setPhoto] = useState("");
  const [menu, setMenu] = useState(false);
  const menuRef = useDismiss(menu, () => setMenu(false));
  const scene = useRef(null);
  const answer = useRef(onAnswer);
  answer.current = onAnswer;

  useEffect(() => {
    joinPhoto().then(setPhoto, () => {});
  }, []);

  useEffect(() => {
    if (approved) {
      const t = setTimeout(() => window.location.reload(), 3200);
      return () => clearTimeout(t);
    }
    let busy = false;
    const look = async () => {
      if (busy || document.hidden) return;
      busy = true;
      try {
        const rows = await myAccessRequests();
        const mine = rows.find((r) => r.id === request.id);
        if (mine?.status === "approved") setApproved(true);
        else if (mine?.status !== "pending") answer.current(rows);
      } catch {
        // No internet for a moment: the next look will do
      }
      busy = false;
    };
    look();
    const t = setInterval(look, EVERY);
    document.addEventListener("visibilitychange", look);
    return () => {
      clearInterval(t);
      document.removeEventListener("visibilitychange", look);
    };
  }, [approved, request.id]);

  // The badge leans a little towards the pointer
  const lean = (e) => e.pointerType === "mouse" && scene.current?.style.setProperty("--lean", `${((e.clientX / window.innerWidth) * 2 - 1) * -4}deg`);

  const name = request.name || user.displayName || "";
  const first = name.trim().split(/\s+/)[0];
  const video = heroUrl(request.hero_video_path);
  const poster = heroUrl(request.hero_poster_path);
  const still = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

  return createPortal(
    <main ref={scene} className={`wait${approved ? " is-day" : ""}`} data-clarity-mask="True" onPointerMove={lean}>
      <div className={`wait-school${poster || video ? "" : " is-icon"}`} aria-hidden="true">
        {video && !still ? <video src={video} poster={poster} muted loop autoPlay playsInline /> : poster ? <img src={poster} alt="" /> : <img src={picUrl("school")} alt="" />}
      </div>
      <div className="wait-sky is-dawn" aria-hidden="true" />
      <div className="wait-sky" aria-hidden="true" />
      <div className="wait-stars" aria-hidden="true">
        {STARS.map(([x, y, s], i) => (
          <i key={i} style={{ left: `${x}%`, top: `${y}%`, width: s, height: s, animationDelay: `${(i % 5) * -1.3}s` }} />
        ))}
      </div>

      <header className="wait-top">
        <span className="wait-menu" ref={menuRef}>
          <button type="button" aria-label="Account" aria-expanded={menu} onClick={() => setMenu(!menu)}>
            {(first || user.email || "?").slice(0, 1).toUpperCase()}
          </button>
          {menu && (
            <span className="wait-menu-list">
              <small>{user.email}</small>
              <button type="button" onClick={onEdit}>Change my details</button>
              <button type="button" onClick={() => onSwitch().catch(() => {})}>Switch account</button>
              <button type="button" onClick={onSignOut}>Sign out</button>
            </span>
          )}
        </span>
      </header>

      <div className="wait-hang">
        <div className="wait-strap" aria-hidden="true" />
        <section className="wait-badge" aria-label="Your staff badge">
          <span className="wait-slot" aria-hidden="true" />
          <span className="wait-name">
            {request.logo_path && <img src={logoUrl(request.logo_path)} alt="" />}
            {request.school_name}
          </span>
          <span className="wait-who">
            {photo ? <img src={photo} alt="" /> : <span className="wait-face" aria-hidden="true">{first.slice(0, 1).toUpperCase()}</span>}
            <span>
              <strong>{name}</strong>
              <span>{request.designation}</span>
            </span>
          </span>
          <span className="wait-status">
            {approved ? <Icon name="check" size={14} /> : <i aria-hidden="true" />}
            {approved ? "Approved" : "Waiting for approval"}
          </span>
        </section>
      </div>

      <div className="wait-words" role="status">
        <h1>{approved ? `You’re in${first ? `, ${first}` : ""}!` : `Almost in${first ? `, ${first}` : ""}`}</h1>
        <p>{approved ? "Opening your school…" : "The school is looking at your request. This opens by itself once you’re approved."}</p>
      </div>
    </main>,
    document.body
  );
}
