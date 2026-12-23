import FactCard from "./FactCard.jsx";
import { none } from "../data/homeFacts.js";

// Home's birthdays: whose it is today (or whose is next), then the ones
// after, each with its day.
// born: from birthdays() in data/homeFacts.js. people: Map of id to student.
export default function BirthdayCard({ born, people, onClick, onStudent }) {
  const face = (id, value) => ({ key: id, label: people.get(id).name, value, student: id });
  const rows = [...born.lead.map((id) => face(id, born.today ? "Today" : "")), ...born.soon.map((x) => face(x.id, x.day))];
  return <FactCard fact={{ ...none(born.text), rows }} onClick={onClick} onStudent={onStudent} />;
}
