# Voice assistant

Status, 2026-11-20:
- **Requirements:** confirmed by the owner (D18 amended, D21–D23).
- **Backend, Android connectivity, and the app-wide client on web and Android:** implemented and tested with a scripted model and fake speech.
- **Not yet done:** evaluation with a real model and real speech. Do not call the assistant working until the [evaluation gates](#evaluation-gates) pass.

## Requirements (owner, 2026-11-20)

- **Flow:** the doctor presses and holds the assistant button on any screen, speaks, and releases. The assistant opens the right screen with the fields filled. The doctor reviews, edits, and saves with the normal Save button. The assistant never saves.
- **Coverage:** it knows every feature, and a new feature becomes available as soon as it is registered.
- **Data:** it searches existing data before preparing a draft, for example finding the patient by name before booking.
- **Clarification:** it asks when a request is incomplete or could mean more than one thing.
- **Speech:** recognition runs on the device when an Arabic recognizer is installed. Otherwise the audio goes to the server, where a model that accepts audio directly interprets it.
- **Model:** isolated from application logic and replaceable. Start with free tiers and move to paid ones later.
- **Platforms (owner choice):**
  - The web app on every device, including iPhone, using the server audio path.
  - An Android app.
  - Native iOS waits for macOS build access and an Apple Developer Program account.

## How a request flows

1. **Capture.** The client records the request when the press starts.
   - On Android with an installed on-device Arabic recognizer, it sends text.
   - Otherwise, and always on the web, it sends a 16 kHz mono WAV clip of at most 15 seconds.
2. **Context.** The client posts to `/api/assistant/drafts` (text) or `/api/assistant/drafts/audio` (multipart), with:
   - the screen key;
   - the names of fields that are already filled (never their values);
   - the open patient record, if any;
   - the day being viewed.
3. **Model call.** The server makes one model call. The functions offered are:
   - every registered action;
   - `ask_clarification`, which offers a choice between actions;
   - `cannot_prepare`, which carries a reason.

   The system prompt holds the clinic-local date, a two-week calendar, the screen key, and the field names. No clinic record is sent to the model.
4. **Validation.** The server checks the chosen function against the registry and reads each argument defensively.
   - An unknown function, or more than one function call, gives `UNSUPPORTED`.
   - A malformed value counts as not said.
5. **Resolution.** The action resolves its draft in a read-only transaction, using read-only ports.
   - `PatientMatcher` searches the caller's clinic. Names are matched with spelling variants folded (أ/ا, ة/ه, ى/ي, diacritics); phones by digits, in either digit script.
   - One unique full-name match, or a matching phone, selects the patient.
   - Several matches give choices, plus a new-patient option when booking.
   - No match gives a new-patient draft, or the search screen.
6. **Response.** The result is one of:
   - `DRAFT`: target screen, patient ID, field values, missing fields, and assumed fields;
   - `NEEDS_CLARIFICATION`: choices built by the server;
   - `UNSUPPORTED`: a reason.

   It always includes `heard`, the request as understood, which the client shows to the doctor.
7. **Review.** The client opens the target screen with the suggested fields marked.
   - If the target is the open form, only empty fields are filled, and replacing a value needs confirmation.
   - Picking a choice completes the draft on the device, with no second request.
   - Saving uses the normal manual operation.

A bare hour without a part of day is read as follows. This is a proposed clinic default for the dentists to confirm.
- 1 to 6 means afternoon.
- Other hours are kept.
- The time is marked as assumed.

## What leaves the device

| Path | Sent to our server | Sent by the server to the provider |
| --- | --- | --- |
| On-device recognition | Transcript and screen context | Transcript, screen key, field names, date context |
| Server audio | WAV clip and screen context | Clip, screen key, field names, date context |

- **Never sent to the provider:** patient records, IDs, or search results.
- **Nothing is stored.** Uploads under 2 MB stay in memory.
- **Logs** hold metadata only: mode, function, status, reason, and latency. They never include the transcript, `heard`, or field values. HTTP client debug logging is pinned off.
- **The provider still receives what the doctor said**, including spoken names and numbers. On the free tier, Google may use inputs to improve its products, and human reviewers may read them. **Use fictional data only.**

## Adding a feature

The registry makes coverage grow without central changes:

1. Build and test the manual screen first.
2. Add a value to `AssistantScreen` in Java and in `backend/openapi.yaml`. `ContractTest` fails if they differ.
3. Implement `AssistantAction` as a Spring bean with:
   - a name;
   - an Arabic label;
   - a description with Arabic examples;
   - a JSON Schema for the arguments;
   - the target screen;
   - a read-only `resolve` that uses read-only ports only, never write services.
4. Add the client destination. A Flutter test fails if a target in the contract has no destination.
5. Add evaluation cases for both dialects.

Current actions:

| Action | Target | Resolution |
| --- | --- | --- |
| `open_day` | Today list for a date | Date, default today |
| `find_patients` | Patient search with a query | None |
| `open_patient` | Patient record | Match by name or phone; choices; search when not found |
| `create_patient` | New patient form | Name and phone; notes a similar existing name |
| `edit_patient` | Patient edit form | Match, or the open record; new name or phone |
| `book_arrival` | Booking form | Match, or the open record; date (default: the viewed day); time |

Visits, attachments, statistics, and appointment status join when their screens exist.

## API and limits

The authoritative contract is [openapi.yaml](../backend/openapi.yaml).

- `GET /api/assistant/capabilities` tells the client whether to show the assistant.
- Both POST endpoints need the DOCTOR role and CSRF.

**Limits**

| Limit | Value |
| --- | --- |
| Transcript | 500 characters |
| Audio clip | 15 seconds, 1.5 MiB, 16-bit mono PCM WAV |
| Requests per doctor | 10 per minute, 300 per day |
| Concurrent model calls | 3 |
| Provider timeout | 15 seconds |

A clip under 0.3 seconds returns `NO_SPEECH` without a model call.

**Errors**

| Code | Status | Meaning |
| --- | --- | --- |
| `ASSISTANT_UNAVAILABLE` | 503 | Disabled, busy, out of quota, or unreachable |
| `ASSISTANT_TIMEOUT` | 504 | The model did not answer in time |
| `ASSISTANT_PROVIDER_ERROR` | 502 | The model's answer was unusable |
| `ASSISTANT_RATE_LIMITED` | 429 | Too many requests from this doctor |
| `AUDIO_TOO_LARGE` | 413 | Clip too long or too large |
| `UNSUPPORTED_AUDIO` | 415 | Not 16-bit mono PCM WAV |

Every failure leaves the manual screens usable.

**Configuration.** Environment variables only; never commit a key:
- `ASSISTANT_ENABLED` (default `false`)
- `ASSISTANT_API_KEY`
- `ASSISTANT_BASE_URL` (default: the Gemini OpenAI-compatible endpoint)
- `ASSISTANT_MODEL` (default `gemini-3.5-flash-lite`)
- `ASSISTANT_AUDIO_INPUT`
- `ASSISTANT_TOOL_CHOICE` (default `required`)
- `ASSISTANT_TIMEOUT`

Without a key, the assistant reports itself unavailable.

## Speech capture

- **Android.** The existing native channel uses `createOnDeviceSpeechRecognizer`, which needs Android 12. The client checks for an installed Arabic recognizer first (Android 13+); after a `language` or `unavailable` error it switches to the server path.
  - Google publishes no on-device language list. Its ML Kit documentation lists Arabic only for some Pixel and Gemini Nano devices. Expect the server path on most phones (checked 2026-11-20).
  - The `speech_to_text` plugin is not used on Android, because in on-device mode it can silently fall back to cloud recognition.
- **Web.** The `record` package captures WAV in Chrome, Firefox, and Safari. Browsers allow the microphone only on HTTPS or localhost, so iPhone Safari needs an HTTPS test origin.
- **iOS (deferred).** The [native probe](../experiments/voice-ios/README.md) tests `SFSpeechRecognizer` with on-device recognition. Apple's iOS 26 `SpeechTranscriber` does not support Arabic, despite an earlier listing.

## Provider

**Development** uses the Gemini API free tier through its OpenAI-compatible endpoint. Facts checked 2026-11-20:
- Flash and Flash-Lite models accept audio and support function calling in one request.
- Free-tier limits are shown only in AI Studio.
- The model names come from that check; confirm them in AI Studio before use.

**Regions.** Google's available-regions list includes Iraq but not Syria, and its terms limit both using the API and offering it to listed regions. OpenAI's and Mistral's terms also exclude Syria. Sending requests from an AWS server does not change this. The Syrian pilot clinic keeps the manual path until a legal review or another provider resolves it.

**Before real data:**
- a paid tier that does not train on inputs;
- reviewed data terms and retention;
- an availability check for both pilot countries.

**Cost reference.** Audio is counted at 32 tokens per second, so a 15-second clip is about 480 tokens. At the published Flash-Lite paid audio price this is roughly USD 0.00015 per clip (2026-11-20).

**Swapping providers.**
- Any OpenAI-compatible endpoint works by changing the three environment variables.
- A provider without audio input needs a transcription step; that is not implemented.
- Spring AI is not used: its 1.1 line, like Spring Boot 3.5, left free support on 2026-06-30.

## Evaluation gates

Tests with a scripted model prove the plumbing, isolation, and safety rules only. They do not measure understanding.

**Running the evaluation (manual):**
- Run it from `backend`, with the key set only in your shell:

  ```powershell
  $env:ASSISTANT_EVAL='true'; $env:ASSISTANT_API_KEY='<set in your shell>'; mvn -Pmodel-eval test
  ```

- The fictional cases are in `backend/src/test/resources/assistant-eval/cases.json` (Syrian and Iraqi phrasing).
- Optional recordings go in `.local/assistant-eval/audio/<case id>.wav`; set `ASSISTANT_EVAL_AUDIO_DIR` to that folder. The folder is ignored by Git. Use fictional names and numbers.
- Requests are paced 4.5 seconds apart for free-tier limits.
- The report is written to `backend/target/assistant-eval/report.json`. It holds function accuracy, full-match rate by dialect, and median and p95 latency.

**Before describing the assistant as working:**
1. Record the evaluation result here, with the date and model.
2. Use human Syrian and Iraqi recordings for the audio path.
3. Run a phone test on Android and a browser test on an HTTPS origin.
4. Observe both dentists using fictional cases, counting corrections and comparing time against manual entry.

## Verification record

On 2026-11-20, backend `mvn verify` passed on a disposable MySQL 8.0.46 database. 44 tests ran with no failures or skips:

| Tests | Count |
| --- | --- |
| Assistant integration | 12 |
| Adapter, against a local HTTP stub | 4 |
| WAV parsing | 3 |
| Arabic matching | 2 |
| Contract | 2 |
| Existing backend | 21 |

What the integration tests check:
- table checksums are unchanged after every kind of request;
- matching never crosses clinics;
- shared names produce choices;
- spelling-variant and Arabic-digit matching work;
- limits, error codes, CSRF, and roles are enforced;
- no names, phones, or transcripts appear in model prompts or logs.

No real provider was called, and no speech was processed.

The same day, the Flutter client passed `flutter analyze` and 28 tests. The tests use a fake assistant client and injected speech. They check:
- a voice booking opens a prefilled form, and nothing is saved before Save;
- typed values are kept unless the doctor confirms;
- a same-name choice completes the draft without a second request;
- a late answer after navigation is dropped;
- a short tap toggles listening and cancel sends nothing;
- errors leave the manual path;
- no microphone appears when the assistant is off or in the demo;
- speech-path selection and the on-device channel;
- WAV wrapping;
- the screen enum matches `openapi.yaml`.

Connected web builds compiled. A real microphone, a phone, and a real model were not exercised.

**Local end-to-end check (2026-11-20)**

Setup:
- the backend JAR on a disposable MySQL;
- a local stub OpenAI-compatible provider that returns a fixed answer and understands nothing;
- the connected web build in a desktop browser.

Results:
- A typed request returned a booking draft for the stored patient over real HTTP.
- No booking or patient was created.
- The backend log held only the metadata line.

The check found and fixed two defects:
1. The adapter streamed its request without `Content-Length`, and some compatible servers reject that. It now sends a fixed-length body, and the adapter test asserts it.
2. The microphone's accessibility node merged into the screen's root node, so a screen reader would treat the whole screen as one button. It is now its own 60×60 node, and a widget test checks this.

Messages now float above the microphone. At 390 px, 1100 px, and on the booking form, the microphone covers no button or field.

The browser pane blocks microphones, so recording was not exercised. The permission message appeared as designed.

The Android APK was not built locally: the Gradle download ran at about 80 KB/s. On 2026-11-20 the `android_apk` CI job ([18216437745](https://gitlab.com/muhbackend/clinics/-/jobs/18216437745)) passed `flutter analyze`, the Flutter tests, and a debug APK build, so the new Kotlin channel code and the recording plugin compile. The jobs API ignored the `api_base` input, so that APK is the in-memory demo and has no assistant. A connected APK needs the input entered in the GitLab UI.

## Earlier experiments

- **GitLab CPU jobs** (`whisper_arabic_smoke`, `whisper_my_recording`) ran whisper.cpp on CPU in 2026-11:
  - [Small](https://gitlab.com/muhbackend/clinics/-/jobs/17816228612) took about 20 seconds per clip, including model load, and produced mismatched transcripts.
  - [Turbo](https://gitlab.com/muhbackend/clinics/-/jobs/17821194687) took 92 seconds.
  - Silence produced text.

  This is why the server path uses a hosted audio-capable model. The jobs remain available for comparison.
- **Android demo.** The demo-mode dictation button that filled the name and phone with a local parser is replaced by the app-wide assistant.
