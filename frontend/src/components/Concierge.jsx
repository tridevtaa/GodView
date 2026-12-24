import { useCallback, useEffect, useRef, useState } from "react";
import Icon from "./Icon.jsx";
import { LogoMark } from "./Logo.jsx";
import { askConcierge, assistantVoice } from "../data/api.js";
import ReportCard, { cardLine, reportFacts, useReports } from "./ConciergeCards.jsx";
import { primeVoice, voiceAudio } from "./voicePlayer.js";
import { ClipStage, DEMI, useClips } from "./GoddessStage.jsx";
import { Bars, SpokenWords, readTime, useGlide } from "./GoddessTalk.jsx";

export { preloadConcierge } from "./GoddessStage.jsx";
import "./concierge.css";
import "./demi.css";

// godview.in/avatar: Demi, the assistant, as a page (and over the parents'
// app). Demi stands on the left; the right side takes a question (typed or
// spoken), the answer is said aloud and can open a page, a student or a
// form, which closes this page and goes there.
//
// Demi is a set of short clips made in Blender (see docs/demi.md), listed in
// /demi/clips.json. Each clip starts and ends on the same pose, so any clip
// can follow any other.
// The voice comes from the voice function (Google, free allowance, cached);
// when that is off, slow or used up, the device's own voice speaks.
// Listening uses the browser's speech recognition: nothing per minute.

// Report cards Demi can show here; chips with these keys open the card.
const CARDS = [
  ["fees", "Fee report"],
  ["attendance", "Attendance today"],
];
// The shortcut cards' icons, as in the app's own menus.
// The shortcuts that show their report here, with what the report is.
const REPORT_SUB = { attendance: "Today's report", fees: "Session report" };
const ICONS = {
  attendance: "register",
  fees: "rupee",
  students: "scholar",
  requests: "plane",
  employees: "teacher",
  transport: "bus",
  calendar: "calendar",
  homework: "book",
  notices: "notice",
};
const ERRORS = {
  premium: "I come with the Premium plan.",
  not_allowed: "I’m switched off for you here. The school owner can turn me on.",
  busy: "Lots of questions right now. Try again in a minute.",
  too_fast: "Let's pause for a moment. Try again in a few minutes.",
  daily_limit: "That's all the questions for today. Ask me again tomorrow.",
  ai_failed: "Something went wrong there. Try asking again.",
};
// How long before this page gives way to the one asked for: with the
// gesture clip, long enough for Demi to turn and point to it (out 1.5 to 4s).
const LEAVE_MS = 2500;
const LEAVE_PLAIN_MS = 600;

// After a failed fetch, the device voice for this long before trying again.
const CLOUD_RETRY_MS = 10 * 60 * 1000;
// Longest wait for Demi's voice before the device voice takes over.
const CLOUD_WAIT_MS = 6000;
let cloudOffUntil = 0;

const SR = typeof window !== "undefined" ? window.SpeechRecognition || window.webkitSpeechRecognition : null;

function greeting() {
  const h = new Date().getHours();
  return h >= 4 && h < 12 ? "Good morning" : h >= 12 && h < 17 ? "Good afternoon" : "Good evening";
}

// A warm English voice, Indian English first; whatever the device has.
// Chosen once and kept: the device's voice list can be empty on the first
// call and fill in moments later, which used to make the fallback voice
// itself change partway through a session.
let cachedDeviceVoice;
function pickVoice() {
  if (cachedDeviceVoice !== undefined) return cachedDeviceVoice;
  const en = (window.speechSynthesis?.getVoices?.() ?? []).filter((v) => /^en/i.test(v.lang));
  if (!en.length) return null; // list not loaded yet; try again next call
  let found = null;
  for (const re of [/Neerja|Isha|Veena/i, /Google UK English Female/i, /Samantha|Serena|Karen|Moira|Aria|Jenny|Libby|Sonia/i, /female/i]) {
    found = en.find((x) => re.test(x.name));
    if (found) break;
  }
  cachedDeviceVoice = found ?? en.find((v) => v.lang === "en-IN") ?? en[0] ?? null;
  return cachedDeviceVoice;
}

