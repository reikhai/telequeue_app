/**
 * Waiting-time model. Pure functions with no Firestore access, shared by the
 * live queue and the Step 06 replay.
 *
 *   wait = time left in the active call + patients ahead x average duration
 *
 * "Fixed" always uses the baseline average. "EMA" uses an average that adapts
 * after each completed call.
 */
export interface PredictionState {
  /** Fixed average, m0. Never changes. */
  baselineMeanMin: number;
  /** Adaptive average. Starts equal to the baseline. */
  emaMeanMin: number;
  /** Weight of the latest call: 0 < alpha <= 1. */
  alpha: number;
}

export interface WaitEstimate {
  position: number;
  etaFixedMinutes: number;
  etaEmaMinutes: number;
}

function requireNonnegative(value: number, name: string): void {
  if (!Number.isFinite(value) || value < 0) throw new Error(`Invalid ${name}`);
}

export function validatePredictionState(model: PredictionState): void {
  requireNonnegative(model.baselineMeanMin, "baselineMeanMin");
  requireNonnegative(model.emaMeanMin, "emaMeanMin");
  if (!(model.alpha > 0 && model.alpha <= 1)) {
    throw new Error("alpha must satisfy 0 < alpha <= 1");
  }
}

/** Call once for each completed call, and for no other event. */
export function updateEmaOnCompletedCall<T extends PredictionState>(
  model: T,
  durationMinutes: number,
): T {
  validatePredictionState(model);
  requireNonnegative(durationMinutes, "durationMinutes");
  return {
    ...model,
    emaMeanMin:
      model.alpha * durationMinutes + (1 - model.alpha) * model.emaMeanMin,
  };
}

/**
 * Both estimates for every waiting entry, from one order and one moment.
 *
 * Known limitation: once a call runs longer than the average, its remaining
 * time is taken as zero although the wait continues.
 *
 * @param waitingEntryIds the server's service order
 * @param activeElapsedMinutes null when the doctor is idle
 */
export function estimateWaitingList(
  waitingEntryIds: readonly string[],
  model: PredictionState,
  activeElapsedMinutes: number | null,
): Map<string, WaitEstimate> {
  validatePredictionState(model);
  if (activeElapsedMinutes !== null) {
    requireNonnegative(activeElapsedMinutes, "activeElapsedMinutes");
  }
  const wait = (mean: number, ahead: number) => {
    const remaining =
      activeElapsedMinutes === null
        ? 0
        : Math.max(0, mean - activeElapsedMinutes);
    return remaining + ahead * mean;
  };
  const estimates = new Map<string, WaitEstimate>();
  waitingEntryIds.forEach((id, index) => {
    if (estimates.has(id)) throw new Error(`Duplicate queue entry: ${id}`);
    estimates.set(id, {
      position: index + 1,
      etaFixedMinutes: wait(model.baselineMeanMin, index),
      etaEmaMinutes: wait(model.emaMeanMin, index),
    });
  });
  return estimates;
}
