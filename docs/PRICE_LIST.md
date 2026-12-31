# Price list and procedure quantities

Decision D109. The server side and the screens are built.

## Price list
- One price for each procedure, built-in or added by the clinic (D99), in **one currency for the whole list**. A visit's fee is in one currency and nothing is converted (D28), so a mixed list could not be added up. Changing the currency clears the prices on the screen after asking.
- A procedure without a price stays usable; the visit form says which ones the fee does not include and offers «أضف سعرًا» in place.
- A price is only a suggestion. The server never charges from the list, and no visit, plan, or ledger row refers to it: changing a price changes nothing already recorded.
- `GET` and `PUT /api/price-list` (migration V39). `PUT` replaces the whole list under a version; sending the stored list again changes nothing. Audited as `PRICE_LIST_SAVED`, never with a price.
- Prices are financial data (D33): read with `FINANCE_READ` or `FINANCE_WRITE`, changed with `FINANCE_WRITE`. A secretary and a nurse see none, and without `FINANCE_WRITE` the visit form shows no fee or payment.

## In the visit form («تسجيل مراجعة»)
- Pressing a procedure again adds one to its row instead of a new row; the button shows the count. «−» at one removes the row.
- One button chooses the row's teeth. The number of teeth sets the count, unless more times than teeth were asked for; then the row says how many are left without a tooth. Check-up, cleaning, and consultation ask for no tooth.
- Each time is stored as its own procedure on its own tooth, as before, so the tooth chart and history do not change. At most 50 in one visit. The record reads them back together: «حشوة · 14، 15».
- The fee is the sum of price times count until the doctor types a fee, clears it, or chooses another currency. It then stays, and one button returns to the sum. «المدفوع الآن» follows the fee (D97).
- A session of a treatment keeps its share of the agreed cost. Another procedure added to it is not charged from the list, because the visit's whole fee counts towards that treatment.

## In the treatment plan
The cost of a new treatment starts as the price of its procedure. An existing treatment never follows the list.

## Not built
Raising all prices by a percentage, prices for some patients, a price history, offline sync of the list, and renaming an added procedure. Removing one is in [CLINIC_LISTS](CLINIC_LISTS.md) (D110).
