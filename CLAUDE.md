# NutriX — Project Memory (CLAUDE.md)

> Yeh file Claude Code har session ke shuru mein automatically read karta hai.
> Isay tab tab update karna hai jab koi bara decision badle ya phase complete ho.

## Project Kya Hai

NutriX ek Flutter mobile app hai (FYP — Group S26CS044, UCP) jo Pakistani khane ki
photo le kar uska **dish name, estimated weight (grams), aur calories/macros**
batati hai. Target dishes (10 classes):

Bhutta (Boiled Corn), Aloo Gobi, Aloo Mutter, Chicken Biryani, Chicken Wings,
Chicken Roast, Gajar Ka Halwa, Bhindi, Mutton Chops, Gulab Jamun

## Current Scope (MVP — Iske Alawa Kuch Nahi Abhi)

- Food image classification
- Food area segmentation (weight estimation ke liye)
- Weight → calories/macros calculation
- Basic auth (signup/login/forgot password)
- User health-stats onboarding (height/weight/goal) — **koi medical alert logic nahi**
- Home dashboard (daily calories/macros)
- History/analytics (weekly/monthly)
- Profile/settings

**NutriBot chatbot = FUTURE feature. Is phase mein sirf UI placeholder rahega, koi backend logic nahi.**

## Tech Stack (Confirmed — Purane SDS document se DIFFERENT hai, woh outdated hai)

| Layer | Technology |
|---|---|
| Frontend | Flutter |
| State Management | **Provider** |
| Backend (main API) | **Node.js / Express** — auth, MongoDB, business logic, routing |
| ML Inference | **Python (FastAPI)** — separate microservice, PyTorch models yahan load hote hain. Node backend isay internally call karta hai jab image analyze karni ho. (Yeh split isliye hai kyunke trained models .pth/PyTorch mein hain — Python mein load karna sabse reliable hai) |
| Database | MongoDB Atlas |
| Classification Model | EfficientNet-B0 (timm), 10 classes, **94.86% test accuracy** — TRAINED |
| Segmentation Model | SMP UNet + ResNet34 encoder, binary mask, **91.85% IoU** — TRAINED |
| Weight Estimation | Hybrid: Plate-detection (Hough Circle, precise) + Standard-table fallback (area-ratio based) |
| Auth | JWT + bcrypt |
| Image hosting | Cloudinary (TBD — confirm in Phase 1) |
| Camera/Image Capture | `image_picker` package — single-shot capture/gallery-pick, cross-platform incl. web. NOT the `camera` package (no live preview needed, see rejected-approaches note) |

## Explicitly REJECTED Approaches (Don't Suggest These Again)

- ❌ YOLOv8-cls — purana SDS document mein tha, hum EfficientNet use kar rahe hain
- ❌ ARCore/ARKit spatial scanning — reject kiya, phone-hardware dependent tha
- ❌ Depth Anything V2 + coin calibration — reject kiya, unreliable/arbitrary calibration nikla
- ❌ Live real-time video AI overlay — hamara pipeline static photo capture → backend analyze karta hai (2-3 sec), live-frame detection NAHI hai. Figma ke "Live AI Camera Viewfinder" screen ka UI concept rakhna hai, lekin "live detection" wala real-time overlay backend se match nahi karta — Capture → Analyzing → Result flow use hoga.
  **Ban chuka hai:** `log_screen.dart` (capture, scan-frame visual, koi live dish-label/kcal overlay nahi) →
  `analyzing_screen.dart` (simulated 2.5s delay) → `confirm_log_screen.dart` (captured photo asli hoti hai,
  analysis data abhi bhi dummy). Camera access `image_picker` package se hai (single-shot capture/pick,
  `camera` package ka live-preview jaanbojh kar avoid kiya — hamari pipeline ko uski zaroorat nahi).

## Weight/Calorie Estimation — Kaise Kaam Karta Hai

```
Image → EfficientNet (dish label) → UNet (food segmentation mask)
      → Plate detected (Hough Circle)?
            YES → area_ratio = food_pixels / plate_pixels  ("plate_calibrated")
            NO  → area_ratio = food_pixels / total_image_pixels  ("estimated")
      → get_portion_grams(dish, area_ratio) → small/medium/large → standard-table lookup
      → grams × calories_per_100g (from researched reference table) → result
```

**Phase 2 mein confirm hui implementation details (ml_service/):**
- Classification input: 224x224 (EfficientNet-B0). Segmentation input: 256x256 (UNet).
  Dono ImageNet mean/std normalization use karte hain (pretrained backbones ke sath standard).
