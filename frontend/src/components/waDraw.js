// Draws what goes out on WhatsApp: a payment QR and a fee receipt, each as one
// picture. And gets a photo ready to send.
import qrcode from "qrcode-generator";
import { logoUrl } from "../data/api.js";
import { amountInWords, METHODS, rupees } from "../data/money.js";
import { feeNote, upiLink } from "../data/upi.js";

const W = 1080, M = 88, INK = "#16181d", QUIET = "#6a6f78", LINE = "#e6e7ea";
const day = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "long", year: "numeric" });
const blobOf = (canvas, type, quality) => new Promise((done, no) => canvas.toBlob((b) => (b ? done(b) : no(new Error("picture"))), type, quality));

async function logoOf(path) {
  if (!path) return null;
  const img = new Image();
  img.crossOrigin = "anonymous";
  img.src = logoUrl(path);
  try {
    await Promise.race([img.decode(), new Promise((_, no) => setTimeout(no, 4000))]);
    return img;
  } catch {
    return null; // the picture stands without it
  }
}

// A page that is measured first (ctx on nothing), then drawn
async function page(draw) {
  const font = getComputedStyle(document.body).fontFamily;
  await Promise.all([500, 600, 700].map((w) => document.fonts.load(`${w} 40px ${font}`, "A₹"))).catch(() => {});
  const canvas = document.createElement("canvas");
  const pen = () => {
    const ctx = canvas.getContext("2d");
    ctx.textBaseline = "top";
    const put = (text, x, y, { size = 34, weight = 500, color = INK, align = "left", width = W - 2 * M, gap = 1.32 } = {}) => {
      ctx.font = `${weight} ${size}px ${font}`;
      ctx.fillStyle = color;
      ctx.textAlign = align;
      const lines = [""];
      for (const word of String(text).split(/\s+/)) {
        const longer = lines.at(-1) ? `${lines.at(-1)} ${word}` : word;
        if (lines.at(-1) && ctx.measureText(longer).width > width) lines.push(word);
        else lines[lines.length - 1] = longer;
      }
      lines.forEach((l, i) => ctx.fillText(l, x, y + i * size * gap, width));
      return y + lines.length * size * gap;
    };
    const rule = (y) => {
      ctx.fillStyle = LINE;
      ctx.fillRect(M, y, W - 2 * M, 2);
    };
    return { ctx, put, rule };
  };
  canvas.width = W;
  canvas.height = 10;
  const height = Math.ceil(draw(pen()));
  canvas.height = height;
  const p = pen();
  p.ctx.fillStyle = "#fff";
  p.ctx.fillRect(0, 0, W, height);
  draw(p);
  return blobOf(canvas, "image/png");
}

const fitted = (ctx, img, x, y, size) => {
  const s = Math.min(size / img.width, size / img.height), w = img.width * s, h = img.height * s;
  ctx.drawImage(img, x + (size - w) / 2, y + (size - h) / 2, w, h);
};

export async function drawQr({ school }, child) {
  const qr = qrcode(0, "M");
  qr.addData(upiLink({ upiId: school.upi_id, name: school.upi_name || school.name, amount: child.due, note: feeNote(child), merchantCode: school.upi_mcc }));
  qr.make();
  const count = qr.getModuleCount(), cell = Math.floor(720 / count), side = cell * count;
  const logo = await logoOf(school.logo_path);
  return page(({ ctx, put }) => {
    const mid = { align: "center" };
    let y = 72;
    if (logo) {
      fitted(ctx, logo, W / 2 - 60, y, 120);
      y += 144;
    }
    y = put(school.name, W / 2, y, { ...mid, size: 40, weight: 600 }) + 34;
    y = put(rupees(child.due), W / 2, y, { ...mid, size: 116, weight: 700, gap: 1.14 }) + 6;
    y = put(`${child.name}, ${child.class}`, W / 2, y, { ...mid, size: 36, color: QUIET }) + 46;
    ctx.fillStyle = "#000";
    for (let r = 0; r < count; r++) for (let c = 0; c < count; c++) if (qr.isDark(r, c)) ctx.fillRect((W - side) / 2 + c * cell, y + r * cell, cell, cell);
    y = put("Scan to pay by UPI", W / 2, y + side + 46, { ...mid, size: 34, color: QUIET }) + 4;
    return put(school.upi_id, W / 2, y, { ...mid, size: 38, weight: 600 }) + 64;
  });
}

export async function drawReceipt({ school }, child, payment) {
  const logo = await logoOf(school.logo_path);
  const spare = Number(payment.amount) - payment.lines.reduce((t, l) => t + Number(l.amount), 0);
  const lines = [...payment.lines, ...(spare > 0.009 ? [{ label: "Advance", amount: spare }] : [])];
  const left = Number(payment.left);
  return page(({ ctx, put, rule }) => {
    const end = { align: "right" }, right = W - M;
    let y = 76;
    const x = logo ? M + 148 : M;
    if (logo) fitted(ctx, logo, M, y, 116);
    let to = put(school.name, x, y + 6, { size: 42, weight: 700, width: right - x, gap: 1.22 });
    to += 6;
    for (const t of [school.address, school.phone]) if (t) to = put(t, x, to, { size: 28, color: QUIET, width: right - x });
    y = Math.max(to, logo ? y + 116 : 0) + 44;
    rule(y);
    y += 46;
    put("Fee receipt", M, y, { size: 32, color: QUIET });
    put(day(payment.paid_on), right, y, { ...end, size: 32, color: QUIET });
    y = put(rupees(payment.amount), M, y + 50, { size: 104, weight: 700, gap: 1.16 });
    y = put(amountInWords(payment.amount), M, y + 2, { size: 29, color: QUIET }) + 44;
    const row = (label, value, strong) => {
      const a = put(label, M, y, { size: 33, color: strong ? INK : QUIET, weight: strong ? 700 : 500, width: value.length > 14 ? 300 : 600 });
      const b = put(value, right, y, { ...end, size: 33, weight: strong ? 700 : 600, width: value.length > 14 ? 580 : 340 });
      y = Math.max(a, b) + 17;
    };
    row("Student", child.name);
    row("Class", child.class);
    if (child.admission_no) row("Admission no.", String(child.admission_no));
    row("Receipt no.", payment.receipt_no);
    row("Paid by", [METHODS[payment.method] ?? payment.method, payment.reference && `(${payment.reference})`].filter(Boolean).join(" "));
    y += 20;
    rule(y);
    y += 40;
    for (const l of lines) row(l.label, rupees(l.amount));
    row("Total", rupees(payment.amount), true);
    if (left > 0.009) row("Still due on these fees", rupees(left));
    return put("Generated by Godview", W / 2, y + 42, { align: "center", size: 26, color: "#8b9099" }) + 52;
  });
}

// What was picked, as WhatsApp takes it: a JPEG of up to 2000 px, or the PDF
export async function readyFile(file) {
  const plain = file.name.replace(/\.[^.]*$/, "") || "File";
  if (file.type === "application/pdf") {
    if (file.size > 16 * 1024 * 1024) throw new Error("That PDF is over 16 MB.");
    return { blob: file, name: `${plain}.pdf` };
  }
  let img;
  try {
    img = await createImageBitmap(file);
  } catch {
    throw new Error("Pick a photo or a PDF.");
  }
  const s = Math.min(1, 2000 / Math.max(img.width, img.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(img.width * s);
  canvas.height = Math.round(img.height * s);
  const ctx = canvas.getContext("2d");
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  return { blob: await blobOf(canvas, "image/jpeg", 0.86), name: `${plain}.jpg` };
}
