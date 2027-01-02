// What can be attached to an answer on WhatsApp for a family: a QR to pay with
// for each child who owes, and the receipts of their last payments. kit: from
// wa_papers, null for those who don't see fees.
import { rupees } from "./money.js";

export const shortDay = (d) => new Date(`${d}T12:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

export function papersOf(kit) {
  const list = [];
  for (const child of kit?.children ?? []) {
    const first = child.name.split(" ")[0];
    if (kit.school.upi_id && Number(child.due) >= 1) {
      list.push({
        what: "qr", child, title: "Payment QR", sub: `${first}, ${rupees(child.due)}`, name: `Fees QR ${child.name}.png`,
        words: `${rupees(child.due)} is due for ${child.name}${child.by ? ` by ${shortDay(child.by)}` : ""}. Scan this QR, or open it from your gallery in your UPI app. Once it is paid, please send us the UTR number.`,
      });
    }
    for (const payment of child.payments) {
      list.push({ what: "receipt", child, payment, title: "Receipt", sub: `${first}, ${rupees(payment.amount)}, ${shortDay(payment.paid_on)}`, name: `Receipt ${payment.receipt_no}.png`, words: `Here is the receipt for ${rupees(payment.amount)}, paid for ${child.name} on ${shortDay(payment.paid_on)}.` });
    }
  }
  return list.sort((a, b) => (a.what === b.what ? 0 : a.what === "qr" ? -1 : 1));
}
export const offered = (list, offer) => (offer ? list.find((p) => p.what === offer.what && p.child.id === offer.child && (p.what === "qr" || p.payment.id === offer.payment)) : undefined);
