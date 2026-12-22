# Waiting-time evaluation

Compares the fixed average with EMA on synthetic queue logs. Results: `docs/STEP_06_EVALUATION.md`.

- `config.json`: scenarios, seeds and rules, declared before scoring
- `generate.mjs`: makes the logs in `fixtures/`
- `replay.mjs`: forecasts and scoring
- `parity.mjs`: checks the replay against the app's own model
- `run.mjs`: tune, freeze, score, verify
- `manifest.json`: frozen alpha and checksums
- `output/`: forecasts, outcomes and metrics

To check everything: `npm --prefix functions run build`, then `node evaluation/run.mjs verify`.

The held-out data is already scored. For a new experiment, use a copy with new seeds and report both.
