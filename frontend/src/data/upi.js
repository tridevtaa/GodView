export const apps = [
  ["Google Pay", "com.google.android.apps.nbu.paisa.user", "gpay://upi/pay"],
  ["PhonePe", "com.phonepe.app", "phonepe://pay"],
  ["Paytm", "net.one97.paytm", "paytmmp://upi/pay"],
];

// A fresh reference for each app handoff. A UTR comes from the bank after payment.
export function upiReference() {
  const bytes = crypto.getRandomValues(new Uint8Array(10));
  return "GV" + Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

// Whether to offer app buttons and our QR code, or just the UPI ID to copy.
// They need the school's merchant code, and Punjab & Sind Bank (@psbpay)
// refused every link we tried, even its own QR's details (Dec 2026).
export const takesLinks = (school) =>
  /^[0-9]{4}$/.test(school?.upi_mcc ?? "") && school.upi_mcc !== "0000" && !/@psbpay\s*$/i.test(school.upi_id ?? "");

export function upiLink({ upiId, name, amount, merchantCode, reference = upiReference() }) {
  const payee = Array.from(name?.trim().replace(/\s+/g, " ") || "School").slice(0, 50).join("");
  const code = merchantCode?.trim();
  const params = {
    pa: upiId.trim(),
    pn: payee,
    ...(/^[0-9]{4}$/.test(code) && code !== "0000" ? { mc: code } : {}),
    tr: reference,
    tn: "School fees",
    am: Number(amount).toFixed(2),
    cu: "INR",
  };
  return "upi://pay?" + Object.entries(params).map(([k, v]) => k + "=" + encodeURIComponent(v)).join("&");
}

export function providerLink(link, android, app) {
  if (!app) return link;
  const [, packageId, scheme] = app;
  const query = link.slice(link.indexOf("?"));
  return android ? `intent://pay${query}#Intent;scheme=upi;package=${packageId};end` : scheme + query;
}