- Plate-detect hone par bhi weight **discrete small/medium/large table se hi aati hai** —
  farq sirf itna hai ke ratio poori image ki bajaye plate-ke-andar (plate-relative) nikalti
  hai, jo zyada accurate hai (background/table exclude ho jata hai). Koi physical cm²→grams
  formula nahi hai — real plate diameter (cm) currently unused hai isi wajah se.
- `get_portion_grams()` ke thresholds (0.15/0.30) abhi generic hain, dono paths
  (plate-relative aur whole-image ratio) same thresholds share karte hain — real
  test-images se tune karne honge (already flagged in reference_data.py, Phase 5 kaam hai).
- `/analyze` response mein `confidence` field bhi hai (0-100) — classification
  model ka softmax probability of the predicted class, Confirm & Log screen ke
  "XX% Match" badge ke liye add kiya gaya.

Reference weight/calorie table research-based hai (Pakistani/South-Asian nutrition
sources se), exact-measured dataset nahi — yeh disclosed limitation hai, documented
honi chahiye FYP report mein.

## Design Source

Figma design `/design` folder mein screenshots ke tor par hai. Isi ko base bana kar
Flutter widgets banane hain — improve karna hai (spacing/hierarchy/consistency),
lekin overall structure/flow same rakhna hai jo Figma mein hai.

## App Flow (Confirmed Order)

Splash (2s auto-skip) → Onboarding (3 screens) → Signup/Login/Forgot-Password →
User Setup (Identity → Stats → Goal) → Home Dashboard → [Bottom nav: Home | History |
Log(camera) | NutriBot | Profile]

Sab screens (Flutter) ab ban chuki hain — dummy/static data ke sath, koi backend call nahi
(Phase 4 kaam hai). NutriBot ka UI shell bhi ban chuka hai (chat bubbles, suggested prompts,
input bar) lekin **koi real AI/backend logic nahi** — har user-message ka reply hardcoded
static text hai ("NutriBot abhi development mein hai — jald aa raha hai!"), jaisa Current
Scope mein already decide tha.

## Design Quality Bar (Zaroori)

Figma screenshots (`/design`) **base/starting point** hain, final polish nahi.
Jab Flutter mein banayein: spacing consistency fix karo, proper visual hierarchy,
smooth micro-interactions/animations, polished component states (loading, empty,
error) — Figma se ache dikhne chahiye, copy-paste nahi. Har screen banate waqt
"kya yeh production-app jaisa lag raha hai?" test lagana hai, sirf "kya yeh
wireframe match karta hai" nahi.

## Confirm & Log Screen (Analyze Ke Baad) — CORRECTION: Figma Mein Thi

Pehle yaha likha tha "Figma mein nahi thi, yeh spec hai" — galat nikla.
`design/confirm and log.png` mein yeh screen maujood hai, aur uska structure
humari text-spec se kaafi zyada elaborate hai. Ab **Figma design authoritative
hai**, purani text-spec sirf fallback/reference hai jahan kuch missing lage.

Final structure (Flutter mein ban chuki hai — `confirm_log_screen.dart`).
Figma ka "Ingredients" section **hata diya gaya** — ML pipeline dish-level hai,
ingredient-level detection karta hi nahi, isliye woh section hamesha
hardcoded-dummy hi rehta aur misleading tha:
```
[Photo/background] [Back button]
[Dish Name]  [XX% Match]           [Edit icon]
MEAL TYPE: [Breakfast] [Lunch] [Dinner] [Snack]  (chip-select)
Estimated Weight: XXXg
Total Nutrients Estimated: XXX kcal [edit]
  PROTEIN Xg | CARBS Xg | FATS Xg
[Confirm & Log button]
```

**Gaps resolve ho chuke hain:**
- **Confidence %** — ADD ho gaya. `ml_service/services/inference.py`'s
  `predict_dish()` ab `(dish_key, confidence)` return karta hai (softmax
  probability of predicted class), aur `/analyze` response mein `confidence`
  field hai (0-100 scale). Verify kiya real test images se (100.0%, 99.6%).
- **Meal Type** — ADD ho gaya. `backend/models/MealLog.js` mein `mealType`
  enum field hai (`breakfast/lunch/dinner/snack`). Confirm&Log screen ke
  chips isi enum ki values (lowercase keys) set karte hain locally —
  backend call Phase 4 mein hoga.
