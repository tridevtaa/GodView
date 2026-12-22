// A fresh reference for each payment QR. A UTR comes from the bank after payment.
export function upiReference() {
  const bytes = crypto.getRandomValues(new Uint8Array(10));
  return "GV" + Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

// Keep names and phone numbers out of the bank narration.
export function feeNote(student) {
  const clean = (value) => String(value ?? "").replace(/[^a-zA-Z0-9]/g, "").toUpperCase();
  const admission = clean(student.admission_no);
  return "GVF" + (admission ? admission.slice(-16) : "ID" + clean(student.id).slice(0, 10));
}

export function upiLink({ note = "School fees", upiId, name, amount, merchantCode, reference = upiReference() }) {
  const payee = Array.from(name?.trim().replace(/\s+/g, " ") || "School").slice(0, 50).join("");
  const code = merchantCode?.trim();
  const params = {
    pa: upiId.trim(),
    pn: payee,
    ...(/^[0-9]{4}$/.test(code) && code !== "0000" ? { mc: code } : {}),
    tr: reference,
    tn: note,
    am: Number(amount).toFixed(2),
    cu: "INR",
  };
  return "upi://pay?" + Object.entries(params).map(([k, v]) => k + "=" + encodeURIComponent(v)).join("&");
}
