# Design system

Status: the owner confirmed two points on 2026-11-19 (D19, D20). Reference C is
the default visual design, and the product must be responsive across phones,
tablets, and desktop web. Token values, breakpoints, and component details
below are engineering proposals derived from that direction. Colors and sizes
are estimates sampled from images and compressed video frames.

Implemented so far: the shared theme in `mobile/lib/theme.dart` and the
responsive appointments screen (curved header, week strip, arrival cards, side
rail from 600 px, inline calendar from 1024 px). `accent` is deepened to
`#F2634E` in code so a white icon on it reaches 3:1; the reference coral
`#FF7A66` is used for decoration only. Booking opens as a full page under
600 px and as a 560 px dialog over the list above that. Sign-in stacks a curved
header over the form under 840 px and splits into a brand panel and the form
above that. Search, patient record, and patient edit use cards, initials
avatars, and tinted notices in a centered 620 px column at every width; a
list-plus-detail patient layout for wide screens is not built yet.
Checked on 2026-11-20 with `flutter analyze`, the 12 Flutter tests, and the demo build
in a desktop browser at 390, 768, and 1440 px. iPhone Safari, the connected
build, and the CI browser scenario were not run.

## Sources and how to use them

| Ref | Material | Role |
| --- | --- | --- |
| C | Phone still of a blue dental booking app: welcome screen and schedule screen | **Default look**: palette, header shape, cards, chips |
| A | Phone still and 17 s desktop video of an appointments product | Structure: day list, counters, booking dialog, popover, toast, wide layouts |
| B | 20 s phone video of a dental patient app | Structure: tooth chart, per-tooth history sheet, record detail |

When the references disagree on appearance, C wins. A and B supply screens and
interactions that C does not show, restyled with C's tokens.

All three are third-party concept designs. Reuse the patterns, spacing, and
interaction ideas. Do not copy brand names, logos, illustrations, photos, or
exact screen compositions. Tooth artwork and any illustration must be redrawn
or taken from a source with a compatible license.

## Visual language

- A saturated royal-blue header carries the screen title and date navigation.
  Its lower edge is a shallow convex curve over a white body.
- Soft organic shapes in coral and a lighter blue decorate the header corners.
  They are decoration only and never carry information or sit behind body text.
- The body is white. Cards are white with a wide, very soft blue-grey shadow
  and no border.
- Blue is the action and selection color. Coral is the single accent, used for
  the one forward action on a card and for attention.
- On the blue header the selected day is a white pill with blue text. On the
  white body the selected chip is a blue pill with white text.
- Controls are pills. Cards are 12–16 px rounded. Icons are line drawings with
  one solid blue dot as a highlight.
- Calm hierarchy: bold dark section titles, regular body text, grey captions.
- From A: pastel tints with a saturated leading edge mark categories in dense
  lists, and three text levels per block (meta, title, caption).

## Tokens

### Color

| Token | Value | Use |
| --- | --- | --- |
| `primary` | `#2660D9` | Header, primary button, selected chip, links |
| `primary-bright` | `#1A7FE8` | Header shapes, icon highlight dot, pressed/hover |
| `primary-soft` | `#E6F0FE` | Selected-row fill, hint banner, tinted tiles |
| `sky` | `#BEEBFB` | Decorative shapes, empty-state backgrounds |
| `accent` | `#FF7A66` | Card forward action, now-line, notification dot |
| `on-primary` | `#FFFFFF` | Text and icons on blue; selected-day pill fill |
| `canvas` | `#F4F8FC` | Page background behind panes on wide screens |
| `surface` | `#FFFFFF` | Body, cards, sheets, dialogs |
| `surface-sunken` | `#F3F5F9` | Input fills, info rows, note boxes |
| `ink` | `#1B1D28` | Titles and primary text |
| `ink-muted` | `#6B7280` | Captions, secondary labels |
| `ink-faint` | `#A3A9B5` | Placeholder, unselected times, disabled |
| `hairline` | `#E6EAF1` | Dividers, table lines |
| `success` | `#1FA463` | Done, completed count |
| `warning` | `#E9A21B` | Pending, recommended-treatment tooth |
| `danger` | `#D64545` | Errors, cancelled, destructive actions |

`accent` is not an error color. Coral text on white fails contrast at body
sizes, so use coral as a fill behind white icons, not as text.

Category tints from A (fill / edge and label), for use only if categories are
adopted:

