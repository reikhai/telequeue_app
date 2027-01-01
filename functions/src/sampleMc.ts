import { Timestamp } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import {
  consultationRef,
  db,
  entryRef,
  recordEvent,
  requireRole,
  requireUid,
  stateRef,
  TRANSACTION,
} from "./common";

// Both use the queue entry's ID, so a consultation has one certificate at most.
const certificateRef = (entryId: string) =>
  db.collection("simulatedMedicalCertificates").doc(entryId);
// Server-only. The app gets a PDF from getSampleMcDownload and nowhere else.
const fileRef = (entryId: string) =>
  db.collection("simulatedMedicalCertificateFiles").doc(entryId);

const DOCTOR_ALIAS = "Dr. A"; // the one simulated doctor
const MIN_REASON = 5;
const MAX_REASON = 200;

function requireEntryId(value: unknown): string {
  if (typeof value !== "string" || !/^[A-Za-z0-9]{1,128}$/.test(value)) {
    throw new HttpsError("invalid-argument", "A valid entryId is required.");
  }
  return value;
}

function requireReason(value: unknown): string {
  const reason =
    typeof value === "string" ? value.trim().replace(/\s+/g, " ") : "";
  if (reason.length < MIN_REASON || reason.length > MAX_REASON) {
    throw new HttpsError(
      "invalid-argument",
      `The reason must have ${MIN_REASON} to ${MAX_REASON} characters.`,
    );
  }
  // The PDF's built-in font has no other characters.
  if (!/^[\x20-\x7E]+$/.test(reason)) {
    throw new HttpsError(
      "invalid-argument",
      "Use English letters, numbers and punctuation only.",
    );
  }
  return reason;
}

/** A real calendar date such as 2026-12-23. */
function requireDate(value: unknown): string {
  const time =
    typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value)
      ? Date.parse(`${value}T00:00:00Z`)
      : NaN;
  // Some impossible dates, such as 30 February, would become another day.
  if (
    Number.isNaN(time) ||
    new Date(time).toISOString().slice(0, 10) !== value
  ) {
    throw new HttpsError("invalid-argument", "Choose valid sample dates.");
  }
  return value as string;
}

/**
 * Creates the sample certificate of a completed consultation. It never touches
 * the queue order, the consultation or the EMA. Asking again returns the first
 * certificate and creates nothing.
 */
export const issueSampleMc = onCall(async (request) => {
  const uid = requireUid(request);
  const entryId = requireEntryId(request.data?.entryId);
  const reason = requireReason(request.data?.reason);
  const leaveStartDate = requireDate(request.data?.leaveStartDate);
  const leaveEndDate = requireDate(request.data?.leaveEndDate);
  if (leaveStartDate > leaveEndDate) {
    throw new HttpsError(
      "invalid-argument",
      "The start date must not be after the end date.",
    );
  }
  // Loaded only here, so the other functions start faster without it. Before
  // the transaction, so the queue does not wait for it.
  const { renderSampleMc } = await import("./sampleMcPdf.js");

  return db.runTransaction(async (tx) => {
    const state = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "DOCTOR");
    const entry = await tx.get(entryRef(entryId));
    const consultation = await tx.get(consultationRef(entryId));
    const existing = await tx.get(certificateRef(entryId));
    if (entry.get("state") !== "COMPLETED" || !consultation.exists) {
      throw new HttpsError(
        "failed-precondition",
        "A sample MC needs a completed consultation.",
      );
    }
    if (consultation.get("doctorId") !== uid) {
      throw new HttpsError("permission-denied", "This is not your consultation.");
    }
    if (existing.exists) {
      return {
        certificateId: existing.get("certificateId") as string,
        alreadyIssued: true,
      };
    }

    const number = String(entry.get("arrivalSequence")).padStart(3, "0");
    const issuedAt = Timestamp.now();
    // Who it is about comes from the consultation, never from the request.
    const certificate = {
      certificateId: `MC-DEMO-${number}`,
      consultationId: entryId,
      patientAlias: `P${number}`,
      doctorAlias: DOCTOR_ALIAS,
      reason,
      leaveStartDate,
      leaveEndDate,
    };
    const pdf = await renderSampleMc({
      ...certificate,
      issuedAt: issuedAt.toDate(),
    });
    // All of it is saved, or none of it.
    tx.create(certificateRef(entryId), {
      ...certificate,
      patientId: entry.get("patientId"),
      doctorId: uid,
      status: "ISSUED",
      isSimulation: true,
      storagePath: fileRef(entryId).path,
      issuedAt,
    });
    tx.create(fileRef(entryId), { pdf: Buffer.from(pdf) });
    recordEvent(
      tx,
      state,
      { actorId: uid, actorRole, entryId, eventType: "SAMPLE_MC_ISSUE" },
      { certificateId: certificate.certificateId },
    );
    return { certificateId: certificate.certificateId, alreadyIssued: false };
  }, TRANSACTION);
});

/** The patient's own PDF, as base64. There is no link that could be shared. */
export const getSampleMcDownload = onCall(async (request) => {
  const uid = requireUid(request);
  const entryId = requireEntryId(request.data?.entryId);

  return db.runTransaction(async (tx) => {
    const state = await tx.get(stateRef);
    const actorRole = await requireRole(tx, uid, "PATIENT");
    const certificate = await tx.get(certificateRef(entryId));
    const file = await tx.get(fileRef(entryId));
    // The same answer for another patient's as for none, so nothing is revealed.
    if (certificate.get("patientId") !== uid || !file.exists) {
      throw new HttpsError(
        "permission-denied",
        "This certificate is not available to you.",
      );
    }
    const certificateId: string = certificate.get("certificateId");
    recordEvent(
      tx,
      state,
      { actorId: uid, actorRole, entryId, eventType: "SAMPLE_MC_DOWNLOAD" },
      { certificateId },
    );
    return {
      fileName: `SAMPLE-${certificateId}.pdf`,
      pdfBase64: (file.get("pdf") as Buffer).toString("base64"),
    };
  }, TRANSACTION);
});
