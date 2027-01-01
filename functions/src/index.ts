import {
  DocumentSnapshot,
  FieldValue,
  Timestamp,
  Transaction,
} from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import {
  type AuditedEvent,
  consultationRef,
  createEvent,
  db,
  entryRef,
  presenceRef,
  requireRole,
  requireUid,
  stateRef,
  summaryRef,
  TRANSACTION,
} from "./common";
import {
  estimateWaitingList,
  PredictionState,
  updateEmaOnCompletedCall,
  validatePredictionState,
} from "./prediction";
import { roomNameFor } from "./video";

export { getSampleMcDownload, issueSampleMc } from "./sampleMc";
export { closeVideoRoom, getVideoToken, markConnected } from "./video";

const markerRef = (uid: string) =>
  db.collection("activeQueueByPatient").doc(uid);
const requestRef = (id: string) => db.collection("priorityRequests").doc(id);
// Kept after a decision, so each queue entry gets one request at most.
const requestMarkerRef = (entryId: string) =>
  db.collection("priorityRequestByEntry").doc(entryId);
const MAX_WAITING = 30;
/** The doctor's app reports every 15 s, so this allows for two lost reports. */
const DOCTOR_TIMEOUT_MS = 45_000;

interface QueueState {
  /** Approved entries by approval order, then normal entries by arrival. */
  waitingEntryIds: string[];
  activeEntryId: string | null;
  /** While false, nobody can join or be called. */
  isOnline: boolean;
  /**
   * DISCONNECTED ends by itself when the doctor's app reports again. DOCTOR,
   * the doctor's own choice, does not.
   */
  offlineReason: "DOCTOR" | "DISCONNECTED" | null;
  nextArrivalSequence: number;
  nextEventSequence: number;
  nextApprovalSequence: number;
  prediction: PredictionModel;
}

interface PredictionModel extends PredictionState {
  completedCallCount: number;
  lastUpdatedEventSequence: number | null;
  modelVersion: string;
}

/**
 * Used until systemState has a saved model. Alpha was chosen on separate
 * tuning data in Step 06 (docs/STEP_06_EVALUATION.md).
 */
function defaultModel(baselineMeanMin: number): PredictionModel {
  return {
    baselineMeanMin,
    emaMeanMin: baselineMeanMin,
    alpha: 0.1,
    completedCallCount: 0,
    lastUpdatedEventSequence: null,
    modelVersion: "fixed-v1-ema-v1",
  };
}

function parseState(snapshot: DocumentSnapshot): QueueState {
  if (!snapshot.exists) {
    throw new HttpsError(
      "failed-precondition",
      "Initialise systemState/mainDoctor first.",
    );
  }
  const prediction: PredictionModel =
    snapshot.get("prediction") ??
    defaultModel(snapshot.get("demonstrationMeanMin") ?? 10);
  try {
    validatePredictionState(prediction);
  } catch {
    throw new HttpsError(
      "failed-precondition",
      "The prediction settings in systemState/mainDoctor are invalid.",
    );
  }
  return {
    waitingEntryIds: snapshot.get("waitingEntryIds") ?? [],
    activeEntryId: snapshot.get("activeEntryId") ?? null,
    // Missing until the doctor first changes it.
    isOnline: snapshot.get("isOnline") ?? true,
    offlineReason: snapshot.get("offlineReason") ?? null,
    nextArrivalSequence: snapshot.get("nextArrivalSequence") ?? 0,
    nextEventSequence: snapshot.get("nextEventSequence") ?? 0,
    nextApprovalSequence: snapshot.get("nextApprovalSequence") ?? 0,
    prediction,
  };
}

const minutesBetween = (start: Timestamp, end: Timestamp) =>
  Math.max(0, (end.toMillis() - start.toMillis()) / 60_000);

/** When the active call started, or null. Call before any write. */
async function readActiveStart(
  tx: Transaction,
  state: QueueState,
): Promise<Timestamp | null> {
  if (!state.activeEntryId) return null;
  const consultation = await tx.get(consultationRef(state.activeEntryId));
  return consultation.get("startAt") ?? null;
}

/**
 * Position and estimate fields for each waiting entry, all calculated from the
 * same order and moment. Pass the state as it will be after this event.
 */
