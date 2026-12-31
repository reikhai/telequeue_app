# TeleQueue Step 06: evaluation and final testing

Implements `TeleQueue_FYP2_Step_06_Synthetic_Replay_and_Final_Testing.md` v1.0 and FYP 1 report sections 4.4 and 7.
All data is synthetic. All times and errors are in simulated minutes.

## Result in brief

**On this synthetic data, EMA and the fixed average were close to equal overall.** Across the five normal scenarios EMA's MAE was 6.57 against 6.72 minutes, a difference of -0.15, and EMA was better in 26 of 50 sessions. EMA did better in S04, S05 and S06, worse in S02, and about the same in S01 and S03. Both methods underpredict the wait in every scenario.

This does not show that EMA is better in general, or anything about real clinics or patients.

## Method

1. **Declare.** `evaluation/config.json` sets the scenarios, seeds, checkpoints, alpha candidates and selection rule. Written before any scoring.
2. **Generate.** Each scenario has 10 seeded sessions of 8 to 16 patients, for tuning and again, with different seeds, for held-out testing.
3. **Tune.** Alpha is chosen on tuning data only: the lowest plain average of the S01-S05 EMA MAEs, with ties to the lower alpha.
4. **Freeze.** Only then are the held-out logs created. `evaluation/manifest.json` locks SHA-256 checksums of all 120 logs, the code and the settings.
5. **Check parity.** Scoring stops if the replay differs from the app's own model. All 8859 held-out forecasts matched.
6. **Score once.** Forecasts after every event for every waiting patient are saved (`predictions.csv`) separately from outcomes (`scored.csv`).

The scoring steps were first rehearsed on a throwaway copy with other seeds. The real held-out data was scored once.

| ID | What changes |
| --- | --- |
| S01 | Call lengths around 10 min, the same as the fixed average |
| S02 | Runs of 2-4 calls around 6 min, then 2-4 around 14 min |
| S03 | One call of 30-40 min in each session |
| S04 | Three waiting patients cancel. The doctor's average pace is 7-13 min, set per session |
| S05 | Five sessions with short queues, five with long ones. Pace as S04 |
| S06 | Two approvals, one rejection, one approval then cancellation. Pace as S04 |

## Choosing alpha (tuning data)

| Alpha | Average EMA MAE, S01-S05 |
| ---: | ---: |
| 0.1 (chosen) | 6.76 |
| 0.3 | 7.38 |
| 0.5 | 8.07 |
| 0.7 | 8.81 |
| 0.9 | 9.56 |

For reference, the fixed average scored 7.05 on the same data. Low values win mainly because higher ones overreact to the long call in S03.

## Held-out results (alpha 0.1, m0 10)

Negative ΔMAE means EMA had the lower error. Negative MBE means waits were underpredicted.

| Scenario | n checkpoints | n patients | Fixed MAE | EMA MAE | Fixed MBE | EMA MBE | ΔMAE (EMA − Fixed) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| S01 Stable durations | 1406 | 120 | 3.36 | 3.35 | -3.29 | -3.26 | 0.00 |
| S02 Variable durations | 1435 | 120 | 5.65 | 6.04 | -3.57 | -3.46 | 0.39 |
| S03 Long-call shock | 1416 | 120 | 12.13 | 12.18 | -12.03 | -10.28 | 0.04 |
| S04 Cancellation | 981 | 90 | 3.99 | 3.62 | -2.57 | -2.13 | -0.37 |
| S05 Queue length | 1720 | 120 | 7.46 | 6.70 | -5.78 | -5.72 | -0.77 |
| S01-S05 pooled | 6958 | 570 | 6.72 | 6.57 | -5.64 | -5.18 | -0.15 |

**S06, reported separately:**

| Scenario | n checkpoints | n patients | Fixed MAE | EMA MAE | Fixed MBE | EMA MBE | ΔMAE (EMA − Fixed) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| S06 Priority review | 1701 | 110 | 9.06 | 8.58 | -6.21 | -5.80 | -0.48 |
| Before the first approval | 230 | 60 | 18.96 | 18.94 | -12.38 | -12.24 | -0.02 |
| From the first approval on | 1471 | 90 | 7.51 | 6.96 | -5.25 | -4.79 | -0.55 |

Not scored, because the patient cancelled: 133 snapshots in S04 and 67 in S06, for both methods alike.

### Is it consistent?

Checkpoints from one patient are not independent, so this table counts each patient once and compares whole sessions.

| Scenario | Fixed MAE per patient | EMA MAE per patient | ΔMAE per patient | Sessions where EMA was better | ΔMAE across sessions |
| --- | ---: | ---: | ---: | ---: | ---: |
| S01 | 2.89 | 2.90 | 0.00 | 5 of 10 | -0.27 to 0.45 |
| S02 | 4.99 | 5.35 | 0.35 | 4 of 10 | -1.05 to 1.74 |
| S03 | 10.02 | 10.07 | 0.06 | 3 of 10 | -1.11 to 1.15 |
| S04 | 3.44 | 3.16 | -0.28 | 7 of 10 | -1.13 to 0.24 |
| S05 | 5.03 | 4.57 | -0.46 | 7 of 10 | -2.26 to 0.05 |
| S06 | 7.66 | 7.26 | -0.40 | 5 of 10 | -1.62 to 0.31 |
| S01-S05 pooled | 5.37 | 5.32 | -0.05 | 26 of 50 | -2.26 to 1.74 |

No significance test was done, and none should be implied.

### S05: error by patients ahead

