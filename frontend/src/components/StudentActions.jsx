import { useEffect, useRef } from "react";

export default function StudentActions({ person, open, close, chats, collect }) {
  const dialog = useRef(null);
  useEffect(() => {
    const el = dialog.current;
    el.showModal();
    return () => el.close();
  }, []);
  const number = String(person.parent_phone || person.father_phone || person.mother_phone || person.phone || "").replace(/[^+0-9]/g, "");
  return (
    <dialog ref={dialog} className="directory-actions" aria-label={person.name} onCancel={close}
      onClick={(event) => { if (event.target === event.currentTarget) close(); }}>
      <div>
        <strong>{person.name}</strong>
        <button className="btn btn-secondary" onClick={() => { close(); open(person.id); }}>View profile</button>
        {number && <a className="btn btn-secondary" href={`tel:${number}`} onClick={close}>Call {number}</a>}
        {chats && <button className="btn btn-secondary" onClick={() => { close(); open(person.id, "messages"); }}>Message parent</button>}
        {collect && <button className="btn btn-primary" onClick={() => { close(); collect(); }}>Collect fee</button>}
        <button className="btn btn-secondary" onClick={close}>Cancel</button>
      </div>
    </dialog>
  );
}
