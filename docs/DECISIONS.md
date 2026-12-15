# Decision register

Updated: 2026-11-30. Confirmed means chosen by the owner; proposed means an
engineering recommendation; pending means no choice has been made.

## Confirmed
| ID | Decision |
| --- | --- |
| D01 | Start with dental clinics; validate with two dentists before expanding specialties. |
| D02 | Superseded by D32. Originally: pilot countries Iraq and Syria. |
| D03 | Superseded by D33 and D34. Originally: one clinic per doctor, doctor-only operation, online-only first release. |
| D04 | iPhone-oriented web experience first; native iOS is deferred. |
| D05 | Arabic-first UI; English Markdown documentation for agents. |
| D06 | Booking may precede a complete patient profile; use a minimal patient record. |
| D07 | Include patient basics/alerts, dental visits, basic treatment plans, and patient payments/balances. |
| D08 | Explore a limited voice assistant early; maintain manual workflows. |
| D09 | Voice should cover notes and structured patient/visit information, reviewed before saving. |
| D10 | AWS is the hosting provider; current out-of-pocket operating budget is zero. |
| D11 | Prioritize usability, incremental delivery, and reuse over building everything together. |
| D12 | Owner has Spring Boot experience and prefers MySQL or MongoDB; do not use PostgreSQL. |
| D13 | Start implementation with the backend before the Flutter prototype. |
| D14 | Appointments are patient arrival times, with no fixed end/duration or overlap rejection. |
| D15 | Include children's primary teeth as well as permanent teeth. Owner requested numbering appropriate for Syria. |
| D16 | Expand the dental backend with patient edits, clinical amendments that preserve the original, audit, backup/restore, revocable sharing, statistics, tooth state and treatment tracking, and document issuance/sharing. See [Backend expansion](BACKEND_EXPANSION.md) for pending details. |
| D17 | Issue visit summaries, treatment plans, invoices/receipts, and prescriptions as PDFs. Doctors download and share the files manually. No patient login, verification code, or hosted share link is required for document delivery. |
| D18 | Use an app-wide press-and-hold microphone. Transcribe on the device when an on-device Arabic recognizer is installed; otherwise upload the short clip to the backend, which sends it to a model that accepts audio (amended 2026-11-20). The backend returns a draft for the doctor to review and save. See [Voice assistant](AI_ASSISTANT.md). |
| D19 | Superseded by D39. Originally: the blue dental reference of 2026-11-19 with a royal-blue curved header, white cards, and a coral accent. |
| D20 | The client must be responsive across phones, tablets, and desktop web. The owner named this the most important UI requirement. Breakpoints and layouts are proposed in [Design system](DESIGN_SYSTEM.md). |
| D21 | The voice assistant covers every app feature through registration: each feature adds one backend action and one client destination. It searches clinic data before preparing a draft, asks when a request is incomplete or ambiguous, and never saves. The model sits behind a replaceable adapter; development starts on free tiers and paid tiers follow real use. |
| D22 | First assistant platforms: the web app on all devices (server audio path) and an Android app (on-device recognition when available). Native iOS waits for macOS build access and an Apple Developer Program account. This adds an Android native client to D04; the web experience stays iPhone-oriented. |
| D23 | Development uses the Gemini API free tier with fictional data only. Google's terms exclude Syria (checked 2026-11-20), so the Syrian pilot clinic keeps the manual path until a legal review or another provider. Real data requires a tier that does not train on inputs and reviewed data terms. |
| D24 | Patient record (owner, 2026-11-20). <ul><li>Fields: one full-name field; sex; birth date, or an age stored as an estimated date; city or area; occupation; referral source; notes. Guardian and second phone are not collected.</li><li>The full patient form, for create and edit, requires name, phone, sex, and birth date.</li><li>Quick booking of a new patient needs only name and phone, and marks the record incomplete until it is completed.</li></ul> |
| D25 | Medical history is optional. <ul><li>It holds a checklist of common dental-relevant conditions, current medications, and details.</li><li>Until it is recorded, the patient record shows a reminder.</li><li>Alerts appear in the patient header, in booking, on appointment cards, and on list rows. They do not pop up each time a record opens.</li><li>Alert levels are proposed for the two dentists to review.</li></ul> |
| D26 | Navigation. <ul><li>Phones: a bottom bar with المواعيد، المرضى، المزيد.</li><li>From 600 px: a navigation rail.</li><li>The assistant button stays floating.</li></ul> |
| D27 | Appointments. <ul><li>Optional reason from a fixed list (فحص، تنظيف، حشوة، خلع، علاج عصب، تركيبات، تقويم، ألم طارئ، متابعة، أخرى) and an optional note of up to 200 characters.</li><li>Statuses: BOOKED, ARRIVED, CANCELLED, and NO_SHOW. BOOKED becomes ARRIVED, CANCELLED, or NO_SHOW; NO_SHOW becomes ARRIVED for a late patient; any of them can go back to BOOKED. ARRIVED and NO_SHOW wait until the arrival's clinic-local day. Anything else is refused with `INVALID_STATUS_TRANSITION`.</li><li>A cancellation can keep a reason of up to 120 characters. Only BOOKED arrivals can be moved. Every status change and new time is audited.</li><li>Cards show one visible next step («وصل»). The menu holds تغيير الوقت، لم يحضر، إلغاء الموعد، and «إرجاع إلى «محجوز»». After a change from BOOKED, «تراجع» stays for five seconds. Cancelling asks first and offers to change the time instead.</li><li>Counter tiles above the day list: الكل، بالانتظار، وصلوا، لم يحضروا, and ملغاة when there are any. Tapping one filters the list.</li><li>The patient record lists upcoming appointments and the latest past ones, with the same menu.</li><li>D14 still applies: arrival times, with no overlap rule.</li></ul> |
| D28 | Simple payments (implemented; see [PAYMENTS](PAYMENTS.md)). <ul><li>An optional fee per visit; payments with amount, date, and method; a balance in the patient record.</li><li>Currencies are SYP and USD only, not IQD.</li><li>One clinic may use both. Every amount carries its currency, each currency has its own balance, and nothing is converted.</li><li>Corrections use reversing entries. Nothing is deleted.</li></ul> |
| D29 | New screens and deferrals. <ul><li>The app gains screens for dental visits (procedures with FDI tooth codes, and notes), attachments, and statistics.</li><li>Treatment plans and a drawn tooth chart move to a separate plan after visits are in use.</li><li>Visit form (implemented): a date and time that default to now and cannot be in the future; one-tap procedure chips (فحص، تنظيف، حشوة، علاج عصب، خلع، تاج، جسر، طقم، تقويم، أشعة، استشارة) plus a free-text procedure; each procedure may carry an FDI tooth chosen in a picker; notes. A confirmation says a saved visit cannot be edited or deleted. A save with an uncertain result locks the form and tells the doctor to check the visit list first, since a retry would record another visit.</li><li>Tooth picker: permanent or primary teeth, four quadrants drawn as the dentist faces the patient (the patient's upper right at the top left, never mirrored by RTL), then that quadrant's teeth as 44 px buttons, a typed number, and «بدون سن».</li><li>Statistics screen (implemented): in المزيد, over clinic-local days. It reports appointments by status, completed visits, new patients, and the money collected per currency (payments net of reversals, by entry date). The assistant can open it at a period (<code>open_statistics</code>).</li><li>The record shows the latest visits. The assistant can fill the form (<code>record_visit</code>) and open the record at a section (<code>open_patient</code> with a section); a tooth that is not a valid FDI number is left empty for the doctor to pick.</li></ul> |
| D30 | The assistant also answers. <ul><li>It lists its capabilities, built from the action registry.</li><li>It answers questions about the clinic's own records with values the server computes.</li><li>It replies to medical questions with a fixed message that it gives no medical advice. The Gemini API Additional Terms, effective 2026-03-23, bar medical advice and use in clinical practice.</li><li>Task requests still open their screen directly. Answers, questions, and errors appear in a popup.</li><li>Requests can also be typed.</li></ul> See [Voice assistant](AI_ASSISTANT.md). |
| D31 | Android distribution and updates (see [RELEASES](RELEASES.md)). <ul><li>Every push to `main` builds a signed release APK and publishes it, with `version.json` and a download page, to GitLab Pages. Zero cost.</li><li>One stable address and one QR code that never change; the page always holds the newest APK.</li><li>The app checks `version.json` and offers an optional update (postponable) or blocks on a required one. Required is set only by editing `mobile/update-policy.json`. A failed check never blocks.</li><li>One release key, kept outside the repository, in protected CI variables and backed up by the owner. Losing it prevents all updates.</li><li>The APK connects to a server address set later by a CI variable; until then it is the in-memory demo. Hosting the server is a separate task.</li></ul> |
| D32 | Market (owner, 2026-11-26): Syria only. Currencies stay SYP and USD (D28). Supersedes D02. |
| D33 | Staff and tenancy. <ul><li>First usable version: one clinic with a doctor and a secretary on separate accounts.</li><li>The schema must be ready for several doctors per clinic and several branches. Their screens come later (D37).</li><li>The secretary uses appointments and basic patient data, and reads the medical record and visits.</li><li>The secretary does not see payments, balances, financial reports, inventory, or lab orders.</li><li>Pending: whether the secretary records visits or only reads them. Read-only until the owner confirms.</li></ul> Supersedes the doctor-only, one-clinic part of D03. |
| D34 | Offline operation. <ul><li>Appointments, patients, visits, treatment plans, and payments work without internet and sync to the online database when it returns.</li><li>Attachments, reports, and the voice assistant stay online-only.</li><li>The design is proposed, not confirmed: a local database with an outbox that replays the existing server operations. It will be specified in `OFFLINE_SYNC.md` for the owner's review.</li></ul> Supersedes the online-only part of D03. |
| D35 | Platforms. Android by APK. iPhone and desktop through a web app installed from the browser. No App Store release and no Windows build, because the budget is zero and there is no Mac. D04 and D22 otherwise stand. |
| D36 | One permanent QR code and address for every platform and every version. The page offers what suits the device. Extends D31. |
| D37 | Scope and order after the foundation (roles, then offline). <ol><li>Tooth chart, treatment plans, and prescriptions.</li><li>Price list, invoices, expenses, and financial reports.</li><li>Inventory and dental-lab orders.</li><li>A WhatsApp reminder button that opens a prefilled chat. Nothing is sent automatically.</li><li>Several doctors, then branches.</li></ol> Each item starts with a specification the owner approves. This ends the deferral of inventory and reminders in PRODUCT and of treatment plans in D29. |
| D38 | Visual design. The owner chooses the design himself. He rejected three mockups on 2026-11-26 and chose D39 from his own references. |
| D39 | Glass design system (owner, 2026-11-26). <ul><li>Light theme: frosted glass on a soft teal-mint background. Dark theme: glass on deep navy with a glow.</li><li>The brand colour is dynamic; teal-mint is the default.</li><li>The system must be reusable in any app, then applied to this one. It lives in `design-system/`.</li><li>Old design files were removed: the three mockups and `FLUTTER_UX_PLAN.md`. The old Flutter theme is replaced when the system is ported.</li></ul> Supersedes D19. Token values and screen layouts are proposals until the owner approves the web reference. |
| D40 | Teeth are shown with an interactive 3D model that helps the dentist, not a static image. A free model is preferred. Pending: a model whose licence allows commercial use, a renderer that works offline on web and Android, and a performance check on a low-end phone. |
| D41 | Typeface (owner, 2026-11-26): Amiri for the interface. He rejected the modern sans faces and chose it from the Ruqaa and handwriting set. It replaces Noto Sans Arabic in the app when the design system is ported; the font files must be bundled for offline use. |
| D42 | Assistant improvements (owner, 2026-11-26). <ul><li>Goals: fewer model tokens per request and a more capable assistant, measured against the real model before and after.</li><li>Several commands in one sentence: the screens open one after another for review; the assistant still never saves.</li><li>More questions about the clinic's own records, with values the server computes. A secretary gets no financial answers (D33).</li><li>Dictated visit notes arranged into the visit fields for review.</li><li>Medical questions stay refused with the fixed reply (D30).</li></ul> |
| D43 | Assistant provider (owner, 2026-11-26). Gemini stays the development provider. The provider, API key, and model must be changeable later from an admin app, without a new build. Pending: where the admin app lives and who may use it, how the key is stored and protected, and a provider whose terms cover Syria (D23). |
| D44 | Admin app (owner, 2026-11-26). A separate application used only by the owner as super admin. He signs in with a username and a password stored in the database. It is where the assistant provider, API key, and model are changed (D43). Pending: how the password and the API key are protected at rest, whether it shares the clinic backend or runs as its own service, and what else it manages. |
| D45 | Assistant without the model (owner, 2026-11-26). Requests that fixed rules can understand with certainty may be handled on the server without a model call, to save tokens. Anything the rules do not match exactly still goes to the model; a rule never guesses. |
| D46 | Sellable product (owner, 2026-11-30). <ul><li>The goal is a product sold to dental clinics in Syria. Dentists first; other specialties later.</li><li>Ten features must exist before the first sale: patient files and appointments; reminders 24 hours before; a shareable medical record; statistics with each doctor's percentage share; staff accounts with permissions the owner sets; an interactive tooth chart; diagnosis forms customisable by specialty; prescriptions and invoices shared by WhatsApp or QR; a private link per patient; and public online booking per clinic and per doctor.</li><li>Offline operation (D34) moves to after the first sale. Do not block it in the design.</li><li>Diagnosis is built as configurable form templates, with a dental set first.</li></ul> Amends the order in D37. |
| D47 | Reminders. The base product has a daily list of tomorrow's appointments with one-tap sending through WhatsApp. Automatic sending is a paid add-on enabled per clinic; its provider is pending. Amends item 4 of D37. |
| D48 | Selling. A subscription per clinic that the owner activates and extends by hand from the admin app (D44). Only the owner creates clinics; public self-registration closes. An expired clinic becomes read-only. |
| D49 | Tooth chart: an interactive 2D chart first (each tooth, its surfaces, states, and history; permanent and primary). The 3D viewer of D40 is a later, separate feature. |
| D50 | Documents (invoice, prescription, treatment plan) are web pages behind a secret link. WhatsApp sends the link, a QR code opens it, and printing or saving as PDF is done by the browser. The doctor can revoke a link. Revises the "no hosted share link" part of D17. |
| D51 | Public pages. <ul><li>Patient link: an unguessable link plus a verification question (last four phone digits or birth year), revocable by the doctor. It shows the treatment plan, appointments, and payments only.</li><li>Online booking: a link per clinic and per doctor. A request never creates a patient until the doctor accepts; the doctor accepts, rejects, or reschedules.</li></ul> |
| D52 | Hosting. Free services first (Render for the server), paid hosting before any real patient data. This replaces AWS (D10). The database host is pending: MySQL stays the default (D12); Supabase would mean moving the backend to PostgreSQL. |
| D53 | Design. The owner rejected the glass colours and effect and found the app lifeless: no illustrations, charts, real tooth chart, or motion. A new design is built in Figma first, in light and dark, approved there, then implemented. Supersedes the visual part of D39; the token architecture of `packages/glass_ui` is kept and re-skinned. Amiri (D41) stays, to be re-tested at small sizes. |
| D54 | Visual direction (owner, 2026-12-01). The direction in the Figma file "Clinics — Design System" is approved for now: solid surfaces without glass, one brand-filled panel for the next appointment, small charts, and a floating navigation bar. The brand colour is a user setting with presets such as royal blue and emerald green; it is not fixed per clinic. Light and dark both ship. A ready-made component kit is being tried first (`shadcn_ui` over Material, with `fl_chart`); adopting it waits for the owner's review of one screen. |
| D55 | Roles (owner, 2026-12-01). There is no separate owner role: a doctor has a clinic and holds every permission in it. The doctor has a secretary, later possibly several, and grants each one permissions such as finance and expense management. One doctor managing several clinics comes later; the schema must not block it. Replaces the owner, doctor, and assistant roles proposed in `STAFF_ACCESS.md`. Pending: whether a clinic also has other doctors with percentage shares (D46 includes splitting payments by doctors' percentages). |
| D56 | No percentage shares (owner, 2026-12-01). Splitting payments by doctors' percentages is cancelled, so statistics cover the clinic's performance only. Amends feature four of D46. Assumed from this and D55, for the owner to correct: a clinic has one doctor, and increment 1.3 (several doctors) moves after the first sale. |
| D57 | Hosting choice (owner, 2026-12-01). The owner confirms he is in Syria and chooses Render. **Conflict:** Render's terms, section 1.7 (read 2026-11-30), require that the user is not a citizen or resident of, or located in, Syria, and allow immediate termination. Deployment to Render is therefore held: it needs written confirmation from Render, or another host. No deployment may rely on a false statement of residence or on hiding the location. The owner then chose on 2026-12-01 to postpone deployment: development stays local, and no host is chosen until a demo to a clinic is needed. |
| D58 | Component kit (owner, 2026-12-01, after reviewing the trial screen). The app adopts `shadcn_ui` over Material, with `fl_chart` for charts; versions stay pinned (`shadcn_ui` 0.61.2 is pre-1.0). This requires moving the app from `package:flutter/material.dart` to the separate `material_ui` package first. Navigation and large tables may stay on Material. Confirms the trial of D54. Not yet checked: a real phone, performance, and the kit's dialogs and date pickers in Arabic. |
| D59 | Design review without Figma writes (2026-12-02). The Figma MCP allows 20 calls a month on the owner's free plan with a view seat, and the limit was reached after the first design file. Until the limit is lifted (an upgrade, a new month, or another route), new screens are prototyped in Flutter with the adopted kit and with demo data, and reviewed running in the browser; the approved prototype then becomes the real screen. The existing Figma file keeps the visual direction. Amends D53. |
| D60 | Staff sign-in and permissions (owner, 2026-12-02). <ul><li>A secretary is created with a name, a phone number, and a PIN. The phone number is her sign-in name; an email is not required for staff. The doctor may sign in by email or phone.</li><li>A secretary's password is a permanent PIN of exactly eight digits. The owner chose this knowing that it is weaker than the twelve-character rule kept for doctors: eight digits are 100 million combinations, protected online by the sign-in lock (five failures lock for 15 minutes), but easy to learn for someone close to her. Obvious PINs (one repeated digit, plain sequences, the phone number) are refused.</li><li>Permissions are chosen from ready templates (secretary, nurse, accountant) or a custom choice, with the detailed keys shown only when asked. The templates live on the server so every client shows the same ones.</li></ul> Amends D55. Syrian mobile numbers only, normalised to +963. |
| D61 | One sign-in rule and one app for every clinic account (owner, 2026-12-03). <ul><li>The doctor's password is also a permanent PIN of exactly eight digits, with the same refusals of obvious PINs as D60. The twelve-character rule no longer applies to clinic accounts; it stays for the super-admin accounts of increment 1.5. The owner chose this for one sign-in experience across roles. Recorded risk: the doctor's account holds every permission, including money and staff management, so a learned or guessed PIN exposes the whole clinic; the sign-in lock is the online protection, and a leaked database would let eight-digit PINs be recovered far faster than long passwords.</li><li>The same app serves the doctor, secretary, nurse, and accountant. What each account sees (navigation, screens, actions) follows its permissions as returned by `GET /api/auth/me`; the template only names the starting set. The server remains the authority: hiding a screen is never the protection.</li></ul> Amends D60. |
| D62 | Visual direction: floating cards (owner, 2026-12-03, from a reference screen he likes). Blend into the existing kit, not copy: cards separated from a faintly tinted background by a soft, wide shadow instead of a border; large corner radii; simple filled icons in a few clear colours; compact count tiles; and visible feedback on press. Light and dark themes and the user's brand colour (D54) stay. First applied to the staff prototype for review (D59). |
| D63 | Staff details and design approval (owner, 2026-12-03). <ul><li>The doctor's name is required at registration, so nobody is listed by a phone number.</li><li>A clinic's number of staff accounts is not capped.</li><li>Accounts created before D60 that sign in by email are left as they are.</li><li>The owner approved the staff prototype's design (add-member sheet, floating cards of D62) and asked to apply it. It is applied first to the real staff screen, wired to the server, with its building blocks shared so other screens can follow.</li></ul> |
| D64 | Paying for treatment (owner, 2026-12-04). A patient pays a treatment plan through the existing running balance, in any number of free payments, with no installment schedule, due dates, or overdue reminders. The treatment plan (increment 2.4) links its cost to that balance. |
| D65 | Full redesign (owner, 2026-12-15). The owner found the app poor in design and asked for a complete UI/UX renewal before more features; increments 1.5 and 1.6 wait. From three directions shown as a local mockup page (`design/mockups`), the owner chose the bold colourful one: a brand-gradient header holding the greeting and the account avatar, coloured summary tiles, floating cards with large radii, pill buttons, and a floating bottom bar. Light and dark both stay. The avatar in the top corner opens the account profile with a photo. Typeface: Tajawal, replacing Amiri. Amends D41, D54, and D62. |
| D66 | Languages (owner, 2026-12-15). The app must be ready for more than one language; Kurdish and English come later, Arabic stays first. All user-facing text moves to translation files as each screen is redesigned, and layout direction follows the language. Open: which Kurdish (Kurmanji in Latin script or Sorani in Arabic script), which decides direction and font coverage. |
| D67 | Brand colour (owner, 2026-12-15). The colour is fully dynamic: a set of vivid presets plus a colour wheel for any colour. The app derives the shades from the chosen hue so text stays readable in light and dark. Amends D54. |
| D68 | Dates (owner, 2026-12-15). Dates show the weekday name with a numeric day/month/year, such as الثلاثاء 15/12/2026, not Levantine month names. |
| D69 | Entry pattern and booking (owner, 2026-12-15). <ul><li>One field that both searches and accepts new text: it suggests close matches, and when nothing is chosen the typed text is the value. Use it wherever it fits.</li><li>Booking has one patient field: choosing a suggestion books an existing patient, otherwise the typed name becomes a new patient.</li><li>Day: today, tomorrow, or a calendar.</li><li>Time: an hour from 1 to 12 with morning or evening preselected from working hours (6 in the morning to 5 in the evening) unless changed by hand.</li><li>Visit reason: free text with a searchable suggestion list.</li></ul>Amends D27 (fixed reason list). Open: `NewPatientInput` requires a phone and `AppointmentReason` is a fixed list, so the server contract changes with the booking screen. |

D32 to D69 replace D02, D03, D10, and D19. D46 to D53 date from 2026-11-30. Staff, offline synchronization, and
several doctors and branches are now in scope in the order D37 gives. D04
supersedes native iOS-first discussion. Specific AWS services
remain undecided; D23 selects only the development model provider. D22 changes
D04 only by adding an Android client for the assistant.

## Working engineering selections
The owner delegated stack selection and said to continue after discussing Flutter.
Use Flutter web, Java/Spring Boot, and MySQL as the working stack. The backend
uses the owner's expertise; MySQL is the relational choice within D12. These are
engineering selections based on that direction, not individually benchmarked or
separately approved framework decisions. Native app delivery remains deferred.
See [Architecture](ARCHITECTURE.md) and [First milestone](FIRST_MILESTONE.md).

For the backend-first slice, engineering selections are Spring Boot 4.2.0, Java
21 bytecode, Maven, Spring JDBC, Flyway, and Spring Security sessions with CSRF.
The backend moved from 3.5.16 to 4.2.0 on 2026-11-20 because 3.5 open-source
support ended on 2026-06-30. On 2026-11-20 spring.io listed 4.2.0 as the current
release and open-source support for 4.2.x until 2027-12-31; upgrade before then.
Spring JDBC supersedes the earlier JPA proposal. The OpenAPI contract defines
implemented behavior; [BACKEND_MILESTONE](BACKEND_MILESTONE.md) records defaults
and verification. No AWS service selection or provisioning is implied.

The connected Flutter web increment reuses the session/CSRF API through the same
origin. For local testing Spring serves an external Flutter build directory;
only explicit public asset GET paths are unauthenticated. This does not select
the production AWS routing/services. Demo remains the default build; connected
mode is selected explicitly with `CLINICS_DEMO=false`. Android builds keep the
session cookie in memory and take the server origin from `CLINICS_API_BASE`;
the production topology remains pending.

Voice assistant: one model call chooses a registered action; the backend resolves
patients through read-only ports in a read-only transaction and returns a draft.
The model never receives clinic records. A thin OpenAI-compatible `RestClient`
adapter is used instead of Spring AI, whose 1.1 line left open-source support on
2026-06-30 together with Spring Boot 3.5. See [Voice assistant](AI_ASSISTANT.md).

Dental numbering: use two-digit FDI as the working engineering choice in response
to D15. Syrian university teaching material documents FDI for primary/permanent
teeth alongside other systems; this establishes local teaching evidence, not a
national mandate or proof of universal clinic use. See [Dental records](DENTAL_RECORDS.md).

## Proposed defaults
Modular monolith; shared operations for UI/AI; replaceable voice pipeline;
synthetic-data prototype before a real-data pilot. These can guide planning but
must not be presented as completed implementation or user-selected technologies.

## Observed account facts
On 2026-11-03, the owner supplied an AWS screenshot showing Free plan status,
USD 140 credits remaining, and 181 days remaining. This is screenshot evidence,
not live verification or a guarantee of service-specific credit eligibility.
See [Hosting](HOSTING.md) for limitations.

## Pending, in priority order
1. AWS account creation date, exact expiration, service-specific credit eligibility, service access, region, and current usage; refresh the supplied balance before deployment.
2. Flutter runtime/dependencies and deployed identity/session topology; backend versions/contracts are now recorded in BACKEND_MILESTONE.
3. Duplicate-resolution workflows. Patient fields are specified in D24, and clinic timezone is required at registration. Arrival-only booking is confirmed, and D27 sets the status workflow.
4. Treatment rules and tooth states for the separate treatment-plan plan, plus the dentists' review of alert levels (D25). Primary/permanent support is confirmed; FDI is the documented working notation.
5. Price lists, discounts, and invoices. Currencies, fees, payments, corrections, and balances are specified in D28.
6. Real-data model provider and tier, coverage for the Syrian clinic, retention, and measured accuracy/latency of the development model with human recordings.
7. Data handling, access controls, recovery/export, and real-patient pilot readiness.
8. Pilot duration, numeric usability/accuracy targets, and commercial pricing.
12. Deployment is postponed (D57). When a demo needs it: a host whose terms allow a user in Syria, or Render's written confirmation; then the database host and how to pay from Syria (D52).
13. The secretary's starting permissions (D55); proposed in `STAFF_ACCESS.md`.
14. A dentist's review of tooth states and the dental diagnosis questions (D46, D49).
15. The provider and per-message cost of automatic reminders (D47).
16. Legal review of the privacy policy, terms, and patient consent wording.
9. A stable HTTPS origin shared by the web app and the API, needed before the installable web app (D34, D35). Changing it later orphans unsynced data on devices. GitLab Pages cannot serve the connected app. AWS availability for Syria is not verified.
10. Protection of offline data on the device (D34): a PIN to open the app offline is proposed. Android can encrypt the local database; the web app has no dependable encryption.
11. Whether the secretary records visits (D33).

## Documentation map
- [Product](PRODUCT.md): confirmed scope and intended outcomes.
- [User flows](USER_FLOWS.md): journeys and UX acceptance scenarios.
- [Architecture](ARCHITECTURE.md): proposed module boundaries and pending technology.
- [Voice assistant](AI_ASSISTANT.md): requirements, request flow, privacy, provider, evaluation gates.
- [Hosting](HOSTING.md): AWS constraints and dated official sources.
- [Roadmap](ROADMAP.md): incremental delivery and readiness gates.
- [First milestone](FIRST_MILESTONE.md): bounded Flutter/Safari feasibility prototype.
- [Backend milestone](BACKEND_MILESTONE.md): current backend slice and verification.
- [Dental records](DENTAL_RECORDS.md): dentition/FDI decisions and pending visit design.
- [Design system](DESIGN_SYSTEM.md): confirmed look, proposed tokens, components, and responsive rules.
