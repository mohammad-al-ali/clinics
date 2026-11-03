# Voice assistant

Status: limited experiment approved; providers and technical choices pending.

## Intended experience
Press to speak, interpret a short Arabic request, ask a clarification if needed,
prepare the action, confirm writes, and return the actual result. Initial tasks:
patient search, appointment booking, and a structured visit draft. Patient basics
and dictated notes are also intended input capabilities; delivery order is pending.

Example: "احجز لأحمد محمد بكرا الساعة خمسة". Resolve the patient and clinic-local
date/time explicitly; do not guess between matching patients or ambiguous times.

## Proposed pipeline and tool boundary
Audio -> transcription -> intent/tool selection -> validated application operation
-> text response -> optional speech. This is a replaceable pipeline, not a
commitment to a provider or permanent streaming session.

- Search may return results directly, scoped to the authenticated doctor.
- Clinical/financial changes and appointment writes require a preview and explicit confirmation.
- Confirmation must refer to the exact action; changed parameters require renewed confirmation.
- Do not give a model arbitrary database, shell, or unrestricted HTTP access.
- Validate tool arguments and prevent repeated requests from duplicating writes.
- Never announce a completed action if the server reports failure.
- Preserve manual use. This assistant manages records; diagnosis/prescribing is outside scope.

## Experiment and data
Begin with synthetic records. Compare intended actions with stored results and
measure latency, corrections, failed tasks, audio minutes, and billed tokens.
Test Iraqi/Syrian dialects, dental terms, names, phone/tooth numbers, ambiguity,
microphone denial, interruptions, network loss, and provider failure.

Do not send real patient information to a free provider without verifying its
data terms and the chosen deployment. Audio retention policy and real-data pilot
readiness remain pending. No free production AI service is selected.

## Availability and pricing sources
Checked 2026-11-03: Iraq appears in the OpenAI and Gemini availability lists;
Syria does not. Recheck eligibility and terms for the actual users/deployment
before choosing a provider. Hosting in AWS does not establish AI provider access.

- [OpenAI availability](https://developers.openai.com/api/docs/supported-countries)
- [Gemini availability](https://aistudio.google.com/docs/available-regions)
- [Gemini pricing and free-tier data treatment](https://aistudio.google.com/docs/pricing)
- [OpenAI pricing](https://developers.openai.com/api/docs/pricing)
- [Voice pipeline reference](https://developers.openai.com/api/docs/guides/voice-agents)

Earlier chat estimates illustrated assumed usage, not an approved model, measured
accuracy, guaranteed bill, or confirmation of access in either country.
