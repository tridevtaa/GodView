// The app roles an owner can give someone (App access, and a staff
// profile's Give access).
export const ROLE_LABEL = { owner: "Owner", admin: "Admin", principal: "Principal", accountant: "Accountant", teacher: "Teacher" };
// What each role can do, shown when picking one.
export const ROLE_HINT = {
  teacher: "Their classes only",
  admin: "Everything except users",
  principal: "Sees everything, changes nothing",
  accountant: "Fees, read-only students",
};

export default function RolePicker({ value, onChange, disabled, className = "select" }) {
  return (
    <select className={className} value={value} onChange={(e) => onChange(e.target.value)} disabled={disabled} title={ROLE_HINT[value]} aria-label="Role">
      {["teacher", "admin", "principal", "accountant"].map((r) => (
        <option key={r} value={r} title={ROLE_HINT[r]}>
          {ROLE_LABEL[r]}
        </option>
      ))}
    </select>
  );
}
