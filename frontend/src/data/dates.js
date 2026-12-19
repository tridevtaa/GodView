// A day as "YYYY-MM-DD" in the phone's own time zone. (toISOString gives
// the UTC date, which in India is still yesterday until 5:30 am.)
export const localDay = (d = new Date()) => {
  const x = new Date(d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, "0")}-${String(x.getDate()).padStart(2, "0")}`;
};

export const today = () => localDay();