function estimateFields(
  ids: string[],
  state: QueueState,
  activeStart: Timestamp | null,
) {
  const now = Timestamp.now();
  const estimates = estimateWaitingList(
    ids,
    state.prediction,
    activeStart && minutesBetween(activeStart, now),
  );
  return new Map(
    [...estimates].map(([id, estimate]) => [
      id,
      {
        ...estimate,
        etaMinutes: estimate.etaEmaMinutes, // the one patients see
        etaCalculatedAt: now,
        etaCalculatedForEventSequence: state.nextEventSequence + 1,
      },
    ]),
  );
}

const NO_ESTIMATE = {
  position: null,
  etaMinutes: null,
  etaFixedMinutes: null,
  etaEmaMinutes: null,
  etaCalculatedAt: null,
  etaCalculatedForEventSequence: null,
};

/** Why a patient's place or wait changed. Never says which patient. */
type ChangeReason =
  | "PATIENT_LEFT"
  | "PATIENT_CALLED"
  | "PRIORITY_APPROVED"
  | "OWN_PRIORITY_APPROVED"
  | "CALL_LENGTH";

/** A wait that changes by less, with the same place, is not worth an alert. */
const NOTABLE_WAIT_CHANGE_MIN = 5;

/**
 * Saves the estimates. With `change`, also tells each patient whose place or
 * wait changed notably why, as lastChange. Both waits are worked out for the
 * same moment, so time that simply passed is not part of the change.
 */
function updateEstimates(
  tx: Transaction,
  ids: string[],
  state: QueueState,
  activeStart: Timestamp | null,
  change?: {
    before: QueueState;
    activeStartBefore: Timestamp | null;
    reasonFor: (id: string) => ChangeReason;
  },
): void {
  const old =
    change &&
    estimateFields(
      change.before.waitingEntryIds,
      change.before,
      change.activeStartBefore,
    );
  for (const [id, fields] of estimateFields(ids, state, activeStart)) {
    const previous = old?.get(id);
    if (!change || !previous) {
      tx.update(entryRef(id), fields);
      continue;
    }
    const reason = change.reasonFor(id);
    const placesMoved = previous.position - fields.position; // up is positive
    const waitChangeMinutes = fields.etaEmaMinutes - previous.etaEmaMinutes;
    const isNotable =
      placesMoved !== 0 ||
      Math.abs(waitChangeMinutes) >= NOTABLE_WAIT_CHANGE_MIN ||
      reason === "OWN_PRIORITY_APPROVED";
    tx.update(entryRef(id), {
      ...fields,
      ...(isNotable && {
        lastChange: {
          reason,
          placesMoved,
          waitChangeMinutes,
          eventSequence: state.nextEventSequence + 1,
        },
      }),
    });
  }
}

/**
 * What patients see before joining. The estimate is for someone who would join
 * now, at the back. It is a preview and reserves nothing.
 */
function summaryFields(state: QueueState, activeStart: Timestamp | null) {
  const preview = estimateFields(
    [...state.waitingEntryIds, "new-arrival"],
    state,
    activeStart,
  ).get("new-arrival")!;
  // A call past its expected length leaves no time to estimate from, and zero
  // would wrongly promise an immediate call. Nor can anyone say when an
  // offline doctor will be back.
  const isUnknown =
    !state.isOnline || (activeStart !== null && preview.etaEmaMinutes === 0);
  return {
    isOnline: state.isOnline,
    waitingCount: state.waitingEntryIds.length,
    estimatedWaitForNewArrival: isUnknown ? null : preview.etaEmaMinutes,
    updatedAt: preview.etaCalculatedAt,
  };
}

/**
 * Saves the state change, the public summary and the audit event together.
 *
 * Pass activeStart as it will be after this event, or undefined when the queue
 * does not change.
 */
function commitEvent(
  tx: Transaction,
  state: QueueState,
  change: Partial<QueueState>,
  activeStart: Timestamp | null | undefined,
  event: AuditedEvent,
  metadata: Record<string, string | number> = {},
): void {
  const eventSequence = state.nextEventSequence + 1;
  tx.update(stateRef, { ...change, nextEventSequence: eventSequence });
  if (activeStart !== undefined) {
    tx.set(summaryRef, summaryFields({ ...state, ...change }, activeStart));
  }
  createEvent(tx, eventSequence, event, metadata);
}

