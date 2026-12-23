import { useState } from "react";
const AVATAR_TINTS = ["#dbeafe", "#fce7f3", "#dcfce7", "#fef3c7", "#ede9fe", "#e0f2fe"];

export function initials(name = "") {
  return name
    .split(" ")
    .filter(Boolean)
    .slice(0, 2)
    .map((w) => w[0].toUpperCase())
    .join("");
}

// A student's tint follows them (same colour on the tile and in the profile).
export function tintFor(person) {
  const key = String(person?.id ?? person?.name ?? "");
  let h = 0;
  for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) >>> 0;
  return AVATAR_TINTS[h % AVATAR_TINTS.length];
}

// The old ERP sometimes stored a PDF or Word file as the "photo".
// Students without a photo have photo_url = null (not undefined), so guard.
export const isImageUrl = (url) => typeof url === "string" && /\.(jpe?g|png|webp|gif|heic)$/i.test(url.split("?")[0]);

// Old-ERP photos (full size) that have finished showing on this device.
// PhotoUpgrade copies these into small photos on phones: the phone already
// has them, so it costs no extra data.
export const shownOriginals = new Set();
const noteShown = (url) => {
  if (shownOriginals.has(url)) return;
  shownOriginals.add(url);
  window.dispatchEvent(new Event("godview:photo-shown"));
};

// eager: the page's main photo (a student's page), fetched first rather
// than when the browser gets round to it.
export function Photo({ person, className = "card-photo", eager = false }) {
  // Uploaded photos come as short-lived signed URLs; ERP photos as plain links.
  const src = person.photo_src || (isImageUrl(person.photo_url) ? person.photo_url : "");
  const [failed, setFailed] = useState(null); // the src that didn't load
  if (src && failed !== src) {
    // crossOrigin lets the app keep a copy of the photo on the device.
    return (
      <img
        className={className}
        src={src}
        alt={person.name}
        loading={eager ? "eager" : "lazy"}
        fetchpriority={eager ? "high" : undefined}
        decoding="async"
        crossOrigin="anonymous"
        onLoad={src === person.photo_url ? () => noteShown(src) : undefined}
        onError={() => setFailed(src)}
      />
    );
  }
  return (
    <div className={`${className} placeholder`} style={{ background: tintFor(person) }}>
      {initials(person.name)}
    </div>
  );
}

export const FEE_LABEL = {
  paid: "Fees paid",
  due: "Fees due",
  overdue: "Fees overdue",
  unknown: "Fee status not recorded",
};

// The school's own grade names (school_grades.label by code), set once the
// school loads. Falls back to "Grade 2" for numbers and the code otherwise.
let GRADE_LABELS = new Map();
export function setGradeLabels(grades) {
  GRADE_LABELS = new Map(grades.map((g) => [g.code, g.label]));
}

export function gradeLabel(klass = "") {
  return GRADE_LABELS.get(klass) ?? (/^\d+$/.test(klass) ? `Grade ${klass}` : klass);
}

// "Grade 5 · A", or just the grade when there's no section.
export const classText = (klass, section) => `${gradeLabel(klass)}${section ? ` · ${section}` : ""}`;

const inr = new Intl.NumberFormat("en-IN", { style: "currency", currency: "INR", maximumFractionDigits: 0 });
export const formatINR = (n) => inr.format(n);

export function feeTitle(person) {
  const fee = person.fee_status || "unknown";
  return person.fee_due ? `${FEE_LABEL[fee]}: ${formatINR(person.fee_due)}` : FEE_LABEL[fee];
}

export function relation(gender) {
  if (gender === "F") return "D/O";
  if (gender === "M") return "S/O";
  return "C/O";
}

// Photo-first card: the photo fills the card and the name sits on a soft
// fade at the bottom. Students show their class; staff their role. Fees are
// a small coloured dot (owners and admins), not a coin.
export default function PersonCard({ person, mode, index, showFee = false, onOpen }) {
  const isStudent = mode === "students";
  const fee = person.fee_status || "unknown";
  const sub = isStudent
    ? [gradeLabel(person.class), person.section].filter(Boolean).join(" · ")
    : [person.designation, person.department].filter(Boolean).join(" · ");
  return (
    <article
      className={`card pc${person.status === "inactive" ? " inactive" : ""}`}
      role="button"
      tabIndex={0}
      aria-label={`Open profile of ${person.name}`}
      onClick={onOpen}
      onKeyDown={(e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onOpen();
        }
      }}
      style={{ "--tint": tintFor(person) }}
    >
      <Photo person={person} />
      {person.status === "inactive" && <span className="pc-flag">Inactive</span>}
      {isStudent && showFee && person.transfer_cert_pending && (
        <span className="pc-flag pc-doc-flag" title="Transfer certificate (SLC) still owed">
          SLC pending
        </span>
      )}
      {isStudent && showFee && fee !== "unknown" && (
        <span className={`pc-fee is-${fee}`} title={feeTitle(person)} aria-label={feeTitle(person)} />
      )}
      <div className="pc-text">
        <div className="pc-name">{person.name}</div>
        {sub && <div className="pc-sub">{sub}</div>}
      </div>
    </article>
  );
}
