# Medical interview: question list and alert levels

Status: **draft for the owner and the two dentists to review** (2026-12-19, D80). Nothing here is built.
Every level and every wording is a proposal. Codes marked *existing* are in `MedicalCondition` today;
the rest are new. Design and screens are in [MEDICAL_INTERVIEW](MEDICAL_INTERVIEW.md).

## How answers work
- A **question** stores: not asked (default), yes, no, or unknown. A "yes" may carry a detail text (up to 300 characters).
- A **disease step** (the chips in step 3) works differently, because 25 three-way controls would be slow.
  The doctor ticks what the patient has. The step then has its own state: **not asked**, **asked** (every unticked
  disease means "no"), or **patient does not know**. Pressing «لا شيء من هذه» sets the step to *asked* with nothing ticked.
- Alert levels: **HIGH** (red), **CAUTION** (amber), **RECORD** (no alert). A level applies when the answer is "yes".
  "Unknown" on a HIGH or CAUTION question shows a grey «لم يُحسم: …» line in the summary, not an alert.

## Step 1: personal data (fields, not questions)
File number (automatic, per clinic), full name, birth date, age (computed), sex, phone, address (city or area),
occupation, height (cm, 40 to 250), weight (kg, 2 to 400), treating doctor (pick from the clinic's doctors),
interview date (set by the app when the interview is saved).

## Step 2: general history
| Code | Spoken question | Type | Level on yes |
| --- | --- | --- | --- |
| `LAST_CHECKUP` | متى كان آخر فحص طبي؟ | date, optional | none |
| `PERSONAL_DOCTOR` | ما اسم طبيبك الشخصي؟ | text, optional | none |
| `UNDER_TREATMENT` | هل تتلقى علاجًا طبيًا حاليًا؟ | answer + detail | CAUTION |
| `SERIOUS_ILLNESS` | هل أُصبت بمرض خطير سابقًا؟ | answer + detail | CAUTION |
| `SURGERIES` | هل أجريت عمليات جراحية؟ | answer + detail | RECORD |
| `HOSPITALISED_5Y` | هل دخلت المستشفى في السنوات الخمس الأخيرة؟ | answer + detail | RECORD |

## Step 3: diseases (chips, grouped)
| Group | Condition | Code | Level | Source |
| --- | --- | --- | --- | --- |
| القلب والدورة الدموية | مرض قلبي أو في الشرايين | `HEART_DISEASE` | HIGH | existing |
| | حمى روماتيزمية | `RHEUMATIC_FEVER` | CAUTION | new |
| | عيب قلبي خلقي | `CONGENITAL_HEART` | CAUTION | existing |
| | صمام صناعي أو التهاب شغاف سابق | `VALVE_OR_ENDOCARDITIS` | HIGH | existing |
| | ناظم قلب أو اضطراب نظم | `PACEMAKER_ARRHYTHMIA` | CAUTION | existing |
| | ارتفاع ضغط الدم | `HYPERTENSION` | CAUTION | existing |
| | ألم صدر أو ضيق نفس | `CHEST_PAIN_DYSPNEA` | CAUTION | new |
| | تورم الكاحلين | `ANKLE_SWELLING` | CAUTION | new |
| | سكتة دماغية سابقة | `STROKE` | CAUTION | existing |
| الصدر | ربو | `ASTHMA` | CAUTION | existing |
| | حمى القش | `HAY_FEVER` | RECORD | new |
| | سل | `TUBERCULOSIS` | CAUTION | existing |
| | سعال مزمن أو نفث دم | `CHRONIC_COUGH` | CAUTION | new |
| | مرض رئوي مزمن | `CHRONIC_LUNG` | RECORD | existing |
| الغدد والكلى والكبد | سكري | `DIABETES` | CAUTION | existing |
| | الغدة الدرقية | `THYROID` | RECORD | existing |
| | مرض كلوي أو غسيل | `KIDNEY_DISEASE` | CAUTION | existing |
| | مرض كبدي أو يرقان | `LIVER_DISEASE` | CAUTION | existing, label widened |
| | التهاب كبد B أو C | `HEPATITIS` | CAUTION | existing |
| | قرحة معدية | `PEPTIC_ULCER` | CAUTION | new (painkillers) |
| الدم | فقر دم أو تلاسيميا | `ANEMIA` | CAUTION | existing |
| | اضطراب نزف أو تخثر | `BLEEDING_DISORDER` | HIGH | existing |
| العظام والجلد والأعصاب | التهاب مفاصل | `ARTHRITIS` | RECORD | new |
| | مفصل صناعي | `JOINT_REPLACEMENT` | RECORD | existing |
| | هشاشة العظام وأدويتها | `ANTIRESORPTIVE` | HIGH | existing |
| | صرع | `EPILEPSY` | CAUTION | existing |
| | أمراض نفسية وأدويتها | `PSYCHIATRIC` | RECORD | existing |
| | أمراض جلدية | `SKIN_DISEASE` | RECORD | new |
| الأورام والمناعة | ورم أو سرطان سابق | `TUMOUR_HISTORY` | CAUTION | new |
| | أشعة على الرأس أو العنق | `HEAD_NECK_RADIOTHERAPY` | HIGH | existing |
| | علاج كيميائي حالي | `CHEMOTHERAPY` | HIGH | existing |
| | ضعف مناعة أو زرع عضو | `IMMUNOSUPPRESSION` | CAUTION | existing |
| | نقص المناعة المكتسب | `HIV` | CAUTION | existing, **sensitive** |
| | الزهري | `SYPHILIS` | CAUTION | new, **sensitive** |
| عادات | تدخين | `SMOKING` | RECORD | existing |

The screen shows «الحالات المحددة: N». `SYPHILIS` and `HIV` follow the sensitive rule below.

## Step 4: bleeding history (questions)
| Code | Spoken question | Level on yes |
| --- | --- | --- |
| `BLEED_AFTER_EXTRACTION` | هل حدث نزف غير طبيعي بعد قلع سن أو جراحة؟ | HIGH |
| `EASY_BRUISING` | هل تظهر عندك كدمات بسهولة؟ | CAUTION |
| `PRIOR_TRANSFUSION` | هل نُقل إليك دم سابقًا؟ | RECORD |
| `CLOTTING_DISORDER` | هل لديك اضطراب في تخثر الدم؟ | HIGH |

Plus one free note. A "yes" on `CLOTTING_DISORDER` and a ticked `BLEEDING_DISORDER` raise the same alert once.

## Step 5: current medicines (a list)
Each entry: class (required), name (up to 80), dose (up to 40), frequency (up to 40). Up to 30 entries.
"No medicines" is one explicit answer.

| Class code | Arabic | Level |
| --- | --- | --- |
| `ANTICOAGULANT` | مميعات الدم ومضادات التخثر | HIGH |
| `NITROGLYCERIN` | نتروغليسرين | HIGH |
| `ANTIPLATELET` | أسبرين ومضادات الصفيحات | CAUTION |
| `CORTISONE` | كورتيزون | CAUTION |
| `INSULIN` | إنسولين | CAUTION |
| `HEART_DRUG` | أدوية القلب | CAUTION |
| `SEDATIVE` | مهدئات | CAUTION |
| `ANTIBIOTIC` | مضادات حيوية | RECORD |
| `ANTIHYPERTENSIVE` | أدوية ضغط الدم | RECORD |
| `HORMONAL` | موانع الحمل والعلاجات الهرمونية | RECORD |
| `OTHER_DRUG` | أدوية أخرى | RECORD |

The assistant keeps mapping an obvious medicine name to its class (D25).

## Step 6: drug allergies (a list)
Each entry: substance class (required), kind of reaction (rash, swelling, difficulty breathing, anaphylaxis, other),
severity (mild, moderate, severe), free note (up to 200). "No known allergies" is one explicit answer.

| Class code | Arabic | Level |
| --- | --- | --- |
| `ALLERGY_LOCAL_ANESTHETIC` | المخدرات الموضعية | HIGH |
| `ALLERGY_PENICILLIN` | البنسلين والمضادات الحيوية | HIGH |
| `ALLERGY_SULFA` | أدوية السلفا | HIGH |
| `ALLERGY_NSAID` | الأسبرين والمسكنات | HIGH |
| `ALLERGY_LATEX` | اللاتكس | HIGH |
| `ALLERGY_IODINE` | اليود ومواد التباين | CAUTION |
| `ALLERGY_CODEINE_HYPNOTIC` | الكوديين والمنومات | CAUTION |
| `ALLERGY_OTHER` | مواد أو أدوية أخرى | CAUTION |

A reaction of **anaphylaxis**, or severity **severe**, raises any allergy to HIGH.

## Step 7: more information
| Code | Spoken question | Type | Level on yes |
| --- | --- | --- | --- |
| `PRIOR_COMPLICATION` | هل حدثت لك مضاعفات في علاج أسنان سابق؟ | answer + detail | CAUTION |
| `OCCUPATIONAL_RADIATION` | هل تتعرض للإشعاع في عملك؟ | answer | RECORD |
| `CONTACT_LENSES` | هل ترتدي عدسات لاصقة؟ | answer | RECORD |
| `OTHER_DISEASES` | أمراض أخرى غير مذكورة | text | none |
| `PREGNANCY` | هل هناك حمل؟ | answer (female only) | CAUTION |
| `POSSIBLE_PREGNANCY` | هل هناك احتمال حمل؟ | answer (female only) | CAUTION |
| `BREASTFEEDING` | هل ترضعين؟ | answer (female only) | RECORD |

The three female questions are hidden for male patients, as today.

## Sensitive conditions (approved 2026-12-19, rule corrected the same day)
`HIV`, `SYPHILIS`, and `HEPATITIS` are shown by name only to **the clinic's doctor**.
A first draft said "those who hold the medical read permission", but the secretary and nurse templates hold it,
so that would have hidden nothing. The rule is therefore by role:
- Anyone else with `MEDICAL_READ` sees a generic CAUTION alert, `REVIEW_WITH_DOCTOR` («يتطلب مراجعة الطبيب»), instead of the name.
- The same rule covers the history itself, the patient and appointment alerts, the sync feed, and the assistant's answers.
- A save by someone who cannot see them keeps the stored sensitive conditions untouched and ignores any sent.
- The audit event never holds the name.

## Disease step rule (approved 2026-12-19)
A disease step is *asked* once the doctor presses next or «لا شيء من هذه»; until then it stays *not asked*.
The server stores the step state the client sends and never sets "no" by itself.

## Questions for the two dentists
1. Is each wording understandable to a patient, and is each level right? Mark any you change.
2. Should rheumatic fever, ankle swelling, and chest pain raise HIGH when they appear together with a heart condition?
3. Are the eleven medicine classes enough, and should `NITROGLYCERIN` really be HIGH?
4. Is `CONTACT_LENSES` useful for a dental file, or should it be dropped?
5. Anything the form misses that a dentist always asks.
