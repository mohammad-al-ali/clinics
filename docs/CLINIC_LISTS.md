# The clinic's lists

Decision D110. The server side and the screens are built.

## What the doctor manages
«المزيد» has one card for what is set up once and then offered by every form:

| Row | List | Offered in | Permission |
| --- | --- | --- | --- |
| إدارة الإجراءات | Procedures | Visit, treatment plan, price list | `VISITS_WRITE` |
| قائمة الأسعار | Prices ([PRICE_LIST](PRICE_LIST.md)) | Visit fee, new treatment's cost | finance keys |
| إدارة الأدوية | Favourite medicines | Prescription | `PRESCRIPTIONS_WRITE` |
| قوائم أخرى | Wordings of dose, frequency, and duration | Prescription | `PRESCRIPTIONS_WRITE` |
| | Diseases, allergies | Medical history | `MEDICAL_WRITE` |
| | Reasons of an appointment | Booking | `APPOINTMENTS_WRITE` |
| | Areas, occupations | Patient form | `PATIENTS_WRITE` |
| | Expense categories ([EXPENSES](EXPENSES.md)) | Expenses | `EXPENSES_WRITE` |

The visit form and the prescription form also open their list directly.

## Rules
- A list starts with the built-in names, so nothing has to be typed first. One field searches it and adds to it.
- **Removing** takes a name, added or built-in, out of the choices only. Records keep it, and it can be brought back from «المحذوفة». Adding it again also brings it back.
- A name that was removed is not kept again because someone typed it for one patient; it returns only when it is added on purpose.
- **A condition that raises an alert (HIGH or CAUTION, D25) cannot be removed**: with it off the checklist nobody would ask about it. The rest can. A condition a patient already has always shows on that patient's checklist.
- Favourite medicines come first, then the names the clinic prescribed before, then the common ones. A medicine is a name only; dose and duration stay the doctor's (D100).
- Areas list only what the clinic added: the built-in ones depend on the governorate and are offered in the patient form.
- The price of a removed procedure is kept and hidden, and returns with it.
- Whoever may add to a list may also remove from it, as with expense categories. Changes are not audited.

## Server
`GET`, `POST`, and `DELETE /api/clinic-lists/{list}`, one path per list, so each has its own permission. The answer is what differs from the built-in list: `items` (added) and `hidden` (removed). The built-in names live in the app. Migration V40. At most 300 added and 300 removed names in a list.

## Not built
Renaming (remove and add instead), changing the order, a usual dose with a favourite medicine, and offline sync of the lists.
