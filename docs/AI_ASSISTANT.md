# Voice drafts

Status: on-device transcription is the current direction. The [native iOS
probe](../experiments/voice-ios/README.md) is ready for Xcode and device testing.
The text draft endpoint and app-wide Flutter integration remain proposed. A
separate Android experiment fills empty name and phone fields in the new-patient
booking form without a server. See [Android device test](../mobile/README.md#android-voice-test).

## Doctor experience

- A floating microphone button belongs to the authenticated app shell, so it
  is available from Today or any work screen. Press and hold to record; show
  recording state. Release to stop and transcribe one short clip on the device.
  Discard captures interrupted by cancellation, navigation, or permission
  prompts. Provide an accessible start/stop alternative.
- Capture the screen/form context when the press starts. Send the final text with
  the screen key, allowed field keys, and optionally flags indicating fields
  that are already filled. Do not send every field value or the patient record.
  Explicit spoken intent can select a different supported screen; context is
  a hint, never authorization or a substitute for what the doctor said.
- From Today: “أريد إنشاء سجل لمريض جديد، اسمه لينا حسن” opens New Patient
  with the name suggested and the phone left blank. From New Patient: “رقم
  الهاتف هو…” suggests a phone on that form without replacing the name.
- Show proposed values in editable fields, identify missing/unclear values,
  and ask for correction when needed. Confirm before replacing an existing
  value, leaving an unsaved form, or applying a response to a changed form.
  Discard stale responses after a newer capture. Keep manual entry available.
- Only the normal Save action invokes the existing write API. No automatic
  save, remote command execution, or voice confirmation is part of this slice.

## Proposed API boundary

`POST /api/voice/drafts` accepts JSON with a transcript and screen context.
It requires a doctor session and CSRF. Proposed request:

```json
{"requestId":"0192d1e0-5f22-4d5f-93d7-332128a7d8d4","transcript":"أنشئ سجلًا لمريض اسمه لينا حسن","screen":"TODAY","fieldKeys":[]}
```

Illustrative response for the Today example:

```json
{
  "requestId": "0192d1e0-5f22-4d5f-93d7-332128a7d8d4",
  "status": "DRAFT",
  "intent": "CREATE_PATIENT",
  "target": "PATIENT_CREATE",
  "fields": {"name": "لينا حسن"},
  "missingFields": ["phone"]
}
```

The UI maps a typed destination to a local route; the backend never emits an
arbitrary URL. Use the existing PatientInput constraints and keep the phone a
string, including leading zeroes. Distinguish absent/uncertain data from a value
the doctor explicitly stated. Separate DRAFT, NEEDS_CLARIFICATION and
UNSUPPORTED from request errors and timeouts. Allowlist actions, fields and result schemas independently of model
output. For supported on-screen forms, apply only to the form instance captured
by the client, after checking that its fields have not changed.

The client owns audio capture and local transcription. Spring Boot validates
the transcript and context and converts them to a typed draft. Start with a
narrow text interpreter for patient creation and same-form field entry.
The voice module must have no write capability to patient, booking or visit
records. Derive authorization from the session, not the supplied context.
Limit capture duration to 15 seconds initially. Bound transcript length,
processing time, and concurrency.
Do not log audio, transcripts, names, phone numbers, or request bodies. Use
synthetic data, discard processing copies on success and failure, and avoid
recording/transcript storage. Before real data use, agree retention and review
any remote provider's handling and availability in both pilot countries.

## Delivery and gates

1. Run the SwiftUI probe on a physical iPhone and verify Arabic recognition
   in airplane mode after any language assets are ready. Record iOS version,
   device, locale, name/phone accuracy, and release-to-text latency.
2. Implement the text draft API locally and update the authoritative OpenAPI
   contract. Test explicit global intent, in-form fill, missing or ambiguous
   values, zero writes on draft requests, and error handling.
3. After the probe passes, connect the iOS adapter to Flutter through a
   platform channel and build app-shell microphone and navigation. Test denied
   permissions, cancellation, interruption, and late draft responses.
4. Observe both dentists with synthetic cases. Measure exact match for name
   and phone, correct action/destination, number of manual corrections, upload
   and inference latency (median and p95), and time compared with manual entry.
   Expand to booking drafts, then visit drafts, only after the first flow is
   useful. Booking uses the existing arrival-only workflow and retry key;
   ambiguity must be resolved before Save.

## Cost and provider decision

The GitLab job `whisper_arabic_smoke` exercises multilingual Whisper Small
Q5 on CPU with generated Arabic speech and silence. It reports the transcript,
literal normalized match, clip length, and elapsed time including model load.
Use human Syrian and Iraqi recordings with fictional details for the dialect
benchmark. The synthetic smoke output measures the execution path.

On 2026-11-06, [GitLab job 17816228612](https://gitlab.com/muhbackend/clinics/-/jobs/17816228612)
completed on commit `b0fd50d` with two CPU threads. The name and phone clips
were 4.954 and 6.508 seconds. Their CLI times were 19.821 and 20.873 seconds,
including model load, and neither transcript matched the reference. The
one-second silence clip produced text. A production candidate needs a
no-speech gate and warm-model timing on human samples before draft integration.

## Manual transcription on GitLab

1. Record one fictional Arabic command, 15 seconds or less and under 5 MB.
   Name the file `clinics-voice-test.m4a`, `clinics-voice-test.mp3`, or
   `clinics-voice-test.wav`, keeping the actual recording extension.
2. Upload it to **Settings → CI/CD → Secure files**. Keep one matching file in
   the project at a time.
3. Create a pipeline for `codex/whisper-smoke` and start the manual job
   `whisper_my_recording`. Select `small` or `turbo` in the job inputs.
   Enter `secure_file_id` to use a recording with a different name, or leave
   it at zero to use the standard filename. Open `voice-result.txt` as a
   Maintainer or Owner. The recording is temporary on the runner. The
   artifact has a configured one-day expiry. GitLab can retain recent
   pipeline artifacts beyond that setting.
4. Remove the uploaded file from Secure files after the test. Use fictional
   names and numbers. Developer and higher project roles can access Secure files.

The manual job checks for very quiet clips before invoking Whisper. This level
check is not full voice activity detection and may accept background noise.
On 2026-11-06, [job 17817466232](https://gitlab.com/muhbackend/clinics/-/jobs/17817466232)
downloaded a synthetic silence fixture from Secure Files and returned the Arabic
quiet-input message as an artifact. The fixture was removed after the run.

In a single 3.41-second human test clip, [Small Q5](https://gitlab.com/muhbackend/clinics/-/jobs/17821198869)
misspelled the fictional name and [Turbo Q5](https://gitlab.com/muhbackend/clinics/-/jobs/17821194687)
matched it. Neither matched the entire reference verbatim. Turbo took 92.19
seconds on the CPU runner, including model load. Small's timing line could not
be retrieved. Repeat on more speakers and measure warm latency before setting a
default for the app.

Local prototype: no paid API subscription or per-minute inference bill on
existing hardware. The model/binary download, CPU/RAM, electricity and any
hosted compute still have costs or constraints. AWS credits do not establish
that a production voice workload is free.

Managed option: swap the speech adapter first if it measurably improves the
experience. Keep intent extraction local if it works well. Estimate monthly
audio minutes as doctors × clips per day × active days × mean clip seconds / 60.
Example: 2 × 20 × 22 × 8 / 60 ≈ 117 minutes/month. Multiply by the provider's
actual rate and add any minimums, request rounding, text inference and hosting.
No rate or provider has been selected. Verify live rates, account and regional
eligibility, and clinical data terms before moving beyond synthetic clips.

References checked on 2026-11-06:
- [whisper.cpp: CPU inference, model sizes and quantization](https://github.com/ggml-org/whisper.cpp)
- [whisper.cpp model files and download sizes](https://huggingface.co/ggerganov/whisper.cpp/tree/main)
- [WebKit: MediaRecorder and format detection](https://webkit.org/blog/11353/mediarecorder-api/)
