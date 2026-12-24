# TeleQueue — FYP 2 Report Change Log: Simulated MC + Reason + PDF Download

**Version:** 1.0  
**Date:** 23 December 2026  
**Change ID:** FYP2-CR-001  
**Status:** Proposed FYP 2 scope enhancement — requires confirmation of supervisor approval for this *specific* certificate feature.  
**Scope baseline:** Preserve the submitted FYP 1 final report (42-page PDF) and its one simulated doctor, one queue, FIFO + Priority Review + Fixed/EMA design. Do not backdate the MC feature into FYP 1.

## 1. Change summary

Doctor finishes a simulated consultation through existing `completeCall()` → server records `CALL_END` and updates EMA once → authorised doctor may fill in a **sample MC form**, including a required **Reason (Demo Only)** field → secure server generates a downloadable **SAMPLE PDF** → only the matching patient can view/download it. MC issuance is optional and separate from clinical treatment. It must not change waiting order, consultation duration, or EMA.

The Reason field is **free text** to support the requested UI; only fictional, non-identifying, non-clinical demonstration text is permitted. Examples: `Sample leave request for UI testing`, `FYP demonstration reason`. Do **not** enter real symptoms, diagnosis, personal medical history or actual medical justifications. The document does **not** certify illness or entitlement to leave. **Every page** should prominently show `SAMPLE — NOT VALID FOR OFFICIAL USE` and a non-clinical disclaimer.

## 2. Report edit map (FYP 2 report, not retroactive FYP 1 rewrite)

| Report location | Edit type | What to document | Evidence to capture |
|---|---|---|---|
| Introduction / Scope Change | Add paragraph | One simulated doctor retained; optional sample MC enhancement after completed video consultation | Scope decision / supervisor confirmation |
| Requirements: Actors | Add Doctor issue + Patient download actions | Simulated accounts only, certificate belongs to completed consultation | Role test |
| Functional Requirements | Add FR16–FR20 | MC form incl. Reason, server PDF generation, private patient download, audit, idempotency | MC-T01–MC-T12 |
| Non-functional Requirements | Add NFR09–NFR11 | Private storage, non-clinical watermark, reason minimisation | Rules tests and PDF inspection |
| Architecture / System Design | Add trusted certificate service + private object storage | Role-checked callable, metadata record and secure PDF access | Architecture diagram |
| Use-case / Activity / Sequence diagrams | Extend completed-consultation path | Fill reason → issue sample MC → retrieve by owner | Updated diagrams |
| Logical Data Model | Add `SimulatedMedicalCertificate` | consultationId, patientId, doctorId, reason, pdf storage path, issuedAt | Schema review |
| UI Implementation | Add Doctor Sample MC Form + Patient Certificates | Free-text reason, validation, download button and empty/error states | Screenshots |
| Ethics / Security | Add explicit caveat | Fictitious inputs only; not an authentic medical document | Sample PDF and access tests |
| Testing / Evaluation | Add MC test matrix | Access control, duplicate issuance, document content, independence from EMA | Pass/fail evidence |
| Conclusion / Future Improvements | Mention as supplemental simulation feature | Do not claim clinical legitimacy or improvement in health outcomes | Report discussion |
| Appendix: Traceability | Append FR/NFR ↔ MC-T IDs | Consistent evidence map | Test report |

## 3. Full report-ready replacement and insertion paragraphs

### 3.1 Introduction / Scope — ADD paragraph

**Original baseline (FYP 1 final report, Section 1; excerpt of the existing scope statement):**

> The proposed project involves a telemedicine prototype with one simulated doctor and a virtual waiting room, with the regular waiters listed in a FIFO manner.

**FYP 2 — ADD AFTER scope description (do not replace single-doctor statement):**

> As an implementation-level enhancement, the FYP 2 prototype also provides an optional simulated Medical Certificate (MC) workflow after a completed video consultation. The authorised simulated doctor can enter a demonstration reason and generate a clearly labelled sample PDF, which the corresponding test patient can view and download. This enhancement does not alter the single-doctor queue design, the Priority Review process, or the fixed-average versus EMA waiting-time evaluation. The sample PDF is for academic demonstration only and is not a valid medical certificate.

### 3.2 Actors & permissions — ADD paragraph

**Existing FYP 1 Section 5.1 baseline (entire original paragraph):**

