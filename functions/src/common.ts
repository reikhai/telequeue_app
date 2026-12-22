import { initializeApp } from "firebase-admin/app";
import { getFirestore, Transaction } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { CallableRequest, HttpsError } from "firebase-functions/v2/https";

initializeApp();
// The app must use the same region (lib/services/queue_service.dart).
setGlobalOptions({ region: "asia-southeast1", maxInstances: 5 });

export const db = getFirestore();
// Every queue change reads and writes this document, so concurrent changes are
// applied one at a time.
export const stateRef = db.doc("systemState/mainDoctor");
// The only thing patients may know about the whole queue: how many wait, and
// the estimate for someone who would join now.
export const summaryRef = db.doc("queueSummary/mainDoctor");
export const entryRef = (id: string) => db.collection("queueEntries").doc(id);
export const consultationRef = (id: string) => db.collection("consultations").doc(id);

export type Role = "PATIENT" | "DOCTOR";

export function requireUid(request: CallableRequest): string {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in first.");
  }
  return request.auth.uid;
}

export async function requireRole(
  tx: Transaction,
  uid: string,
  role: Role,
): Promise<void> {
  const profile = await tx.get(db.collection("users").doc(uid));
  if (profile.get("role") !== role) {
    throw new HttpsError("permission-denied", `Requires ${role} role.`);
  }
}