export const joinQueue = onCall(async (request) => {
  const uid = requireUid(request);
  const entry = db.collection("queueEntries").doc();

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const marker = await tx.get(markerRef(uid));
    const actorRole = await requireRole(tx, uid, "PATIENT");
    const state = parseState(stateSnapshot);
    if (marker.exists) {
      throw new HttpsError(
        "already-exists",
        "You already have an active queue entry.",
      );
    }
    if (!state.isOnline) {
      throw new HttpsError("failed-precondition", "The doctor is offline.");
    }
    if (state.waitingEntryIds.length >= MAX_WAITING) {
      throw new HttpsError("resource-exhausted", "The demo queue is full.");
    }

    if (await isDoctorGone(tx, state)) {
      throw new HttpsError("failed-precondition", "The doctor is offline.");
    }

    const activeStart = await readActiveStart(tx, state);

    const arrivalSequence = state.nextArrivalSequence + 1;
    const waitingEntryIds = [...state.waitingEntryIds, entry.id];
    const estimates = estimateFields(waitingEntryIds, state, activeStart);
    const own = estimates.get(entry.id)!;
    tx.create(entry, {
      patientId: uid,
      arrivalSequence,
      state: "WAITING",
      ...own,
      joinedAt: FieldValue.serverTimestamp(),
      callStartedAt: null,
      callEndedAt: null,
      durationMinutes: null,
      priorityTier: "NORMAL",
      approvalSequence: null,
      priorityRequestId: null,
      lastChange: null,
    });
    tx.create(markerRef(uid), { entryId: entry.id });
    updateEstimates(tx, state.waitingEntryIds, state, activeStart);
    commitEvent(
      tx,
      state,
      {
        nextArrivalSequence: arrivalSequence,
        waitingEntryIds,
      },
      activeStart,
      { actorId: uid, actorRole, entryId: entry.id, eventType: "JOIN" },
    );
    return { entryId: entry.id, position: own.position };
  }, TRANSACTION);
});

export const cancelQueue = onCall(async (request) => {
  const uid = requireUid(request);

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    // The entry comes from the caller's own marker, never from the request, so
    // nobody can name another patient's entry.
    const marker = await tx.get(markerRef(uid));
    const actorRole = await requireRole(tx, uid, "PATIENT");
    const state = parseState(stateSnapshot);
    if (!marker.exists) throw new HttpsError("not-found", "No active entry.");
    const entryId: string = marker.get("entryId");
    const entry = await tx.get(entryRef(entryId));
    if (entry.get("patientId") !== uid || entry.get("state") !== "WAITING") {
      throw new HttpsError(
        "failed-precondition",
        "Only your WAITING entry can be cancelled.",
      );
    }

    const activeStart = await readActiveStart(tx, state);

    const remaining = state.waitingEntryIds.filter((id) => id !== entryId);
    tx.update(entry.ref, { state: "CANCELLED", ...NO_ESTIMATE });
    tx.delete(marker.ref);
    updateEstimates(tx, remaining, state, activeStart, {
      before: state,
      activeStartBefore: activeStart,
      reasonFor: () => "PATIENT_LEFT",
    });
    commitEvent(
      tx,
      state,
      { waitingEntryIds: remaining },
      activeStart,
      { actorId: uid, actorRole, entryId, eventType: "CANCEL" },
    );
    return { cancelled: true };
  }, TRANSACTION);
});

