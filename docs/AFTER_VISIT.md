# After a visit, and sending documents

Decision D111. Built in the app; the server did not change.

## After a visit
Saving a visit opens one window. The visit is already saved, so closing it loses nothing.
- **What the patient leaves with:** «إرسال الإيصال» when something was paid, «كتابة وصفة» for an account that may.
- **The next appointment** in two taps: a day (3 days, 1 week, 2 weeks, 1 month, 6 months, or another day, each with its
  weekday and date), then «حجز الموعد». The time starts at the hour of this visit and the reason at the treatment that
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

## Not built
Sending an appointment or a treatment plan, a clinic logo and address on the page, receipt numbers, and a record of what
was sent.