> There are only two app roles that are Patient and Doctor and both are covered using the test accounts only. The Patient is able to sign in and join the queue once and check their position as well as ETA, cancel if they want to while waiting, submit a non-urgent request for prioritization, check the status of their request and be able to use always the video call at the moment of being called. The doctor on the other side is able to view all the requests that have been submitted and approve or reject them. They are also able to check the queue and call a patient with the first entry.

**FYP 2 — ADD after describing completed consultation:**

> Following successful completion of a simulated consultation, the authorised doctor may open a Sample Medical Certificate form, enter a non-clinical demonstration reason, select sample leave dates and generate a PDF. The certificate is linked to that completed consultation and its corresponding test patient. Only that patient may view or download the issued PDF. The form must not accept or solicit real patient symptoms, diagnoses, histories or identifying data, and certificate generation cannot modify a completed consultation or the waiting-time model.

### 3.3 Functional Requirements — APPEND

| ID | Requirement | Acceptance condition |
|---|---|---|
| FR16 | Authorised Doctor can open a Sample MC form only for a completed simulated consultation | Non-doctor and incomplete consultation requests denied |
| FR17 | Doctor can enter a required Reason (Demo Only) and simulated leave dates | Reason length/blank validation; non-clinical warning displayed |
| FR18 | System generates a uniquely identified sample PDF with a prominent invalid-for-official-use watermark | Document contains demo data, reason, issuer alias and server timestamp; downloadable by authorised owner |
| FR19 | Patient may list/view/download only their own sample certificates | Cross-patient requests and anonymous downloads denied |
| FR20 | MC creation is idempotent and auditable | Repeat request cannot create duplicate certificates or change EMA |

### 3.4 Non-Functional Requirements — APPEND

| ID | Attribute | Proposed verification |
|---|---|---|
| NFR09 | MC privacy and object access | Authenticated per-owner retrieval; deny public or other-patient access; protect storage paths and download tokens |
| NFR10 | Visible simulated status | PDF and screens marked `SAMPLE — NOT VALID FOR OFFICIAL USE`; avoid real signatures/stamps/license numbers |
| NFR11 | Data minimisation / retention | Synthetic aliases only, demonstration reasons; retention and deletion policy documented; no raw health information |

### 3.5 Architecture / Data Model — ADD

> The certificate subsystem is implemented as a trusted post-consultation workflow. A backend function verifies the authenticated doctor's role, checks the completed consultation and patient ownership, validates the submitted demonstration reason, and creates a sample PDF in private object storage. Certificate metadata is stored in a protected Firestore collection. A separate authorised retrieval operation checks that the requesting patient owns the linked consultation before returning a short-lived means to download the file. Generation and retrieval events are audited. Certificate generation does not invoke `completeCall()`, update EMA or change queue positions.

**Suggested `simulatedMedicalCertificates/{certificateId}` fields:**

```json
{
  "certificateId": "MC-DEMO-001",
  "consultationId": "CONS-001",
  "patientId": "PATIENT-001",
  "doctorId": "DOCTOR-001",
  "reason": "FYP demonstration reason",
  "leaveStartDate": "2026-12-23",
  "leaveEndDate": "2026-12-23",
  "status": "ISSUED",
  "isSimulation": true,
  "storagePath": "sample-mc/MC-DEMO-001.pdf",
  "issuedAt": "SERVER_TIMESTAMP"
}
```

**Important:** `patientId` / `doctorId` must come from trusted consultation records, not from arbitrary client-supplied IDs. The PDF storage path is metadata, **not** permission to access the file. Keep files private and use expiring verified download access or a stream served after backend authorisation. Exact retention duration requires project/supervisor policy.

### 3.6 Sequence / Activity design — ADD after `CALL_END`

```text
Doctor: Complete Consultation
   -> Backend: set COMPLETED, CALL_END, duration, EMA update (exactly once)
Doctor: Open Sample MC Form for completed consultation
Doctor: Enter Reason (Demo Only), sample start/end date
   -> Backend: role + consultation check, input validation, idempotent PDF generation
   -> Private Storage: save SAMPLE-watermarked PDF
   -> Firestore/Audit: certificate issued
Patient: Open My Sample Certificates
   -> Backend: verify ownership, provide short-lived download access
Patient: Download PDF
```

### 3.7 System UI implementation — ADD paragraph