export const callNext = onCall(async (request) => {
  const uid = requireUid(request);

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR");
    const state = parseState(stateSnapshot);
    if (state.activeEntryId) {
      throw new HttpsError(
        "failed-precondition",
        "A consultation is already active.",
      );
    }
    if (!state.isOnline) {
      throw new HttpsError(
        "failed-precondition",
        "Go online before calling a patient.",
      );
    }
    const [entryId, ...remaining] = state.waitingEntryIds;
    if (!entryId) {
      throw new HttpsError("failed-precondition", "No waiting patients.");
    }
    const entry = await tx.get(entryRef(entryId));
    if (entry.get("state") !== "WAITING") {
      throw new HttpsError("failed-precondition", "Queue state inconsistent.");
    }

    const startAt = Timestamp.now();
    tx.update(entry.ref, {
      state: "IN_CALL",
      ...NO_ESTIMATE,
      callStartedAt: startAt,
      callConnectedAt: null, // see markConnected
    });
    tx.create(consultationRef(entryId), {
      entryId,
      doctorId: uid,
      startAt,
      endAt: null,
      durationMinutes: null,
      roomName: roomNameFor(entryId),
      mediaStatus: "ACTIVE",
      mediaClosedAt: null,
    });
    updateEstimates(tx, remaining, state, startAt, {
      before: state,
      activeStartBefore: null,
      reasonFor: () => "PATIENT_CALLED",
    });
    commitEvent(
      tx,
      state,
      { activeEntryId: entryId, waitingEntryIds: remaining },
      startAt,
      { actorId: uid, actorRole, entryId, eventType: "CALL_START" },
    );
    return { entryId };
  }, TRANSACTION);
});

/**
 * Whether the doctor's app has stopped reporting. Never during a call: losing
 * the connection must not end it. Call before any write.
 */
async function isDoctorGone(
  tx: Transaction,
  state: QueueState,
): Promise<boolean> {
  if (state.activeEntryId) return false;
  const lastSeenAt: Timestamp | undefined = (await tx.get(presenceRef)).get(
    "lastSeenAt",
  );
  return (
    lastSeenAt !== undefined &&
    Date.now() - lastSeenAt.toMillis() > DOCTOR_TIMEOUT_MS
  );
}

/** Saves a changed status. There must be no active call. */
function changeStatus(
  tx: Transaction,
  state: QueueState,
  actor: Pick<AuditedEvent, "actorId" | "actorRole">,
  isOnline: boolean,
  reason: "DOCTOR" | "DISCONNECTED",
): void {
  // The time spent offline is not part of the old estimates.
  if (isOnline) updateEstimates(tx, state.waitingEntryIds, state, null);
  commitEvent(
    tx,
    state,
    { isOnline, offlineReason: isOnline ? null : reason },
    null,
    {
      ...actor,
      entryId: null,
      eventType: isOnline ? "DOCTOR_ONLINE" : "DOCTOR_OFFLINE",
    },
    { reason },
  );
}

const isDisconnected = (state: QueueState) =>
  !state.isOnline && state.offlineReason === "DISCONNECTED";

/**
 * The doctor's app calls this every 15 seconds while it is open. It ends an
 * offline status that came from losing contact.
 *
 * Only that needs a transaction. The usual report does without one, so it does
 * not hold up queue changes.
 */
export const doctorHeartbeat = onCall(async (request) => {
  const uid = requireUid(request);
  await requireRole(null, uid, "DOCTOR");
  // Saved before the status is read: a checkDoctorPresence at the same moment
  // either sees this report, or its offline status is seen and ended below.
  await presenceRef.set({ lastSeenAt: Timestamp.now() });
  const current = parseState(await stateRef.get());
  if (!isDisconnected(current)) return { isOnline: current.isOnline };

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR");
    const state = parseState(stateSnapshot);
    const isBack = isDisconnected(state); // it may have changed since
    if (isBack) changeStatus(tx, state, { actorId: uid, actorRole }, true, "DISCONNECTED");
    return { isOnline: state.isOnline || isBack };
  }, TRANSACTION);
});

/**
 * A patient's app calls this when it sees no more reports. Only the server's
 * clock decides, so a patient cannot put the doctor offline.
 */
export const checkDoctorPresence = onCall(async (request) => {
  const uid = requireUid(request);
  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    await requireRole(tx, uid, "PATIENT", "DOCTOR");
    const state = parseState(stateSnapshot);
    if (!state.isOnline || !(await isDoctorGone(tx, state))) {
      return { isOnline: state.isOnline };
    }
    changeStatus(
      tx,
      state,
      { actorId: "SYSTEM", actorRole: "SYSTEM" },
      false,
      "DISCONNECTED",
    );
    return { isOnline: false };
  }, TRANSACTION);
});

/**
 * The doctor's simulated online or offline status. Patients who are waiting
 * keep their places, and the EMA does not change.
 */