const norm = (s) =>
  String(s ?? "")
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, " ")
    .replace(/\s+/g, " ")
    .trim();

// The student Claude named: the exact name, else every word starting a
// word of the name ("aarav sh" finds Aarav Sharma).
function findStudents(all, name) {
  const q = norm(name);
  if (!q) return [];
  const exact = all.filter((p) => norm(p.name) === q);
  if (exact.length) return exact;
  const words = q.split(" ");
  return all.filter((p) => {
    const parts = norm(p.name).split(" ");
    return words.every((w) => parts.some((x) => x.startsWith(w)));
  });
}

// pages / forms: [key, label] this person can open. chips: [key, label],
// the most used first. facts: figures the app already shows them.
// onAct({ type: "go" | "student" | "start" | "map", target | id }).
// sessionId: for the report cards; seesFees: may this person see the fee card.
// dormant: being pulled down, not open yet: silent until it is.
// pulled: came down with the finger, so no fade in.
// asks: questions to tap (teachers, the office, parents). child: a parent's
// open child { id, name }; the server answers about their own children only.
export default function Concierge({ school, sessionId = null, seesFees = false, name = "", students = [], facts = {}, page, pages, forms = [], chips = [], asks = [], child = null, onAct, onClose, dormant = false, pulled = false }) {
  const manifest = useClips(DEMI);
  const clips = manifest?.clips && Object.values(manifest.clips).some((l) => l?.length) ? manifest.clips : null;
  const poster = manifest?.poster ? DEMI + manifest.poster : null;
  const reports = useReports(sessionId, seesFees);
  const cards = CARDS.filter(([k]) => reports[k]);

  const [phase, setPhase] = useState("idle"); // idle | listen | think | talk
  const [shot, setShot] = useState(null); // greet | gesture | nod, while it plays
  const [mood, setMood] = useState(""); // how it is said: pleased | concerned | sorry | show
  const [card, setCard] = useState(null); // fees | attendance
  const [draft, setDraft] = useState("");
  const [asked, setAsked] = useState(""); // the question being answered
  const [reply, setReply] = useState("");
  const [choices, setChoices] = useState([]);
  const [error, setError] = useState("");
  const [chosen, setChosen] = useState(null); // the shortcut card tapped
  const [voiceOn, setVoiceOn] = useState(() => {
    try {
      return localStorage.getItem("gv-voice") !== "off";
    } catch {
      return true;
    }
  });
  const history = useRef([]);
  const asksRef = useRef(null);
  const closeRef = useRef(null);
  const markCards = useGlide(asksRef, () => closeRef.current, `${asked}|${chosen ?? ""}|${Boolean(asked || reply || error || card || choices.length)}`);
  const rec = useRef(null);
  const talkTimer = useRef(0);
  const leaveTimer = useRef(0);
  const leaveFire = useRef(null);
  const leaveMin = useRef(0);
  const leaving = useRef(false);
  const busy = useRef(false);
  const soundUrl = useRef("");
  const greeted = useRef(false);
  const speakSeq = useRef(0);
  const first = String(name ?? "").split(" ")[0];
  const kid = String(child?.name ?? "").split(" ")[0];
  const hello = child ? `Hi! Shall we see how ${kid} is doing?` : `Hi${first ? ` ${first}` : ""}! What shall we look up?`;
  const hi = child ? `Hi! I'm Demi. Shall we see how ${kid} is doing?` : `${greeting()}${first ? `, ${first}` : ""}! I'm Demi. What shall we look up?`;
  // Typing counts as listening: Demi leans in. The gesture always
  // plays out; the greeting gives way as soon as someone types or speaks;
  // the nod (question heard) as soon as the answer is ready.
  const busyNow = phase !== "idle" || Boolean(draft.trim());
  const talk = mood ? `talk-${mood}` : "talk";
  // under: what Demi does with no one-off clip playing.
  const under = busyNow ? (phase === "idle" ? "listen" : phase === "talk" ? talk : phase) : "idle";
  const want = shot === "gesture" ? shot : shot === "nod" && phase === "think" ? shot : busyNow || shot === "nod" ? under : shot ?? "idle";
  const wantBase = want.split("-")[0];
  useEffect(() => {
    if ((shot === "greet" && busyNow) || (shot === "nod" && phase !== "think")) setShot(null);
  }, [shot, busyNow, phase]);

  // Stops whatever is being said, in either voice.
  const hush = useCallback(() => {
    speakSeq.current++;
    clearTimeout(talkTimer.current);
    window.speechSynthesis?.cancel();
    voiceAudio()?.pause();
  }, []);

  // how: pleased | concerned | sorry, for the tone of voice.
  // overClip: a clip that already shows Demi speaking (the greeting) plays;
  // keep it rather than switching to thinking and talking.
  const speak = useCallback(
    (text, how = "", { overClip = false, onStart } = {}) => {
      hush();
      if (!voiceOn || !text) {
        onStart?.();
        return setPhase("idle");
      }
      const n = speakSeq.current;
      let started = false;
      const begin = () => {
        if (started) return;
        started = true;
        onStart?.();
      };
      let over = false;
      const finish = () => {
        if (over || n !== speakSeq.current) return;
        over = true;
        clearTimeout(talkTimer.current);
        setPhase((p) => (p === "talk" ? "idle" : p));
      };
      // Some browsers never say it ended: stop talking after a generous guess.
      const talkFor = (ms) => {
        if (!overClip) setPhase("talk");
        clearTimeout(talkTimer.current);
        talkTimer.current = setTimeout(finish, ms);
      };
      const device = () => {
        begin();
        const synth = window.speechSynthesis;
        if (n !== speakSeq.current) return;
        if (!synth) return setPhase((p) => (p === "think" ? "idle" : p));
        const u = new SpeechSynthesisUtterance(text);
        // Younger and brighter than the device's own reading voice.
        u.pitch = 1.3;
        u.rate = 1.06;
        const v = pickVoice();
        if (v) {
          u.voice = v;
          u.lang = v.lang;
        } else u.lang = "en-IN";
        u.onend = finish;
        u.onerror = finish;
        synth.speak(u);
        talkFor(1500 + text.length * 90);
      };
      if (Date.now() < cloudOffUntil) return device();

      // Demi's own voice: thinks for the moment it takes to arrive.
      if (!overClip) setPhase("think");
      let gaveUp = false;
      const slow = setTimeout(() => {
        gaveUp = true;
        device();
      }, CLOUD_WAIT_MS);
      assistantVoice(school.id, text, how)
        .then((blob) => {
          clearTimeout(slow);
          if (gaveUp || n !== speakSeq.current) return;
          const a = voiceAudio();
          if (soundUrl.current) URL.revokeObjectURL(soundUrl.current);
          soundUrl.current = URL.createObjectURL(blob);
          a.src = soundUrl.current;
          a.onended = finish;
          a.play()
            .then(() => {
              begin();
              talkFor(Number.isFinite(a.duration) ? a.duration * 1000 + 1500 : 1500 + text.length * 90);
            })
            .catch(device);
        })
        .catch(() => {
          clearTimeout(slow);
          cloudOffUntil = Date.now() + CLOUD_RETRY_MS;
          if (!gaveUp) device();
        });
    },
    [voiceOn, hush, school.id]
  );

  // Leaves for the page/student the action points to: once the voice has
  // actually started (not just after a guessed delay: the cloud voice is a
  // network call and can take a couple of seconds), wait the usual gesture
  // timing, then go. If the voice never starts at all (muted, or both the
  // cloud and device voice failed), leave anyway rather than get stuck.
  const go = useCallback(
    (action) => {
      const gesture = Boolean(clips?.gesture?.length);
      if (gesture) setShot("gesture");
      clearTimeout(leaveTimer.current);
      const minMs = gesture ? LEAVE_MS : LEAVE_PLAIN_MS;
      const fire = () => {
        leaving.current = true;
        onAct(action);
      };
      leaveFire.current = fire;
      leaveMin.current = minMs;
      leaveTimer.current = setTimeout(fire, CLOUD_WAIT_MS + minMs);
    },
    [clips, onAct]
  );

  const onVoiceStart = useCallback(() => {
    if (!leaveFire.current) return;
    clearTimeout(leaveTimer.current);
    leaveTimer.current = setTimeout(leaveFire.current, leaveMin.current);
  }, []);

  const respond = useCallback(
    (say, action, how = "") => {
      setChoices([]);
      setMood(how);
      if (action?.type === "card") {
        // Demi points to the card as it opens.
        if (reports[action.target]) {
          setCard(action.target);
          setMood("show");
        }
        setReply(say);
        return speak(say, how);
      }
      if (action?.type === "student") {
        const found = findStudents(students, action.target);
        if (found.length === 1) {
          setReply(say);
          go({ type: "student", id: found[0].id });
          return speak(say, how, { onStart: onVoiceStart });
        }
        const line = found.length ? `I found ${found.length} students called ${action.target}. Which one?` : `I couldn't find a student called ${action.target}.`;
        if (!found.length) setMood("sorry");
        setReply(line);
        setChoices(found.slice(0, 6));
        return speak(line, found.length ? "" : "sorry");
      }
      setReply(say);
      const navigating = action && action.type !== "none";
      if (navigating) go(action);
      speak(say, how, navigating ? { onStart: onVoiceStart } : undefined);
    },
    [students, go, speak, reports, onVoiceStart]
  );

  // A chip or the AI asked for a card: open it and read out its headline.
  const showCard = (kind) => {
    const line = cardLine(kind, reports);
    if (!line) return false;
    setError("");
    setAsked("");
    setChosen(kind);
    setCard(kind);
    setChoices([]);
    setReply(line.say);
    setMood(line.mood || "show");
    speak(line.say, line.mood);
    return true;
  };

  const ask = async (text) => {
    const q = text.trim();
    if (!q || busy.current) return;
    busy.current = true;
    markCards();
    hush();
    setDraft("");
    setChosen(null);
    // A new question: the report open from before goes (Demi opens it again
    // if the answer needs it).
    setCard(null);
    setAsked(q);
    setReply("");
    setChoices([]);
    setError("");
    setPhase("think");
    if (clips?.nod?.length) setShot("nod");
    try {
      const res = await askConcierge(school.id, {
        message: q,
        history: history.current,
        page,
        facts: { ...facts, ...reportFacts(reports) },
        name,
        pages,
        forms,
        cards,
        card,
        ...(child ? { student_id: child.id } : {}),
      });
      history.current = [...history.current, { role: "user", text: q }, { role: "assistant", text: res.say }].slice(-8);
      respond(res.say, res.student_id ? { ...res.action, child: res.student_id } : res.action, res.mood && res.mood !== "neutral" ? res.mood : "");
    } catch (e) {
      const msg = ERRORS[e.code] ?? ERRORS.ai_failed;
      setError(msg);
      setMood("sorry");
      speak(msg, "sorry");
    } finally {
      busy.current = false;
    }
  };
  // The cross: back to the greeting and the cards. A page Demi was about to
  // open stays shut.
  function closeReply() {
    markCards();
    hush();
    clearTimeout(leaveTimer.current);
    leaveFire.current = null;
    setShot(null);
    setPhase("idle");
    setMood("");
    setAsked("");
    setReply("");
    setChoices([]);
    setError("");
    setCard(null);
    setChosen(null);
  }

  const askRef = useRef(ask);
  askRef.current = ask;

  function listen() {
    if (rec.current) return rec.current.stop();
    hush();
    const r = new SR();
    r.lang = "en-IN";
    r.interimResults = true;
    // Keeps listening through a short pause mid-question: stopping at the
    // first final result sent "how much fee is pending" without "for
    // class 5". It stops after a quiet spell instead (shorter once the
    // engine has a final result), or after 20 seconds at most.
    r.continuous = true;
    let heard = "";
    let quiet = null;
    const cap = setTimeout(() => r.stop(), 20000);
    const stopAfter = (ms) => {
      clearTimeout(quiet);
      quiet = setTimeout(() => r.stop(), ms);
    };
    stopAfter(6000); // nothing said at all
    r.onresult = (e) => {
      // Desktop Chrome gives one result per phrase; Android repeats the
      // whole sentence so far in each. Either way, build it up once.
      let text = "";
      for (const x of e.results) {
        const t = x[0].transcript.trim();
        if (!t) continue;
        const lo = text.toLowerCase();
        if (t.toLowerCase().startsWith(lo)) text = t;
        else if (!lo.endsWith(t.toLowerCase())) text = `${text} ${t}`;
      }
      heard = text;
      setDraft(heard);
      stopAfter(e.results[e.results.length - 1].isFinal ? 1500 : 3000);
    };
    r.onerror = (e) => {
      if (e.error === "not-allowed" || e.error === "service-not-allowed") setError("Allow the microphone to talk to Demi.");
    };
    r.onend = () => {
      clearTimeout(quiet);
      clearTimeout(cap);
      rec.current = null;
      setPhase((p) => (p === "listen" ? "idle" : p));
      if (heard.trim()) askRef.current(heard);
    };
    rec.current = r;
    setError("");
    setChoices([]);
    setPhase("listen");
    try {
      r.start();
    } catch {
      rec.current = null;
      setPhase("idle");
    }
  }

  function toggleVoice() {
    const on = !voiceOn;
    setVoiceOn(on);
    if (!on) {
      hush();
      setPhase((p) => (p === "talk" ? "idle" : p));
    }
    try {
      localStorage.setItem("gv-voice", on ? "on" : "off");
    } catch {
      /* private window */
    }
  }

  // Hello: the greeting clip, and said aloud each time the assistant opens
  // (after the first time it comes from the voice cache). Browsers only let
  // a page make sound after a tap, so not on a fresh load of /avatar.
  useEffect(() => {
    if (dormant) return;
    window.speechSynthesis?.getVoices?.();
    const clip = Boolean(clips?.greet?.length);
    if (clip) setShot("greet");
    if (greeted.current) return;
    // Whether a tap has unlocked sound isn't reliably detectable (the
    // userActivation API this used to check is missing on some phones'
    // Safari, which skipped the greeting on them every time, forever).
    // Just try: opening the page from its own icon/link is itself a tap
    // on most phones, and speak() already does nothing harmful if sound
    // really is still locked.
    const t = setTimeout(() => {
      greeted.current = true;
      speak(hi, "pleased", { overClip: clip });
    }, 500);
    return () => clearTimeout(t);
  }, [Boolean(clips), dormant]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (dormant) return;
    document.documentElement.classList.add("cg-open");
    return () => document.documentElement.classList.remove("cg-open");
  }, [dormant]);

  useEffect(() => {
    const onKey = (e) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("keydown", onKey);
      clearTimeout(talkTimer.current);
      clearTimeout(leaveTimer.current);
      rec.current?.abort();
      // Opening a page keeps the sentence going; closing stops it.
      if (!leaving.current) hush();
    };
  }, [onClose, hush]);

  // Two kinds of shortcut: reports Demi shows here (glass cards), and pages
  // Demi opens (smaller pills, folded away during an answer).
  const reportChips = chips.filter(([k]) => CARDS.some(([c]) => c === k));
  const pageChips = chips.filter(([k]) => !CARDS.some(([c]) => c === k));
  const chosenPage = pageChips.find(([k]) => k === chosen);
  const say = reply;

  // Open: answering. The greeting folds away and the cards tuck in behind
  // the one tapped (or the answer's question, when typed or spoken).
  const open = Boolean(asked || reply || error || card || choices.length);
  const stacked = open && Boolean(asked || chosen);
  // On top: a typed question or a page asked for, else the report chosen.
  const topLabel = asked || chosenPage?.[1];
  const behind = reportChips.filter(([k]) => topLabel || k !== chosen).map(([k]) => k);
  const talking = want !== "idle";
  const base = `${readTime(say) + 0.3}s`;

  return (
    <div
      className={`cg cg-demi${clips ? " has-clips" : poster ? " has-still" : ""}${card ? " has-card" : ""}${pageChips.length ? "" : " no-pages"}${dormant ? " is-dormant" : ""}${pulled ? " is-pulled" : ""}`}
      // Phones only play sound a tap started: opened from a link, the
      // first tap here unlocks the voice (opening from the app already did).
      onPointerDownCapture={primeVoice}
    >
      {/* The still also sits under the clips, so the room shows while they load. */}
      {poster && <img className="cg-still" src={poster} alt="" style={manifest.focus ? { objectPosition: manifest.focus } : undefined} />}
      {clips ? (
        <ClipStage base={DEMI} clips={clips} focus={manifest.focus} want={want} after={under} onShotEnd={() => setShot(null)} />
      ) : (
        !poster && <div className={`cg-orb is-${wantBase}`} aria-hidden="true" />
      )}
      <div className="cg-shade" aria-hidden="true" />

      <header className="cg-top">
        <span className="cg-brand">
          <LogoMark size={22} />
          GODVIEW
        </span>
        <span className="cg-top-actions">
          <button type="button" className="cg-icon" onClick={toggleVoice} aria-pressed={voiceOn} aria-label={voiceOn ? "Mute voice" : "Turn voice on"} title={voiceOn ? "Mute voice" : "Turn voice on"}>
            <Icon name={voiceOn ? "speaker" : "speakerOff"} size={20} />
          </button>
          <button type="button" className="cg-icon" onClick={onClose} aria-label="Close" title="Close">
            <Icon name="x" size={20} />
          </button>
        </span>
      </header>

      <section className={`cv-col cg-talk${open ? " is-open" : ""}`} aria-live="polite">
        <div className={`cv-fold${open ? " is-folded" : ""}`}>
          <div>
            <h1 className="cv-title">{hello}</h1>
          </div>
        </div>

        {/* Reports Demi shows right here: glass cards, under the question box.
            Tapped, the other tucks in behind it; a typed question (or a page
            asked for) takes the top and the reports shrink into the cross. */}
        {(reportChips.length > 0 || stacked) && (
          <div ref={asksRef} className={`cv-asks${stacked ? " is-stacked" : ""}`} role="group" aria-label="Show a report" style={{ order: open ? 1 : 2 }}>
            {stacked && topLabel && (
              <div data-k="typed" className="cv-ask cv-typed is-on">
                <span className="cv-ask-icon">
                  <Icon name={asked ? "message" : (ICONS[chosen] ?? "sparkle")} size={17} />
                </span>
                <span>{topLabel}</span>
                {talking && <Bars />}
              </div>
            )}
            {reportChips.map(([key, label]) => {
              const top = stacked && !topLabel && key === chosen;
              const d = stacked && !top ? behind.indexOf(key) + 1 : 0;
              return (
                <button
                  key={key}
                  data-k={key}
                  type="button"
                  className={`cv-ask cv-report${stacked && topLabel ? " is-sunk" : top ? " is-on" : d ? (d > 3 ? " is-behind is-gone" : " is-behind") : ""}`}
                  style={d ? { "--d": Math.min(d, 3) } : undefined}
                  tabIndex={stacked && !top ? -1 : undefined}
                  aria-hidden={stacked && !top ? true : undefined}
                  onClick={() => {
                    if (stacked) return;
                    markCards();
                    if (showCard(key)) return;
                    setChosen(key);
                    setAsked("");
                    respond(`Opening ${label}.`, { type: "go", target: key });
                  }}
                >
                  <span className="cv-ask-icon">
                    <Icon name={ICONS[key] ?? "chart"} size={17} />
                  </span>
                  <span className="cv-report-text">
                    {label}
                    {!stacked && <small>{REPORT_SUB[key]}</small>}
                  </span>
                  {top && talking && <Bars />}
                </button>
              );
            })}
          </div>
        )}

        {/* Questions to tap, for those without report cards. */}
        {!open && reportChips.length === 0 && asks.length > 0 && (
          <div className="cv-links dm-asks" style={{ "--base": "0.1s", order: 2 }} role="group" aria-label="Things to ask">
            {asks.map((q, i) => (
              <button key={q} type="button" className="cv-link" style={{ "--i": i * 0.3 }} onClick={() => ask(q)}>
                {q}
              </button>
            ))}
          </div>
        )}

        {/* The answer, in plain words. */}
        {open && (say || error || card) && (
          <div className="cv-reply" style={{ "--base": base, order: 3 }}>
            {say && (
              <p key={`${asked}|${say}`} className="cv-reply-text" aria-label={say}>
                <SpokenWords text={say} />
              </p>
            )}
            {error && <p className="cg-error">{error}</p>}
            {card && (
              <ReportCard
                kind={card}
                reports={reports}
                onOpen={() => {
                  const label = pages.find(([k]) => k === card)?.[1] ?? "it";
                  respond(`Opening ${label}.`, { type: "go", target: card });
                }}
                onClose={() => setCard(null)}
              />
            )}
          </div>
        )}
        {choices.length > 0 && (
          <div className="cv-links" style={{ "--base": base, order: 4 }}>
            {choices.map((p, i) => (
              <button
                key={p.id}
                type="button"
                className="cv-link"
                style={{ "--i": i }}
                onClick={() => {
                  setChoices([]);
                  setReply(`Opening ${p.name}.`);
                  go({ type: "student", id: p.id });
                  speak(`Opening ${p.name}.`, "", { onStart: onVoiceStart });
                }}
              >
                <span className="cv-link-icon">
                  <Icon name="scholar" size={16} />
                </span>
                <span className="cv-link-name">{p.name}</span>
                {p.class ? <span className="cv-link-sub">{[p.class, p.section].filter(Boolean).join("-")}</span> : null}
              </button>
            ))}
          </div>
        )}
        {open && (
          <button
            key={`close-${asked}|${chosen ?? ""}`}
            type="button"
            ref={closeRef}
            className="cv-close"
            style={{ "--base": card ? "0.5s" : base, "--i": choices.length, order: 5 }}
            onClick={closeReply}
            aria-label="Close answer"
          >
            <Icon name="x" size={18} />
          </button>
        )}

        <form
          className="cg-ask"
          style={{ order: open ? 2 : 1 }}
          onSubmit={(e) => {
            e.preventDefault();
            ask(draft);
          }}
        >
          <input value={draft} onChange={(e) => setDraft(e.target.value)} placeholder="Ask Demi anything" aria-label="Ask Demi" enterKeyHint="send" autoComplete="off" />
          {draft.trim() && phase !== "listen" ? (
            <button type="submit" className="cg-icon" aria-label="Send" title="Send" disabled={phase === "think"}>
              <Icon name="send" size={20} />
            </button>
          ) : SR ? (
            <button type="button" className={`cg-icon${phase === "listen" ? " is-on" : ""}`} onClick={listen} aria-label={phase === "listen" ? "Stop listening" : "Speak"} title="Speak">
              <Icon name="mic" size={20} />
            </button>
          ) : null}
        </form>
      </section>

      {/* Pages Demi opens: along the bottom, out of the way during an answer. */}
      {pageChips.length > 0 && (
        <nav className={`cg-chips cv-pages${open ? " is-hidden" : ""}`} aria-label="Open a page" aria-hidden={open || undefined}>
          {pageChips.map(([key, label]) => (
            <button
              key={key}
              type="button"
              className="cv-page"
              tabIndex={open ? -1 : undefined}
              onClick={() => {
                if (open) return;
                markCards();
                setChosen(key);
                setAsked("");
                respond(`Opening ${label}.`, { type: "go", target: key });
              }}
            >
              <span className="cv-page-icon">
                <Icon name={ICONS[key] ?? "sparkle"} size={15} />
              </span>
              {label}
              <Icon name="arrowRight" size={13} />
            </button>
          ))}
        </nav>
      )}
    </div>
  );
}
