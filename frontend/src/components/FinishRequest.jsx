import { useMemo, useState } from "react";
import { updateMyAccessRequest, uploadStaffDocument } from "../data/api.js";
import { asksClasses, classesDone, detailsDone, documentsDone, documentsLeft } from "../data/joinRequest.js";
import { StepBar } from "./Steps.jsx";
import ClassPicker from "./ClassPicker.jsx";
import { gradeOptions, InChargePicker, inChargeKey, withInCharge } from "./ClassAllocationGate.jsx";
import { setGradeLabels } from "./PersonCard.jsx";
import Icon from "./Icon.jsx";

const ADDRESS_PROOFS = [
  ["aadhaar", "Aadhaar card"],
  ["pan", "PAN card"],
  ["dl", "Driving licence"],
  ["passport", "Passport"],
  ["voter_id", "Voter ID"],
  ["other", "Other"],
];
const DOCS = [
  ["id_proof", "Aadhaar or PAN"],
  ["address_proof", "Address proof"],
  ["education_cert", "Education certificate"],
];
const today = () => new Date().toISOString().slice(0, 10);

// While a request to join waits for the owner: a teacher's classes first,
// the KYC documents (teachers can't be approved without them), then a few
// details for their staff record. Documents save as they're picked.
export default function FinishRequest({ request, onChange, onDone, onEdit, onSwitch, onSignOut }) {
  const docsDone = documentsDone(request);
  const asks = asksClasses(request);
  useMemo(() => asks && setGradeLabels(request.school_classes), [asks, request.school_classes]); // the school's own names for them
  const steps = [...(asks ? ["classes"] : []), "docs", "details"];
  // Starts at what's missing (from the top, if they came back to change things)
  const [step, setStep] = useState(() => (!classesDone(request) ? "classes" : !docsDone ? "docs" : detailsDone(request) || !request.needs_kyc ? steps[0] : "details"));
  const [classes, setClasses] = useState(request.requested_classes ?? []);
  const [inCharge, setInCharge] = useState(inChargeKey(request.requested_classes));
  const [docs, setDocs] = useState({}); // kind: { busy, error }
  const [form, setForm] = useState({
    dob: request.dob ?? "",
    joining_date: request.joining_date ?? "",
    qualification: request.qualification ?? "",
    emergency_name: request.emergency_name ?? "",
    emergency_phone: request.emergency_phone ?? "",
  });
  const [state, setState] = useState(""); // "" | busy | saved | error text
  const left = documentsLeft(request);
  const filled = detailsDone(form);

  async function save(details) {
    await updateMyAccessRequest(request.id, details);
    onChange(details);
  }

  async function pick(kind, e) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    const set = (d) => setDocs((all) => ({ ...all, [kind]: d }));
    if (file.size > 8 * 1024 * 1024) return set({ error: "That file is over 8 MB. Pick a smaller one." });
    set({ busy: true });
    try {
      await save({ [`${kind}_path`]: await uploadStaffDocument(kind, file) });
      set({});
    } catch (err) {
      set({ error: /type/.test(err?.message ?? "") ? "Use a photo (JPG or PNG) or a PDF." : "That didn’t save. Try again." });
    }
  }

  async function saveType(e) {
    const address_proof_type = e.target.value;
    if (!address_proof_type) return;
    try {
      await save({ address_proof_type });
      setDocs((all) => ({ ...all, address_proof: {} }));
    } catch {
      setDocs((all) => ({ ...all, address_proof: { error: "That didn’t save. Try again." } }));
    }
  }

  async function saveClasses(details) {
    setState("busy");
    try {
      await save(details);
      setState("");
      setStep("docs");
    } catch {
      setState("Couldn’t save. Try again.");
    }
  }

  async function saveDetails(e) {
    e.preventDefault();
    if (step !== "details") return;
    setState("busy");
    try {
      await save({ ...form, dob: form.dob || null, joining_date: form.joining_date || null });
      setState("saved");
      // All in: on to the waiting screen. Otherwise back for the documents.
      if (!classesDone(request)) setStep("classes");
      else if (docsDone) onDone();
      else setStep("docs");
    } catch (err) {
      setState(/birth|joining/.test(err?.message ?? "") ? "Check the dates." : "Couldn’t save. Try again.");
    }
  }
  const set = (k) => (e) => {
    setForm({ ...form, [k]: e.target.value });
    setState("");
  };

  return (
    <form className="request-form request-form-wide finish-request" onSubmit={saveDetails}>
      <h1>{{ classes: "Your classes", docs: "Your documents", details: "Your details" }[step]}</h1>
      <p className="muted">
        {step === "classes"
          ? `Request sent. Which classes do you teach at ${request.school_name}?`
          : step === "details"
            ? `For your staff record at ${request.school_name}.`
            : request.needs_kyc
              ? `${request.school_name} can approve you once all three are in.`
              : `Add any you have for ${request.school_name}.`}
      </p>
      <StepBar
        steps={steps.map((s) => ({ classes: "Classes", docs: "Documents", details: "Details" })[s])}
        step={steps.indexOf(step)}
        onPick={(i) => {
          setStep(steps[i]);
          setState("");
        }}
      />

      {step === "classes" && (
        <>
          <ClassPicker options={gradeOptions(request.school_classes)} value={classes} onChange={setClasses} />
          <InChargePicker classes={classes} value={inChargeKey(withInCharge(classes, inCharge))} onChange={setInCharge} />
          {state && state !== "busy" && <p className="field-error">{state}</p>}
          <button type="button" className="btn btn-primary btn-block" disabled={!classes.length || state === "busy"} onClick={() => saveClasses({ requested_classes: withInCharge(classes, inCharge) })}>
            {state === "busy" ? "Saving…" : "Next"}
          </button>
          <button
            type="button"
            className="link-btn finish-skip"
            disabled={state === "busy"}
            onClick={() => {
              setClasses([]);
              saveClasses({ requested_classes: [], no_classes: true });
            }}
          >
            I don’t have a class
          </button>
        </>
      )}

      {step === "docs" && (
        <div className="finish-docs">
          {DOCS.map(([kind, label]) => {
            const d = docs[kind] ?? {};
            const added = Boolean(request[`${kind}_path`]);
            return (
              <div key={kind} className="finish-doc">
                <label className={`finish-doc-row${added ? " is-set" : ""}`}>
                  <span className="finish-doc-icon" aria-hidden="true">
                    <Icon name={added ? "check" : "upload"} size={16} />
                  </span>
                  <span className="finish-doc-name">{label}</span>
                  <span className="finish-doc-act">{d.busy ? "Saving…" : added ? "Change" : "Add"}</span>
                  <input type="file" accept="image/jpeg,image/png,image/webp,application/pdf" disabled={d.busy} onChange={(e) => pick(kind, e)} />
                </label>
                {kind === "address_proof" && added && (
                  <select className="select" aria-label="Which address proof" value={request.address_proof_type ?? ""} onChange={saveType}>
                    <option value="" disabled>
                      Which document is it?
                    </option>
                    {ADDRESS_PROOFS.map(([v, l]) => (
                      <option key={v} value={v}>
                        {l}
                      </option>
                    ))}
                  </select>
                )}
                {d.error && <span className="field-error">{d.error}</span>}
              </div>
            );
          })}
          <p className="row-sub finish-note">
            {request.needs_kyc ? "" : "Optional. "}A photo or PDF of each. Only the school’s owner and admins can see them.
          </p>
          <button type="button" className={`btn btn-block ${left ? "btn-secondary" : "btn-primary"}`} onClick={() => setStep("details")}>
            Next
          </button>
        </div>
      )}

      {step === "details" && (
        <>
          <div className="finish-pair">
            <label>
              <span>Date of birth</span>
              <input type="date" value={form.dob} onChange={set("dob")} max={today()} />
            </label>
            <label>
              <span>Joined the school on</span>
              <input type="date" value={form.joining_date} onChange={set("joining_date")} />
            </label>
          </div>
          <label>
            <span>Qualification</span>
            <input value={form.qualification} onChange={set("qualification")} maxLength={200} placeholder="e.g. M.Sc. Maths, B.Ed." />
          </label>
          <label>
            <span>Emergency contact</span>
            <input value={form.emergency_name} onChange={set("emergency_name")} maxLength={120} placeholder="e.g. Sunita (wife)" />
          </label>
          <label>
            <span>Their phone</span>
            <input type="tel" value={form.emergency_phone} onChange={set("emergency_phone")} maxLength={20} />
          </label>
          {state && !["busy", "saved"].includes(state) && <p className="field-error">{state}</p>}
          <button className="btn btn-primary btn-block" disabled={!filled || state === "busy" || state === "saved"}>
            {state === "busy" ? "Saving…" : state === "saved" ? "Saved" : docsDone && classesDone(request) ? "Finish" : "Save"}
          </button>
        </>
      )}

      <div className="finish-foot">
        <button type="button" className="link-btn" onClick={() => window.location.reload()}>
          Check again
        </button>
        <button type="button" className="link-btn" onClick={onEdit}>
          Edit request
        </button>
        <button type="button" className="link-btn" onClick={() => onSwitch().catch(() => {})}>
          Switch account
        </button>
        <button type="button" className="link-btn" onClick={onSignOut}>
          Sign out
        </button>
      </div>
    </form>
  );
}