| Name | Fill | Edge |
| --- | --- | --- |
| Coral | `#FBE4DC` | `#F2622E` |
| Violet | `#E9E2F6` | `#8B5CF6` |
| Blue | `#DEE6F5` | `#3B82F6` |
| Green | `#DDEBDD` | `#2F9E5B` |
| Amber | `#F6E7CF` | `#E9A21B` |
| Neutral | `#E6E6E6` | `#8A8A8A` |

Check every text/fill pair for WCAG AA before use. The saturated label on a
pastel fill is the pair most likely to fail at small sizes.

Tag pairs (implemented). The reference `success` and `warning` fail as small
text, so tags use darker text on a soft fill. Each pair reaches at least 4.5:1.

| Use | Text | Fill |
| --- | --- | --- |
| Arrived, visit done | `#1F7A4D` | `#E3F4EA` |
| No-show, incomplete record, caution | `#B45309` | `#FFF4E5` |
| Cancelled, neutral | `#4B5563` | `#F1F3F6` |
| Booked | `primary` | `primary-soft` |

### Type

Reference fonts are geometric Latin sans faces. The product keeps the bundled
Noto Sans Arabic. Arabic needs more line height than the references use.

| Role | Size / weight | Example |
| --- | --- | --- |
| Screen title | 28 / 500 | Appointments |
| Section title | 18 / 600 | Today's schedule, Notes |
| Block title | 15–16 / 500 | Patient name on a card |
| Body | 14 / 400 | Field values, list rows |
| Caption | 12–13 / 400, muted | Sub-labels, meta |
| Numeric display | 20–24 / 500 | Day number, counters |

Use tabular figures for times, dates, counters, and money.

### Shape, spacing, elevation

| Token | Value |
| --- | --- |
| Spacing scale | 4, 8, 12, 16, 20, 24, 32 |
| Screen gutter (phone) | 16–20 |
| Radius: control | 999 (pill) |
| Radius: chip / tile | 12–16 |
| Radius: card | 12–16 |
| Radius: dialog / sheet | 24–28 |
| Header curve | Convex arc, about 24 px deep at phone width |
| Shadow: card | `0 8 24 rgba(38,96,217,.08)` |
| Shadow: popover / dialog | `0 16 40 rgba(27,29,40,.16)` |
| Touch target | 44 minimum; primary buttons 48–52 high |

## Responsive layout

Confirmed requirement (D20): every screen works on phones, tablets, and
desktop web from one Flutter codebase. The breakpoints and layouts below are
proposals. Decide layout from the available width with `LayoutBuilder`, never
from the device type.

| Class | Width | Navigation | Layout | Detail and forms |
| --- | --- | --- | --- | --- |
| Compact (phone) | under 600 | Bottom bar | One column, 16 px gutter | Full-screen route or bottom sheet |
| Medium (tablet portrait, small window) | 600–1023 | Navigation rail on the leading side | One wide column, or list plus detail at 840 and above; 24 px gutter | Centered dialog, 560 max width |
| Expanded (tablet landscape, desktop) | 1024 and above | Rail with labels | List pane plus detail pane; content capped at 1200 and centered; 32 px gutter | Detail in the side pane; forms in a dialog |

**Navigation (D26, implemented 2026-11-20).**
- **Tabs:** three, المواعيد، المرضى، المزيد.
- **Phones:** a white bottom bar with a hairline top border.
- **600 px and wider:** a rail on the leading (right) edge, with labels below the icons. From 1024 px the labels sit beside the icons.
- **State:** each tab is built when first shown and then kept, so the chosen day and the search query survive switching.
- **Detail screens:** they open above the bar, as in WhatsApp.
- **Android back:** on another tab, it returns to المواعيد first.
- **Assistant:** the microphone stays on every tab and keeps clear of the bar.
- **Search:** the header search button switches to المرضى.
- **Sign-out:** it moves to المزيد and asks for confirmation.

**Dates.** Dates are written with the month names used in Syria and Iraq («الجمعة، 20 تشرين الثاني 2026») and with Western digits, as in the rest of the app.

**Chevrons.** Material chevrons mirror with the text direction, so the code uses the LTR meaning:
- `chevron_right` means forward, and points left in Arabic.
- In the week strip, «previous» uses `chevron_left`.

Rules that hold at every width:

- One set of tokens and components. Only arrangement changes between classes.
- The blue header keeps its content height. On medium and expanded widths it
  spans the content area only, beside the rail, and the curve gets shallower.
  Decorative shapes are hidden when they would crowd the title.
- Card grids reflow by minimum tile width (about 150 px), not by fixed column
  counts. Horizontal scrollers on phones become wrapping grids on wide screens.