export const setDoctorOnline = onCall(async (request) => {
  const uid = requireUid(request);
  const isOnline: unknown = request.data?.isOnline;
  if (typeof isOnline !== "boolean") {
    throw new HttpsError("invalid-argument", "isOnline must be true or false.");
  }

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR");
    const state = parseState(stateSnapshot);
    // A repeated request changes nothing and adds no event.
    if (state.isOnline === isOnline) {
      // Choosing offline also keeps a lost connection from ending it.
      if (!isOnline) tx.update(stateRef, { offlineReason: "DOCTOR" });
      return { isOnline };
    }
    if (state.activeEntryId) {
      throw new HttpsError(
        "failed-precondition",
        "Complete the consultation before going offline.",
      );
    }
    changeStatus(tx, state, { actorId: uid, actorRole }, isOnline, "DOCTOR");
    return { isOnline };
  }, TRANSACTION);
});

/** Either person in the call can end it, which completes the consultation. */
export const completeCall = onCall(async (request) => {
  const uid = requireUid(request);

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR", "PATIENT");
    const state = parseState(stateSnapshot);
    const entryId = state.activeEntryId;
    if (!entryId) {
      throw new HttpsError("failed-precondition", "No active call.");
    }
    const entry = await tx.get(entryRef(entryId));
    const consultation = await tx.get(consultationRef(entryId));
    if (entry.get("state") !== "IN_CALL" || !consultation.exists) {
      throw new HttpsError("failed-precondition", "Call state inconsistent.");
    }
    const participantId =
      actorRole === "DOCTOR" ? consultation.get("doctorId") : entry.get("patientId");
    if (participantId !== uid) {
      throw new HttpsError("permission-denied", "This is not your call.");
    }

    // Timed by the server. A client can never submit a duration.
    const startAt: Timestamp = consultation.get("startAt");
    const endAt = Timestamp.now();
    const durationMinutes = minutesBetween(startAt, endAt);
    // The only place the EMA changes. A repeated request finds no active call
    // above, so one call is never counted twice.
    const prediction: PredictionModel = {
      ...updateEmaOnCompletedCall(state.prediction, durationMinutes),
      completedCallCount: state.prediction.completedCallCount + 1,
      lastUpdatedEventSequence: state.nextEventSequence + 1,
    };
    tx.update(entry.ref, {
      state: "COMPLETED",
      callEndedAt: endAt,
      durationMinutes,
    });
    // closeVideoRoom reacts to ENDING once this commits. If the video cleanup
    // fails, the completed call and the EMA stay as they are.
    tx.update(consultation.ref, {
      endAt,
      durationMinutes,
      mediaStatus: "ENDING",
    });
    tx.delete(markerRef(entry.get("patientId")));
    updateEstimates(
      tx,
      state.waitingEntryIds,
      { ...state, prediction },
      null,
      {
        before: state,
        activeStartBefore: startAt,
        reasonFor: () => "CALL_LENGTH",
      },
    );
    commitEvent(
      tx,
      state,
      { activeEntryId: null, prediction },
      null,
      { actorId: uid, actorRole, entryId, eventType: "CALL_END" },
      { durationMinutes, emaMeanMin: prediction.emaMeanMin },
    );
    return { entryId, durationMinutes };
  }, TRANSACTION);
});

