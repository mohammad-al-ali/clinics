# Handoff (2027-01-02)

For continuing on another computer. Read `AGENTS.md`, then this file. `docs/LAUNCH_READINESS.md` is the full log.

## Start

```powershell
git clone https://github.com/mohammad-al-ali/clinics.git
```

```powershell
cd clinics
```

```powershell
git switch feature/offline-read
```

Already cloned: `git fetch`, `git switch feature/offline-read`, `git pull`.

Then say to the assistant: «اقرأ docs/HANDOFF.md وتابع».

## Rules the owner set

- Answer the owner in Arabic. They often speak by voice; ask when a word is unclear, do not guess.
- Best UI/UX; show a design and wait for approval before building a screen.
- Tests run on GitHub only: no local `flutter test`, `flutter analyze` or Maven tests. Compile checks are fine:
  `mvn -o -q test-compile` in `backend/`, and `flutter build web --no-pub -o build/zz_check` in `mobile/`
  (delete `build/zz_check` afterwards).
- **No merge to `main`, no deploy, no release** of this branch without a new explicit yes.
- The repository is public: no secrets, real records or personal data in it.

## Where the work stands

Branch `feature/offline-read`, not merged, not released, not tried on a real phone.

| Part | State |
| --- | --- |
| Reading offline, unlock screens (D114) | Built; checks passed |
| Saving offline and sending later (D115) | Built; checks passed |
| Prescriptions offline, a number per phone (D116) | Built; one check failed (a missing i18n mark), fixed in the latest commit, **result not yet seen** |
| «الأمراض والتنبيهات» (D117) | **In progress**: server written and compiling, its tests never run; phone and screens not started |

First thing to do: look at the latest `pilot` run of the branch on GitHub and fix what fails.

## D117: what the owner asked and approved

Asked (2027-01-01): full management of diseases and alerts from «المزيد», with the best UI/UX. The design was shown and
approved («اعتمدته، نفّذه»). It replaces the fixed medicine-family dictionary of [ALLERGY_CLASSES](ALLERGY_CLASSES.md).

The approved design:

- A row «الأمراض والتنبيهات» in «المزيد», opening one page with two tabs: «الأمراض» and «الحساسيات».
- One field that searches and adds, then «إضافة مرض» / «إضافة حساسية».
- Diseases are grouped by body system, then «أضافتها العيادة». Each row has a level badge: «خطر» (red), «انتباه»
  (amber), «تسجيل فقط» (grey). Built-in conditions that raise an alert show a lock: never removed, level fixed.
- Each allergy row says how many medicines it warns about, or «لا أدوية مرتبطة».
- An entry's page: the level (three choices), and for an allergy «تنبّه عند كتابة هذه الأدوية» as removable chips, a
  field «أضف دواءً أو اسمًا تجاريًا», and «مقترحة، لا تعمل حتى تضيفها» as dashed chips; then «حفظ».
- A suggestion never warns until the doctor adds it.

### Done (server)

- `V43__clinic_list_settings.sql`; `ClinicListService.set`, `Items.settings` (reaches phones through the sync
  export's `clinicLists`); `PUT /api/clinic-lists/diseases/settings` and `.../allergies/settings` with
  `{name, level?, medicines[]}`. `name` is the clinic's own name, or the wire code of a built-in condition.
- A level is accepted only for a name the clinic added; medicines only for an allergy; neither removes the row.
- `AllergyCheck.match` takes the linked medicines, keyed by folded class code or folded added name.
- `openapi.yaml`, `RouteTable`, `StaffAccessIntegrationTest`, `RouteIsolationIntegrationTest`, `AllergyCheckTest`.
- Not written yet: an integration test of saving a setting and of the warning on an issued prescription.

### Left (app, `mobile/lib`)

1. `clinic_lists.dart`: read `settings` into `ClinicList` (keyed by `foldName(name)`); `codes.dart` has `AlertLevel`.
2. `ClinicStore.setClinicListEntry` in `clinic.dart` (demo store keeps settings in `_put`) and `api.dart`.
   Saving it needs a connection.
3. `local/allergy_check.dart`: the same linked medicines as the server, with the same test cases;
   `local/synced_store.dart` passes them from the copy in `checkPrescription` and `issuePrescription`.
4. New screen as above (pattern: `manage_lists.dart`); move disease and allergy out of `OtherListsPage` (`_others`),
   update `manageOthersHint` and `test/manage_lists_test.dart`. Texts go in `l10n/app_ar.arb`, then `flutter gen-l10n`.
   - Allergies shown: penicillin, local anaesthetic, NSAID, latex, then sulfa, iodine, codeine (these come from the
     interview, so the old list did not show them), then the clinic's own. Not «حساسية أخرى».
   - Without a setting, an added allergy counts as «انتباه» and an added disease as «تسجيل فقط».
5. Show added names marked «خطر» or «انتباه» as chips in the record (`patients/medical.dart`, `patients/profile.dart`).
   The home and booking lists show only built-in alerts; tell the owner that.
6. Suggestions offered (never applied by themselves):
   penicillin: Amoxicillin, Augmentin, Ampicillin, Penicillin V, Cloxacillin, Cephalexin.
   sulfa: Co-trimoxazole, Sulfamethoxazole, Sulfadiazine.
   NSAID: Ibuprofen, Diclofenac, Naproxen, Ketoprofen, Mefenamic acid, Aspirin, Celecoxib.
   local anaesthetic: Lidocaine, Articaine, Mepivacaine, Prilocaine, Bupivacaine.
   iodine: Povidone-iodine. codeine: Codeine.
7. Add D117 to `DECISIONS.md`, update `CLINIC_LISTS.md`.

## Waiting for the owner, before any merge

- See the screens that were never drawn: «المزامنة» and its refused list, the count in the offline line, the sign-out
  block, other-account and old-PIN messages, the fingerprint switch, «فُحصت بمعلومات هذا الهاتف», the new-warning item.
- Try on a real phone in airplane mode. Deploy the server **before** any phone gets this app version.

## Elsewhere

- `main` is deployed and released as Android 0.1.18 (staged until the owner publishes it in the admin app). It holds
  the price list (D109), managed lists (D110), next appointment and sending documents, letterhead (D111, D112) and the
  server side of offline work (D113). Untried on a phone: sending a PDF to WhatsApp, the logo from the gallery.
- Later: offline manual mode, reminders and conflict screens; lab orders, X-rays per tooth, «دور اليوم», printing.
- Before real patients: publish terms and privacy (their text still says «الزيارات»), paid hosting, domain, lawyer,
  load test. The `security` workflow was failing on `main` (proxy image CVEs); not rechecked.

## Not in git

- `.local\` (backup, signing and release keys), the server SSH key, the pinned host key and the host `.env` are in the
  owner's encrypted file `clinics-secrets-*.tar.gz.gpg` (`deploy/pilot/README.md`). Needed only for server and release
  work. Never commit them.
- Per computer: JDK 21, Maven, MySQL 8.4, Flutter 3.47.5, `gh` signed in. The local test database and its fictional
  data do not move.
- The chat history and the assistant's memory stay on the old computer; this file stands in for them.
