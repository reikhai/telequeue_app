# TeleQueue — MC Feature Implementation Notes (Reason + Download)

**Version:** 1.0 · **Date:** 23 December 2026  
**Related document:** `MC_FEATURE_REPORT_CHANGELOG.md`  
**UI spec:** `TeleQueue_FYP2_Mobile_UI_Design_Specification.md` v1.3  
**Scope:** One simulated doctor, one queue, synthetic consultations, **sample PDF only**.

## UX acceptance criteria

- Doctor route: `Completed Consultation → Issue Sample MC`.
- Inputs: read-only patient alias, consultation ID and doctor alias; required `Reason (Demo Only)` multiline text field (suggested length 5–200 characters); sample leave start/end dates (start must be no later than end); caution that only fictional test information may be entered. No medical condition picker, diagnosis, real medical record, professional registration number or real signature.
- Doctor may submit only for consultation status `COMPLETED`; show loading, duplicate, success and error states.
- Patient route: `Patient Home → My Sample Certificates → View / Download PDF`; only linked patient can retrieve issued files.
- PDF contents: explicit `SAMPLE — NOT VALID FOR OFFICIAL USE` on every page, patient/doctor test aliases, issue date, sample dates, reason and consultation reference; no official letterhead or authentic signatures.
- `CALL_END` is independent: issuing/downloading does not call completeCall or change EMA; patient leaving video is not consultation completion.

## Reason input example (Flutter UI sketch)

```dart
final reasonController = TextEditingController();

TextFormField(
  controller: reasonController,
  minLines: 3,
  maxLines: 5,
  maxLength: 200,
  decoration: const InputDecoration(
    labelText: 'Reason (Demo Only)',
    hintText: 'e.g. Sample leave request for UI testing',
    helperText: 'Use fictional text only. No real symptoms or medical details.',
  ),
  validator: (value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter a demo reason.';
    if (text.length < 5) return 'Use at least 5 characters.';
    return null;
  },
)
```

**This is a UI example**, not server-side validation. Backend must repeat length and date checks; a free-text field cannot automatically guarantee no sensitive information is typed. Use a staff-only demo environment and synthetic accounts.

## Backend contract (suggested)

| Function | Caller | Role validation | Side effect |
|---|---|---|---|
| `issueSampleMc` | Doctor | Auth role doctor, completed linked consultation | Store private PDF, metadata and audit; idempotency key = consultationId |
| `listMySampleMcs` | Patient | Authenticated owner | Return only own metadata |
| `getSampleMcDownload` | Patient | Authenticated patient matches linked consultation | Short-lived verified download or authenticated stream |

Use trusted server timestamps, immutable ownership fields and private Cloud Storage paths. Avoid permanent public `getDownloadURL()` links where they would bypass subsequent authorisation. Consider keeping a secured doctor-only view of past sample MCs for demonstration and auditing.

## Local file locations (recommended)

```text
telequeue_app/
├── lib/screens/doctor/sample_mc_form_screen.dart
├── lib/screens/patient/my_sample_certificates_screen.dart
├── lib/services/sample_mc_service.dart
├── functions/src/sample_mc.ts
├── docs/MC_FEATURE_REPORT_CHANGELOG.md
└── docs/MC_FEATURE_IMPLEMENTATION.md
```

## Open checks

- Confirm supervisor acceptance of the MC-specific addition before claiming it was approved.
- Check Firebase Storage availability, rules and deployment requirements in the actual project.
- Decide whether sample reasons are retained and for how long; restrict access and document deletion.
- Run MC-T01–MC-T14; record actual Pass/Fail rather than filling results in advance.
