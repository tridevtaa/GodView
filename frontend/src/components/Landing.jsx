import { useEffect, useRef, useState } from "react";
import { ArrowUpRight, QrCode, X } from "@phosphor-icons/react";
import qrcode from "qrcode-generator";
import { LogoMark } from "./Logo.jsx";
import Icon from "./Icon.jsx";
import {
  AdmissionsMock,
  AppMock,
  AttendanceMock,
  CertificateMock,
  CheckinMock,
  FeeMock,
  DemiMock,
  EmployeeMock,
  HomeMock,
  MapMock,
  ParentMock,
  UpiMock,
} from "./LandingMocks.jsx";
import { parentLoginLive } from "../pwa/install.js";
import { BASE, ClipStage, useClips } from "./GoddessStage.jsx";
import { Bars, SpokenWords, readTime, useGlide } from "./GoddessTalk.jsx";
import { useLaptopScene } from "./LaptopScene.js";
import { primeVoice, voiceAudio } from "./voicePlayer.js";
import { faq as FAQ } from "../data/landing-faq.json";
import { supabase } from "../supabase.js";
import "./concierge.css";
import "./landing.css";

// Public page at godview.in for anyone not signed in. Claims are limited to
// what Godview does today: no invented customers, numbers or certifications.
// The hero is Goddess, the AI receptionist, in her room, answering a few questions;
// every other picture is a drawn product preview (LandingMocks.jsx).

const MARQUEE = [
  "Android app", "Fees by UPI", "Printed receipts", "Fee reports", "Attendance", "Staff check-in",
  "Parent app", "Homework", "Exam results", "Datesheet and syllabus", "Timetable", "Calendar",
  "Admissions", "Visitor register", "Certificates", "Letterhead notices", "Bulk messages", "Student map",
  "Buses and routes", "Student documents", "Home screen widgets", "Excel import", "Demi, the AI helper", "AI staff", "Data in India",
];

// What's new: pinned on computers, the picture changing as each one scrolls past.
const NEW = [
  {
    mock: AppMock,
    kicker: "Android app",
    title: "A new app, in your school’s colours.",
    body: "Open it and the day is there: what came in, who is present, what needs you. Staff and parents use the same app, and each sees their own Home.",
    points: ["Your school’s name, logo and colour", "Choose and arrange the cards on Home", "Widgets for your phone’s home screen"],
  },
  {
    mock: UpiMock,
    kicker: "Fees by UPI",
    title: "Fees, straight to your bank.",
    body: "Parents pay your school’s own UPI ID from any UPI app and send the payment’s reference number. Your office checks it and confirms, and the receipt is made.",
    points: ["No payment gateway in between", "Parents see when it’s confirmed", "Nothing is marked paid until your office confirms"],
  },
  {
    mock: CheckinMock,
    kicker: "Staff check-in",
    title: "Know who’s in, without a register.",
    body: "Staff check in and out on their phone, and only when they are at school. You see who is in, who is late and who hasn’t come yet.",
    points: ["You set the distance and the late time", "Their exact location is never saved", "Off until the owner turns it on"],
  },
  {
    mock: DemiMock,
    kicker: "Demi · Premium",
    title: "Just ask Demi.",
    body: "Parents ask about their own child, staff about their classes, and you about the whole school. Type or speak, and Demi answers from what’s already in Godview.",
    points: ["Answers by voice or text", "Opens the right screen for you", "Nobody is told more than their app already shows them"],
  },
  {
    mock: EmployeeMock,
    kicker: "AI staff",
    title: "Hire your AI staff.",
    body: "A receptionist who asks why a child is away. An accountant who reminds about fees. Seven roles, each with their own work, from ₹2,000 a month on top of Premium.",
    points: ["Hire only the ones you need", "They get the work ready, you approve it", "Let them go any time"],
  },
];

const BENEFITS = [
  ["search", "Every student, one tap away", "Photo tiles for the whole school. Search by name, parent or phone, then call or WhatsApp a family straight from the profile."],
  ["upload", "Bring your data in minutes", "Import the student export and the pending dues list from your current system. Classes, parents, photos and balances come across in one go."],
  ["book", "Homework and syllabus", "Teachers set homework for a class or a few students, and keep the syllabus covered for each subject. Parents see both.", "homework"],
  ["exam", "Exams and results", "Set the datesheet for each class, then enter marks or upload a sheet. Totals and percentages are worked out for you.", "results"],
  ["calendar", "Calendar and notices", "Holidays, exams and meetings on one calendar. Notices go out with pictures, or as a letter on your letterhead."],
  ["bell", "On every phone", "An Android app on Google Play, and on iPhone, Godview added to the home screen. Notifications bring messages, absences and homework."],
];

