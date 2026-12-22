// The evaluation, in a fixed order so held-out data cannot influence alpha:
//
//   node evaluation/run.mjs tune     choose alpha, using tuning data only
//   node evaluation/run.mjs freeze   create the held-out logs and lock everything
//   node evaluation/run.mjs score    score the held-out logs, once
//   node evaluation/run.mjs verify   recalculate and compare; changes nothing
//
// Build the app model first: npm --prefix functions run build
import assert from 'node:assert/strict';
import fs from 'node:fs';

import { config, generateSplit, toText } from './generate.mjs';
import { assertParity } from './parity.mjs';
import { checksum, predict, score, summarize } from './replay.mjs';

const root = new URL('./', import.meta.url);
const file = (path) => new URL(path, root);
const exists = (path) => fs.existsSync(file(path));
const read = (path) => fs.readFileSync(file(path), 'utf8');
const write = (path, text) => fs.writeFileSync(file(path), text);
const json = (value) => `${JSON.stringify(value, null, 2)}\n`;

const scenarios = Object.keys(config.scenarios);
const fifo = scenarios.filter((id) => id !== 'S06');
const LOCKED = [
  'config.json', 'generate.mjs', 'replay.mjs', 'parity.mjs', 'run.mjs',
  '../functions/src/prediction.ts', '../functions/src/evaluationMetrics.ts',
];
const mean = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;

function compare(rows) {
  const pairs = (field) => rows.map((s) => ({ predicted: s[field], actual: s.actualWaitMin }));
  const fixed = summarize(pairs('predFixedMin'));
  const ema = summarize(pairs('predEmaMin'));
  return { fixedMAE: fixed.MAE, emaMAE: ema.MAE, fixedMBE: fixed.MBE, emaMBE: ema.MBE, deltaMAE: ema.MAE - fixed.MAE };
}

/** Each patient counts once: errors are averaged per patient first. */
function comparePatients(rows) {
  const patients = Map.groupBy(rows, (s) => `${s.seed}/${s.entryId}`);
  const each = [...patients.values()].map(compare);
  return Object.fromEntries(Object.keys(each[0]).map((key) => [key, mean(each.map((x) => x[key]))]));
}

function describe(rows) {
  const scored = rows.filter((s) => s.scoringStatus === 'SCORED');
  if (scored.length === 0) return { checkpoints: 0, scoreable: false };
  const sessions = [...Map.groupBy(scored, (s) => s.seed).values()].map((x) => compare(x).deltaMAE);
  return {
    checkpoints: scored.length,
    patients: new Set(scored.map((s) => `${s.seed}/${s.entryId}`)).size,
    notScored: rows.length - scored.length,
    ...compare(scored),
    perPatient: comparePatients(scored),
    sessions: sessions.length,
    sessionsWithLowerEmaMAE: sessions.filter((delta) => delta < 0).length,
    sessionDeltaMAE: { lowest: Math.min(...sessions), highest: Math.max(...sessions) },
  };
}

function toCsv(rows) {
  const columns = Object.keys(rows[0]);
  return `${[columns, ...rows.map((row) => columns.map((c) => row[c] ?? ''))].map((r) => r.join(',')).join('\n')}\n`;
}

function tuningResult() {
  const fixtures = generateSplit('tuning').map(([, fixture]) => fixture);
  const table = config.alphaCandidates.map((alpha) => {
    const byScenario = Object.fromEntries(scenarios.map((id) => {
      const rows = fixtures.filter((x) => x.scenarioId === id)
        .flatMap((x) => score(predict({ ...x, alpha }), x.events))
        .filter((s) => s.scoringStatus === 'SCORED');
      return [id, compare(rows)];
    }));
    return {
      alpha,
      criterion: mean(fifo.map((id) => byScenario[id].emaMAE)),
      fixedForReference: mean(fifo.map((id) => byScenario[id].fixedMAE)),
      emaMAE: Object.fromEntries(scenarios.map((id) => [id, byScenario[id].emaMAE])),
    };
  });
  const best = table.reduce((a, b) =>
    b.criterion < a.criterion || (b.criterion === a.criterion && b.alpha < a.alpha) ? b : a);
  return { criterion: config.alphaCriterion, table, chosenAlpha: best.alpha };
}

