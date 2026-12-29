# Expenses and income

Decision D107. The server side and the screens are built.

## What it does
- An **expense** is an amount in SYP or USD, a category, a clinic-local day (today unless changed, never later), and an optional note.
- **Income is never entered here.** It is what the patient ledger collected: payments less refunds, net of reversals (the same figure as the statistics). What patients still owe is not income.
- The summary of a period shows income, expenses, and net per currency, and expenses by category. Nothing is converted (D28). Net may be negative.

## Rules
- Amounts are text, as in [PAYMENTS](PAYMENTS.md). The `Idempotency-Key` becomes the expense's id, so a retry never counts twice.
- An expense is never edited or deleted. **Cancel** keeps it in the list, marked, and out of every total. **Correct** cancels it and records the right one in the same transaction; the new one names it in `correctsId`.
- A cancelled expense stops counting on its own day, so the month of the mistake is right again. This differs from the patient ledger, where a reversal is dated today; there is no running balance here for it to disturb.
- Recording and cancelling are audited (`EXPENSE_RECORDED`, `EXPENSE_CANCELLED`): who and when, never the amount or the category.

## Categories
- Built in: إيجار، رواتب، مواد طبية، مخبر الأسنان، كهرباء وماء وإنترنت، صيانة وأجهزة، أخرى.
- The doctor adds and removes categories, built-in ones included. «أخرى» always stays, so an expense can always be recorded. At most 60.
- Removing one takes it out of the choices only. Recorded expenses keep its name and still count under it. Adding the name again brings it back.
- An expense under a category removed meanwhile is accepted, so an open form or an offline device does not lose it. A name the clinic never had is refused.
- Renaming a category is not built. Changes to the list are not audited.

## Permissions
- `EXPENSES_READ`: the list, the summary, the categories. Income and net are absent, not zero, without `FINANCE_READ`.
- `EXPENSES_WRITE`: record expenses and manage the categories. Correcting and cancelling show a stored amount, so they need `EXPENSES_READ` too.
- The doctor holds both and grants them per person. They are in no template, the accountant's included.
- The income list (`GET /api/finance/payments`) names patients: `FINANCE_READ` and `PATIENTS_READ`.

## Screens
Built from the mockups the owner approved on 2026-12-29 (D53, D107), in `mobile/lib/expenses_page.dart`; the models are in `expenses.dart`.

- «المزيد» has «الدخل والمصاريف»: the period, one card per currency (net, income, expenses), and the lists «المصاريف» and «الدخل». It is «المصاريف» alone, with no income or net, without `FINANCE_READ`; the income list also needs `PATIENTS_READ`.
- A wide window adds «أين ذهب المال؟»: the expenses by category.
- «إضافة مصروف» on that screen, and «مصروف» in the half circle of «+» and the home tiles, for whoever holds `EXPENSES_WRITE`. No category is chosen for the user.
- A row opens the expense, where it is corrected (the form, filled) or cancelled (after a confirmation).
- «إدارة التصنيفات», from the form, adds and removes categories; a removal can be undone from its notice.
- The two keys are in the staff screen under «المال».

## Not in this slice
- Income that does not come from patients: recommended against for now; the owner has not answered.
- A photo of the receipt, repeating monthly expenses, lab orders (D96), and the assistant.
- Offline: expenses are not in the sync feed yet. Ids already come from the device, so adding them needs a new `SyncLog.Kind`.
