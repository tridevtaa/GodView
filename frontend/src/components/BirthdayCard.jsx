import { Photo } from "./PersonCard.jsx";
import { picUrl } from "../data/icons.js";

// Home's birthdays: whose it is today (or whose is next), then the faces of
// the ones after, each with its day.
// born: from birthdays() in data/homeFacts.js. people: Map of id to student.
export default function BirthdayCard({ born, people, onClick, onStudent }) {
  if (!born.lead.length) {
    return (
      <button type="button" className="hc-card hc-fact is-none" onClick={onClick}>
        <span className="hc-fact-top">
          <span className="hc-fact-text">{born.text}</span>
          <img src={picUrl("cake")} alt="" width={34} height={34} />
        </span>
      </button>
    );
  }
  const Row = onStudent ? "button" : "span";
  const open = (id) => (onStudent ? { type: "button", onClick: () => onStudent(id) } : {});
  return (
    <section className="hc-card hc-fact hb">
      <button type="button" className="hc-fact-head" onClick={onClick}>
        <span className="hc-fact-text">{born.text}</span>
      </button>
      <div className="hb-body">
        <div className="hb-leads">
          {born.lead.map((id) => {
            const p = people.get(id);
            return (
              <Row key={id} className="hb-lead" {...open(id)}>
                <span className="hb-face">
                  <Photo person={p} className="hb-photo" />
                  {born.today && <img src={picUrl("cake")} alt="" width={16} height={16} />}
                </span>
                <span className="hb-who">
                  <strong>{p.name}</strong>
                  <span>{p.klass}</span>
                </span>
              </Row>
            );
          })}
        </div>
        {born.soon.length > 0 && (
          <div className="hb-soon">
            {born.soon.map(({ id, day }) => {
              const p = people.get(id);
              return (
                <Row key={id} title={p.name} aria-label={`${p.name}, ${day}`} {...open(id)}>
                  <Photo person={p} className="hb-photo" />
                  <span>{day}</span>
                </Row>
              );
            })}
          </div>
        )}
      </div>
    </section>
  );
}
