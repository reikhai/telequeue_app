import { initializeApp } from "firebase-admin/app";
import {
  DocumentSnapshot,
  FieldValue,
  getFirestore,
  Transaction,
} from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { CallableRequest, HttpsError } from "firebase-functions/v2/https";

initializeApp();
// The app must use the same region (lib/services/queue_service.dart).
setGlobalOptions({ region: "asia-southeast1", maxInstances: 2 });

export const db = getFirestore();
// Every queue change reads and writes this document, so concurrent changes are
// applied one at a time.
export const stateRef = db.doc("systemState/mainDoctor");
// The only thing patients may know about the whole queue: how many wait, and
// the estimate for someone who would join now.
export const summaryRef = db.doc("queueSummary/mainDoctor");
/** When the doctor's app last reported in. Missing until it first does. */
export const presenceRef = db.doc("doctorPresence/mainDoctor");
export const entryRef = (id: string) => db.collection("queueEntries").doc(id);
export const consultationRef = (id: string) => db.collection("consultations").doc(id);

export type Role = "PATIENT" | "DOCTOR";

export function requireUid(request: CallableRequest): string {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in first.");
  }
  return request.auth.uid;
}

/** Checks the caller's role, in the transaction if there is one. */
export async function requireRole(
  tx: Transaction | null,
  uid: string,
  ...roles: Role[]
): Promise<Role> {
  const profileRef = db.collection("users").doc(uid);
  const profile = await (tx ? tx.get(profileRef) : profileRef.get());
  const role = roles.find((allowed) => allowed === profile.get("role"));
  if (!role) {
    throw new HttpsError(
      "permission-denied",
      `Requires ${roles.join(" or ")} role.`,
    );
  }
  return role;
}

export const TRANSACTION = { maxAttempts: 20 };

export type EventType =
  | "JOIN"
  | "CANCEL"
  | "CALL_START"
  | "CALL_END"
  | "PRIORITY_REQUEST"
  | "PRIORITY_APPROVE"
  | "PRIORITY_REJECT"
  | "DOCTOR_ONLINE"
  | "DOCTOR_OFFLINE"
  | "SAMPLE_MC_ISSUE"
  | "SAMPLE_MC_DOWNLOAD";

/**
 * Who did what. The role is the one the server checked for this action, never
 * one the app sent. SYSTEM is the server acting by its own clock.
 */
export interface AuditedEvent {
  actorId: string;
  actorRole: Role | "SYSTEM";
  /** Null for an event about the doctor, not a patient's entry. */
  entryId: string | null;
  eventType: EventType;
}

/**
 * Saves an audit event. Events have their own counter in systemState, so
 * eventSequence is unique and gives the order events happened. Read the state
 * in the same transaction.
 */
export function recordEvent(
  tx: Transaction,
  state: DocumentSnapshot,
  event: AuditedEvent,
  metadata: Record<string, string | number> = {},
): void {
  const eventSequence = (state.get("nextEventSequence") ?? 0) + 1;
  tx.update(stateRef, { nextEventSequence: eventSequence });
  createEvent(tx, eventSequence, event, metadata);
}

export function createEvent(
  tx: Transaction,
  eventSequence: number,
  event: AuditedEvent,
  metadata: Record<string, string | number>,
): void {
  // create() fails if the ID exists, so an event can never be overwritten.
  const id = String(eventSequence).padStart(10, "0");
  tx.create(db.collection("auditEvents").doc(id), {
    ...event,
    eventSequence,
    serverTime: FieldValue.serverTimestamp(),
    metadata: { simulationOnly: true, ...metadata },
  });
}
