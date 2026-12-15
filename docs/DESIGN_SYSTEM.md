# Design system

Status: on 2026-11-26 the owner chose a glass visual direction (D39) from his
own references and asked for a system that any app can reuse. This replaces
the blue curved-header design (D19) and every earlier palette and mockup.

**Change on 2026-12-01 (D53, D54, D58):** the glass look below is superseded. The new direction is in the Figma file "Clinics — Design System" (solid surfaces, a user-selected brand colour, light and dark), built with `shadcn_ui` and `fl_chart` over Material. It is tried in `mobile/lib/spike`; the app still shows the glass theme until the re-skin. The rest of this document describes the current app.

The system lives in [design-system](../design-system/README.md). That folder
is the single source for tokens and components. This document records only how
the clinic app applies it.

## Confirmed by the owner
- Light theme: frosted glass on a soft teal-mint background. Dark theme: glass on deep navy with a glow.
- The brand colour is dynamic. The default is teal-mint; an app or a user can change it.
- Everything must be visually consistent across screens.
- The typeface is Tajawal (D65, replacing Amiri of D41).
- Teeth are shown with an interactive 3D model that helps the dentist, not a static picture. A free model is preferred (D40, pending).
- The product stays responsive across phones, tablets, and desktop web (D20).

## Proposed, not yet confirmed
- Token values, type sizes, component shapes, and layouts in `design-system/`.
- Clinic screens as drawn in `design-system/clinic.html`: the next appointment as the one brand panel on the day screen, patient record tabs (ملخص، الأسنان، الزيارات، الحساب), booking on one surface with no review step, and a three-pane desktop layout.

## Rules kept from earlier decisions
- Navigation (D26): bottom bar on phones, rail from 600 px.
- Status tags are always icon, word, and colour. Medical alerts appear once per screen (D25).
- The tooth chart is never mirrored by RTL: the patient's right is on the viewer's left. FDI numbering (see [Dental records](DENTAL_RECORDS.md)).
- Dates use the month names of Syria («26 تشرين الثاني 2026») and Western digits.
- Touch targets are at least 44 px. Check screens at 360, 390, 768, 1024, and 1440 px in Arabic RTL.

## Implemented on 2026-11-26
- The reusable Flutter package [packages/glass_ui](../packages/glass_ui/README.md): tokens, theme, and glass widgets.
- The app uses it everywhere. The old blue theme, the curved header, every hard-coded colour, and Noto Sans Arabic are gone. Tajawal (regular, medium, and bold) is bundled.
- المزيد › المظهر switches light, dark, or the device setting, and the brand colour, at once. The choice is kept in memory only and resets when the app restarts.
- CanvasKit is bundled in the web build (`--no-web-resources-cdn`), so the app makes no request to another host.
- Checked: `flutter analyze` clean; 92 app tests and 15 package tests pass; the demo web build viewed in a desktop browser at 390 and 1440 px, light and dark, teal and blue.

## Not done yet
- Screen structure still follows the old layout. The changes drawn in `design-system/clinic.html` (next appointment as the hero, record tabs, booking without the review step, one calendar on wide screens, Syrian month names in the calendar) are the next increment.
- Saving the appearance choice across restarts (needs local storage, which arrives with offline support).
- The 3D tooth model and its renderer (D40).
- A check on a real iPhone and a low-end Android phone, including the cost of the glass effect.