const SPOTLIGHTS = [
  {
    id: "attendance",
    mock: AttendanceMock,
    kicker: "Attendance",
    title: "The register, done in a minute.",
    body: "The class teacher marks Present, Absent or Leave from their phone each morning. The office sees which classes are still unmarked, and parents of absent children hear about it the same morning.",
    points: ["All present in one tap, then change the few", "Reminders for classes still unmarked", "Parents see the month at a glance"],
  },
  {
    id: "parents",
    mock: ParentMock,
    kicker: "Parent app",
    title: "Parents in the loop, without the calls.",
    body: "Parents log in with the mobile number the school has on record. Each child has their own home with attendance, fees, results, homework, the datesheet and a chat with the class teacher.",
    points: ["All their children under one login", "One conversation per child with the school", "In the Android app or on the web"],
  },
  {
    id: "fees",
    mock: FeeMock,
    kicker: "Fees",
    title: "Set your fees once. Dues follow.",
    body: "Add a fee, choose when it falls due and fill in an amount for each grade, split by stream for 11th and 12th. One click creates every student’s dues, and new admissions get theirs straight away.",
    points: ["Concessions and payment plans for each student", "Receipts with a school copy and a parent copy", "Start a new session by raising last year’s fees"],
  },
  {
    id: "admissions",
    mock: AdmissionsMock,
    kicker: "Front desk",
    title: "From first enquiry to first day.",
    body: "Note every enquiry, register with a fee and a printed receipt, then admit in one step. Their details and documents carry over, so nothing is typed twice.",
    points: ["Seats per class, with a warning when full", "An optional test or interview step", "A register of the day’s visitors"],
  },
  {
    id: "certificates",
    mock: CertificateMock,
    kicker: "Certificates",
    title: "Certificates in a few clicks.",
    body: "Bona fide, leaving (SLC), no dues, character, fee paid and date of birth, filled in from the student’s record and printed on your letterhead.",
    points: ["Serial numbers kept in a register", "No dues refused while fees are due", "A second SLC is marked duplicate"],
  },
  {
    id: "map",
    mock: MapMock,
    kicker: "Student map and transport",
    title: "See where your students come from.",
    body: "Every student is placed by their village, with rings at 5, 10 and 15 km around the school. Set up bus routes with their stops in order and see how many children board at each one.",
    points: ["Click a village to see exactly who lives there", "Transport fees set by bus stop", "Buses with their drivers and papers"],
  },
];

const ROLES = [
  ["Owner", "Sees everything, sets the fees and decides what everyone else can open."],
  ["Admin", "Runs the office: students, fees, admissions, certificates and buses."],
  ["Principal", "Sees the whole school, posts notices and answers parents."],
  ["Academic head", "Checks every class’s results."],
  ["Accountant", "Collects fees, prints receipts and runs the reports."],
  ["Receptionist", "Handles enquiries, admissions, visitors and certificates."],
  ["Teacher", "Works with their own classes only, without parents’ phone numbers."],
  ["Parent", "Sees their own children, and no one else’s."],
];

const JOURNEY = [
  ["upload", "Import your students", "Upload the Excel export from your current system.", "import"],
  ["file", "Set your fees", "Add each fee once; dues are created for every student."],
  ["plus", "Invite your staff", "Share your join code; approve each request and pick their classes.", "invite"],
  ["check", "Bring parents in", "They get the app and log in with their mobile number."],
];

const NEXT = [
  ["bus", "Live bus tracking", "Parents and the school see where the bus is and when it will reach each stop."],
  ["whatsapp", "WhatsApp sign-in", "Parents sign in with a one-time code sent on WhatsApp, with no password to remember."],
  ["newAdmission", "Online enquiries", "A link and QR code for your website and banners. Enquiries land straight in Admissions."],
];

// [text, id]: Goddess's answers link to some of these.
const TRUST = [
  ["Data stored in India (Mumbai)", "in-india"],
  ["Encrypted in transit and at rest", "encrypted"],
  ["Two-step login for owners"],
  ["Documents and home locations seen only by staff you allow"],
  ["Every fee payment and cancellation kept in a log"],
  ["Each school’s data is walled off from every other"],
];

const LINKS = [
  ["benefits", "Why Godview"],
  ["new", "What’s new"],
  ["features", "Features"],
  ["journey", "How it works"],
  ["privacy", "Privacy"],
];
const LINK_IDS = LINKS.map(([id]) => id);

const PLAY_STORE = "https://play.google.com/store/apps/details?id=in.godview.app";

function PlayStoreLink({ hero = false }) {
  return (
    <a
      className={hero ? "lp-play" : "lp-play btn lp-btn-lg lp-ghost"}
      href={PLAY_STORE}
      target="_blank"
      rel="noopener noreferrer"
      aria-label="Get Godview on Google Play"
    >
      <svg width={hero ? 26 : 20} height={hero ? 28 : 22} viewBox="0 0 26 28" aria-hidden="true">
        <path fill="#4285f4" d="M1.2 1.2A2.8 2.8 0 0 0 .5 3v22q0 1.1.7 1.8L14.5 14Z" />
        <path fill="#34a853" d="M1.2 1.2Q2.6-.3 4.6.8l14.8 8.5-5 4.8Z" />
        <path fill="#ea4335" d="M1.2 26.8q1.4 1.5 3.4.4l14.8-8.5-5-4.8Z" />
        <path fill="#fbbc04" d="m14.3 14 5-4.8 5 2.9a2.2 2.2 0 0 1 0 3.8l-5 2.9Z" />
      </svg>
      {hero ? <span><small>Get it on</small> Google Play</span> : "Get it on Google Play"}
      {hero && <ArrowUpRight className="lp-play-arrow" size={17} aria-hidden="true" />}
    </a>
  );
}

function PlayStoreCode() {
  const [src] = useState(() => {
    const code = qrcode(0, "M");
    code.addData(PLAY_STORE);
    code.make();
    return code.createDataURL(4);
  });
  return (
    <div className="lp-download-code">
      <img src={src} alt="QR code for Godview on Google Play" />
      Scan with your phone
    </div>
  );
}

