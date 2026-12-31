# Update latency (NFR03)

FYP 1 asks to "measure update latency in a test environment" and report the observed values. Measured on 31 December 2026. No limit was set beforehand, and no service level is claimed.

## Result

Time from an action on another phone until the patient's screen shows it, in milliseconds. Two runs of 25 samples for each event.

| Update | Samples | Minimum | Median | 95th percentile | Maximum |
| --- | --- | --- | --- | --- | --- |
| Queue position and estimated wait (a patient ahead leaves) | 50 | 42 | 79 | 94 | 104 |
| Priority Review status (the doctor approves) | 50 | 42 | 67 | 86 | 87 |
| Doctor online or offline | 50 | 39 | 61 | 69 | 79 |
| All | 150 | 39 | 66 | 87 | 104 |

The two runs agree: their medians differ by 5 ms at most for each event.

The first call of each function after the server starts took about 1.0 to 1.4 seconds. These 6 warm-up calls are saved but not counted above.

## Method

- `integration_test/latency_test.dart` runs the real app, signed in as a patient on My Queue. It sends the other person's request itself, so one clock measures the start and the end.
- The clock starts just before the request is sent. It stops after the first frame that contains the new text. It includes the server's checks and transaction, the database update and drawing the screen.
- Between 26 patients and none are ahead during the position samples, close to the limit of 30 waiting.
- Percentiles are nearest-rank, so each is a time that was really measured.
- Environment: iPhone 17e simulator, debug build, local Firebase emulators, all on one Mac (Apple M2 Pro, macOS 27.3.1, Flutter 3.47.7).

Repeat it with:

```bash
tools/measure_latency.sh <device id> <name of the result>
```

Every sample is in `test_evidence/latency`.

## Limits

- **No internet is involved.** The app, server and database are on one computer. With the live project, the time to and from the Singapore region (`asia-southeast1`) and the phone's network would be added. These figures are a lower bound and must not be reported as live performance.
- It measures one phone receiving updates, not many at once.
- An automatic offline is different: it takes about 45 to 60 seconds by design (`docs/DOCTOR_STATUS.md`).

## Suggested wording for the report

> Update latency was measured in a local test environment (iOS simulator and Firebase emulators on one computer). Over 150 updates, the median time from an action on another device to the updated patient screen was 66 ms (95th percentile 87 ms, maximum 104 ms). Internet delay is not included, so these values describe the prototype's own processing and not a deployed service.