- Text lines stay under about 70 characters; forms stay under 560 px wide.
- The tooth chart scales as a vector up to a 480 px maximum and keeps 44 px
  targets per tooth; on compact width the two arches may stack.
- Tables are allowed only from medium width up. On compact width the same data
  is a list of cards.
- Hover and keyboard focus states exist for pointer devices; nothing depends
  on hover. Tab order follows the RTL visual order.
- Respect safe areas, the on-screen keyboard, 200% text zoom, and both
  orientations. A sticky primary action stays above the keyboard on phones.

Check each affected screen at 360, 390, 768, 1024, and 1440 px wide in Arabic
RTL. A narrow desktop browser does not replace the iPhone Safari check.

## Components

| Component | Anatomy and behavior | Source |
| --- | --- | --- |
| Curved header | Blue block with back and menu icons, centered title, month switcher with chevrons, and a week strip; convex lower edge | C |
| Week strip (on header) | Seven columns of weekday over day number in white; the selected day is a tall white pill with blue text | C |
| Section header | Bold title with a trailing blue text link ("See all") | C |
| Icon tile | White raised tile, line icon with a blue dot, label below; scrolls sideways on phones, wraps on wide screens | C |
| Person card | White raised card: avatar or initials, name, caption, a row of time chips, and a coral square forward button in the trailing bottom corner | C |
| Time chip (inline) | Plain grey time text; the selected one is a blue pill with white text | C |
| Page dots | Three dots, the current one solid white, for onboarding only | C |
| Top bar | Wordmark, then round 40 px icon buttons (menu, notifications with dot, avatar) | A |
| Search and voice bar | Pill field with leading accent mark, placeholder, trailing black round microphone | A |
| Assistant window (implemented) | One dialog, at most 520 px wide. It holds the icon and title, «سمعت» or «طلبت» with the request, the text, rows or capability examples as chips, follow-up buttons, and a box for the next request. Buttons: إغلاق; «حاول مجددًا» for a failed typed request; the answer's action as the primary button. Used for answers, choices, and problems, never for a plain task | Owner request |
| Alert chips (implemented) | Medical alerts (D25): a red chip with a warning icon for a high alert, amber with an info icon for caution, always icon plus word. The compact form on list rows and day cards shows the first alert and «+N». They never pop up on their own | Owner request, research |
| Assistant note (implemented) | A card above the screen after a task opens: what was heard, what was done, amber for a warning, follow-up buttons, and a close button. Placed above the microphone. On phones it spans the width; on wide windows it is 420 px at the bottom end. Hidden while the keyboard is open and while a dialog or sheet is open, so it never covers that window's buttons | Owner request |
| Day counters (implemented) | Equal tiles in one row above the day list, even at 360 px: a large count over a short label (الكل، بالانتظار، وصلوا، لم يحضروا، ملغاة when any). The selected tile is filled `primary`. Tapping filters the list (D27) | A, owner request |
| Arrival card (implemented) | Time pill at the start; the name with the next step («وصل», a filled button) and a ⋮ menu on the first line; status, reason, alert, and «ناقص» tags below at the card's width; then the note and any cancellation reason. Cancelled and no-show cards use a grey time pill and muted name | C, owner request |
| Status and reason tags (implemented) | Small pills, always an icon plus a word. Status: «وصل» or «تمت الزيارة» green, «لم يحضر» amber, «ملغى» grey, «محجوز» blue. Reason: white with a hairline edge | Owner request |
| Assistant button (implemented) | 60 px round button, `primary`, `accent` while listening, with a dark status pill (listening seconds, cancel, or "preparing"). When idle, a 44 px white keyboard button beside it opens the typed request box. Bottom start on phones, raised above a screen's bottom bar; bottom end on wide windows, clear of the side rail. Hidden while the keyboard is open, on dialogs, and when the assistant is off | Owner request |
| Segmented control | Sunken pill track; the selected segment is a `primary` pill | A, B |
| Day strip (on body) | Seven tiles with weekday letter above day number. Selected is `primary`; days with bookings carry a dot | A |
| Counter tiles | Three equal tiles: large number and a caption. Number color carries status | A |
| Appointment block | Tinted rounded block: leading edge, small colored time, name, muted caption, optional trailing avatar or badge | A |
| Now indicator | Accent pill with the current time, plus a thin accent line across the list | A |
| Popover card | Anchored white card: avatar, name, status chip, sunken info rows with icons, then one primary action, one secondary action, one icon action | A |
| Booking dialog | Title and round close; stacked labelled select rows (avatar or icon, value, caption); day tiles; time chips; hint banner; footer with checkbox, text cancel, primary pill | A |
| Time chip | Outlined pill; selected state fills with `primary` | A |
| Hint banner | Tinted row with the accent mark and one sentence | A |
| Toast | Dark (`ink`) pill at the bottom: success icon, one-line message, colored trailing note | A |
| Tooth chart | Two arches drawn as outlines with numbers outside the arch. Fill color carries state; the selected tooth is solid with a halo. Legend sits above | B |
| Tooth history sheet | Draggable sheet: tooth name, number badge, record count; a dated timeline of cards | B |
| Record card | Title, status with icon (Done / Pending), diagnosis chip, footer strip with dentist and clinic | B |
| Record detail | Summary card, key-value rows, before/after notes on a vertical timeline, itemized lines with quantity badge and right-aligned amount, section totals | B |
| Settings list | Grouped rows under small uppercase section labels: icon, label, chevron | B |
| Skeleton | Grey rounded bars matching the final layout while content loads | B |