- **Ingredients** — REMOVE ho gaya, poori tarah. Feature scope se bahar hai.
- **"Visual Portion" slider (Spoon/Katori/Plate)** — REMOVE ho gaya, poori
  tarah (2026-08-18 testing pass mein bug report hui thi). Yeh feature kabhi
  explicitly decide nahi hua tha, aur `/analyze` response ka shape
  (`weight_grams` — ek single number, koi discrete portion-size enum nahi)
  se match nahi karta tha; slider bhi UX-buggy tha. Ab iski jagah seedha
  `AnalysisResult.weightGrams` (backend se aayega, Phase 4) ek plain
  "Estimated Weight: XXXg" row mein dikhta hai — koi manual override nahi.
  `models/analysis_result.dart` ka `dummyAnalysisResult` (single constant,
  ab `PortionSize` enum/`biryaniPortionPresets` map nahi) preview ke liye
  use hota hai jab screen bina real result ke khulti hai.
- **Dish correction (manual)** — ADD ho gaya (2026-08-19). Dish-name ke
  pehle se maujood Edit icon (jo "Dish correction comes in Phase 4."
  snackbar dikhata tha) ab ek search-list bottom sheet kholta hai (10
  supported dishes, `dishDisplayNames` se). Naya dish select karne par
  calories/macros turant recalculate hote hain — `weight_grams` constant
  rehta hai, sirf dish-identity badalti hai (`recalculateForDish()`,
  `analysis_result.dart` mein), `ml_service/config/reference_data.py`'s
  `calculate_nutrition()` (per_100g × weight/100) ka exact mirror. Naya
  `dishReferenceData` const map bhi wahi per_100g/source values rakhta hai
  jo Python side pe hain — dono files manually sync rakhni hongi jab tak
  Phase 4 mein yeh call backend se na ho. Correction ke baad confidence
  badge "XX% Match" ki jagah "Manually selected" dikhata hai (purani
  confidence ab irrelevant hai, kyunke woh originally-predicted dish ke
  liye thi). `source` field bhi naye dish ke hisab se update hota hai
  (USDA vs secondary_estimate); `methodUsed`/`confidence` unchanged rehte
  hain (weight-estimation method dish-identity se independent hai).

"Confirm & Log" backend call abhi nahi karta (Phase 4 kaam hai).

## Open Items (Still Need Deciding)

- [ ] Macros (protein/carbs/fat) reference values — abhi sirf calories/100g researched hai, yeh Phase 2 mein add karni hain
- [ ] Image hosting service confirm (Cloudinary — purane doc mein tha, verify karna hai)
- [ ] Profile & Settings screens abhi Provider-backed dummy data pe hain. Theme toggle
      **UI-only hai** (state save hoti hai, lekin app ka actual dark theme nahi banaya
      abhi — sirf light `AppTheme` hai). Phase 4 mein backend + (agar chahiye) real
      dark-theme decide karna hai.
- [x] User Setup — Stats step (`user_setup_screen.dart`) aur Profile → Edit Stats
      (`stats_edit_screen.dart`) — dono ka cm/ft-in aur kg/lb unit toggle ab **real
      hai** (2026-08-18 bug-fix pass) — dono units mein input le sakte hain, canonical
      cm/kg mein hamesha convert hota hai (User.js schema isi format ki expect karta
      hai). Pehle "coming soon" visual-only tha, ab nahi. Dono screens same
      cm/inch aur kg/lb conversion constants use karte hain, alag-alag UI pattern ke
      sath (Setup Stats: always-visible text fields; Edit Stats: tap-to-edit dialog).
- [ ] Figma ke Profile-related screens mein email inconsistent tha (`Profile & Settings.png`
      mein "scheeza.wellness@email.com", `Account and Secuirity.png`/`Change Email.png` mein
      "alex.design@example.com") — dummy data mein pehla wala consistently use kiya hai
      sab jagah.
