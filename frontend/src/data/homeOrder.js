// Where Home's cards go, kept apart from React so it can be tested. The app
// has the same rules (mobile/lib/data/home_layout.dart): both read one saved
// layout, and each has cards the other doesn't.

// The saved order, with any card it doesn't know put after the card that
// comes before it by default.
export function placeNew(order, keys) {
  const list = [...order];
  keys.forEach((key, i) => {
    if (list.includes(key)) return;
    let at = 0;
    for (let j = i - 1; j >= 0; j--) {
      const found = list.indexOf(keys[j]);
      if (found >= 0) {
        at = found + 1;
        break;
      }
    }
    list.splice(at, 0, key);
  });
  return list;
}

// A new order for the cards on this screen, keeping the others (hidden, or
// only in the app) after the card they used to follow.
export function keepOthers(old, next) {
  const list = [...next];
  old.forEach((key, i) => {
    if (list.includes(key)) return;
    list.splice(i ? list.indexOf(old[i - 1]) + 1 : 0, 0, key);
  });
  return list;
}

// Card widths that fill every row: when the next card doesn't fit, the ones
// already in the row grow to take up the space left.
export function fillRows(widths, columns) {
  const out = widths.map((w) => Math.min(w, columns));
  let start = 0;
  let used = 0;
  const close = (end) => {
    if (end === start) return;
    for (let i = end - 1; used < columns; used++) {
      out[i] += 1;
      i = i > start ? i - 1 : end - 1;
    }
    start = end;
    used = 0;
  };
  widths.forEach((_, i) => {
    if (used + out[i] > columns) close(i);
    used += out[i];
  });
  close(out.length);
  return out;
}
