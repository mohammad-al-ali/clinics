# After a visit, and sending documents

Decisions D111 and D112.

## After a visit
Saving a visit opens one window. The visit is already saved, so closing it loses nothing.
- **What the patient leaves with:** «إرسال الإيصال» when something was paid, «كتابة وصفة» for an account that may.
- **The next appointment** in two taps: a day, then «حجز الموعد». The fields are the ones of booking from the diary: «بعد أسبوع»,
  «بعد شهر», or «تاريخ آخر» with its calendar, and the time on the wheel. The weekday and the date show under the choice. The time starts at the hour of this visit and the reason at the treatment that
  still has sessions, otherwise «متابعة». The day shows how many appointments it already has.
- An appointment the patient already has is shown instead of the question, with «إضافة موعد آخر».
- Without `APPOINTMENTS_WRITE` the booking part is not shown.

## Sending
| Document | From | Needs |
| --- | --- | --- |
| Prescription | The prescription, and the notice after issuing it | `PRESCRIPTIONS_READ` |
| Receipt of a payment | The window after a visit, the notice after a payment, ⋮ on the payment | `FINANCE_READ` or `FINANCE_WRITE` |
| Account statement | «إرسال كشف الحساب» on «المال» | `FINANCE_READ` |

The window shows who it goes to with the full number, a choice of «رسالة نصية» or «ملف PDF» (the last one is offered
first), and exactly what will be sent. Nothing leaves before «إرسال عبر واتساب». «نسخ النص» and «فتح أو طباعة» are beside it.

- **Never included:** notes on account entries, reasons of a refund, allergy warnings, the medical history, and visit notes.
- A cancelled prescription and a reversed payment cannot be sent. A statement leaves out an entry and its reversal, reads
  at most the latest 200 entries, and carries the rest as one line, so it always adds up to the balance.
- **PDF:** A5. The app draws the page and the file holds it as a picture, so Arabic looks as on the screen and no library
  was added. Its text cannot be selected.

| Where | Message | PDF |
| --- | --- | --- |
| Android | WhatsApp opens on the patient's chat with the text | WhatsApp gets the file; with both WhatsApp and WhatsApp Business, Android asks which |
| Phone browser | As on Android | The phone's share window |
| Computer | The text is copied and the chat opens; paste it | The file is downloaded and the chat opens; attach it |

On a computer the text is not put in the link, because the link stays in the browser's history. The number passed with a
file on Android uses an extra WhatsApp does not document; if it ignores it, it asks for the chat.

The file is kept in the app's private cache until the next one or the next start. The app cannot know whether a message
was sent, so it records nothing about it. This replaces the web page behind a secret link (D50) for these documents.

## The letterhead («معلومات الوصفة», D112)
Under «المزيد», for the clinic's doctor: a logo, the doctor's name, credentials and licence number, the clinic's phone,
address and hours, and a line at the bottom of prescriptions. A preview drawn by the same code shows the page.
- It is printed on all three documents; the closing line on prescriptions only. In a message the contacts come last.
- An empty field is not printed. Nothing is required.
- It is read when a document is sent, so an old prescription gets today's letterhead. What was prescribed never changes.
- The logo is saved at once and the fields by «حفظ المعلومات». A picture that cannot be drawn is refused before it is sent.
- Server: `GET` and `PUT /api/letterhead`, and `/api/letterhead/logo` (migration V41). Every member reads it, because it is
  printed for patients; only the clinic's doctor changes it. Changes are audited without the text.
- Printing later uses the same page. A printer's own paper size, or paper that already has the clinic's heading, is not
  handled yet.

## Not built
Printing from the app itself (the system's own print from «فتح أو طباعة» works), sending an appointment or a treatment plan,
receipt numbers, and a record of what was sent.
