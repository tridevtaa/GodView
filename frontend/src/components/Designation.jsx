import { useState } from "react";
import Choice from "./Choice.jsx";
import { Field } from "./JoinPage.jsx";

// Designation, picked from a short list (signup and My profile). Other
// lets them type theirs; left empty, it's saved as "Other".
export const DESIGNATIONS = ["Admin", "Principal", "Academic head", "Accountant", "Receptionist", "Teacher", "Other"];

// The role the owner most likely wants for a designation (approval).
export const roleFor = (designation = "") =>
  /admin/i.test(designation) ? "admin" : /principal/i.test(designation) ? "principal" : /academic|coordinator/i.test(designation) ? "academic_head" : /account|cashier|fee/i.test(designation) ? "accountant" : /recept|front desk|front office/i.test(designation) ? "receptionist" : "teacher";

export default function DesignationField({ value, onChange }) {
  const listed = DESIGNATIONS.slice(0, -1).includes(value);
  const [other, setOther] = useState(!listed && Boolean(value));
  const pick = other ? "Other" : listed ? value : "";
  return (
    <>
      <Choice
        label="Job title"
        options={DESIGNATIONS.map((d) => [d, d])}
        value={pick}
        onChange={(v) => {
          setOther(v === "Other");
          onChange(v);
        }}
      />
      {other && (
        <Field label="Your job title" value={value === "Other" ? "" : value} onChange={(e) => onChange(e.target.value.trim() ? e.target.value : "Other")} maxLength={80} />
      )}
    </>
  );
}

// Aadhaar or PAN, only ever the last 4 shown: "Aadhaar •••• •••• 1234"
export const ID_LABEL = { aadhaar: "Aadhaar", pan: "PAN" };
export function idText(type, last4) {
  if (!last4) return "";
  return type === "pan" ? `PAN ••••••${last4}` : `${ID_LABEL[type] ?? "Aadhaar"} •••• •••• ${last4}`;
}
