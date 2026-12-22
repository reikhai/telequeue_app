// Copies the saved Step 06 results into the file the app's Evaluation screen
// reads. It calculates nothing new. Usage: node tools/build_evaluation_asset.mjs
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('..', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const results = JSON.parse(read('evaluation/output/results.json'));

const [header, ...lines] = read('evaluation/output/scored.csv').trim().split('\n');
const names = header.split(',');
const rows = lines.map((line) => {
  const values = line.split(',');
  return Object.fromEntries(names.map((name, i) => [name, values[i]]));
});
const round = (value) => Math.round(Number(value) * 100) / 100;

const scenarios = Object.entries(results.scenarios)
  .filter(([id]) => /^S0\d$/.test(id))
  .map(([id, result]) => {
    const own = rows.filter((row) => row.scenarioId === id);
    // The chart shows session 1 of each scenario, chosen by order and not by
    // result: each scored patient's first forecast, made when they joined.
    const seed = own[0].seed;
    const first = new Map();
    for (const row of own) {
      if (row.seed === seed && !first.has(row.entryId)) first.set(row.entryId, row);
    }
    return {
      id,
      name: result.name,
      checkpoints: result.checkpoints,
      patients: result.patients,
      notScored: result.notScored,
      fixedMAE: result.fixedMAE,
      emaMAE: result.emaMAE,
      fixedMBE: result.fixedMBE,
      emaMBE: result.emaMBE,
      deltaMAE: result.deltaMAE,
      sample: [...first.values()]
        .filter((row) => row.scoringStatus === 'SCORED')
        .map((row) => ({
          entry: row.entryId,
          actual: round(row.actualWaitMin),
          fixed: round(row.predFixedMin),
          ema: round(row.predEmaMin),
        })),
    };
  });

mkdirSync(new URL('assets/', root), { recursive: true });
writeFileSync(
  new URL('assets/evaluation_results.json', root),
  `${JSON.stringify({ alpha: results.alpha, initialMeanMin: results.initialMeanMin, scenarios }, null, 1)}\n`,
);
console.log(`${scenarios.length} scenarios written`);
