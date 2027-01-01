import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { defineSecret } from "firebase-functions/params";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import {
  CallableRequest,
  HttpsError,
  onCall,
} from "firebase-functions/v2/https";

import {
  consultationRef,
  db,
  entryRef,
  requireUid,
  Role,
  stateRef,
  TRANSACTION,
} from "./common";

const livekitKey = defineSecret("LIVEKIT_API_KEY");
const livekitSecret = defineSecret("LIVEKIT_API_SECRET");
const livekitUrl = defineSecret("LIVEKIT_WS_URL");
const secrets = [livekitKey, livekitSecret, livekitUrl];

export const roomNameFor = (entryId: string) => `telequeue-${entryId}`;

// Loaded only when used, so the queue functions start faster without it.
const livekit = () => import("livekit-server-sdk");

async function rooms() {
  const { RoomServiceClient } = await livekit();
  return new RoomServiceClient(
    // The management API uses https:// where clients use wss://.
    livekitUrl.value().replace(/^ws/, "http"),
    livekitKey.value(),
    livekitSecret.value(),
  );
}

async function deleteRoom(roomName: string): Promise<void> {
  try {
    await (await rooms()).deleteRoom(roomName);
  } catch (error) {
    // Already gone, for example because nobody joined.
    if ((error as { code?: string }).code !== "not_found") throw error;
  }
}

/**
 * Checks that this user belongs in this active call. All documents are read in
 * one transaction, so they describe the same moment.
 */
async function authorise(
  uid: string,
  entryId: string,
): Promise<{ role: Role; roomName: string }> {
  return db.runTransaction(
    async (tx) => {
      const [user, state, entry, call] = await tx.getAll(
        db.collection("users").doc(uid),
        stateRef,
        entryRef(entryId),
        consultationRef(entryId),
      );
      const role: unknown = user.get("role");
      const allowed =
        (role === "PATIENT" && entry.get("patientId") === uid) ||
        // Until the call starts there is no assigned doctor.
        (role === "DOCTOR" && (!call.exists || call.get("doctorId") === uid));
      if (!allowed) {
        throw new HttpsError("permission-denied", "This is not your call.");
      }
      const roomName: unknown = call.get("roomName");
      if (
        state.get("activeEntryId") !== entryId ||
        entry.get("state") !== "IN_CALL" ||
        call.get("mediaStatus") !== "ACTIVE" ||
        typeof roomName !== "string"
      ) {
        throw new HttpsError("failed-precondition", "No active consultation.");
      }
      return { role: role as Role, roomName };
    },
    { readOnly: true },
  );
}

/** The only thing accepted. Role and room come from the database. */
function requireEntryId(request: CallableRequest): string {
  const entryId: unknown = request.data?.entryId;
  if (typeof entryId !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(entryId)) {
    throw new HttpsError("invalid-argument", "A valid entryId is required.");
  }
  return entryId;
}

export const getVideoToken = onCall({ secrets }, async (request) => {
  const uid = requireUid(request);
  const entryId = requireEntryId(request);
  const { role, roomName } = await authorise(uid, entryId);

  // Creating the room here lets the LiveKit server refuse unknown rooms, so an
  // old token cannot reopen a room after its call ends.
  try {
    await (await rooms()).createRoom({ name: roomName, maxParticipants: 2 });
  } catch (error) {
    logger.error("Could not create the video room", (error as Error).message);
    throw new HttpsError("unavailable", "Video is not available right now.");
  }
  try {
    // The call may have been completed while the room was being created.
    await authorise(uid, entryId);
  } catch (error) {
    await deleteRoom(roomName).catch(() => undefined);
    throw error;
  }

  const { AccessToken } = await livekit();
  const access = new AccessToken(livekitKey.value(), livekitSecret.value(), {
    identity: uid,
    name: role === "DOCTOR" ? "Simulated Doctor" : "Simulated Patient",
    ttl: "5m", // to join; it does not end a connected session
  });
  access.addGrant({
    roomJoin: true,
    room: roomName,
    canPublish: true,
    canSubscribe: true,
    canPublishData: false,
  });
  // Never log this response.
  return { url: livekitUrl.value(), token: await access.toJwt(), entryId };
});

/**
 * Saves when both people were first connected, which is where the call's shown
 * time starts. The apps ask, but the video server says whether it is true and
 * this server sets the time. Later requests change nothing.
 *
 * Waiting times and the EMA still count from CALL_START: the doctor is busy
 * from then on.
 */
export const markConnected = onCall({ secrets }, async (request) => {
  const uid = requireUid(request);
  const entryId = requireEntryId(request);
  const { roomName } = await authorise(uid, entryId);
  let connected;
  try {
    const { ParticipantInfo_State } = await livekit();
    connected = (await (await rooms()).listParticipants(roomName)).filter(
      (person) => person.state === ParticipantInfo_State.ACTIVE,
    );
  } catch (error) {
    logger.error("Could not read the video room", (error as Error).message);
    throw new HttpsError("unavailable", "Video is not available right now.");
  }
  if (connected.length < 2) {
    throw new HttpsError("failed-precondition", "Not both connected yet.");
  }
  await db.runTransaction(async (tx) => {
    const entry = await tx.get(entryRef(entryId));
    if (entry.get("state") !== "IN_CALL" || entry.get("callConnectedAt")) return;
    tx.update(entry.ref, { callConnectedAt: Timestamp.now() });
  }, TRANSACTION);
  return { entryId };
});

/**
 * Disconnects everyone once a call is completed. It runs separately from
 * completeCall, so a LiveKit problem cannot undo or repeat a completion. If it
 * fails, the status stays ENDING and Firebase runs it again.
 */
export const closeVideoRoom = onDocumentUpdated(
  { document: "consultations/{entryId}", retry: true, secrets },
  async (event) => {
    const call = event.data?.after;
    if (!call || call.get("mediaStatus") !== "ENDING") return;
    await deleteRoom(call.get("roomName") ?? roomNameFor(call.id));
    await call.ref.update({
      mediaStatus: "CLOSED",
      mediaClosedAt: FieldValue.serverTimestamp(),
    });
  },
);