- [x] User Setup progress bar (`setup_progress_header.dart`) — **DECISION CHANGE, v2**
      (2026-08-19). Do iterations hui: pehle step-number-based tha (Step 1/2/3 of 3 =
      33/67/100%, "yeh normal hai" confirm kiya gaya tha ek pichle pass mein). Phir
      per-step form-completion (current step ke apne fields ki % — Identity 1/2 filled
      = 50% *us step ke andar*). Ab **TRUE OVERALL progress** hai — saare 3 steps ke
      total fields (Identity: gender+age=2, Stats: height+weight+activityLevel=3, Goal:
      goal+targetWeight=2 — total 7; activityLevel 2026-08-19 ko add hui,
      targetWeight ek baad wale 2026-08-19 pass mein) mil kar ek hi 0-100% scale
      banate hain, jo abhi tak kitne fields fill hue (kisi bhi step mein) uska
      proportion hai, current step se independent.
      "Step X of 3" label alag/step-number-based hi rehta hai. Progress bar visually
      `totalSteps` segments mein bata hai (ek segment per step) taake 33%/67%/100%
      step-boundaries dikhte rahein — `SetupProgressHeader._segmentFill(i)` har
      segment ka apna fill fraction compute karta hai overall value se.
      `_UserSetupScreenState` text-controllers pe listener lagate hain taake typing ke
      sath progress bar live update ho.
- [x] Onboarding "Skip" — **DECISION CHANGE** (2026-08-19). Pehle poori onboarding skip
      karke seedha Signup pe le jata tha (standard carousel pattern). User ne explicitly
      single-step-advance choose kiya (Next jaisa behave kare) — ab "Skip" bhi ek waqt
      mein sirf agli onboarding screen pe le jata hai, teesri/aakhri screen pe hidden
      rehta hai (jaisa pehle bhi tha).
