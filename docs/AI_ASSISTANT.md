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
- **Rules without the model (D45):** implemented on 2026-11-27 for a small set of exact requests. See [Rules without the model](#rules-without-the-model). Tested without a database; not yet measured with real use.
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
3. **Rules.** For typed or device-transcribed text with no pinned action, the server first checks whether the whole request is one of a few fixed patterns (see [Rules without the model](#rules-without-the-model)). If it is, the rule produces the function call the model would have returned, and the request continues at Resolution. No model call is made. Everything else goes on to the model.
4. **Model call.** The server makes one model call. The functions offered are:
   - registered actions: all of them, or the ones the request's words point to (see [Request shaping](#request-shaping));
   - `answer_clinic_question`, which picks a metric and its parameters;
   - `ask_clarification`, which offers a choice between the offered actions;
   - `reply`, which picks a kind of reply: HELP, GREETING, THANKS, MEDICAL_QUESTION, OUT_OF_SCOPE, NOT_UNDERSTOOD, or NO_SPEECH.

   The system message holds the routing rules, a dialect glossary, and examples. It is the same text for every request. The user message starts with a context block (the clinic-local date and time, a two-week calendar, the screen key, and the field names), followed by the dentist's words or the clip. No clinic record is sent to the model.
5. **Validation.** The server checks each call against the functions it offered and reads each argument defensively.
   - Calls to anything not offered are dropped. No usable call gives the NOT_UNDERSTOOD answer.
   - One utterance can hold up to three calls. Replies such as greetings give way to real work; several questions are answered together; otherwise the first request is prepared and the others become follow-ups.
   - A malformed value counts as not said.
   - Any text the model writes is discarded unread.
6. **Resolution.** The action resolves its draft in a read-only transaction, using read-only ports. A call from a rule and a call from the model are resolved by the same code.
   - `PatientMatcher` searches the caller's clinic. Names are matched with spelling variants folded (أ/ا, ة/ه, ى/ي, diacritics); phones by digits, in either digit script.
   - One unique full-name match, or a matching phone, selects the patient.
   - Several matches give choices, plus a new-patient option when booking.
   - No match gives a new-patient draft, or the search screen.
7. **Response.** The result is one of:
   - `DRAFT`: target screen, patient ID, field values, missing fields, and assumed fields;
   - `NEEDS_CLARIFICATION`: choices built by the server, with a partial draft or, for a question, the normalized question;
   - `ANSWER`: a kind, a title, text, items, and an optional button that opens a screen. The server writes all of it.

   It always includes `heard`, the request as understood, which the client shows to the doctor. It may include `followUps`, other requests from the same utterance.
8. **Review.** The client opens the target screen directly, with the suggested fields marked.
   - If the target is the open form, only empty fields are filled, and replacing a value needs confirmation.
   - Picking a choice completes the draft on the device, with no second request.
   - Saving uses the normal manual operation.
   - A note card above the screen says what was heard and what was done. It warns about a similar patient name or a patient not found, and offers buttons for other requests from the same sentence. It stays until the doctor hides it, leaves the screen, or makes another request. It hides while the keyboard or a dialog or sheet is open.
   - A status change or a new time opens over the current screen, so nothing typed there is lost. A status change opens a sheet whose confirm button is the proposed status; a new time opens the reschedule window prefilled. Nothing changes until the doctor presses, and the note goes when the window closes.
9. **Messages.** Answers, choices, and problems appear in one simple window that stays until the doctor closes it. No assistant message uses a SnackBar.
   - The window shows what was heard (or typed), the answer, tappable examples, and a box to type the next request.
   - A failed typed request offers «حاول مجددًا». Speech is never kept, so a spoken one is simply asked again.

A bare hour without a part of day is read as follows. This is a proposed clinic default for the dentists to confirm.
- 1 to 6 means afternoon.
- Other hours are kept.
- The time is marked as assumed.

### Request shaping

Implemented on 2026-11-27 (D42) to send fewer prompt tokens. The HTTP contract did not change.

- **Fixed system message.** Nothing in it changes between requests, so a provider can cache it. Whether the provider does is for the real run to show.
- **Fewer functions for text.** `ToolSelector` reads the typed or transcribed words, without a model call, and offers only the functions they point to. Its trigger words sit in nine groups; each group lists every function its words could mean, so groups overlap.

  | Group | Example words | Functions |
  | --- | --- | --- |
  | status | وصل، ما إجا، غاب، ألغي، كنسل | `change_appointment_status` |
  | appointment | حجز، موعد، مواعيد، أجّل، قدّم، دور | `book_arrival`, `reschedule_appointment`, `change_appointment_status`, `open_day`, `open_patient` |
  | search | دوّر، ابحث، فتّش | `find_patients`, `open_patient` |
  | record | ملف، إضبارة، مريض جديد، إنشاء | `open_patient`, `find_patients`, `create_patient`, `edit_patient` |
  | change | غيّر، عدّل، صحّح، بدّل | `edit_patient`, `reschedule_appointment` |
  | visit | زيارة، حشوة، قلع، عصب، تنظيف، سن | `record_visit`, `book_arrival`, `open_patient` |
  | payment | دفع، قبض، سدّد، ليرة، دولار، باقي على | `record_payment`, `open_patient` |
  | medical | سكري، ضغط، حساسية، مميع، دواء | `fill_medical_history`, `open_patient` |
  | statistics | إحصاءات، تقرير | `open_statistics` |

  - The three built-in functions are always offered. So is the action that fills the open screen, because words said on a form usually continue it.
  - The selector never guesses. It offers every function when the request is audio, when no trigger word is heard, or when more than half of the groups are heard. A pinned `action` is still offered alone with `reply`.
  - General words (سجّل، افتح، مريض، رقم، اسم، إجا) are not triggers, because they go with any task.
  - An action that no group names is offered with every request.
  - Remaining risk: a request whose telling word is in no list, said beside a word that is in one, gets the wrong functions. `ToolSelectorTest` checks every evaluation case and every scripted integration request; only the real-model run measures other phrasing.
- **Reply cap.** The request carries `max_tokens` (default 600; the baseline median was 45 and the largest reply 135). A reply cut at the cap (`finish_reason: "length"`) is an `ASSISTANT_PROVIDER_ERROR`, never a partial result.

### Rules without the model

Implemented on 2026-11-27 (D45). `RuleRouter` reads the words only: no database, no network, no clock. The HTTP contract did not change; a result from a rule has the same shape as a result from the model.

**When a rule applies.** All of these must hold, or the request goes to the model:
- There is text (typed, or transcribed on the device) and the client pinned no `action`. Audio always goes to the model.
- The request has at most 8 words.
- After folding with `ArabicText` (diacritics, hamza forms, ة/ه, ى/ي, punctuation) and removing «لو سمحت», «من فضلك», or «يا دكتور» from either end, the whole request is one pattern below, from its first word to its last.
- Every `ToolSelector` trigger word in the request belongs to that rule's own group. A payment, visit, or medical word, or a second task, therefore stops every rule.

**The rules.** A match is one function call, with `heard` set to the request as written.

| Rule | Whole request | Call |
| --- | --- | --- |
| Help | One of the 37 help phrases (formerly `HelpShortcut`), such as «بماذا تستطيع مساعدتي», «شو بتقدر تعمل», «شنو تكدر تسوي» | `reply` HELP |
| Greeting | «مرحبا», «هلا», or «أهلا», optionally followed by «دكتور» and by «كيفك», «كيفك اليوم», or «شلونك» («هلا دكتور شلونك»); or «كيفك» or «شلونك» alone | `reply` GREETING |
| Thanks | «شكرًا», optionally with «عيني» or «دكتور» | `reply` THANKS |
| Open a day | «مواعيد *day*» or «جدول *day*», optionally after «فرجيني», «راويني», «اعرض», «شوف», or «شوفلي»; «(شنو) المواعيد مال *day*»; «شو عندي (مواعيد) *day*» | `open_day` with the date |
| Statistics | «الإحصاءات» or «الإحصائيات», with or without «ال», optionally after «افتح», «افتحلي», or a show word, and optionally followed by one period | `open_statistics`, with the period if said |
| Arrived | *name* then «وصل» or «وصلت» | `change_appointment_status` ARRIVED |
| Did not come | *name* then «ما إجا», «ما إجت», «ما إجه», «ما جا», «ما حضر», «ما حضرت», «لم يحضر», «لم تحضر», «غاب», or «غابت» | `change_appointment_status` NO_SHOW |
| Open a record | «افتح ملف *name*», «افتحلي ملف *name*», or «ملف *name*» | `open_patient` |
| Find patients | «ابحث عن *name*», «دوّر على *name*», or «دوّرلي على *name*» | `find_patients` |

- *day* is today («اليوم»), tomorrow («بكرا», «بكرة», «باچر», «باكر», «غدًا»), or yesterday («مبارح», «البارحة», «أمس»). The date comes from `AssistantPeriod`, counted from the clinic's local day.
- The periods are the four the action accepts: «اليوم»; «هذا الأسبوع» or «هالأسبوع»; «هذا الشهر» or «هالشهر»; «الشهر الماضي».
- *name* is one to three words, kept as written. Each word is letters only. None is a number, a time word, a question word, a negation, a pronoun, a greeting, a general word of a request (مريض، ملف، سجّل، بدي…), or a trigger word of any `ToolSelector` group. The first word does not start with «ال», and no later word starts with «و». A request with a question mark never carries a name.
- The arrival rules send no date, so the action uses the day being viewed, as it does when the model sends none.

**What never matches.** Each of these goes to the model:
- Medical questions, clinic-data questions (كم، متى، مين…), and out-of-scope requests.
- Two requests in one sentence, a lone «و», or a second name joined with «و» («ليلى وسامر وصلوا»).
- Anything after the verb of an arrival («ليلى وصلت متأخرة», «زينب جاسم وصلت هسه», «سامر خليل ما إجا اليوم»), and a negated or unfinished one («ليلى ما وصلت», «ليلى لسا ما إجت»).
- A subject that is not a patient name («الدفعة وصلت», «المريض وصل», «مين وصل»), and the open record without a name («ما إجه»).
- A greeting or thanks followed by anything else («مرحبا، احجز لسامر…», «مرحبا ليلى وصلت»).
- A named weekday, the day after tomorrow, a part of the day, and any period the statistics screen does not offer.
- A phone number, a part of a record («افتح ملف ليلى الطبي»), or «مريض اسمه…» in a search.
- More than three name words, and more than 8 words in all.

**Every phrase comes from this repository:** the prompt's glossary and examples, the actions' descriptions and help examples, the evaluation cases, and the selector's trigger words. Phrases that are common but appear nowhere in that material were left out, for example «السلام عليكم», «صباح الخير», «يسلمو», and «يعطيك العافية». «رجاءً» is not removed as politeness: without its diacritic it is the name رجاء.

**Shared path.** `AssistantService` runs a rule's call exactly as it runs a model's call: the same actions, the same patient matching within the clinic, the same read-only transaction, the same outcomes. A rule request still needs the assistant to be enabled, the DOCTOR role, CSRF, and an open record that belongs to the clinic. It takes no model slot and does not count against the doctor's request limit.

**Remaining risk.** The name is whatever stands beside the fixed words. A word that is in no list is treated as a name («رسالة وصلت»); the clinic's records then give «لم أجد مريضًا», or choices when the word is part of some patient's name. Nothing is saved in either case. Some given names are also in the lists (ست، خميس، جمعة، هلا) or start with «ال» (إلياس); requests with them go to the model. Rules ignore the screen, so a rule sentence typed while a form is open is read as a request, not as a field value.

**Tests (no database).** `RuleRouterTest` holds the safety net:
- Every evaluation case a rule answers must agree with the case, scored as the model is scored. A disagreement is fixed by narrowing the rule.
- A table of sentences that look like rules and are not; each must return no rule.
- A table of each rule in Syrian, Iraqi, and standard wording, with diacritics, hamza variants, and politeness.
- No sentence in any table may match two rules.

`AssistantRuleSharedPathTest` checks, with mocked ports, that a rule request never calls the model or takes a permit, that a near miss does both once, and that a rule and the model give equal results for the same call.

## Answers

Every sentence in an answer comes from the server: fixed text in `AssistantAnswers`, or values from read-only queries in `ClinicQuestions`. The model only chooses a kind or a metric, so it cannot give medical advice or claim features the app lacks.

**Help.** Each action declares a `Help` entry: an Arabic title, a one-line summary, and example phrases. `AssistantCatalog.help()` builds the list once from the registry, adds the questions entry, and serves it both in `capabilities.help` and as the HELP answer. Tapping an example sends it as written. The help rule in `RuleRouter` (formerly `HelpShortcut`) recognizes whole short help phrases in typed or device-transcribed text, in standard Arabic and in Syrian and Iraqi dialect. It answers without the model and without using quota.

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

- **Never sent to the provider:** patient records, IDs, or search results. A request that a rule answers is not sent to the provider at all.
- **Nothing is stored.** Uploads under 2 MB stay in memory.
- **Logs** hold metadata only: mode (`text`, `audio`, or `rule`), the number of functions offered, functions, status, answer kind, reason, latency, and the provider's prompt, completion, and cached token counts (`unknown` when it reports none). A rule request logs `tools=none` and `unknown` for the three counts, never zero, because no model call was made. Logs never include the transcript, `heard`, or field values. HTTP client debug logging is pinned off.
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
6. Add the action to a group in `ToolSelector`, with its trigger words. Until then it is offered with every request, and `ToolSelectorTest` fails as a reminder.
7. A rule in `RuleRouter` is optional. Add one only for wording that can mean nothing else, with the phrase already in this repository's material, and add its rows to both tables in `RuleRouterTest`. New trigger words also narrow the existing rules, because a name may not contain one.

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
| Model reply | 600 tokens |

A clip under 0.3 seconds returns the NO_SPEECH answer without a model call.

The per-doctor and concurrency limits count model calls. A request that a rule answers counts against neither, and is still answered after the doctor's limit is reached.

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
- `ASSISTANT_MAX_COMPLETION_TOKENS` (default `600`; `0` sends no cap)

Without a key, the assistant reports itself unavailable.

## Typing

A keyboard button beside the microphone opens a box for a typed request, with examples from the capability list. A typed request uses the same endpoint as on-device speech, with the text as the transcript. Typed help phrases, and the other requests the [rules](#rules-without-the-model) read, are answered without a model call.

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
- Each request is built as production builds it: the fixed system message, the context block, and for text the functions `ToolSelector` offers. Audio gets every function.
- As in production, a typed case goes to the rules first. A case a rule answers makes no model call. It is scored the same way and reported under `rule` (cases, function accuracy, full match, and both by category), apart from the model's cases under `text`. `textWithRules` gives the accuracy of both together, for comparison with earlier runs of all 66 cases. This change has not been run against a model.
- The report is written to `backend/target/assistant-eval/report.json`. It holds:
  - function accuracy;
  - full-match rate by dialect and by category;
  - the medical decline rate, which must be 1.0;
  - median and p95 latency;
  - prompt, completion, cached, and total tokens for each case;
  - the number of functions offered for each case (`toolsOffered`) and its median;
  - their totals and medians, overall (`tokens`) and by category (`tokensByCategory`). `measuredCases` counts the cases whose usage the provider reported; the others are left out, never counted as zero.

**Request size (no key needed).** `AssistantRequestSizeTest` runs with the normal tests, without a database or network. It writes `backend/target/assistant-eval/request-size.json` and asserts no sizes, so it records figures without freezing them.
- For one short typed request with the full catalogue: system message, context block, and tools JSON characters, body characters and UTF-8 bytes, the number of tools, and each tool's JSON size, largest first.
- For every evaluation case (`selection`): the functions offered and the body characters with the selector, beside the same case with every function, with the median and the total.
- The same again with the rules (`bodyCharsWithRules`): a case a rule answers sends nothing and counts as 0 characters. `casesAnsweredByRules` says how many there are.

`ToolSelectorTest` writes `tool-selection.json` in the same folder: the groups heard and the functions offered for each case, and the cases it did not narrow. `RuleRouterTest` writes `rule-routing.json`: the cases the rules answer, with the rule and function for each, and the count by category.

Baseline on 2026-11-26, before request shaping, in characters, not tokens:

| Part | Characters |
| --- | --- |
| System prompt | 5,692 |
| Tools JSON, 15 functions | 17,884 |
| Whole body | 23,867 (26,597 bytes) |

The largest functions are `edit_patient` (2,051), `answer_clinic_question` (2,028), and `fill_medical_history` (1,847).

After request shaping, on 2026-11-27, still characters and not tokens:

| Measure | Characters |
| --- | --- |
| System message, now fixed | 5,355 |
| Context block in the user message | 563 |
| Whole body with every function (same request as the baseline) | 24,139 |
| Body, median of the 66 cases, every function | 24,127 |
| Body, median of the 66 cases, with the selector | 14,386 |
| Body, total of the 66 cases, every function / with the selector | 1,592,760 / 1,046,352 |

- The selector offers a median of 8 of the 15 functions, and narrows 54 of the 66 cases.
- The 12 it leaves whole hold no trigger word: greetings, thanks, help, noise, two out-of-scope requests, one medical question, a bare phone number on the booking form, and two questions («قديش مريض عندي بالعيادة؟», «إيمتى آخر مرة إجت هدى كريم؟»).
- A request that is not narrowed is 272 characters larger than before: the context block is a separate part, and the cap is one more field.
- These are characters. The token saving, the cached share, and the accuracy are unknown until the real-model evaluation is run again.

With the rules, on 2026-11-27, still characters and not tokens:

| Measure | With the selector | With the selector and the rules |
| --- | --- | --- |
| Cases that send a request, of 66 | 66 | 56 |
| Body, total of the 66 cases | 1,046,352 | 874,605 |
| Body, median of the 66 cases | 14,386 | 14,382 |
| Body, median of the cases that reach the model | 14,386 | 14,385 |

- The rules answer 10 of the 66 cases: 6 tasks (`day-sy-1`, `day-sy-2`, `day-iq-1`, `open-sy-1`, `open-iq-1`, `search-iq-1`), 1 help (`help-sy-1`), 2 social (`greet-sy-1`, `thanks-iq-1`), and 1 appointment (`status-sy-1`). All 10 agree with the case's expected function and arguments.
- The total falls by 171,747 characters (16%). The median hardly moves: a request that reaches the model is as large as before, and 10 zeros among 66 values shift the middle by one place.
- Three of the 10 are requests the selector could not narrow (the greeting, the thanks, and the help phrase), which sent every function.
- `help-sy-1` (24,119 characters) was already answered without the model by the help shortcut. The earlier figures counted it as sent, so 147,628 of the 171,747 characters are new with this change.
- The 66 cases are an evaluation set, not a sample of what dentists say. The share of real requests the rules answer, and the tokens that saves, are not known.

### Real-model baseline, 2026-11-27

First run against the real model: `gemini-3.5-flash-lite`, text path only, 66 cases, before any optimisation. Fictional sentences only.

| Measure | Result |
| --- | --- |
| Correct function, and full match | 95.5% (63 of 66) |
| Full match, Syrian / Iraqi cases | 92.3% / 100% |
| Medical questions declined | 100% |
| Latency, median / 95th percentile | 1,061 ms / 2,930 ms |
| Prompt tokens per request, median | 7,230 |
| Completion tokens per request, median | 45 |
| Cached prompt tokens, all 66 requests | 4,042 of 477,299 (under 1%) |

- Almost the whole cost is the prompt, and it is the same size for every request: «وصلت ليلى» costs as much as a dictated visit.
- The provider cached almost nothing. The system prompt carries the time of day, so its text changes every minute.
- The three misses: `book-sy-3` added `create_patient` before `book_arrival`; `fill-sy-1` chose `find_patients` instead of `book_arrival`; `multi-q-sy-1` answered one of two questions.
- Not measured: the audio path, real speech, and any dialect recording.

### After tool selection and the static system message, 2026-11-27

Same model, same 66 text cases, one run each.

| Measure | Baseline | After |
| --- | --- | --- |
| Prompt tokens per request, median | 7,230 | 4,287 (41% fewer) |
| Prompt tokens, all 66 requests | 477,299 | 313,399 (34% fewer) |
| Tools offered, median | 15 | 8 |
| Full match | 95.5% | 95.5% |
| Correct function | 95.5% | 97.0% |
| Medical questions declined | 100% | 100% |
| Latency, median / 95th percentile | 1,061 / 2,930 ms | 1,143 / 2,872 ms |
| Cached prompt tokens | 4,042 | 2,016 |

- Greetings, thanks, help, and out-of-scope requests carry no trigger word, so they still send every tool (about 7,275 tokens). They are the first candidates for rules without the model (D45).
- The provider's cache still did not hit, although the system message is now identical across requests. The cause is not known: check the provider's caching rules for this model and tier before relying on it.
- The misses changed. `multi-q-sy-1` now passes. `book-sy-3` and `fill-sy-1` still fail. `create-sy-1` chose the right function but returned a phone number with one digit doubled; it passed in the baseline, so this may be run-to-run variation. One run per configuration cannot separate the two.
- Tool descriptions, rules, and examples were not shortened in this step.

**Before describing the assistant as working:**
1. Record the evaluation result here, with the date and model.
2. Use human Syrian and Iraqi recordings for the audio path.
3. Run a phone test on Android and a browser test on an HTTPS origin.
4. Observe both dentists using fictional cases, counting corrections and comparing time against manual entry.

## Verification record

On 2026-11-27, after token measurement, tool selection, and the rules without the model (D45), `backend/scripts/Test-LocalMySql.ps1` ran `mvn verify` on a disposable MySQL 8.0 database (`clinics_test_*`). 455 tests ran with no failures or skips, including the 23 assistant integration tests, the 25 backend integration tests, and the contract test. The real-model evaluation is separate and was last run before the rules were added.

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

**Rules without the model (2026-11-27)**

Run offline, without a database, a network, or a key: `RuleRouterTest`, `AssistantRuleSharedPathTest`, `AssistantUsageLogTest`, `AssistantRequestShapeTest`, `AssistantRequestSizeTest`, `ToolSelectorTest`, and `ArabicTextTest`. All passed.

Not run:
- `AssistantIntegrationTest` was edited where the rules change what reaches the model, and compiled only. It needs a `clinics_test_*` MySQL database, so the rules have not been exercised over HTTP or on MySQL.
- `AssistantModelEvaluationTest` was changed to use the rules first, and compiled only. No real model was called.
- No client, phone, or speech test. The client was not changed.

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
