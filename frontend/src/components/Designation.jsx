import { useState } from "react";

// Designation, picked from a short list (signup and My profile). Other
// lets them type theirs; left empty, it's saved as "Other".
export const DESIGNATIONS = ["Admin", "Principal", "Academic head", "Accountant", "Receptionist", "Teacher", "Other"];

// The role the owner most likely wants for a designation (approval).
export const roleFor = (designation = "") =>
  /admin/i.test(designation) ? "admin" : /principal/i.test(designation) ? "principal" : /academic|coordinator/i.test(designation) ? "academic_head" : /account|cashier|fee/i.test(designation) ? "accountant" : /recept|front desk|front office/i.test(designation) ? "receptionist" : "teacher";

export default function DesignationField({ value, onChange, autoFocus = false }) {
  const listed = DESIGNATIONS.slice(0, -1).includes(value);
  const [other, setOther] = useState(!listed && Boolean(value));
  const pick = other ? "Other" : listed ? value : "";
  return (
    <>
      <label>
        <span>Designation *</span>
        <select
          className="select"
          value={pick}
          required
          autoFocus={autoFocus}
          onChange={(e) => {
            const v = e.target.value;
            setOther(v === "Other");
            onChange(v);
          }}
        >
          <option value="" disabled>
            Pick one
          </option>
          {DESIGNATIONS.map((d) => (
            <option key={d} value={d}>
              {d}
            </option>
          ))}
        </select>
      </label>
      {other && (
        <label>
          <span>Your designation</span>
          <input value={value === "Other" ? "" : value} onChange={(e) => onChange(e.target.value.trim() ? e.target.value : "Other")} maxLength={80} placeholder="e.g. Accountant, Librarian" />
        </label>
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
