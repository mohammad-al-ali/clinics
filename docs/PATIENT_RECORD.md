# Patient record

Status: implemented 2026-11-20 (D24, D25). Contract: [openapi.yaml](../backend/openapi.yaml), schemas
`PatientInput`, `NewPatientInput`, `PatientUpdate`, `Patient`, `MedicalHistory`, and `MedicalCondition`.

## Fields

| Field | Required in the full form | Notes |
| --- | --- | --- |
| Full name | Yes | One field for the triple or quadruple name. Search folds spelling variants. |
| Phone | Yes | Shown left to right. Shared family numbers are allowed. |
| Sex | Yes | `MALE` or `FEMALE`. |
| Birth date | Yes | From 1900 to the clinic's today. The doctor may enter an age instead; the client sends today minus that many years with `birthDateEstimated: true`. |
| City or area | No | Up to 120 characters. |
| Occupation | No | Up to 80 characters. |
| Referral source | No | `FAMILY_FRIEND`, `EXISTING_PATIENT`, `DOCTOR`, `SOCIAL_MEDIA`, `INTERNET`, `CLINIC_SIGN`, `OTHER`. |
| Notes | No | Up to 1000 characters. |

The owner did not choose guardian or second-phone fields.

## Rules
- **Full form:** creating a patient (`POST /api/patients`) and editing one (`PUT /api/patients/{id}`) both use the full form.
  - Name, phone, sex, and birth date are required by the server, not only the client.
  - Editing an older or quickly booked patient therefore asks for sex and birth date.
- **Quick booking:** booking a new patient (`newPatient` in `POST /api/appointments`) needs only a name; the phone is optional (D73).
  - The record is then incomplete: `profileIncomplete` is true while sex or birth date is missing. It is derived, not stored.
  - The booking request fingerprint keeps its format, so retries of older bookings still match.
- **Optional fields:** empty ones are stored as NULL and left out of the JSON.
- **Database checks:** named CHECK constraints guard the sex and referral codes, and refuse an estimated flag without a date (`V6__patient_profile.sql`).
- **Search:** newest first. Names match `ة/ه` and `ى/ي` at word ends, and diacritics, as the assistant's matching does.

## Screens
- **Form:** two sections.
  - **Basic (required):** name, phone, sex as a two-option segmented control, and birth date typed as day/month/year. Arabic-Indic digits are accepted, and the age shows as the date is typed. «أعرف العمر فقط» switches the date field to an age field.
  - **Additional:** optional and folded until it holds a value: city or area, occupation, referral source, notes.
- **Form behaviour:**
  - Required labels end with «*», and fields are checked when the doctor leaves them.
  - The save button stays at the bottom and steps aside while the keyboard is open.
  - Leaving with unsaved changes asks first.
  - On a new patient, a name that already exists shows a warning with «فتح ملفه»; it does not block saving.
- **Record:**
  - The header shows the name; age and sex («35 سنة · أنثى», or «35 سنة تقريبًا» when the age was estimated); and the phone.
  - Call and WhatsApp buttons open the device's apps. A local number takes the clinic's country code: 963 for Damascus, 964 for Baghdad.
  - An incomplete record shows «ملف ناقص: أكمِل الجنس وتاريخ الميلاد», which opens the edit form.
  - Edit and «حجز موعد» buttons sit under the header, followed by the details.
- **List:**
  - Each row shows age and sex, and an amber «ناقص» tag on incomplete records.
  - An empty search offers «إضافة «…» كمريض جديد» with the typed name or phone filled in.
- **Booking:** a new patient needs only a name. One field finds an existing patient or names a new one, and warns when the typed name already exists (D69).

## Medical history and alerts (D25)

**Checklist.** 36 conditions in ten groups. The codes, Arabic labels, and levels are in `MedicalCondition` (Java and Dart) and in `x-alert-levels` in openapi.yaml; tests compare all three.
- **HIGH**, shown red:
  - heart disease;
  - a prosthetic valve or past endocarditis;
  - anticoagulants;
  - a bleeding disorder;
  - antiresorptive drugs;
  - head and neck radiotherapy;
  - current chemotherapy;
  - allergies to penicillin, local anaesthetic, painkillers, or latex.
- **CAUTION**, shown amber: for example hypertension, diabetes, asthma, epilepsy, pregnancy, hepatitis.
- **RECORD**, shown without an alert: for example thyroid disease, smoking, a joint replacement.
- The levels are a proposal for the two dentists to review.

**Optional history.**
- Until it is first saved, the record shows a reminder and «تسجيل التاريخ الطبي».
- A save with no conditions means «لا توجد حالات معروفة».
- Medicines and details are free text.

**Saving.**
- `PUT /api/patients/{id}/medical-history` uses an optimistic version: 0 for the first save.
- Every save marks the history reviewed now, copies it to `patient_medical_history_revisions`, and records an audit event that holds no medical content.
- «لا تغيير» on the record saves the same answers as reviewed today.

**Alerts.**
- Shown red then amber, with an icon and a word, never color alone.
- They appear:
  - in the record header;
  - on the medical card;
  - in booking, once a patient is chosen;
  - on day-list cards and patient rows, compact: the first alert and «+N».
- They do not pop up when a record opens.
- Patient and appointment JSON carry `alerts` and `patientAlerts` from a primary-key subquery, with no extra request.

**Form.**
- Pregnancy and breastfeeding are hidden for male patients.
- A new patient can be saved with medical answers in one step. The history is saved right after the patient; if that fails, the patient is kept and a message says to re-enter the history.

## Assistant
`create_patient` and `edit_patient` accept the new fields:
- sex, only when said or clear from Arabic gender words;
- birth date or age in years;
- city or area, occupation, referral source, and notes.

A birth date outside 1900 to today counts as not said. A create draft lists missing name, phone, sex, and birth date. A said age opens the form in age mode, and a filled optional field unfolds the additional section.

`fill_medical_history` fills the medical form for the open or named patient.
- It ticks only conditions stated as present, and adds them to what is already ticked.
- It maps an obvious medicine to its class, such as وارفارين to anticoagulants.
- Saving is the doctor's.

The question `PATIENT_ALERTS` answers with what the record lists («ليلى حسن: حساسية البنسلين، سكري.»), or says the history was never recorded. It never gives advice.