- [x] Home Dashboard ki date (`user_dashboard_data.dart`'s `dateLabel`) — pehle hardcoded
      "Thursday, Jun 11" thi, ab `DateTime.now()` se real current date compute hoti hai
      (weekday + month-abbreviation + day). History screen mein koi "aaj ki date" display
      nahi hai — waha ke `dateLabel`s dummy PAST log-entries ki fixed dates hain (Monday
      May 15, etc.), jo intentionally static rehni chahiye (Phase 4 mein real backend
      data se aayengi).
- [x] Home Dashboard "Today's Meals" — Dinner/Snack cards ke "+" (quick-add) button pehle
      unwired thay (`onAddPressed` kabhi pass hi nahi hota tha `home_screen.dart` se).
      Ab `LogScreen` navigate karte hain, wahi flow jo bottom-nav ka camera-icon karta hai.
- [x] Account & Security screen ke top-bar ka gear/settings-icon (jo sirf "Settings coming
      soon" snackbar dikhata tha) hata diya, uski jagah Profile-avatar (`CircleAvatar`,
      name-initial, `primaryLight` background — Home/History screens jaisa) laga diya.
      Tap `Navigator.pop()` karta hai (Profile pe wapis) — naya `ProfileScreen()` push
      nahi karta, kyunke yeh screen khud Profile ka child hai (Reminders screen ke avatar
      jaisa pattern). Reminders/Change Email/Stats Edit screens check kiye — kisi mein
      gear-icon nahi tha, sirf Account & Security affected thi.
- [x] Auth/profile forms mein validation timing — **DECISION**: har `AppTextField` ab
      `AutovalidateMode.onUnfocus` use karta hai (Flutter ka built-in blur-validation
      mode), `onUserInteraction` ki jagah. Pehle field ka error turant har keystroke pe
      dikh jata tha; ab sirf tab dikhta hai jab field focus lose kare. Yeh centralized
      hai (`app_text_field.dart` mein default), isliye Signup/Login/Forgot Password/
      Change Email/User Setup — sab AppTextField-based forms automatically consistent
      hain. Submit-button-triggered `Form.validate()` is se unaffected hai — Sign
      Up/Login jaisi buttons dabane par sab fields ke errors turant dikhte hain jaisa
      pehle bhi tha.
- [x] Age/Height/Weight realistic bounds — **DECISION** (2026-08-19, height max-bound
      hata di gayi 2026-08-19 ke ek baad wale pass mein). User Setup (Identity/Stats)
      aur Profile → Edit Stats, dono jagah: Age 1-120 (already tha, User.js schema se
      match), Height **sirf minimum 50cm** (koi upper bound nahi — insaan-heights bohot
      vary karti hain, ek arbitrary max reject karna galat tha), Weight 20-300kg (lb
      mode mein equivalent). Unit-toggle jis mode mein ho usi ke hisab se bounds convert
      ho kar error-message mein dikhte hain (e.g. "Height should be at least 50 cm" ya
      ft/in mode mein "at least 1'8""). Stats Edit screen ke tap-to-edit dialogs mein
      inline error text hai (StatefulBuilder se), Save button out-of-range value pe
      dialog band nahi karta. `_editValue()`'s `max` param ab nullable hai (`null` =
      no upper bound) taake weight/calorie-goal jaisi genuinely-bounded fields apna
      max rakh sakein jabke height ka na ho.
- [x] Age field — **BUG FIX** (2026-08-19). Age field mein decimal-point (`.`) type ho
      pa raha tha (`keyboardType: TextInputType.number` sirf OS-keyboard ko HINT deta
      hai, character-level input ko enforce nahi karta) — `inputFormatters:
      [FilteringTextInputFormatter.digitsOnly]` add kiya (naya `AppTextField.
      inputFormatters` param, centralized widget mein). "0" already correctly reject
      ho raha tha submit-validation (`Next Step` → `Form.validate()`) ke through —
      empirically test likh kar verify kiya (`age of 0 is rejected...` test) — is
      symptom ka koi separate bug nahi mila, sirf "." allow hona hi asal masla tha.

## BMI + Daily Calorie-Goal (Automatic + Manual Override)

**Add ho gaya (2026-08-19).** Naya `lib/utils/health_metrics.dart` — pure functions,
koi Provider dependency nahi, isliye standalone unit-tested (`test/health_metrics_test.dart`):

- **BMI**: `weight_kg / height_m²`, WHO categories — Underweight <18.5, Healthy
  18.5-25, Overweight 25-30, Obese 30+. Har category ka apna color hai
  (`AppColors.info`/`primary`/`warning`/`error` — do naye colors add kiye,
  `info` aur `warning`, jo already `home_screen.dart` ke macro-bars mein
  inline use ho rahe thay, ab named constants hain).
- **Daily Calorie Goal**: Mifflin-St Jeor BMR formula
  (`10×weight_kg + 6.25×height_cm − 5×age + 5` male ke liye, `−161` female
  ke liye) × activity-factor = TDEE, phir goal ke hisab se adjust. Result
  hamesha `800-6000 kcal` (`minCalorieGoal`/`maxCalorieGoal`) ke beech clamp
  hota hai.
- **Target-weight-aware adjustment — DECISION CHANGE (2026-08-19).** Pehle
  fixed deficit/surplus tha (lose `−500`, gain `+400`, maintain `0`),
  current/target-weight ka farak consider nahi hota tha. Ab
  `_weightGapAdjustmentKcal()` current-weight aur target-weight ke gap
  (`(targetWeightKg - weightKg).abs()`) ke hisab se tiered adjustment deta
  hai — jitna bara gap utna bara deficit/surplus (dono lose_weight aur
  gain_weight ke liye symmetric):
  - `<2kg` gap → `200 kcal/day` (already close, minimal push)
  - `2-5kg` gap → `350 kcal/day` (halka/light)
  - `5-10kg` gap → `500 kcal/day` (standard/moderate — purana fixed default)
  - `10kg+` gap → `750 kcal/day` (max safe — `maxDailyAdjustmentKcal`)

  750 kcal/day cap safe-guideline ke andar hai: `750×7 = 5250 kcal/week`,
  `÷~7700 kcal per kg fat ≈ 0.68kg/week`, jo standard 0.5-1kg/week safe
  weight-change rate ke andar hai. `maintain_weight` hamesha `0` adjustment
  leta hai, gap se independent.

  **Target-weight gap — RESOLVED (2026-08-19).** Pehle User Setup target-weight
  collect nahi karta tha, isliye `_onCompleteSetup()` fallback `targetWeightKg:
  _weightKg` pass karta tha (gap=0 → hamesha gentlest tier, real gap-aware
  logic ka fayda sirf Profile → Edit Stats mein milta tha). **Naya "TARGET
  WEIGHT" field Goal step mein add ho gaya** (Figma mein yeh field nahi tha —
  yeh check kar liya gaya `design/Setup_ Goal.png` aur `design/Setup_
  Stats.png` dono dekh kar — genuinely-new field hai, Figma-gap nahi). Weight
  field jaisa hi AppTextField (bounds 20-300kg, weight ke `_minWeightKg`/
  `_maxWeightKg` reuse kiye), Weight ke SAME `_useImperialWeight` kg/lb toggle
  share karta hai (alag toggle nahi banaya — ek dafa unit choose karo, poori
  flow mein consistent rahe; `_toggleWeightUnit()` ab dono controllers
  convert karta hai). Goal step ab `Form(key: _goalFormKey)` mein wrap hai
  (pehle sirf SelectionCards thay, koi Form nahi tha), "Complete Setup"
  target-weight bhi validate karta hai (required, bounds-checked) goal-selection
  ke sath. `_onCompleteSetup()` ab real `_targetWeightKg` `calculateCalorieGoal()`
  aur `ProfileProvider.updateStats()` dono ko deta hai — fallback poori tarah
  hata diya, User Setup se hi accurate gap-aware calorie-goal milta hai.
  Backend `User.js` mein `targetWeight` field add hui (Number, kg — "Setup —
  Goal" group mein `goal` ke sath), `userRoutes.js` validator aur
  `userController.js`'s `updateSetup` (destructure + assignment + response +
  `isSetupComplete` completeness-check) teeno update kiye consistency ke liye.