> Two certificate-related screens were added to the purple-themed mobile UI. The Doctor Sample MC Form is accessible only after a consultation reaches COMPLETED and includes a required Reason (Demo Only) text area, optional example dates, a visible disclaimer and an Issue Sample MC action. The Patient My Certificates screen lists only documents related to that patient and offers a View or Download PDF action. Unsupported, unavailable and unauthorised states are displayed without exposing certificate contents. The other doctor cards in the Doctor Listing remain disabled Coming Soon placeholders.

### 3.8 Ethics / Limitations — ADD paragraph

> The MC feature is strictly an academic simulation. A free-text Reason field is included to demonstrate the data-entry workflow but is restricted to fictional, non-clinical example content. The application must not solicit or store real symptoms, diagnoses or medical history, and the generated PDF does not represent a professional assessment or evidence of entitlement to medical leave. Every PDF prominently states “SAMPLE — NOT VALID FOR OFFICIAL USE” and must omit authentic certification marks, registration identifiers or real physician signatures. Access to MC metadata and files is restricted to the corresponding simulated patient and authorised doctor. Any later deployment involving real clinical documentation would require a separately scoped system, professional, legal, institutional and security review.

### 3.9 Evaluation and conclusion — ADD paragraph

> Certificate issuance and download were evaluated as a separate post-consultation functional workflow, independent of the six synthetic waiting-time prediction scenarios. Verification focused on authorization, PDF content, owner-only access, input validation, audit events and duplicate-submit behaviour. Generating or downloading a sample MC was not treated as a `CALL_END` event and did not update EMA or waiting-time forecasts. No medical validity or patient-outcome improvement is claimed.

Do **not** describe tests as passed until execution evidence is recorded.

## 4. MC functional and security test plan

| Test | Action | Expected |
|---|---|---|
| MC-T01 | Doctor opens form for COMPLETED consultation | Form available |
| MC-T02 | Doctor opens form while IN_CALL / WAITING | Rejected |
| MC-T03 | Patient attempts to issue MC | Permission denied |
| MC-T04 | Doctor enters an empty/whitespace Reason | Clear validation error |
| MC-T05 | Doctor enters > configured character limit | Validation error |
| MC-T06 | Doctor enters fictional reason and valid sample dates | PDF issued, SAMPLE watermark visible |
| MC-T07 | Patient views/downloads own PDF | Successful retrieval |
| MC-T08 | Patient A requests Patient B's PDF | Denied, no file disclosed |
| MC-T09 | Anonymous / public URL requests sample PDF | Denied |
| MC-T10 | Doctor repeats issue action / network retry | One issued record, no duplicate event |
| MC-T11 | Issue/download MC after CALL_END | No second CALL_END; EMA unchanged |
| MC-T12 | Readonly patient changes Reason/record | Denied |
| MC-T13 | Offline generation or failed upload | Clear retry status; no claim of successful issue |
| MC-T14 | Other doctor placeholder `Coming Soon` is tapped | No MC / queue interaction |

**Evidence template:** `Test ID | Setup | Steps | Expected | Actual | Pass/Fail | Screenshot/Log | Date`.

## 5. Report figure/table revision checklist

- [ ] FYP 2 Use-case: `Issue Sample MC`, `View / Download Own Sample MC`.
- [ ] FYP 2 Activity flow: add optional post-COMPLETED MC branch.
- [ ] FYP 2 Sequence: add role check → create PDF → owner-authorised download.
- [ ] FYP 2 Architecture: protected callable functions + private file storage.
- [ ] FYP 2 Logical Data Model: `SimulatedMedicalCertificate` related to `Consultation`.
- [ ] FYP 2 Doctor UI: MC form with editable **Reason (Demo Only)**.
- [ ] FYP 2 Patient UI: My Sample Certificates and Download.
- [ ] FYP 2 Appendix traceability: FR16–FR20, NFR09–NFR11, MC-T01–MC-T14.
- [ ] Leave single-doctor FIFO/EMA equations and six prediction scenarios unchanged.

## 6. Changelog and scope safeguards

| Date | Change | Impact |
|---|---|---|
| 2026-12-23 | Proposed simulated MC form, editable reason, PDF retrieval | FYP 2 add-on only; no FYP 1 historical rewrite |

**Decision requiring confirmation:** The conversation establishes supervisor approval for the earlier multi-doctor idea, but does **not** establish approval for simulated MC issuance. Do not say MC is supervisor-approved until confirmed.
