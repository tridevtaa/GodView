import DemiFace from "./DemiFace.jsx";
import Icon from "./Icon.jsx";

// Computers: Demi in the bottom right corner. A click opens the chat just
// above (Concierge.jsx, its small window in demi.css); another closes it.
export default function DemiLaunch({ open, onOpen, onClose }) {
  const label = open ? "Close Demi" : "Ask Demi";
  return (
    <button type="button" className={`demi-launch${open ? " is-open" : ""}`} onClick={open ? onClose : onOpen} aria-expanded={open} aria-label={label} title={label}>
      {open ? <Icon name="chevronDown" size={24} /> : <DemiFace />}
    </button>
  );
}
