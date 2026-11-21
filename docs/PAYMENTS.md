# Payments and the patient account

Decision D28. Local, synthetic-data development scope.

## What it does
- Each patient has an account with two balances: Syrian pounds (SYP) and US dollars (USD).
- One clinic may use both. Every amount carries its currency, each currency has its own balance, and the app never converts between them.
- Two kinds of entry:
  - a **charge**: an amount the patient owes, such as a visit fee or «إضافة مستحق»;
  - a **payment**: an amount the patient paid, with a method (cash, card, transfer, wallet, other).
- The balance is owed minus paid, per currency. Positive means the patient owes («عليه»), negative means the patient has paid ahead («له»).

## Rules
- Amounts are text such as `50000` or `20.50`: at most 12 digits and 2 decimals, more than zero. The app and the server never use floating-point numbers, so a typed value cannot change on the way. Arabic-Indic digits are accepted when typing.
- A date cannot be after the clinic-local today. The default is today.
- Entries are append-only. They are never edited or deleted. A mistake is corrected with a **reversal**: a new entry that copies the original with today's date and an optional reason. The original stays visible, marked «معكوس».
  - An entry can be reversed once. A reversal cannot itself be reversed. A wrong amount is reversed, then added again correctly.
- Saving a payment or charge needs an `Idempotency-Key`. Repeating the same request with the same key returns the same entry; a different request with that key is refused with 409. The app keeps the key until the server answers, so an unanswered save can be retried without counting twice.
- A visit's optional fee is saved with the visit in one transaction. A bad fee saves neither.
- Payments, charges, and reversals are written to the audit log (who and when, never the amount).
- Every route needs a doctor session, enforces clinic ownership (another clinic gets 404), and writes need CSRF.

## Screens
- The patient record has an «الحساب» card: one tile per currency («عليه 250,000 ل.س»، «له 20 $»، «لا رصيد»), the buttons «تسجيل دفعة» and «إضافة مستحق», and the latest entries with «عكس القيد».
- The payment form takes the amount, the currency (the last one used comes first), the method, a date, and a note. It shows the balance after the entry and asks for confirmation, saying that the entry cannot be edited or deleted.
- The visit form has an optional fee with a currency.

## Assistant
- `record_payment` fills the form with the amount, currency, and method said, and never saves. A missing amount or currency is left empty for the doctor.
- The question `PATIENT_BALANCE` («كم باقي على ليلى حسن؟») is answered by the server from the ledger, per currency.

## Not in this slice
- Price lists, invoices, receipts, discounts, installment plans, and conversion between currencies.
- Outstanding balances across patients. The statistics screen shows what was collected per currency, net of reversals; the total owed is not shown.
- Reports of a redenomination of the Syrian pound were not confirmed from an official source, so two decimals are allowed and the doctor reviews the amount before saving.