**Activity-level assumption — RESOLVED (2026-08-19).** Pehle User Setup koi
"activity level" question collect nahi karta tha, isliye `calculateCalorieGoal`
fixed "light activity" factor (1.375) default use karta tha (flagged as an
assumption). Ab **Stats step mein real "ACTIVITY LEVEL" field hai** — 4 options
(Sedentary/Light/Moderate/Active, `SelectionCard` 2×2 grid), gender selection
jaisi required-selection validation ke sath (`_showActivityLevelError`, Next
Step block karta hai jab tak select na ho). BMR-calculation ab user-selected
value se hoti hai, hardcoded default sirf tab use hota hai jab profile purani
ho (activityLevel kabhi set hi nahi hua — `activityLevelFromStorage()` null-safe
fallback deta hai). `ActivityLevel` enum mein `veryActive` bhi maujood hai
(5th value) lekin Setup UI mein sirf 4 options surface kiye — user ne explicitly
yehi 4 maange thay.

**Data flow (koi backend nahi, sab Provider-based, existing dummy-data pattern
jaisa):**
- `UserProfile` model mein `age`/`gender`/`activityLevel`/`goal` fields add hue
  (pehle sirf User Setup collect karta tha, kahin store nahi hota tha) —
  `.dummy()` factory mein `age: 28, gender: 'female', activityLevel: 'light',
  goal: 'maintain_weight'` (175cm/72kg dummy stats ke sath consistent, BMI
  ~23.5 "Healthy" nikalta hai).
- User Setup ka "Complete Setup" ab collected gender/age/height/weight/
  activityLevel/goal ko `ProfileProvider.updateSetupInfo()` + `.updateStats()`
  se save karta hai, aur calculated calorie-goal ko
  `DashboardProvider.setCalorieGoal()` se — demo dialog mein "Activity Level"
  aur "Calculated Daily Calorie Goal: XXXX kcal" lines bhi dikhti hain.
- **Backend**: `backend/models/User.js` mein `activityLevel` field add hui
  ("Setup — Stats" group mein, height/weight ke sath — enum
  `['sedentary','light','moderate','active']`). `userRoutes.js`'s
  `PUT /api/users/setup` validator aur `userController.js`'s `updateSetup`
  (destructure + `isSetupComplete` completeness-check) dono update kiye taake
  existing pattern se consistent rahein — yeh endpoint abhi Flutter se call
  nahi hota (Phase 4 wiring baaki hai), lekin schema/route/controller teeno
  sync mein hone chahiye thay.
- **BMI card**: Profile screen pe, "Current Stats" card ke turant baad
  (`_BmiCard` widget) — Home Dashboard pe nahi (dono jagah ki jagah scope
  control ke liye sirf Profile choose kiya, jaha height/weight already dikh
  rahe hain).
- **Manual override**: Profile → Edit Stats screen mein naya "Daily Calorie
  Goal" section, AUTO/CUSTOM pill toggle (`_UnitSegment` widget reuse kiya).
  CUSTOM mode mein tap-to-edit dialog hai (800-6000 kcal bounds, `_editValue`
  ka wahi generic helper jo Height/Weight edit karta hai). Save button
  `ProfileProvider.setCalorieGoalOverride()` aur `DashboardProvider.setCalorieGoal()`
  dono ko effective value se update karta hai — Home Dashboard turant naya
  goal reflect karta hai.

## Nutrient Insight (History Screen)

**Add ho gaya (2026-08-19).** Naya `lib/utils/nutrient_insight.dart` — pure
functions, koi Provider dependency nahi, standalone unit-tested
(`test/nutrient_insight_test.dart`):

