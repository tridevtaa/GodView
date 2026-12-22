// Create a self-contained printable copy, without account controls or remote assets.
export function reportDocument(child, exam, pct, table) {
  const doc = document.implementation.createHTMLDocument("Report card");
  const style = doc.createElement("style");
  style.textContent = `
    body { max-width: 760px; margin: 5% auto; padding: 18px; color: #18233a; font: 16px/1.5 system-ui,sans-serif }
    h1 { margin-bottom: 4px; font-size: 24px }
    h2 { color: #28467b; border-top: 2px solid; padding-top: 12px; font-size: 19px }
    table { border-collapse: collapse; width: 100% }
    th,td { text-align: left; padding: 10px; border-bottom: 1px solid #ccd5e4 }
    tr { break-inside: avoid }
    thead,tfoot { background: #f4f7fa }
    .pa-remark { display: block; font-size: 14px; color: #394865 }
  `;
  doc.head.append(style);
  function add(tag, text) {
    const el = doc.createElement(tag);
    el.textContent = text;
    doc.body.append(el);
  }
  add("strong", child.school?.name || "Report card");
  add("h1", child.name);
  add("p", [child.gradeLabel, child.section, child.session?.name, child.admission_no && "#" + child.admission_no].filter(Boolean).join(" · "));
  add("h2", pct == null ? exam : exam + " · " + pct + "%");
  const copy = table.cloneNode(true);
  copy.querySelectorAll(".pa-new-tag").forEach((el) => el.remove());
  doc.body.append(copy);
  return '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">' + doc.head.innerHTML + "</head>" + doc.body.outerHTML + "</html>";
}

export function saveReport(child, exam, pct, table) {
  const file = new Blob([reportDocument(child, exam, pct, table)], { type: "text/html;charset=utf-8" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(file);
  a.download = `Report-${child.name}-${exam}.html`.replace(/[^a-zA-Z0-9._-]/g, "_");
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}
