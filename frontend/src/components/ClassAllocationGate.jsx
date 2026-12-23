import { useEffect, useState } from "react";
import { listGrades, myClassAllocationRequest, requestClassAllocation } from "../data/api.js";
import ClassPicker from "./ClassPicker.jsx";
import { gradeLabel } from "./PersonCard.jsx";
import { logOut } from "./AuthGate.jsx";
import Choice from "./Choice.jsx";
import JoinPage, { Field, JoinAccount } from "./JoinPage.jsx";

// The school's classes and their sections, as pickable options. From the
// class list (any member can read it), not from enrolments: a teacher with
// no classes yet can't see any students, so that list came back empty.
// The request is still checked against real enrolments when it's sent.
export const gradeOptions = (grades) =>
  grades.flatMap((g) => (g.sections?.length ? g.sections.map((s) => ({ class: g.code, section: s })) : [{ class: g.code, section: "" }]));

const classText = (c) => `${gradeLabel(c.class)}${c.section ? ` · ${c.section}` : ""}`;
const classList = (classes = []) => classes.map((c) => `${classText(c)}${c.in_charge ? " (class teacher)" : ""}`).join(", ");
const keyOf = (c) => `${c.class}|${c.section ?? ""}`;

// Which of the picked classes they're class teacher of (or none). The
// pick travels with the request as in_charge on that class.
export function InChargePicker({ classes, value, onChange }) {
  if (!classes.length) return null;
  return <Choice label="Class teacher of" options={[["", "None"], ...classes.map((c) => [keyOf(c), classText(c)])]} value={value} onChange={onChange} />;
}

export const withInCharge = (classes, key) => classes.map(({ in_charge, ...c }) => ({ ...c, in_charge: keyOf(c) === key }));
export const inChargeKey = (classes = []) => {
  const c = classes.find((x) => x.in_charge);
  return c ? keyOf(c) : "";
};

// Full-screen, shown instead of the dashboard to a teacher with no classes
// assigned this session: pick classes, then wait for the owner to approve.
export default function ClassAllocationGate({ school, session, email }) {
  const [classOptions, setClassOptions] = useState([]);
  const [request, setRequest] = useState(undefined); // undefined = loading, null = none yet
  const [classes, setClasses] = useState([]);
  const [inCharge, setInCharge] = useState("");
  const [subjects, setSubjects] = useState("");
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    let alive = true;
    Promise.all([listGrades(school.id), myClassAllocationRequest(school.id)]).then(
      ([grades, latest]) => {
        if (!alive) return;
        setClassOptions(gradeOptions(grades));
        setRequest(latest);
        if (latest && latest.status !== "approved") {
          setClasses(latest.classes ?? []);
          setInCharge(inChargeKey(latest.classes));
          setSubjects(latest.subjects ?? "");
          setNote(latest.note ?? "");
        }
      },
      () => alive && setRequest(null)
    );
    return () => {
      alive = false;
    };
  }, [school.id, session.id]);

  async function submit(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      const sent = withInCharge(classes, inCharge);
      await requestClassAllocation(school.id, sent, subjects, note);
      setRequest({ status: "pending", classes: sent, subjects, note, created_at: new Date().toISOString() });
    } catch (err) {
      setError(/pick at least one/i.test(err?.message ?? "") ? "Pick at least one class." : "Couldn’t send that. Try again.");
    } finally {
      setBusy(false);
    }
  }

  const account = <JoinAccount email={email} actions={[["Sign out", logOut]]} />;
  if (request === undefined) return <JoinPage inside title="" />;

  if (request?.status === "pending") {
    return (
      <JoinPage inside art="teacher" title="Waiting for approval" text={`You’ll have ${classList(request.classes)} once ${school.name} approves.`} account={account}>
        <button className="btn btn-primary btn-block" onClick={() => window.location.reload()}>
          Check again
        </button>
        <button type="button" className="join-text-btn" onClick={() => setRequest(null)}>
          Change my classes
        </button>
      </JoinPage>
    );
  }

  return (
    <JoinPage inside lead art="teacher" title="Your classes" text={request?.status === "rejected" ? `${school.name} didn’t approve your last list. Pick again.` : "Which ones do you teach?"} account={account}>
      <form className="join-form" onSubmit={submit}>
        <ClassPicker options={classOptions} value={classes} onChange={setClasses} />
        <InChargePicker classes={classes} value={classes.some((c) => keyOf(c) === inCharge) ? inCharge : ""} onChange={setInCharge} />
        <Field label="Subjects (optional)" value={subjects} onChange={(e) => setSubjects(e.target.value)} maxLength={200} />
        <Field label="Note for the owner (optional)" value={note} onChange={(e) => setNote(e.target.value)} maxLength={500} />
        {error && <p className="field-error">{error}</p>}
        <button className="btn btn-primary btn-block" disabled={busy || !classes.length}>
          {busy ? "Sending…" : "Send to the owner"}
        </button>
      </form>
    </JoinPage>
  );
}