- **Simple rule-based comparison, koi ML/AI nahi**: `DailyCalorieEntry` ab
  per-day `proteinG`/`carbsG`/`fatsG` bhi rakhta hai (pehle sirf `calories`
  tha). `HistoryData` mein 3 naye daily-goal fields hain
  (`proteinGoalG`/`carbsGoalG`/`fatsGoalG` — dummy values Home Dashboard ke
  dummy goals se numerically consistent hain: 120g/250g/70g, lekin actual
  cross-Provider wiring nahi hai, har screen apni dummy data self-contained
  rakhta hai jaisa established pattern hai).
- `calculateWeeklyNutrientAverages()` 7 dino ka average nikalta hai har
  macro ke liye. Agar average apne daily-goal ka **80% se kam** ho
  (`lowNutrientThreshold`), woh nutrient "consistently low" flag hota hai.
- `nutrientInsightMessage()` ek plain-English summary banata hai un
  nutrients ke liye jo low hain — `null` agar kuch bhi low nahi (tab card
  hide rehta hai, hamesha visible nahi).
- **History screen** pe "Weekly Progress" card ke turant baad ek subtle
  card dikhta hai (agar koi deficiency ho) — `AppColors.warning` tinted
  background, info-icon, "NUTRIENT INSIGHT" label. Dummy week mein protein
  deliberately low rakha (65g avg vs 120g target, ~54%) taake feature
  dummy-data pe bhi demonstrate ho sake; carbs/fats apne goals ke qareeb
  hain (flag nahi hote).
- Phase 4 mein `days` list real logged-meals se aayegi, formula khud-ba-khud
  kaam karega — koi extra logic nahi likhni hogi.

## Bottom-Nav "Home" Bug — Root Cause aur Fix

**Fix ho gaya (2026-08-19).** Bug report: History (aur Profile) screen se
"Home" tab tap karne pe kabhi NutriBot khulta tha, kabhi Profile — path-
dependent, isliye manual testing mein random/inconsistent lagta tha.

**Root cause — CONFIRMED, koi shared/static/global state nahi hai:**
`AppTab` sirf ek plain `enum` hai, `AppBottomNav` (`app_bottom_nav.dart`)
ek pure `StatelessWidget` hai jiska `current` field sirf ek immutable
constructor-parameter hai — har screen apna khud ka literal
`current: AppTab.xxx` hardcode karti hai. Poori codebase grep ki, koi
static/global nav-index variable exist nahi karta — is design mein
race-condition structurally possible hi nahi hai.

Asal masla: `history_screen.dart` aur `profile_screen.dart` ka
`onHomeTap` `Navigator.of(context).pop()` use kar raha tha — jo sirf EK
route hataata hai aur jo neeche ho wahi reveal ho jata hai. Yeh
**path-dependent** hai: Home→NutriBot→History→Home pe `pop()` NutriBot
dikhata, Home→Profile→History→Home pe `pop()` Profile dikhata — dono
"sahi" tha apne hi logic ke hisab se, bas dono GALAT the (Home nahi tha).
Baaki saari screens (`nutribot_screen.dart`, `account_security_screen.dart`,
`reminders_screen.dart`, `stats_edit_screen.dart`) already
`popUntil((route) => route.isFirst)` use kar rahi thin (depth/path-
independent, hamesha true root/HomeScreen tak wapis jata hai — Home
`pushAndRemoveUntil` se sole root banta hai jab User Setup complete hota
hai) — sirf History aur Profile miss thi.

**Related fix**: `nutribot_screen.dart`'s "Profile" tab `ProfileScreen()`
push karte waqt `name: profileRouteName` pass nahi kar raha tha (Home/
History dono karte hain) — isse ChangeEmail/StatsEdit ka
`popUntil(name == profileRouteName)` pattern NutriBot→Profile path se
break ho sakta tha. `_push()` helper mein optional `name` param add kiya.

**Test coverage**: `test/bottom_nav_navigation_test.dart` (naya, 24
tests) — Home/History/NutriBot/Profile ke beech har pairwise combination
(direct + multi-hop), exact bug-reproduction scenario
(Home→NutriBot→History→Home = Home, NutriBot nahi), aur 4 Profile-
sub-screens (Reminders/Account & Security/Change-Email-nested/Stats
Edit) ka Home-return + Profile-return dono check karta hai.

## User Setup — Minor-Age Informational Notice

