# Patient record

Status: implemented 2026-11-20 (D24). The medical history and alerts (D25) are a later phase of
the same plan. Contract: [openapi.yaml](../backend/openapi.yaml), schemas `PatientInput`, `NewPatientInput`,
`PatientUpdate`, and `Patient`.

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
- **Quick booking:** booking a new patient (`newPatient` in `POST /api/appointments`) needs only name and phone.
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
- **Booking:** a new patient still needs only name and phone, with a line saying the rest can be completed from the record.

## Assistant
`create_patient` and `edit_patient` accept the new fields:
- sex, only when said or clear from Arabic gender words;
- birth date or age in years;
- city or area, occupation, referral source, and notes.

A birth date outside 1900 to today counts as not said. A create draft lists missing name, phone, sex, and birth date. A said age opens the form in age mode, and a filled optional field unfolds the additional section.
