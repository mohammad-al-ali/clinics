# Payments and the patient account

Decision D28. Local, synthetic-data development scope.

## What it does
- Each patient has an account with two balances: Syrian pounds (SYP) and US dollars (USD).
- One clinic may use both. Every amount carries its currency, each currency has its own balance, and the app never converts between them.
- Two kinds of entry:
  - a **charge**: an amount the patient owes, such as a visit fee or «إضافة مستحق»;
  - a **payment**: an amount the patient paid, with a method (cash, card, transfer, wallet, other).
- One more kind for the doctor (D95), a **refund**: cash handed back to the patient. It raises the balance and comes off what was collected. There is no discount entry: the owner removed it as unnecessary. A lower price is a lower charge.
- The balance is charges and refunds minus payments, per currency. Positive means the patient owes («عليه»), negative means the patient has paid ahead («له»). A payment larger than what is owed is accepted: the patient is then in credit, by the owner's decision (D95).

## Rules
- Amounts are text such as `50000` or `20.50`: at most 12 digits and 2 decimals, more than zero. The app and the server never use floating-point numbers, so a typed value cannot change on the way. Arabic-Indic digits are accepted when typing.
- A date cannot be after the clinic-local today. The default is today.
- Entries are append-only. They are never edited or deleted. A mistake is corrected with a **reversal**: a new entry that copies the original with today's date and an optional reason. The original stays visible, marked «معكوس».
  - An entry can be reversed once. A reversal cannot itself be reversed. A wrong amount is reversed, then added again correctly.
- Saving a payment or charge needs an `Idempotency-Key`. Repeating the same request with the same key returns the same entry; a different request with that key is refused with 409. The app keeps the key until the server answers, so an unanswered save can be retried without counting twice.
- A visit's optional fee is saved with the visit in one transaction. A bad fee saves neither.
- Payments, charges, and reversals are written to the audit log (who and when, never the amount).
- A refund needs `FINANCE_REFUND` (the doctor's, and in no template) and a written reason, stored as the entry's note. It is undone by a reversal, which then needs `FINANCE_REFUND` too. The audit log records `REFUND_PAID`, never the amount or the reason.
- `GET /api/finance/balances` lists the patients whose balance is not zero, largest first: `side=OWES` for those who owe the clinic, `side=CREDIT` for those in credit, with a total per currency. It needs `FINANCE_READ` and `PATIENTS_READ`.
- Pay by session (D97): a treatment of the plan has an agreed cost and an expected number of sessions (`plannedVisits`, 1 to 50). A visit recorded with `planItemId` is a session of it. The server counts the sessions from those visits and sums their fees, and returns `nextShare`: what is left of the cost divided by the sessions left (at least one), whole pounds for SYP. Adding a session changes the share, never the cost. The debt is entered session by session as each visit's fee, not all at the start.
- Every route needs a doctor session, enforces clinic ownership (another clinic gets 404), and writes need CSRF.

## Screens
- The patient record shows the balance with one clear button, «تسجيل دفعة». Its money tab has one tile per currency («عليه 250,000 ل.س»، «له 20 $»، «لا رصيد») and the latest entries with «عكس القيد».
- The payment form takes the amount, the currency (the last one used comes first), the method, a date, and a note. It shows the balance after the entry and asks for confirmation, saying that the entry cannot be edited or deleted.
- Approved by the owner (2026-12-29): when the patient owes in exactly one currency, a payment (not a charge or a refund) opens on that currency and lists it first. A currency already picked or said, or an amount already typed, is never changed.
- The money tab keeps one quiet control under the balances, «تعديل الحساب», which opens a sheet with «إضافة مستحق», and with `FINANCE_REFUND` «إرجاع مبلغ», each with a line saying what it does. The payment itself stays the record's one clear button.
- The payment form offers «كامل المتبقي: …» while the amount is empty and the patient owes in that currency: one tap fills it.
- The visit form has an optional fee with a currency, and «المدفوع الآن» beside it, with «دفع الأجر كاملًا». The app saves the visit, then the payment; if the payment fails the visit stays saved and the app says so.
- The record's overview has «خطة العلاج»: each open treatment with a dot per session, the cost and what is left, and «تسجيل مراجعة · 50 $». That opens the visit form with the treatment and its share as the fee. «المدفوع الآن» is filled with the fee less any credit the patient has (the usual case), with «كامل المتبقي» (the balance plus the rest of the treatment) and «لم يدفع الآن» beside it. The «⋯» sheet has «مراجعة إضافية», «إنقاص مراجعة», «تعديل العلاج», «انتهى العلاج», «إلغاء العلاج». The plan is optional: a visit without it works as before.
- «المزيد» has «الأرصدة»: two pills, «عليهم» and «لهم رصيد», a total per currency, and the patients; a tap opens the record.

## Assistant
- `record_payment` fills the form with the amount, currency, and method said, and never saves. A missing amount or currency is left empty for the doctor.
- The question `PATIENT_BALANCE` («كم باقي على ليلى حسن؟») is answered by the server from the ledger, per currency.

## Not in this slice
- Price lists, invoices, receipts, installment plans, and conversion between currencies.
- A warning when a payment is larger than what is owed.
- The statistics screen shows what was collected per currency, net of refunds and reversals; the total owed is on «الأرصدة», not there.
- Reports of a redenomination of the Syrian pound were not confirmed from an official source, so two decimals are allowed and the doctor reviews the amount before saving.