**Add ho gaya (2026-08-19).** Identity step mein age field bharne ke baad,
agar entered age 13 se kam ho, "Next Step" press karne par ek non-blocking
`AlertDialog` dikhta hai ("A Quick Note" — is app 13+ ke liye design ki gayi
hai, minor ho to guardian-supervision mein use karo). **Purely informational**
— `barrierDismissible: false` hai (accidental-tap-outside se close nahi hota)
lekin sirf ek "OK, Continue" action hai jo hamesha aage badhne deta hai, koi
account-creation block nahi hai. `_onIdentityNext()` sync se `async` convert
hui — dialog `await` hota hai, uske baad hi `_step = 2` set hota hai (dialog
dismiss hone tak step advance nahi hota, taake "Step 2 of 3" background mein
render na ho jaye dialog ke peeche).

`test/user_setup_screen_test.dart` mein 2 naye tests: age 10 par dialog
dikhta hai aur "OK, Continue" ke baad hi step 2 pe advance hota hai; age 13
par dialog bilkul nahi dikhta.

## Reminders Screen — "Add Reminder"

**Add ho gaya (2026-08-19).** Profile → Reminders screen pe pehle sirf 4
fixed dummy-reminders dikhte thay, naya add karne ka koi tareeqa nahi tha.
Ab "MEAL REMINDERS" section-header ke right mein ek "+ Add Reminder" trigger
hai (`history_screen.dart`'s "Recent Logs" + "Filter" row layout jaisa —
FAB slot app-wide camera/Log-meal action ke liye reserved hai, isliye
repurpose nahi kiya).

Tap karne par ek `showModalBottomSheet` + `StatefulBuilder` sheet khulta hai
(`confirm_log_screen.dart`'s dish-picker/`history_screen.dart`'s filter-sheet
jaisa established pattern) — meal-type chips (Breakfast/Lunch/Dinner/Snacks,
naya `_MealTypeChip` widget) aur ek time-row jo Flutter ka native
`showTimePicker` kholta hai. "Add" submit karne par sheet
`(String, TimeOfDay)` record return karta hai, jisay
`ProfileProvider.addReminder()` (naya method) se list mein append kiya jata
hai.

**`MealReminder` model mein naya required `id` field add hua** — pehle
`name` (meal-type) hi implicit key thi, lekin ab multiple reminders same
meal-type share kar sakte hain (do alag Breakfast reminders), isliye
toggle/removal ab `id` se key hota hai, `name` se nahi.
`ProfileProvider.setReminderEnabled` signature name-keyed se id-keyed hui.
Naya reminder ka id `'${mealType}_${DateTime.now().microsecondsSinceEpoch}'`
se generate hota hai (dummy-state ke liye kaafi hai; real backend Phase 4
mein apna id assign karega).

Dummy-state hi hai abhi — real push-notification scheduling Phase 4-ke-baad
ka kaam hai (jaisa user ne khud clarify kiya), yeh feature sirf UI-list mein
naya reminder reflect karta hai.

`test/reminders_screen_test.dart` mein 3 naye tests: sheet khulne par
MEAL TYPE/TIME sections aur default time (08:00 AM) dikhte hain; default
values se submit karne par naya Breakfast reminder list mein add hota hai;
Lunch chip select kar ke submit karne par naya reminder Lunch type ka hota
hai. (Chhota side-fix: "MEAL REMINDERS" header row ko `Expanded`+ellipsis
mein wrap karna pada — naya trigger add hone se narrow-width test-viewports
[400px] par 2px `RenderFlex` overflow ho raha tha.)

## Status Tracker

- [x] Classification model trained
- [x] UNet trained
- [x] Weight-estimation approach finalized (hybrid)
- [x] Phase 0 — Project scaffolding (Flutter frontend/ + Provider, Node backend/, Python ml_service/, git + GitHub remote, folder structure)
- [x] Phase 1 — Backend foundation (User/MealLog/FoodNutrition schemas, JWT+bcrypt auth API with signup/login/forgot-password/reset-password, input validation, rate-limiting)
- [x] Phase 2 — ML inference API (`POST /analyze` in ml_service/: EfficientNet-B0 classify -> UNet segment -> Hough-circle plate detect -> portion lookup -> nutrition calc)
- [x] Phase 3 — Frontend screens (Flutter): Splash, Onboarding, Signup/Login/Forgot-Password,
      User Setup, Home Dashboard, History, Camera capture (Log -> Analyzing -> Confirm & Log),
      Profile & Settings (+ Reminders, Account & Security, Change Email, Stats Edit), NutriBot
      (UI shell only). Sab Provider-backed dummy/static data pe hain, koi backend call nahi.
- [ ] Backend setup (Node backend still needs to call ml_service's /analyze endpoint — that's Phase 4)
- [ ] Frontend-backend integration
- [ ] Testing
