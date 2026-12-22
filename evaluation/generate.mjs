// Makes synthetic clinic sessions from config.json. The same seed always gives
// the same log. No real people, durations or medical details are involved.
import fs from 'node:fs';

export const config = JSON.parse(
  fs.readFileSync(new URL('./config.json', import.meta.url), 'utf8'),
);

/** Seeded random numbers (mulberry32). */
function randomFrom(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const round = (minutes) => Math.round(minutes * 100) / 100;

export function seedFor(split, scenarioId, session) {
  return config.baseSeeds[split] + Number(scenarioId.slice(1)) * 1000 + session;
}

export function generateSession(split, scenarioId, session) {
  const seed = seedFor(split, scenarioId, session);
  const scenario = { ...config.defaults, ...config.scenarios[scenarioId] };
  Object.assign(scenario, session % 2 ? scenario.shortQueue : scenario.longQueue);
  const random = randomFrom(seed);
  const between = ([low, high]) => low + random() * (high - low);
  const wholeBetween = ([low, high]) => low + Math.floor(random() * (high - low + 1));
  const normal = (mean, sd) =>
    mean + sd * Math.sqrt(-2 * Math.log(1 - random())) * Math.cos(2 * Math.PI * random());

  // Call lengths are fixed first, by call number, so they cannot depend on
  // the queue order or on either prediction method.
  const sessionMean = between(scenario.sessionMeanMin);
  const means = [];
  let long = random() < 0.5;
  while (means.length < scenario.patients) {
    const run = scenario.runLength ? wholeBetween(scenario.runLength) : scenario.patients;
    const mean = scenario.alternatingMeansMin ? scenario.alternatingMeansMin[Number(long)] : sessionMean;
    means.push(...Array(run).fill(mean));
    long = !long;
  }
  const durations = means
    .slice(0, scenario.patients)
    .map((mean) => Math.max(scenario.shortestCallMin, normal(mean, scenario.durationSdMin)));
  if (scenario.longCallMin) {
    durations[wholeBetween(scenario.longCallNumber) - 1] = between(scenario.longCallMin);
  }

  const agenda = []; // things still to happen
  const plan = (timeMin, type, entryId) =>
    agenda.push({ timeMin: round(timeMin), order: agenda.length ? agenda.at(-1).order + 1 : 0, type, entryId });
  let arrival = 0;
  for (let number = 1; number <= scenario.patients; number++) {
    const id = `P${String(number).padStart(2, '0')}`;
    plan(arrival, 'JOIN', id);
    if (scenario.cancelPatients?.includes(number)) {
      plan(arrival + between(scenario.cancelAfterMin), 'CANCEL', id);
    }
    const [approve, reject, leave] = ['approvePatients', 'rejectPatients', 'approveThenCancelPatients']
      .map((key) => scenario[key]?.includes(number));
    if (approve || reject || leave) {
      const request = arrival + between(scenario.requestAfterMin);
      const decision = request + between(scenario.decisionAfterMin);
      plan(request, 'PRIORITY_REQUEST', id);
      plan(decision, reject ? 'PRIORITY_REJECT' : 'PRIORITY_APPROVE', id);
      if (leave) plan(decision + between(scenario.cancelAfterApprovalMin), 'CANCEL', id);
    }
    arrival += between(scenario.arrivalGapMin);
  }

  const events = [];
  const normalQueue = [];
  const approvedQueue = [];
  const waiting = (id) => normalQueue.includes(id) || approvedQueue.includes(id);
  const remove = (id) => {
    for (const queue of [normalQueue, approvedQueue]) {
      if (queue.includes(id)) queue.splice(queue.indexOf(id), 1);
    }
  };
  let calls = 0;
  let doctorBusy = false; // in a call, or about to start one
  while (agenda.length > 0) {
    const next = agenda.reduce((a, b) =>
      b.timeMin < a.timeMin || (b.timeMin === a.timeMin && b.order < a.order) ? b : a);
    agenda.splice(agenda.indexOf(next), 1);
    const { timeMin, type } = next;
    let { entryId } = next;
    if (type === 'CALL_START') {
      entryId = approvedQueue[0] ?? normalQueue[0];
      if (!entryId) {
        doctorBusy = false;
        continue;
      }
    } else if (type !== 'JOIN' && type !== 'CALL_END' && !waiting(entryId)) {
      continue; // already called, so this can no longer happen
    }
    events.push({ eventSequence: events.length + 1, timeMin, type, entryId });
    if (type === 'JOIN') normalQueue.push(entryId);
    if (type === 'CANCEL' || type === 'CALL_START' || type === 'PRIORITY_APPROVE') remove(entryId);
    if (type === 'PRIORITY_APPROVE') approvedQueue.push(entryId);
    if (type === 'CALL_START') plan(timeMin + durations[calls++], 'CALL_END', entryId);
    if (type === 'CALL_END') doctorBusy = false;
    if (!doctorBusy && normalQueue.length + approvedQueue.length > 0) {
      doctorBusy = true;
      plan(timeMin + between(scenario.callGapMin), 'CALL_START', null);
    }
  }
  return {
    scenarioId, split, session, seed,
    generatorVersion: config.generatorVersion,
    eventLogVersion: config.eventLogVersion,
    initialMeanMin: config.initialMeanMin,
    events,
  };
}

/** One event per line, so a log is easy to read and compare. */
export function toText({ events, ...header }) {
  const lines = events.map((event) => `    ${JSON.stringify(event)}`).join(',\n');
  return `${JSON.stringify(header, null, 2).slice(0, -2)},\n  "events": [\n${lines}\n  ]\n}\n`;
}

/** Every session of one split, as [file name, fixture]. */
export function generateSplit(split, extra = {}) {
  const files = [];
  for (const scenarioId of Object.keys(config.scenarios)) {
    for (let session = 1; session <= config.sessionsPerScenario; session++) {
      files.push([
        `${scenarioId}-${String(session).padStart(2, '0')}.json`,
        { ...extra, ...generateSession(split, scenarioId, session) },
      ]);
    }
  }
  return files;
}