function heldoutResult() {
  const manifest = JSON.parse(read('manifest.json'));
  for (const [path, expected] of Object.entries({ ...manifest.code, ...manifest.heldout, ...manifest.tuning })) {
    assert.equal(checksum(read(path)), expected, `${path} changed after the freeze`);
  }
  const fixtures = Object.keys(manifest.heldout).map((path) => JSON.parse(read(path)));
  // Stop before any score is calculated if the replay and the app disagree.
  const parityForecasts = fixtures.reduce((sum, fixture) => sum + assertParity(fixture), 0);

  const predictions = fixtures.flatMap(predict);
  const firstApproval = new Map(fixtures.map((x) =>
    [x.seed, x.events.find((e) => e.type === 'PRIORITY_APPROVE')?.eventSequence]));
  const scored = fixtures.flatMap((x) => score(predictions.filter((s) => s.seed === x.seed), x.events));
  const of = (id) => scored.filter((s) => s.scenarioId === id);
  const s06 = of('S06');
  const ahead = [[0, 0], [1, 2], [3, 5], [6, 99]];
  const results = {
    alpha: manifest.alpha,
    initialMeanMin: config.initialMeanMin,
    parityForecasts,
    scenarios: Object.fromEntries(scenarios.map((id) => [id, { name: config.scenarios[id].name, ...describe(of(id)) }])),
    normalFifoPooled: describe(scored.filter((s) => s.scenarioId !== 'S06')),
    s05ByPatientsAhead: ahead.map(([low, high]) => ({
      patientsAhead: high === 99 ? `${low}+` : low === high ? `${low}` : `${low}-${high}`,
      ...describe(of('S05').filter((s) => s.numberAhead >= low && s.numberAhead <= high)),
    })),
    s06BeforeFirstApproval: describe(s06.filter((s) => s.eventSequence < firstApproval.get(s.seed))),
    s06AfterFirstApproval: describe(s06.filter((s) => s.eventSequence >= firstApproval.get(s.seed))),
  };

  // Position and estimates of the reviewed patient, one decision per row.
  const audit = fixtures.filter((x) => x.scenarioId === 'S06').flatMap((x) =>
    x.events.filter((e) => /APPROVE|REJECT/.test(e.type)).map((e) => {
      const at = (sequence) => scored.find((s) =>
        s.seed === x.seed && s.eventSequence === sequence && s.entryId === e.entryId);
      const [before, after] = [at(e.eventSequence - 1), at(e.eventSequence)];
      return {
        session: x.session, eventSequence: e.eventSequence, entryId: e.entryId,
        decision: e.type.replace('PRIORITY_', ''), activeEntryId: after.activeEntryId,
        timeBeforeMin: before.checkpointTimeMin, timeAfterMin: after.checkpointTimeMin,
        positionBefore: before.queuePosition, positionAfter: after.queuePosition,
        fixedBeforeMin: before.predFixedMin.toFixed(2), fixedAfterMin: after.predFixedMin.toFixed(2),
        emaBeforeMin: before.predEmaMin.toFixed(2), emaAfterMin: after.predEmaMin.toFixed(2),
      };
    }));
  return {
    'output/predictions.csv': toCsv(predictions), // as forecast, outcomes blank
    'output/scored.csv': toCsv(scored),
    'output/priority_audit.csv': toCsv(audit),
    'output/results.json': json(results),
  };
}

const steps = {
  tune() {
    assert.ok(!exists('manifest.json'), 'alpha is already frozen in manifest.json');
    fs.mkdirSync(file('fixtures/tuning'), { recursive: true });
    fs.mkdirSync(file('output'), { recursive: true });
    for (const [name, fixture] of generateSplit('tuning')) write(`fixtures/tuning/${name}`, toText(fixture));
    const result = tuningResult();
    write('output/tuning.json', json(result));
    console.table(result.table.map(({ alpha, criterion, emaMAE }) => ({ alpha, criterion, ...emaMAE })));
    console.log(`Chosen alpha: ${result.chosenAlpha}. Fixed average, for reference: ${result.table[0].fixedForReference}`);
  },
  freeze() {
    assert.ok(!exists('manifest.json'), 'already frozen');
    const { chosenAlpha } = JSON.parse(read('output/tuning.json'));
    fs.mkdirSync(file('fixtures/heldout'), { recursive: true });
    const heldout = {};
    for (const [name, fixture] of generateSplit('heldout', { alpha: chosenAlpha })) {
      const path = `fixtures/heldout/${name}`;
      write(path, toText(fixture));
      heldout[path] = checksum(read(path));
    }
    const sums = (paths) => Object.fromEntries(paths.map((path) => [path, checksum(read(path))]));
    write('manifest.json', json({
      frozenAt: new Date().toISOString(),
      node: process.version,
      alpha: chosenAlpha,
      alphaSelection: 'fixed-on-tuning-only',
      scenarioIds: scenarios,
      ...Object.fromEntries(['initialMeanMin', 'alphaCandidates', 'baseSeeds', 'sessionsPerScenario', 'checkpointPolicy',
        'cancellationPolicy', 'queuePolicy', 'metricVersion', 'generatorVersion'].map((key) => [key, config[key]])),
      code: sums(LOCKED),
      tuning: sums(fs.readdirSync(file('fixtures/tuning')).filter((n) => n.endsWith('.json')).sort().map((n) => `fixtures/tuning/${n}`)),
      heldout,
    }));
    console.log(`Frozen: alpha ${chosenAlpha}, ${Object.keys(heldout).length} held-out logs. Nothing has been scored.`);
  },
  score() {
    assert.ok(!exists('output/results.json'), 'already scored; use verify');
    for (const [path, text] of Object.entries(heldoutResult())) write(path, text);
    console.log('Scored. See evaluation/output/results.json');
  },
  verify() {
    const { alpha } = JSON.parse(read('manifest.json'));
    assert.equal(tuningResult().chosenAlpha, alpha);
    for (const split of ['tuning', 'heldout']) {
      for (const [name, fixture] of generateSplit(split, split === 'heldout' ? { alpha } : {})) {
        assert.equal(toText(fixture), read(`fixtures/${split}/${name}`), `${split}/${name}`);
      }
    }
    for (const [path, text] of Object.entries(heldoutResult())) assert.equal(text, read(path), path);
    console.log('Verified: the same logs, alpha, forecasts and results were reproduced.');
  },
};

const step = steps[process.argv[2]];
assert.ok(step, 'usage: node evaluation/run.mjs tune|freeze|score|verify');
step();