function AppDownload() {
  const [mode, setMode] = useState(null);
  const scan = useRef(null);

  useEffect(() => {
    if (!mode) return;
    const dismiss = (e) => {
      if (!scan.current?.contains(e.target)) setMode(null);
    };
    const escape = (e) => {
      if (e.key === "Escape") setMode(null);
    };
    document.addEventListener("pointerdown", dismiss);
    document.addEventListener("focusin", dismiss);
    document.addEventListener("keydown", escape);
    return () => {
      document.removeEventListener("pointerdown", dismiss);
      document.removeEventListener("focusin", dismiss);
      document.removeEventListener("keydown", escape);
    };
  }, [mode]);

  return (
    <div className="lp-download">
      <PlayStoreLink hero />
      <div
        className="lp-download-scan"
        ref={scan}
        onPointerEnter={(e) => e.pointerType === "mouse" && !mode && setMode("preview")}
        onPointerLeave={() => mode === "preview" && setMode(null)}
      >
        <button
          type="button"
          aria-label={mode === "pinned" ? "Hide QR code" : "Show Google Play QR code"}
          aria-expanded={!!mode}
          onClick={() => setMode(mode === "pinned" ? null : "pinned")}
        >
          {mode === "pinned" ? <X size={22} /> : <QrCode size={25} />}
        </button>
        {mode && <PlayStoreCode />}
      </div>
    </div>
  );
}

// Width the dashboard preview is drawn at; it is scaled to fit the screen.
// Phones show its left part, closer up, so it stays readable.
const homeWidth = () => (window.innerWidth <= 640 ? 720 : 1120);

// ------------------------------------------------------------- motion ---

const reducedMotion = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

// Adds .is-in to [data-reveal] elements as they scroll into view.
function useReveal(root) {
  useEffect(() => {
    const els = root.current?.querySelectorAll("[data-reveal]") ?? [];
    if (reducedMotion() || !("IntersectionObserver" in window)) {
      els.forEach((el) => el.classList.add("is-in"));
      return;
    }
    const io = new IntersectionObserver(
      (entries) =>
        entries.forEach((e) => {
          if (e.isIntersecting) {
            e.target.classList.add("is-in");
            io.unobserve(e.target);
          }
        }),
      { threshold: 0.18, rootMargin: "0px 0px -8% 0px" }
    );
    els.forEach((el) => io.observe(el));
    return () => io.disconnect();
  }, [root]);
}

// Page scroll as CSS variables (the hero, the progress bar) and a "scrolled"
// flag for the nav.
function useScrollVars(root) {
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    let frame = 0;
    const onScroll = () => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const y = window.scrollY;
        const room = document.documentElement.scrollHeight - window.innerHeight;
        if (!reducedMotion()) root.current?.style.setProperty("--scroll", String(y));
        root.current?.style.setProperty("--progress", String(room <= 0 ? 0 : y >= room - 1 ? 1 : y / room));
        setScrolled(y > 12);
      });
    };
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("scroll", onScroll);
    };
  }, [root]);
  return scrolled;
}

// Scales a fixed-width drawing to the width of its box, as --k.
function useFit(box, width) {
  useEffect(() => {
    const el = box.current;
    if (!el) return;
    const fit = () => el.style.setProperty("--k", String(Math.min(1, el.clientWidth / width())));
    fit();
    if (!("ResizeObserver" in window)) return;
    const ro = new ResizeObserver(fit);
    ro.observe(el);
    return () => ro.disconnect();
  }, [box, width]);
}

// The nav link of the section in the middle of the screen.
function useSpy(ids) {
  const [on, setOn] = useState(null);
  useEffect(() => {
    if (!("IntersectionObserver" in window)) return;
    const io = new IntersectionObserver(
      (entries) =>
        entries.forEach((e) =>
          setOn((cur) => (e.isIntersecting ? e.target.id : cur === e.target.id ? null : cur))
        ),
      { rootMargin: "-50% 0px -50% 0px" }
    );
    ids.forEach((id) => {
      const el = document.getElementById(id);
      if (el) io.observe(el);
    });
    return () => io.disconnect();
  }, [ids]);
  return on;
}

// Which What's new step is in the middle of the screen.
function useActiveStep(list) {
  const [active, setActive] = useState(0);
  useEffect(() => {
    const steps = list.current?.querySelectorAll("[data-step]") ?? [];
    if (!("IntersectionObserver" in window)) return;
    const io = new IntersectionObserver(
      (entries) => entries.forEach((e) => e.isIntersecting && setActive(Number(e.target.dataset.step))),
      { rootMargin: "-45% 0px -45% 0px" }
    );
    steps.forEach((s) => io.observe(s));
    return () => io.disconnect();
  }, [list]);
  return active;
}

// A heading whose words rise into place one after another once it's in view.
function Words({ text }) {
  return text.split(" ").map((w, i) => (
    <span key={i}>
      {i > 0 && " "}
      <span className="lp-w" style={{ "--w": i }}>
        <span>{w}</span>
      </span>
    </span>
  ));
}

function Checks({ points }) {
  return (
    <ul className="lp-checks">
      {points.map((p, i) => (
        <li key={p} style={{ "--i": i }}>
          <Icon name="check" size={16} />
          {p}
        </li>
      ))}
    </ul>
  );
}

// Section title: a hairline, the kicker, the heading and an optional line.
function Head({ kicker, title, sub, light }) {
  return (
    <div className="lp-head" data-reveal>
      <span className={`lp-kicker${light ? " lp-kicker-light" : ""}`}>{kicker}</span>
      <h2 className="lp-h2">
        <Words text={title} />
      </h2>
      {sub && <p className="lp-sub">{sub}</p>}
    </div>
  );
}

// ------------------------------------------------------------ Goddess ---

