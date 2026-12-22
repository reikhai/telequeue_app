/**
 * Scoring for the Step 06 replay. Pure functions: nothing here generates data
 * or runs an experiment.
 */
import { estimateWaitingList, PredictionState } from "./prediction";

/** Where and when a set of predictions was made. Times are simulated. */
export interface Checkpoint {
  scenarioId: string;
  seed: number;
  /** Last event applied before the prediction. */
  eventSequence: number;
  simTimeMin: number;
  waitingOrder: readonly string[];
  /** Null when the doctor is idle. */
  activeElapsedMinutes: number | null;
  modelVersion: string;
}

/** One patient's prediction, saved as made and never rewritten. */
export interface PredictionSnapshot extends Checkpoint, PredictionState {
  entryId: string;
  patientsAhead: number;
  etaFixedMinutes: number;
  etaEmaMinutes: number;
}

export interface ReplayEvent {
  eventSequence: number;
  eventType: string;
  entryId: string;
  simTimeMin: number;
}

export interface PairedWait {
  predictedMin: number;
  actualMin: number;
}

export function takeSnapshots(
  checkpoint: Checkpoint,
  model: PredictionState,
): PredictionSnapshot[] {
  const { baselineMeanMin, emaMeanMin, alpha } = model;
  const estimates = estimateWaitingList(
    checkpoint.waitingOrder,
    model,
    checkpoint.activeElapsedMinutes,
  );
  return [...estimates].map(([entryId, estimate]) => ({
    ...checkpoint,
    waitingOrder: [...checkpoint.waitingOrder],
    baselineMeanMin,
    emaMeanMin,
    alpha,
    entryId,
    patientsAhead: estimate.position - 1,
    etaFixedMinutes: estimate.etaFixedMinutes,
    etaEmaMinutes: estimate.etaEmaMinutes,
  }));
}

/**
 * Pairs saved predictions with what happened later in the same log. Entries
 * that never reached a call, such as cancellations, are excluded from both
 * methods alike.
 */
export function matchActualWaits(
  snapshots: readonly PredictionSnapshot[],
  events: readonly ReplayEvent[],
): { fixed: PairedWait[]; ema: PairedWait[]; excluded: number } {
  const fixed: PairedWait[] = [];
  const ema: PairedWait[] = [];
  for (const snapshot of snapshots) {
    const start = events.find(
      (event) =>
        event.eventType === "CALL_START" &&
        event.entryId === snapshot.entryId &&
        event.eventSequence > snapshot.eventSequence,
    );
    if (!start) continue;
    const actualMin = start.simTimeMin - snapshot.simTimeMin;
    fixed.push({ predictedMin: snapshot.etaFixedMinutes, actualMin });
    ema.push({ predictedMin: snapshot.etaEmaMinutes, actualMin });
  }
  return { fixed, ema, excluded: snapshots.length - fixed.length };
}

/** MBE above zero means waits were overpredicted, below zero underpredicted. */
export function metrics(rows: readonly PairedWait[]): {
  n: number;
  mae: number;
  mbe: number;
} {
  if (rows.length === 0) throw new Error("No eligible matched observations");
  const errors = rows.map(({ predictedMin, actualMin }) => {
    if (!Number.isFinite(predictedMin) || !Number.isFinite(actualMin)) {
      throw new Error("Invalid prediction pair");
    }
    return predictedMin - actualMin;
  });
  const mean = (values: number[]) =>
    values.reduce((sum, value) => sum + value, 0) / values.length;
  return { n: errors.length, mae: mean(errors.map(Math.abs)), mbe: mean(errors) };
}