## Interaction and motion

- Pressing a block highlights it with a colored outline and opens its detail
  next to it (popover on wide screens, sheet on phones).
- Dialogs fade and scale in over a blurred, dimmed background.
- View switches (day, week, month) crossfade; the selected pill slides.
- Sheets rise from the bottom with a drag handle and can expand to full height.
  A second level stacks above the first, which recedes.
- Detail screens show a skeleton first, then crossfade to content.
- A successful save closes the dialog, highlights the new block in place, and
  shows a toast. No separate confirmation screen.
- Durations look like 200–300 ms with ease-out. Honor reduced-motion settings.

## UX patterns worth adopting

1. The day list is the home screen. Counters above it answer "how is today
   going" without navigation.
2. Booking is one surface: patient, day, time, save. Day and time are tiles
   and chips, not system pickers.
3. Detail comes to the item. Open a popover or sheet, keep the list visible.
4. The tooth is the entry point to clinical history. Tap a tooth, read its
   records, open one record.
5. Status is always icon plus word plus color, never color alone.
6. Search and voice share one always-visible bar.

## Adaptation required for this product

| Reference behavior | Required change | Reason |
| --- | --- | --- |
| Left-to-right layout | Mirror everything: leading edge on the right, back chevron flipped, timeline rail on the right, amounts on the left. Keep phone numbers and tooth codes left-to-right | Arabic-first RTL |
| Time-range blocks (9:00–10:00) sized by duration | Show a single arrival time; equal-height rows in a list. Identical times stack | D14: arrival times, no duration or overlap rule |
| Several therapists, columns per therapist, avatars | Remove. One doctor, one list | D03 |
| "Send SMS confirmation" checkbox | Remove | Patient reminders are deferred |
| AI suggestion and auto-book | Remove, or keep the banner only for reviewed voice drafts | D18: drafts only, the doctor saves |
| Patient-facing tooth chart with two states | Doctor-facing chart. Add primary teeth (51–85) and mixed dentition. Distinguish unassessed from healthy, and observed state from planned work | D15, backend expansion |
| Chart numbers 11–48 | Already FDI. Keep, and add the primary quadrants | Working FDI selection |
| Prices and totals in record detail | Hide until charges and payments are specified | Finance rules are pending |
| Desktop week and month grids | Defer. Phone day list first; `table_calendar` only if dentists ask for month view | iPhone-oriented first release |
| Photo avatars | Use initials. No patient photos | Synthetic data only; less personal data |
| "Available doctors" list with star ratings and specialties (C) | Reuse the card for patients and today's arrivals: name, phone, arrival time. No ratings | C is a patient-facing booking app; this product is used by one doctor |
| "Choose procedures" tiles (C) | Reuse the tile for quick actions or for procedure choice when recording a visit | Booking does not select a procedure |
| Welcome illustration and onboarding pages (C) | Optional. Keep the blue and coral shapes on the sign-in screen; commission or license any illustration | Third-party artwork; the doctor signs in daily and needs speed |
| Near-black buttons and warm canvas (A) | Replace with C's blue primary and white body | D19 |

## Open decisions for the owner

1. Whether category tints mean anything in a single-doctor clinic. Candidates:
   appointment status, or new versus returning patient.
2. How far this document replaces the layout direction in
   [FLUTTER_UX_PLAN](FLUTTER_UX_PLAN.md). Its palette is superseded by D19; its
   rail, table, and dialog layout matches the responsive rules above.
3. Source and license for the tooth artwork and any illustration.
4. Whether the product needs a dark theme. None of the references show one.
