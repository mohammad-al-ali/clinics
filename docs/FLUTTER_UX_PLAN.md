# Flutter web UX improvement plan

Status: proposed design and delivery order. The first review uses the cached
`fe0c4f1` Flutter Web demo. It runs at `http://127.0.0.1:8765/` while the local
preview server is running. The demo uses fictional in-memory data. The newer
Android booking work exists on `codex/mobile-booking-ux`; compare its reusable
widgets with this baseline before changing the web layout.

The implementation adopts the standard Flutter Material 3 admin layout. On
desktop it uses a navigation rail, an arrival table with column labels, and a
booking dialog. On a phone it uses a compact arrival list and a full-screen
booking form. Both sizes share the same theme and booking workflow. The
two-panel patient record layout remains a candidate for a later increment.
The search field now supports keyboard submission and a clear action that
returns focus to the field. Runtime verification of these source changes is
pending a fresh Flutter Web build.

## Current browser observations

- At 1440 × 900 the appointment list sits on the right with substantial
  unused space, while patient search is a small icon at the far-left edge.
  The full-row booking button is prominent but separates date selection from
  the arrivals it controls.
- At 390 × 844 the booking form exposes both patient paths and the review
  button. Counters under name and phone compete with the field labels, and
  the review button scrolls with the form.
- The patient search shows fictional patients with identical names and
  distinguishes them by phone. Blank booking review displays inline errors.
  Both behaviors should carry over.
- Desktop and narrow Chromium rendered in the review. The only console error
  observed was the missing favicon. A narrow browser viewport does not cover
  the iPhone Safari keyboard and touch interaction checks.

## Design direction

Use the arrival list as the visual anchor. Each row starts on the right with
a tabular time, followed by the patient name and the action to open the file.
Keep the date controls next to the list heading and make patient search an
explicit text action. Use the existing bundled Noto Sans Arabic family, with
the Material 3 type scale and bold section headings. The shared palette uses
canvas `#F4F6FA`, surface `#FFFFFF`, ink `#17243A`, action `#2357C5`, and divider
`#DAE2EF`. Check text and focus contrast before merge.

```text
Wide layout (visual order left to right)
[ New appointment / Patient search ] [ Selected day ] [ Appointments / Patients rail ]
[ Arrivals table with day controls                  ] [ Navigation rail             ]

Narrow layout (top to bottom)
[ Clinic / selected day ]
[ Search patients ] [ New appointment ]
[ Day controls ]
[ Arrivals ]

Booking on phone
[ New or existing patient ]
[ Patient fields or search ]
[ Arrival day and time ]
[ Sticky Review appointment action ]
```

The wide layout opens booking in a dialog over the appointment list. On phones,
use a dedicated booking screen and a sticky review action above the safe area.
Booking takes an arrival time, and the
same arrival time may be used for multiple patients. Show voice only where
the implementation is available and keep editable fields and manual booking
available on every supported browser.

## Delivery order

| Increment | Changes | Acceptance |
| --- | --- | --- |
| 1. Today and booking | Share Flutter theme, field and action components. Add explicit search, compact day navigation, responsive arrival list, and a persistent review action. Use short inline validation and preserve values on retry. | From Today, book a new patient and an existing patient using fictional data. Review, back, error, and retry preserve values. Equal arrival times are accepted. |
| 2. Patient search and record | Make name or phone search easy to find, distinguish identical names, support keyboard traversal, and make the patient record easy to open and edit. | An operator can select the intended patient among duplicate names. Browser Back restores search context. Loading, empty results and errors each have an appropriate action. |
| 3. Browser and pilot review | Run the same scenarios in Chrome desktop and on an actual iPhone with Safari. Observe both dentists performing three tasks using fictional data. | Check visible focus, RTL order, mixed Arabic text and phone numbers, long names, 200% zoom, on-screen keyboard, failed saves and session expiry. Record completion time, wrong selections and requests for help before and after. |

## Flutter package choices

| Component | Recommendation |
| --- | --- |
| Material 3 and `flutter_localizations` | Start here for layout, dialogs, form validation and accessibility. Keep the current bundled Arabic font, use `LayoutBuilder` for responsive layouts, and `Semantics` for custom controls. [Flutter adaptive design](https://docs.flutter.dev/ui/adaptive-responsive) · [Flutter localization](https://docs.flutter.dev/ui/internationalization) |
| `intl` | Adopt for shared Arabic date and time labels where the existing Material formatter is insufficient. Match the SDK's compatible version and continue using the clinic timezone for business logic. Dart-maintained, BSD-3-Clause, web support. [Package](https://pub.dev/packages/intl) |
| `go_router` | Evaluate in increment 2 if browser Back, refresh, and URL-based navigation require a dedicated router. Use a compatible release and keep authentication and record authorization in the existing services. Flutter-maintained, BSD-3-Clause, web support. [Package](https://pub.dev/packages/go_router) |
| `table_calendar` | Reserve for a month view if the dentists need navigation across several weeks. Reuse the SDK date picker and existing arrival list in increment 1. Community-maintained, Apache-2.0, web support. Verify RTL, focus traversal, and date handling before adopting. [Package](https://pub.dev/packages/table_calendar) |

Execute `flutter run -d chrome` from `mobile` once the Flutter SDK is available.
For the current review, serve the cached demo artifact with a local HTTP server
and open its loopback URL in Chrome. A connected check requires the Spring Boot
test environment described in the [mobile README](../mobile/README.md).
