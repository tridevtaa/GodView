// Pick one of a few, as pills: every option in view, no menu to open.
// options: [value, label]. The website's version of the app's PickChip.
export default function Choice({ label, options, value, onChange, disabled = false }) {
  return (
    <div className="pick-one" role="radiogroup" aria-label={label}>
      <span className="pick-one-label" aria-hidden="true">
        {label}
      </span>
      <div className="pick-one-options">
        {options.map(([v, text]) => (
          <button type="button" role="radio" key={v} aria-checked={value === v} disabled={disabled} onClick={() => onChange(v)}>
            {text}
          </button>
        ))}
      </div>
    </div>
  );
}