export const requestPriority = onCall(async (request) => {
  const uid = requireUid(request);
  const review = db.collection("priorityRequests").doc();

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    // As in cancelQueue, the entry comes from the caller's own marker.
    const marker = await tx.get(markerRef(uid));
    const actorRole = await requireRole(tx, uid, "PATIENT");
    const state = parseState(stateSnapshot);
    if (!marker.exists) {
      throw new HttpsError("failed-precondition", "Join the queue first.");
    }
    const entryId: string = marker.get("entryId");
    const entry = await tx.get(entryRef(entryId));
    const requestMarker = await tx.get(requestMarkerRef(entryId));
    if (entry.get("patientId") !== uid || entry.get("state") !== "WAITING") {
      throw new HttpsError(
        "failed-precondition",
        "You can only request a review while waiting.",
      );
    }
    if (requestMarker.exists) {
      throw new HttpsError(
        "already-exists",
        "You have already requested a review for this visit.",
      );
    }

    // The queue order, positions and estimates stay as they are.
    tx.create(review, {
      requestId: review.id,
      entryId,
      patientId: uid,
      status: "PENDING",
      requestedAt: FieldValue.serverTimestamp(),
      decidedAt: null,
      decidedBy: null,
      approvalSequence: null,
      note: "SIMULATION_ONLY",
    });
    tx.create(requestMarkerRef(entryId), { requestId: review.id });
    tx.update(entry.ref, { priorityRequestId: review.id });
    commitEvent(
      tx,
      state,
      {},
      undefined,
      { actorId: uid, actorRole, entryId, eventType: "PRIORITY_REQUEST" },
      { requestId: review.id },
    );
    return { requestId: review.id, status: "PENDING" };
  }, TRANSACTION);
});

export const reviewPriority = onCall(async (request) => {
  const uid = requireUid(request);
  const requestId: unknown = request.data?.requestId;
  const decision: unknown = request.data?.decision;
  if (typeof requestId !== "string" || !/^[A-Za-z0-9]{1,128}$/.test(requestId)) {
    throw new HttpsError("invalid-argument", "A valid requestId is required.");
  }
  if (decision !== "APPROVED" && decision !== "REJECTED") {
    throw new HttpsError(
      "invalid-argument",
      "Decision must be APPROVED or REJECTED.",
    );
  }

  return db.runTransaction(async (tx) => {
    const stateSnapshot = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR");
    const state = parseState(stateSnapshot);
    const review = await tx.get(requestRef(requestId));
    if (review.get("status") !== "PENDING") {
      throw new HttpsError(
        "failed-precondition",
        "This request is no longer pending.",
      );
    }
    const entryId: string = review.get("entryId");
    if (!state.waitingEntryIds.includes(entryId)) {
      throw new HttpsError(
        "failed-precondition",
        "This patient is no longer waiting.",
      );
    }
    const waiting = await tx.getAll(...state.waitingEntryIds.map(entryRef));
    const entry = waiting.find((snapshot) => snapshot.id === entryId)!;
    if (
      entry.get("state") !== "WAITING" ||
      entry.get("priorityRequestId") !== requestId
    ) {
      throw new HttpsError("failed-precondition", "Queue state inconsistent.");
    }

    const decided = {
      status: decision,
      decidedBy: uid,
      decidedAt: FieldValue.serverTimestamp(),
    };
    if (decision === "REJECTED") {
      // The entry keeps its normal place, so the queue is left untouched.
      tx.update(review.ref, decided);
      commitEvent(
        tx,
        state,
        {},
        undefined,
        { actorId: uid, actorRole, entryId, eventType: "PRIORITY_REJECT" },
        { requestId },
      );
      return { status: decision, entryId, approvalSequence: null };
    }

    const activeStart = await readActiveStart(tx, state);
    const approvalSequence = state.nextApprovalSequence + 1;
    const others = waiting.filter((snapshot) => snapshot.id !== entryId);
    // Entries from before Step 03 have no tier and count as normal.
    const isApproved = (snapshot: DocumentSnapshot) =>
      snapshot.get("priorityTier") === "APPROVED";
    const reordered = [
      ...others.filter(isApproved),
      entry,
      ...others.filter((snapshot) => !isApproved(snapshot)),
    ].map((snapshot) => snapshot.id);

    tx.update(review.ref, { ...decided, approvalSequence });
    tx.update(entry.ref, { priorityTier: "APPROVED", approvalSequence });
    updateEstimates(tx, reordered, state, activeStart, {
      before: state,
      activeStartBefore: activeStart,
      reasonFor: (id) =>
        id === entryId ? "OWN_PRIORITY_APPROVED" : "PRIORITY_APPROVED",
    });
    commitEvent(
      tx,
      state,
      { waitingEntryIds: reordered, nextApprovalSequence: approvalSequence },
      activeStart,
      { actorId: uid, actorRole, entryId, eventType: "PRIORITY_APPROVE" },
      { requestId, approvalSequence },
    );
    return { status: decision, entryId, approvalSequence };
  }, TRANSACTION);
});