| Patients ahead | Fixed MAE | EMA MAE |
| --- | ---: | ---: |
| 0 | 1.72 | 1.66 |
| 1-2 | 4.07 | 3.82 |
| 3-5 | 7.30 | 6.66 |
| 6+ | 13.35 | 11.68 |

### S06: priority decisions, session 1

"Before" is the previous checkpoint, so a little time has also passed.

| Event | Entry | Decision | Position before | Position after | Time | Fixed estimate | EMA estimate |
| ---: | --- | --- | ---: | ---: | --- | --- | --- |
| 11 | P05 | APPROVE | 3 | 1 | 18.15 → 21.91 | 24.58 → 0.82 | 24.69 → 0.86 |
| 16 | P07 | APPROVE | 5 | 2 | 27.67 → 27.68 | 40.00 → 10.00 | 42.11 → 10.53 |
| 20 | P08 | REJECT | 5 | 5 | 29.25 → 30.37 | 49.80 → 48.68 | 52.44 → 51.32 |
| 23 | P09 | APPROVE | 6 | 2 | 32.26 → 34.48 | 56.79 → 14.57 | 59.96 → 15.63 |

All 40 decisions are in `evaluation/output/priority_audit.csv`.

## Interpretation

- **S01:** with steady calls there is nothing to adapt to, so the two methods tie, as FYP 1 expected.
- **S02:** EMA was slightly worse. By the time it adapts to short calls, the long ones return.
- **S03:** the largest errors apart from S06 before approval. Neither method can foresee a long call, and once a call passes the average its remaining time is taken as zero.
- **S04-S06:** the doctor's pace differs by session, which EMA can learn and a fixed average cannot. **This advantage comes partly from how these scenarios were designed.**
- **S05:** error grows with the number of patients ahead, for both methods.
- **S06:** errors are high before the first approval, because patients cannot be told they will be overtaken.
- **Underprediction everywhere:** one cause is that the formula leaves out the 0.5-1.5 min between calls, which adds up along the queue. In S03 the long call matters more, and in S06 being overtaken. Including it is a possible improvement. It was not added, because the formula was fixed in advance.

## Differences from the supplied files

| Supplied `replay.mjs` | Used here | Reason |
| --- | --- | --- |
| Skips a call in the same minute as the checkpoint | Scores it as a zero wait | Event order decides, as in Step 04 and guide section 6.1 |
| Predicts and scores in one function | `predict()` then `score()` | Outcomes cannot reach a forecast |
| One log per scenario | Ten seeded sessions | One session is too few to show consistency |

The supplied 6 tests are kept and pass. `S06-example.json` is kept as an example and is not part of the results.

## Test matrix

| Category | Result | Evidence |
| --- | --- | --- |
| Authentication and roles | Pass | Step 01 log; server role and rules tests |
| FIFO queue | Pass | Server tests S02-T01 to T13; iOS flow |
| Priority Review | PR-T01 to PR-T10 pass | Server tests; iOS flow; PR-T10 is the S06 result above |
| Prediction | ETA-01 to ETA-16 pass, plus parity | Model and server tests; replay tests |
| Video | 19 of 19 pass | `docs/STEP_05_VIDEO.md`. VID-T06 done on two real iPhones |
| Simultaneous actions (guide 10.2) | Pass | S02-T11, S02-X1, PR-T03, PR-T06b, PR-T08, PR-X1, PR-X2, PR-X5, VID-T08, VID-T10, VID-T17 |
| Replay | 16 of 16 pass | `test_evidence/step06/replay_tests.txt` |
| Accessibility | Automated checks pass | Contrast, labels and touch size on sign-in, patient queue, Emergency Help, doctor and video screens |
| Usability | **Not done** | Needs people, and ethics approval where required |
| Update speed (NFR03) | Measured on 31 December 2026: median 66 ms, local only | `docs/UPDATE_LATENCY.md`. No service level is claimed |
| Data handling | Synthetic data only | No symptoms, real people or survey data in the logs |

Full run on 22 December 2026: server 58 of 58, app 31 of 31, replay 16 of 16, and the iOS simulator flows for Steps 02, 03, 04 and 05 all pass. Server, app and iOS tests ran against local emulators or stand-ins, not the live project

The queue, priority, estimate, video and camera flows also pass on the Android emulator (`test_evidence/android`). All of these runs came before the later redesign of the app's screens, which needs its own test run.

## Execution record

| Field | Value |
| --- | --- |
| Git commit | None: the project is not in Git. Code is identified by the checksums in `manifest.json` |
| Frozen at | 2026-12-22T06:16:08.392Z |
| Generator and seeds | telequeue-generator-v1; base 1082026 (tuning), 6082026 (held-out) |
| Input SHA-256 | One per log, in `manifest.json` |
| Checkpoints | After every event, for every waiting patient |
| m0 and alpha | 10 (preset), 0.1 (tuned) |
| Node.js | v22.23.2 |

## Limitations

- Results depend on the chosen scenarios, call lengths and pace range. Other choices could change which method is ahead.
- m0 equals the middle of the generated call lengths, which suits the fixed average. A badly set m0 would suit EMA.
- One doctor, simulated calls, no real behaviour. Nothing here shows clinical safety or patient benefit.
- After scoring, the app's alpha was changed from the guide's example of 0.3 to the tuned 0.1. Evidence from Steps 04 and 05 was recorded with 0.3.

## Reproduce it

```
npm --prefix functions run build
node --test evaluation/replay.test.mjs
node evaluation/run.mjs verify
```

`verify` rebuilds every log and result and compares them with the saved ones. Do not edit locked files: it will then fail, as intended.
