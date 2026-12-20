// The app roles an owner can give someone (App access, and a staff
// profile's Give access).
export const ROLE_LABEL = { owner: "Owner", admin: "Admin", principal: "Principal", accountant: "Accountant", academic_head: "Academic head", receptionist: "Receptionist", teacher: "Teacher" };
// What each role can do, shown when picking one.
export const ROLE_HINT = {
  teacher: "Their classes only",
  admin: "Everything except users",
  principal: "Sees everything, changes nothing",
  accountant: "Fees, read-only students",
  academic_head: "Checks every teacher's results",
  receptionist: "Admissions, certificates, the front desk",
};

export default function RolePicker({ value, onChange, disabled, className = "select" }) {
  return (
    <select className={className} value={value} onChange={(e) => onChange(e.target.value)} disabled={disabled} title={ROLE_HINT[value]} aria-label="Role">
      {["teacher", "admin", "principal", "accountant", "academic_head", "receptionist"].map((r) => (
        <option key={r} value={r} title={ROLE_HINT[r]}>
          {ROLE_LABEL[r]}
        </option>
      ))}
    </select>
  );
}
