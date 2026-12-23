// What a request to join still needs. Teachers need all three documents (an
// address proof counts once they've said what it is); everyone needs the
// details for their staff record.
const KINDS = ["id_proof", "address_proof", "education_cert"];
const DETAILS = ["dob", "joining_date", "qualification", "emergency_name", "emergency_phone"];

export const hasDocument = (r, kind) => Boolean(r[`${kind}_path`]) && (kind !== "address_proof" || Boolean(r.address_proof_type));
export const documentsLeft = (r) => KINDS.filter((k) => !hasDocument(r, k)).length;
export const detailsDone = (r) => DETAILS.every((k) => String(r[k] ?? "").trim());
export const documentsDone = (r) => !r.needs_kyc || documentsLeft(r) === 0;
// Teachers are asked for their classes first, where the school has any.
export const asksClasses = (r) => Boolean(r.needs_kyc && r.school_classes?.length);
export const classesDone = (r) => !asksClasses(r) || Boolean(r.requested_classes?.length || r.no_classes);
export const requestComplete = (r) => classesDone(r) && documentsDone(r) && detailsDone(r);
