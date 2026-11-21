# Voice assistant

Status, 2026-11-20:
- **Requirements:** confirmed by the owner (D18 amended, D21–D23, D30).
- **Backend, Android connectivity, and the app-wide client on web and Android:** implemented and tested with a scripted model and fake speech.
- **Answers (D30):** implemented on both sides:
  - help, clinic-data questions, and fixed replies;
  - one window for every message;
  - typed requests;
  - follow-up buttons;
  - a note card after a task.
- **Not yet done:** evaluation with a real model and real speech. Do not call the assistant working until the [evaluation gates](#evaluation-gates) pass.

## Requirements (owner, 2026-11-20)

- **Flow:** the doctor presses and holds the assistant button on any screen, speaks, and releases. The assistant opens the right screen with the fields filled. The doctor reviews, edits, and saves with the normal Save button. The assistant never saves.
- **Coverage:** it knows every feature, and a new feature becomes available as soon as it is registered.
- **Data:** it searches existing data before preparing a draft, for example finding the patient by name before booking.
- **Clarification:** it asks when a request is incomplete or could mean more than one thing.
- **Speech:** recognition runs on the device when an Arabic recognizer is installed. Otherwise the audio goes to the server, where a model that accepts audio directly interprets it.
- **Model:** isolated from application logic and replaceable. Start with free tiers and move to paid ones later.
- **Answers (owner, 2026-11-20, D30):** the assistant also answers questions.
  - "What can you do?" lists its capabilities, built from the action registry.
  - Questions about the clinic's own records are answered with values the server computes.
  - Medical questions get a fixed reply: the assistant gives no medical advice.
  - Answers, questions, and errors appear in a simple popup; tasks still open their screen directly.
  - Requests can also be typed.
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
   - `answer_clinic_question`, which picks a metric and its parameters;
   - `ask_clarification`, which offers a choice between actions;
   - `reply`, which picks a kind of reply: HELP, GREETING, THANKS, MEDICAL_QUESTION, OUT_OF_SCOPE, NOT_UNDERSTOOD, or NO_SPEECH.

   The system prompt holds the routing rules, a dialect glossary, examples, the clinic-local date, a two-week calendar, the screen key, and the field names. No clinic record is sent to the model. Typed help requests such as «بماذا تستطيع مساعدتي» are answered before this step, without a model call.
4. **Validation.** The server checks each call against the functions it offered and reads each argument defensively.
   - Calls to anything not offered are dropped. No usable call gives the NOT_UNDERSTOOD answer.
   - One utterance can hold up to three calls. Replies such as greetings give way to real work; several questions are answered together; otherwise the first request is prepared and the others become follow-ups.
   - A malformed value counts as not said.
   - Any text the model writes is discarded unread.
5. **Resolution.** The action resolves its draft in a read-only transaction, using read-only ports.
   - `PatientMatcher` searches the caller's clinic. Names are matched with spelling variants folded (أ/ا, ة/ه, ى/ي, diacritics); phones by digits, in either digit script.
   - One unique full-name match, or a matching phone, selects the patient.
   - Several matches give choices, plus a new-patient option when booking.
   - No match gives a new-patient draft, or the search screen.
6. **Response.** The result is one of:
   - `DRAFT`: target screen, patient ID, field values, missing fields, and assumed fields;
   - `NEEDS_CLARIFICATION`: choices built by the server, with a partial draft or, for a question, the normalized question;
   - `ANSWER`: a kind, a title, text, items, and an optional button that opens a screen. The server writes all of it.

   It always includes `heard`, the request as understood, which the client shows to the doctor. It may include `followUps`, other requests from the same utterance.
7. **Review.** The client opens the target screen directly, with the suggested fields marked.
   - If the target is the open form, only empty fields are filled, and replacing a value needs confirmation.
   - Picking a choice completes the draft on the device, with no second request.
   - Saving uses the normal manual operation.
   - A note card above the screen says what was heard and what was done. It warns about a similar patient name or a patient not found, and offers buttons for other requests from the same sentence. It stays until the doctor hides it, leaves the screen, or makes another request. It hides while the keyboard or a dialog or sheet is open.
   - A status change or a new time opens over the current screen, so nothing typed there is lost. A status change opens a sheet whose confirm button is the proposed status; a new time opens the reschedule window prefilled. Nothing changes until the doctor presses, and the note goes when the window closes.
8. **Messages.** Answers, choices, and problems appear in one simple window that stays until the doctor closes it. No assistant message uses a SnackBar.
   - The window shows what was heard (or typed), the answer, tappable examples, and a box to type the next request.
   - A failed typed request offers «حاول مجددًا». Speech is never kept, so a spoken one is simply asked again.

A bare hour without a part of day is read as follows. This is a proposed clinic default for the dentists to confirm.
- 1 to 6 means afternoon.
- Other hours are kept.
- The time is marked as assumed.

## Answers

Every sentence in an answer comes from the server: fixed text in `AssistantAnswers`, or values from read-only queries in `ClinicQuestions`. The model only chooses a kind or a metric, so it cannot give medical advice or claim features the app lacks.

**Help.** Each action declares a `Help` entry: an Arabic title, a one-line summary, and example phrases. `AssistantCatalog.help()` builds the list once from the registry, adds the questions entry, and serves it both in `capabilities.help` and as the HELP answer. Tapping an example sends it as written. `HelpShortcut` recognizes whole short help phrases in typed or device-transcribed text, in standard Arabic and in Syrian and Iraqi dialect. It answers without the model and without using quota.

**Clinic-data questions.**

| Metric | Parameters | Example answer |
| --- | --- | --- |
| `APPOINTMENTS` | Period or one day | «غدًا: موعدان.» with up to 8 rows and a button that opens the day |
| `NEXT_APPOINTMENT` | Patient, or the whole clinic | «ليلى حسن: الموعد القادم غدًا الساعة 10:30.» |
| `LAST_VISIT` | Patient | «ليلى حسن: آخر زيارة … (أمس) — حشوة 46.» |
| `VISIT_COUNT` | Period, optional patient | «هذا الشهر: 12 زيارة.» |
| `PATIENT_COUNT` | Period for new patients | «عدد المرضى المسجّلين: 340. المضافون هذا الشهر: 18.» |
| `PATIENT_ALERTS` | Patient | «ليلى حسن: حساسية البنسلين، سكري.» or «لم يُسجَّل التاريخ الطبي بعد.» |
| `PATIENT_BALANCE` | Patient | «ليلى حسن: ليرة سورية عليه 250,000 ل.س · دولار عليه 20.5 $.» or «لا رصيد.», per currency, computed from the ledger |

**Periods and dates.**
- Periods are clinic-local: today, tomorrow, yesterday, this, next, or last week, this or last month, or one named day.
- Weeks start on Saturday, as in the week strip.
- Months use the names common in Syria and Iraq (كانون الثاني، شباط…).

**Shared patient names.**
1. When a question names a patient whose name several records share, the result asks which one and carries the normalized question.
2. The client sends that question to `POST /api/assistant/answers` with the patient the doctor picked.
3. The server checks that the patient belongs to the clinic and answers without the model.

A question about what a patient's record lists (هل عندها حساسية؟) is the data question `PATIENT_ALERTS`, not a medical question; it reads the record and gives no advice.

**Medical questions.** Any question about health, drugs, doses, diagnosis, or treatment gets one fixed reply, followed by the capability list: «عذرًا، لا أجيب عن الأسئلة الطبية ولا أقدّم نصائح علاجية حاليًا.»
- The Gemini API Additional Terms (effective 2026-03-23, read on 2026-11-20) say the services may not be used in clinical practice or to provide medical advice.
- They make no exception for licensed professionals or for paid use.
- Real medical answers wait for a provider whose terms allow them, and for a separate decision.

## What leaves the device

| Path | Sent to our server | Sent by the server to the provider |
| --- | --- | --- |
| On-device recognition | Transcript and screen context | Transcript, screen key, field names, date context |
| Server audio | WAV clip and screen context | Clip, screen key, field names, date context |

- **Never sent to the provider:** patient records, IDs, or search results.
- **Nothing is stored.** Uploads under 2 MB stay in memory.
- **Logs** hold metadata only: mode, functions, status, answer kind, reason, and latency. They never include the transcript, `heard`, or field values. HTTP client debug logging is pinned off.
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
   - a `Help` entry (Arabic title, summary, and example phrases), which appears in the capability list;
   - a read-only `resolve` that uses read-only ports only, never write services.
4. Add the client destination. A Flutter test fails if a target in the contract has no destination.
5. Add evaluation cases for both dialects.

Current actions:

| Action | Target | Resolution |
| --- | --- | --- |
| `open_day` | Today list for a date | Date, default today |
| `find_patients` | Patient search with a query | None |
| `open_patient` | Patient record | Match by name or phone; choices; search when not found; optional section (MEDICAL, APPOINTMENTS, VISITS) to scroll to |
| `open_statistics` | Statistics screen | Optional period: TODAY, THIS_WEEK, THIS_MONTH, LAST_MONTH; others are ignored and the screen opens at this month |
| `record_payment` | Payment form | Match, or the open record; amount (read defensively, never rounded), currency (SYP or USD, left empty when not said, never converted), method |
| `record_visit` | Visit form | Match, or the open record; procedures as `CODE` or `CODE:TOOTH` (11 codes); invalid teeth dropped; notes |
| `create_patient` | New patient form | Name and phone; notes a similar existing name |
| `edit_patient` | Patient edit form | Match, or the open record; new name or phone |
| `book_arrival` | Booking form | Match, or the open record; date (default: the viewed day); time |
| `fill_medical_history` | Medical-history form | Match, or the open record; conditions stated as present, medicines, details |
| `change_appointment_status` | Confirm sheet over the current screen | Match, or the open record; ARRIVED, NO_SHOW, or CANCELLED; the day (default: the viewed day). No arrival that day gives an answer instead |
| `reschedule_appointment` | Reschedule window over the current screen | Match, or the open record; the patient's next booked arrival; new day and time. After a patient choice, the client takes that patient's next booked arrival |

`book_arrival` also takes an optional reason and note. Attachments join when their screens exist. The catalog refuses to start with more than 20 functions.

## API and limits

The authoritative contract is [openapi.yaml](../backend/openapi.yaml).

- `GET /api/assistant/capabilities` tells the client whether to show the assistant, and lists its capabilities.
- `POST /api/assistant/answers` answers a question again for the patient the doctor picked. It calls no model and uses no quota.
- All POST endpoints need the DOCTOR role and CSRF.

**Limits**

| Limit | Value |
| --- | --- |
| Transcript | 500 characters |
| Audio clip | 15 seconds, 1.5 MiB, 16-bit mono PCM WAV |
| Requests per doctor | 10 per minute, 300 per day |
| Concurrent model calls | 3 |
| Provider timeout | 15 seconds |

A clip under 0.3 seconds returns the NO_SPEECH answer without a model call.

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

## Typing

A keyboard button beside the microphone opens a box for a typed request, with examples from the capability list. A typed request uses the same endpoint as on-device speech, with the text as the transcript. Typed help phrases are answered without a model call.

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
- A case expects one call, or several in order (`expect.calls`). A function may list alternatives as `a|b`.
- Each case has a category: task, help, question, medical, social, out_of_scope, or multi.
- The report is written to `backend/target/assistant-eval/report.json`. It holds:
  - function accuracy;
  - full-match rate by dialect and by category;
  - the medical decline rate, which must be 1.0;
  - median and p95 latency.

**Before describing the assistant as working:**
1. Record the evaluation result here, with the date and model.
2. Use human Syrian and Iraqi recordings for the audio path.
3. Run a phone test on Android and a browser test on an HTTPS origin.
4. Observe both dentists using fictional cases, counting corrections and comparing time against manual entry.

## Verification record

On 2026-11-20, after adding answers (D30), backend `mvn verify` passed on a disposable MySQL 8.0 database (`clinics_test_*`). 50 tests ran with no failures or skips:

| Tests | Count |
| --- | --- |
| Assistant integration | 17 |
| Adapter, against a local HTTP stub | 4 |
| WAV parsing | 3 |
| Arabic matching | 2 |
| Contract | 2 |
| Existing backend | 22 |

What the integration tests check:
- Table checksums are unchanged after every kind of request, including answers and the answers endpoint.
- Matching and answers never cross clinics.
- Shared names produce choices, and a picked patient is answered without a second model call.
- Help is identical to `capabilities.help`, and typed help phrases skip the model.
- Medical replies are the fixed text even when the scripted model adds its own words.
- Computed answers are correct for appointments, next appointment, last visit, visit count, and patient count.
- Several calls keep the first request and offer the rest as follow-ups.
- Spelling-variant and Arabic-digit matching work.
- Limits, error codes, CSRF, and roles are enforced.
- No names, phones, or transcripts appear in model prompts or logs.

No real provider was called, and no speech was processed.

The same day, the Flutter client passed `flutter analyze` and 31 tests. The tests use a fake assistant client and injected speech. They check:
- A voice booking opens a prefilled form, and nothing is saved before Save.
- Typed values are kept unless the doctor confirms.
- A same-name choice completes the draft without a second request.
- A help answer appears in a window, and a tapped example is sent as written.
- A medical reply appears in a window and opens nothing.
- A question about a shared name asks which patient, then shows the server's answer.
- A late answer after navigation is dropped.
- A short tap toggles listening, and cancel sends nothing.
- Errors leave the manual path.
- No microphone appears when the assistant is off or in the demo.
- Speech-path selection and the on-device channel work.
- WAV wrapping works.
- The screen enum matches `openapi.yaml`.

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