// Her recorded answers (scripts/landing-voice.mjs): voice.json lists the
// text each file says; a file plays only while it matches the answer.
const VOICE = "/landing/voice/";
let voiceList = null;
const loadVoiceList = () =>
  (voiceList ??= fetch(`${VOICE}voice.json`, { cache: "no-cache" })
    .then((r) => (r.ok ? r.json() : {}))
    .catch(() => ({})));

// How long she thinks before answering, so the question lands first.
const THINK_MS = 700;

const SALES_SAY = "Leave your details and our team will call you back.";
const SALES_CLIP = "sales.mp4"; // her saying it
const THANKS_CLIP = "sales-thanks.mp4"; // once the form is sent
const tenDigits = (v) => v.replace(/\D/g, "").replace(/^(?:91|0)(?=\d{10}$)/, "");


// The hero: Goddess, the AI receptionist, in the room her page in the app shows,
// with no question box: a tap on a question and she answers aloud.
// Browsers only allow sound a tap started, so she greets in writing.
// scene: scrolling on comes down to the laptop in front of her
// (LaptopScene.js); off for reduced motion.
function GoddessHero({ error, scene }) {
  const box = useRef(null);
  const track = useRef(null);
  const front = useRef(null);
  const back = useRef(null);
  const laptop = useRef(null);
  const caption = useRef(null);
  const manifest = useClips();
  const clips = manifest?.clips && Object.values(manifest.clips).some((l) => l?.length) ? manifest.clips : null;
  const poster = BASE + (manifest?.poster ?? "still.jpg");
  const focus = manifest?.focus;
  const [phase, setPhase] = useState("idle"); // idle | think | talk
  const [asked, setAsked] = useState(null); // the FAQ item she's answering
  const [reply, setReply] = useState("");
  const [filmOn, setFilmOn] = useState(false); // an answer's own clip is showing
  // Contact Sales: null, or the call-back form in the box.
  const [sales, setSales] = useState(null); // { step: "form" | "sending" | "sent", error }
  const [lead, setLead] = useState({ name: "", school: "", phone: "" });
  const seq = useRef(0);
  const timer = useRef(0);
  const film = useRef(null);
  const filmSrc = FAQ.find((f) => f.clip)?.clip;

  const hush = () => {
    seq.current++;
    clearTimeout(timer.current);
    const a = voiceAudio();
    if (a) {
      a.onended = null;
      a.onerror = null;
      a.pause();
    }
    const v = film.current;
    if (v) {
      v.onplaying = v.onended = v.onerror = null;
      v.pause();
    }
    setFilmOn(false);
    setPhase("idle");
  };

  // An answer filmed with her voice (FAQ "clip"): fetched once the page has
  // settled, so it is ready by the time someone taps.
  useEffect(() => {
    if (!filmSrc) return;
    const t = setTimeout(() => {
      const v = film.current;
      if (v && !v.src) {
        v.src = VOICE + filmSrc;
        v.load();
      }
    }, 2500);
    return () => clearTimeout(t);
  }, [filmSrc]);

  // Stops her when the hero scrolls away or the page closes.
  useEffect(() => {
    loadVoiceList();
    const el = box.current;
    let io;
    if (el && "IntersectionObserver" in window) {
      io = new IntersectionObserver(([e]) => !e.isIntersecting && hush(), { threshold: 0.15 });
      io.observe(el);
    }
    return () => {
      io?.disconnect();
      hush();
    };
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  // She says a line silently: there's no recording of it, or it can't play.
  function talkFor(text) {
    const n = seq.current;
    setPhase("talk");
    timer.current = setTimeout(() => n === seq.current && setPhase("idle"), 1200 + text.length * 60);
  }

  const edit = (k) => (e) => {
    setLead({ ...lead, [k]: e.target.value });
    if (sales?.error) setSales({ step: "form" });
  };

  // The cards glide between the grid and the stack.
  const asks = useRef(null);
  const stackKey = sales ? "sales" : (asked?.id ?? "");
  const markCards = useGlide(asks, stackKey);

  // The cross under her answer: back to the headline and all four cards.
  function closeReply() {
    markCards();
    hush();
    setAsked(null);
    setReply("");
    setSales(null);
  }

  function openSales() {
    markCards();
    hush();
    setAsked(null);
    setReply("");
    setSales({ step: "form" });
    setPhase("think");
    playFilm(SALES_CLIP, seq.current, null, () => talkFor(SALES_SAY));
  }


  async function sendLead(e) {
    e.preventDefault();
    const name = lead.name.trim();
    const school = lead.school.trim();
    const phone = tenDigits(lead.phone);
    if (!name || !school) return setSales({ step: "form", error: "Your name and your school's name, please." });
    if (!/^[6-9]\d{9}$/.test(phone)) return setSales({ step: "form", error: "A 10-digit mobile number, please." });
    setSales({ step: "sending" });
    const { error: err } = await supabase.rpc("request_sales_call", { p_name: name, p_school: school, p_phone: phone });
    if (err) {
      const mine = err.code === "22023" || err.code === "53400";
      return setSales({ step: "form", error: mine ? err.message : "Couldn't send that. Please try again." });
    }
    hush();
    setSales({ step: "sent", phone });
    playFilm(THANKS_CLIP, seq.current, null, () => talkFor("Thank you. We'll call you soon."));
  }

  function ask(item) {
    markCards();
    hush();
    setSales(null);
    const n = seq.current;
    setAsked(item);
    setReply("");
    setPhase("think");
    if (!item.clip) return speak(item, n);
    playFilm(item.clip, n, () => setReply(item.a), () => speak(item, n));
  }

  // A filmed line, sound and all: started inside the tap, which is what
  // lets phones play it with sound. Shown once it is moving; if it can't
  // play, otherwise() takes over.
  function playFilm(clip, n, onStart, otherwise) {
    const v = film.current;
    if (!v) return otherwise();
    const end = () => {
      if (n !== seq.current) return;
      clearTimeout(timer.current);
      setFilmOn(false);
      setPhase("idle");
    };
    const fail = () => {
      if (n !== seq.current) return;
      v.onplaying = v.onended = v.onerror = null;
      v.pause();
      otherwise();
    };
    v.onplaying = () => {
      if (n !== seq.current) return;
      setFilmOn(true);
      onStart?.();
      setPhase("talk");
      clearTimeout(timer.current);
      timer.current = setTimeout(end, ((Number.isFinite(v.duration) ? v.duration : 10) + 2) * 1000);
    };
    v.onended = end;
    v.onerror = fail;
    if (!v.src.endsWith(VOICE + clip)) v.src = VOICE + clip;
    v.muted = false;
    try {
      v.currentTime = 0;
    } catch {
      /* not loaded yet: it starts at 0 anyway */
    }
    v.play().catch(fail);
  }

  async function speak(item, n) {
    const [list] = await Promise.all([loadVoiceList(), new Promise((r) => setTimeout(r, THINK_MS))]);
    if (n !== seq.current) return;
    setReply(item.a);
    setPhase("talk");
    // No recording (yet), or it can't play: she still talks, silently, for
    // about as long as the answer takes to say.
    const silent = () => {
      if (n !== seq.current) return;
      clearTimeout(timer.current);
      timer.current = setTimeout(() => n === seq.current && setPhase("idle"), 1200 + item.a.length * 60);
    };
    const a = voiceAudio();
    if (!a || list[item.id] !== item.a) return silent();
    const done = () => n === seq.current && setPhase("idle");
    a.onended = done;
    a.onerror = silent;
    a.src = `${VOICE}${item.id}.mp3`;
    a.play()
      .then(() => {
        clearTimeout(timer.current);
        // Some browsers never say it ended.
        timer.current = setTimeout(done, (Number.isFinite(a.duration) ? a.duration * 1000 : item.a.length * 70) + 1500);
      })
      .catch(silent);
  }

  const want = phase === "idle" ? "idle" : phase;
  const open = Boolean(asked || sales);
  // Stacked: the chosen card on top, the others tucked behind it.
  const pick = sales ? FAQ.length : FAQ.findIndex((f) => f.id === asked?.id);
  const depth = (i) => (i === pick ? 0 : 1 + [0, 1, 2, 3].filter((j) => j !== pick).indexOf(i));
  const first = lead.name.trim().split(/\s+/)[0];
  const say =
    sales?.step === "sent"
      ? `Thank you${first ? `, ${first}` : ""}. Our team will call you on +91 ${sales.phone.slice(0, 5)} ${sales.phone.slice(5)} soon.`
      : sales
        ? SALES_SAY
        : reply;

  useLaptopScene({ track, front, back, screen: laptop, caption, focus, enabled: scene, onStart: () => hush() });

  return (
    <div ref={track} className={`lp-hero-track${scene ? " has-scene" : ""}`}>
    <section
      ref={box}
      className={`cg lp-goddess${clips ? " has-clips" : " has-still"}`}
      aria-label="Ask Goddess about Godview"
      // Phones: the first tap unlocks sound for the answers that follow.
      onPointerDownCapture={primeVoice}
    >
      <img className="cg-still" src={poster} alt="" style={focus ? { objectPosition: focus } : undefined} fetchpriority="high" />
      {clips && <ClipStage clips={clips} focus={focus} want={filmOn ? "idle" : want} after={filmOn ? "idle" : want} onShotEnd={() => {}} />}
      {filmSrc && (
        <video
          ref={film}
          className={`lp-film${filmOn ? " is-on" : ""}`}
          style={focus ? { objectPosition: focus } : undefined}
          playsInline
          preload="auto"
          aria-hidden="true"
        />
      )}
      <div className="cg-shade" aria-hidden="true" />
      {scene && (
        <>
          {/* The scroll scene: frames of the camera coming down to the laptop */}
          <canvas ref={back} className="lp-scene-back" aria-hidden="true" />
          <canvas ref={front} className="lp-scene-front" aria-hidden="true" />
          <div className="lp-scene-dim" aria-hidden="true" />
          <div ref={laptop} className="lp-laptop-screen" aria-hidden="true">
            <div className="lp-laptop-inner">
              <HomeMock />
            </div>
          </div>
          <div ref={caption} className="lp-scene-cap">
            <span className="lp-kicker">Godview</span>
            <h2 className="lp-h2">Your whole school, on one screen.</h2>
          </div>
        </>
      )}

      <div className={`cv-col lp-goddess-col${open ? " is-open" : ""}`}>
        {/* Folds away while she answers. */}
        <div className={`cv-fold${open ? " is-folded" : ""}`}>
          <div>
            <h1 className="cv-title">See everything that goes on in your school</h1>
            {error && <p className="cg-error">{error}</p>}
          </div>
        </div>

        {/* What to ask her: four glass cards. Once one is chosen, the rest
            tuck in behind it until the cross closes her answer. */}
        <div ref={asks} className={`cv-asks${open ? " is-stacked" : ""}`} role="group" aria-label="Ask Goddess">
          {FAQ.map((item, i) => (
            <button
              key={item.id}
              data-k={item.id}
              type="button"
              className={`cv-ask${asked?.id === item.id ? " is-on" : open ? " is-behind" : ""}`}
              style={open ? { "--d": depth(i) } : undefined}
              tabIndex={open && i !== pick ? -1 : undefined}
              aria-hidden={open && i !== pick ? true : undefined}
              onClick={() => !open && ask(item)}
            >
              <span className="cv-ask-icon">
                <Icon name={item.icon} size={17} />
              </span>
              <span>{item.q}</span>
              {asked?.id === item.id && want !== "idle" && <Bars />}
            </button>
          ))}
          <button
            data-k="sales"
            type="button"
            className={`cv-ask lp-ask-sales${sales ? " is-on" : open ? " is-behind" : ""}`}
            style={open ? { "--d": depth(FAQ.length) } : undefined}
            tabIndex={open && !sales ? -1 : undefined}
            aria-hidden={open && !sales ? true : undefined}
            onClick={() => !open && openSales()}
          >
            <span className="cv-ask-icon">
              <Icon name="phone" size={17} />
            </span>
            <span>Contact Sales</span>
            {sales && want !== "idle" && <Bars />}
          </button>
        </div>

        {!open && <AppDownload />}

        {/* Her answer, as plain words over the room. */}
        {(asked || sales) && (
          <div className="cv-reply" aria-live="polite" style={{ "--base": `${(say ? readTime(say) : 0) + 0.3}s` }}>
            {say && (
              <p key={`${stackKey}-${say.length}`} className="cv-reply-text" aria-label={say}>
                <SpokenWords text={say} />
              </p>
            )}
            {(sales?.step === "form" || sales?.step === "sending") && (
              <form className="lp-sales" onSubmit={sendLead} noValidate>
                <input
                  className="lp-field"
                  placeholder="Your name"
                  autoComplete="name"
                  maxLength={80}
                  value={lead.name}
                  onChange={edit("name")}
                  aria-label="Your name"
                />
                <input
                  className="lp-field"
                  placeholder="School name"
                  autoComplete="organization"
                  maxLength={120}
                  value={lead.school}
                  onChange={edit("school")}
                  aria-label="School name"
                />
                <label className="lp-field lp-field-phone">
                  <span>+91</span>
                  <input
                    type="tel"
                    inputMode="numeric"
                    placeholder="Mobile number"
                    autoComplete="tel-national"
                    maxLength={14}
                    value={lead.phone}
                    onChange={edit("phone")}
                    aria-label="Mobile number"
                  />
                </label>
                {sales.error && <p className="cg-error">{sales.error}</p>}
                <button type="submit" className="lp-send" disabled={sales.step === "sending"}>
                  {sales.step === "sending" ? "Sending…" : "Request a call"}
                </button>
              </form>
            )}
          </div>
        )}
        {/* Once she answers: where on the page to read more. */}
        {reply && asked?.links?.length > 0 && (
          <nav key={asked.id} className="cv-links" aria-label="Read more" style={{ "--base": `${readTime(reply) + 0.3}s` }}>
            {asked.links.map((l, i) => (
              <a
                key={l.to}
                href={`#${l.to}`}
                className="cv-link"
                style={{ "--i": i }}
                onClick={(e) => {
                  const el = document.getElementById(l.to);
                  if (!el) return;
                  e.preventDefault();
                  el.scrollIntoView({ behavior: reducedMotion() ? "auto" : "smooth", block: "center" });
                  // Show it now rather than when the scroll reaches it, then a glow
                  // on arrival, so the eye finds it.
                  for (let r = el.closest("[data-reveal]"); r; r = r.parentElement?.closest("[data-reveal]")) r.classList.add("is-in");
                  el.classList.remove("lp-flash");
                  void el.offsetWidth;
                  el.classList.add("lp-flash");
                  setTimeout(() => el.classList.remove("lp-flash"), 3200);
                }}
              >
                <span className="cv-link-icon">
                  <Icon name={l.icon} size={16} />
                </span>
                {l.label}
              </a>
            ))}
          </nav>
        )}
        {open && say && (
          <button
            key={`close-${stackKey}`}
            type="button"
            className="cv-close"
            style={{
              "--base": `${say ? readTime(say) + 0.3 : 0.3}s`,
              "--i": reply && asked?.links?.length ? asked.links.length : 0,
            }}
            onClick={closeReply}
            aria-label="Close answer"
          >
            <Icon name="x" size={18} />
          </button>
        )}
      </div>
    </section>
    </div>
  );
}

// --------------------------------------------------------------- page ---

export default function Landing({ onLogin, onParentLogin, error, busy }) {
  // Keep session replay off direct links to staff and parent screens.
  // Body-level masking stays in force if the visitor signs in within the tab.
  useEffect(() => {
    if (!["godview.in", "www.godview.in"].includes(location.hostname) || window.clarity) return;
    window.clarity = function (...args) { (window.clarity.q ??= []).push(args); };
    const script = document.createElement("script");
    script.async = true;
    script.src = "https://www.clarity.ms/tag/yvmq56x8is";
    document.head.append(script);
  }, []);

  const root = useRef(null);
  const steps = useRef(null);
  const screen = useRef(null);
  useReveal(root);
  const scrolled = useScrollVars(root);
  // The hero's scroll scene down to the laptop (not for reduced motion)
  const [scene] = useState(() => !reducedMotion());
  const spied = useSpy(LINK_IDS);
  const step = useActiveStep(steps);
  useFit(screen, homeWidth);
  const toStep = (i) =>
    steps.current
      ?.querySelector(`[data-step="${i}"]`)
      ?.scrollIntoView({ behavior: reducedMotion() ? "auto" : "smooth", block: "center" });

  const secondCta = parentLoginLive ? (
    <button className="btn lp-btn-lg lp-ghost" onClick={onParentLogin}>
      <Icon name="phone" />
      I’m a parent
    </button>
  ) : (
    <button className="btn lp-btn-lg lp-ghost" onClick={onLogin} disabled={busy}>
      Join with a school code
    </button>
  );

  return (
    <div className="lp" ref={root}>
      <header className={`lp-nav${scrolled ? " is-scrolled" : ""}`}>
        <div className="lp-wrap lp-nav-inner">
          <a className="logo" href="/" aria-label="Godview home">
            <LogoMark size={28} />
            <span className="logo-word">Godview</span>
          </a>
          <nav className="lp-links" aria-label="Page">
            {LINKS.map(([id, label]) => (
              <a key={id} href={`#${id}`} className={spied === id ? "is-on" : ""}>
                {label}
              </a>
            ))}
          </nav>
          <div className="lp-nav-actions">
            {parentLoginLive && (
              <button className="btn lp-parent" onClick={onParentLogin}>
                Parent login
              </button>
            )}
            <button className="btn lp-login" onClick={onLogin} disabled={busy}>
              Log in
            </button>
          </div>
        </div>
        <span className="lp-progress" aria-hidden="true" />
      </header>

      <main>
        {/* ------------------------------------------------------- hero */}
        <GoddessHero error={error} scene={scene} />

        {/* --------------------------------------------------- product */}
        {!scene && (
        <section className="lp-section lp-product">
          <div className="lp-wrap">
            <Head kicker="Godview" title="Your whole school, on one screen." sub="One app for your whole school. Made for India." />
            <div className="lp-stage" data-reveal="tilt">
              <div className="lp-window" aria-hidden="true">
                <div className="lp-window-bar">
                  <span className="lp-dot" />
                  <span className="lp-dot" />
                  <span className="lp-dot" />
                  <span className="lp-url">godview.in</span>
                </div>
                <div className="lp-screen" ref={screen}>
                  <div className="lp-screen-inner">
                    <HomeMock />
                  </div>
                </div>
              </div>
              <div className="lp-toast lp-toast-1" aria-hidden="true">
                <span className="lp-toast-icon lp-ok">
                  <Icon name="check" size={14} />
                </span>
                <div>
                  <strong>Payment recorded</strong>
                  <span>₹7,200 · Receipt printed</span>
                </div>
              </div>
              <div className="lp-toast lp-toast-2" aria-hidden="true">
                <span className="lp-toast-icon">
                  <Icon name="bell" size={14} />
                </span>
                <div>
                  <strong>Grade 3 · Attendance</strong>
                  <span>38 of 40 present today</span>
                </div>
              </div>
            </div>
          </div>
        </section>
        )}

        {/* ---------------------------------------------------- marquee */}
        <div className="lp-marquee" aria-label="What Godview covers">
          <p className="lp-marquee-cap">One app for the whole school</p>
          <div className="lp-marquee-row">
            <div className="lp-marquee-track">
              {[...MARQUEE, ...MARQUEE].map((m, i) => (
                <span key={i} aria-hidden={i >= MARQUEE.length}>
                  <i className="lp-marquee-dot" />
                  {m}
                </span>
              ))}
            </div>
          </div>
        </div>

        {/* --------------------------------------------------- benefits */}
        <section id="benefits" className="lp-section">
          <div className="lp-wrap">
            <Head kicker="Why Godview" title="Everything your school runs on, beautifully simple." />
            <div className="lp-grid">
              {BENEFITS.map(([icon, title, body, id], i) => (
                <article
                  key={title}
                  id={id}
                  className="lp-card"
                  data-reveal="blur"
                  style={{ "--d": `${i * 80}ms` }}
                  onMouseMove={(e) => {
                    const r = e.currentTarget.getBoundingClientRect();
                    e.currentTarget.style.setProperty("--mx", `${e.clientX - r.left}px`);
                    e.currentTarget.style.setProperty("--my", `${e.clientY - r.top}px`);
                  }}
                >
                  <span className="lp-icon">
                    <Icon name={icon} size={20} />
                  </span>
                  <h3>{title}</h3>
                  <p>{body}</p>
                </article>
              ))}
            </div>
          </div>
        </section>

        {/* -------------------------------------------------- what's new */}
        <section id="new" className="lp-section lp-new lp-band-cool">
          <div className="lp-wrap">
            <Head kicker="What’s new" title="A new app, and fees by UPI." />
            <div className="lp-new-body">
              <div className="lp-new-steps" ref={steps}>
                {NEW.map((f, i) => (
                  <article key={f.title} className={`lp-new-step${step === i ? " is-on" : ""}`} data-step={i}>
                    <div className="lp-new-inline" data-reveal="zoom">
                      <f.mock />
                    </div>
                    <div data-reveal>
                      <span className="lp-kicker">{f.kicker}</span>
                      <h3 className="lp-h2">{f.title}</h3>
                      <p className="lp-sub">{f.body}</p>
                      <Checks points={f.points} />
                    </div>
                  </article>
                ))}
              </div>
              <div className="lp-new-stage" aria-hidden="true">
                <div className="lp-new-sticky">
                  {NEW.map((f, i) => (
                    <div
                      key={f.title}
                      className={`lp-new-frame${i === step ? " is-on" : i < step ? " is-past" : ""}`}
                    >
                      <f.mock />
                    </div>
                  ))}
                  <div className="lp-new-dots">
                    {NEW.map((f, i) => (
                      <button
                        key={f.title}
                        type="button"
                        tabIndex={-1}
                        className={i === step ? "is-on" : ""}
                        onClick={() => toStep(i)}
                        aria-label={f.kicker}
                      />
                    ))}
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* ------------------------------------------------- spotlights */}
        <section id="features" className="lp-section lp-spotlights">
          <div className="lp-wrap">
            <Head kicker="Features" title="Built for the way schools really run." />
            {SPOTLIGHTS.map((s, i) => (
              <div key={s.title} className={`lp-spot${i % 2 ? " is-flipped" : ""}`}>
                <div id={s.id} className="lp-spot-media" data-reveal={i % 2 ? "right" : "left"}>
                  <s.mock />
                </div>
                <div className="lp-spot-copy" data-reveal style={{ "--d": "120ms" }}>
                  <span className="lp-kicker">{s.kicker}</span>
                  <h3 className="lp-h2">
                    <Words text={s.title} />
                  </h3>
                  <p className="lp-sub">{s.body}</p>
                  <Checks points={s.points} />
                </div>
              </div>
            ))}
          </div>
        </section>

        {/* ---------------------------------------------------- journey */}
        <section id="journey" className="lp-section lp-band-warm">
          <div className="lp-wrap">
            <Head kicker="How it works" title="From first import to a school that runs itself." />
            <div className="lp-journey" data-reveal>
              <svg className="lp-journey-path" viewBox="0 0 1000 120" preserveAspectRatio="none" aria-hidden="true">
                <path d="M10 100 C 180 100, 220 40, 340 60 S 560 110, 680 50 S 880 10, 990 20" />
              </svg>
              <ol>
                {JOURNEY.map(([icon, title, text, id], i) => (
                  <li key={title} id={id} style={{ "--d": `${300 + i * 260}ms` }}>
                    <span className={`lp-step${i === JOURNEY.length - 1 ? " lp-step-goal" : ""}`}>
                      {i === JOURNEY.length - 1 ? "🏆" : <Icon name={icon} size={18} />}
                    </span>
                    <h3>{title}</h3>
                    <p>{text}</p>
                  </li>
                ))}
              </ol>
            </div>
          </div>
        </section>

        {/* ------------------------------------------------------ roles */}
        <section id="roles" className="lp-section">
          <div className="lp-wrap">
            <Head
              kicker="Roles"
              title="The right access for every person."
              sub="Owners set Off, View or Edit for each area, by role or by person. The database enforces it, not just hidden buttons."
            />
            <div className="lp-roles">
              {ROLES.map(([role, text], i) => (
                <div key={role} className="lp-role" data-reveal="flip" style={{ "--d": `${i * 100}ms` }}>
                  <span className="tag">{role}</span>
                  <p>{text}</p>
                </div>
              ))}
            </div>
          </div>
        </section>

        {/* ------------------------------------------------------- next */}
        <section className="lp-section lp-band-cool">
          <div className="lp-wrap">
            <Head
              kicker="On the way"
              title="Coming next."
              sub="What we’re building now, on top of everything your school already has."
            />
            <div className="lp-next">
              {NEXT.map(([icon, title, text], i) => (
                <article key={title} className="lp-next-card" data-reveal style={{ "--d": `${i * 100}ms` }}>
                  <span className="lp-next-icon">
                    <Icon name={icon} size={18} />
                  </span>
                  <span className="lp-soon">In development</span>
                  <h3>{title}</h3>
                  <p>{text}</p>
                </article>
              ))}
            </div>
          </div>
        </section>

        {/* ------------------------------------------- privacy and end */}
        <div className="lp-dark">
          <section id="privacy" className="lp-section">
            <div className="lp-wrap">
              <Head
                light
                kicker="Privacy"
                title="Built to protect children’s data."
                sub="Student records belong to the school. Godview keeps them private, in India, and visible only to the people who need them."
              />
              <ul className="lp-trust">
                {TRUST.map(([t, id], i) => (
                  <li key={t} id={id} data-reveal="right" style={{ "--d": `${i * 90}ms` }}>
                    <span className="lp-trust-icon">
                      <Icon name="check" size={16} />
                    </span>
                    {t}
                  </li>
                ))}
              </ul>
            </div>
          </section>

          <section className="lp-final">
            <div className="lp-wrap">
              <div className="lp-final-card" data-reveal="zoom">
                <div className="lp-confetti" aria-hidden="true">
                  {Array.from({ length: 28 }, (_, i) => (
                    <i key={i} style={{ "--i": i, left: `${(i * 37 + 11) % 100}%` }} />
                  ))}
                </div>
                <h2 className="lp-h2">
                  <Words text="Every school deserves to shine." />
                </h2>
                <p className="lp-sub">Bring your staff, parents, fees and results together and see your school clearly.</p>
                <div className="lp-cta">
                  <button className="btn lp-btn-lg lp-solid lp-shine" onClick={onLogin} disabled={busy}>
                    Log in with Google
                    <Icon name="arrowRight" size={16} className="lp-arrow" />
                  </button>
                  {secondCta}
                  <PlayStoreLink />
                </div>
              </div>
            </div>
          </section>

          <footer className="lp-footer">
            <div className="lp-wrap lp-footer-inner">
              <span className="logo">
                <LogoMark size={20} />
                <span className="logo-word">Godview</span>
              </span>
              <span>© {new Date().getFullYear()} Godview</span>
            </div>
          </footer>
        </div>
      </main>
    </div>
  );
}
