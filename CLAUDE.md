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
- [x] User Setup progress bar (`setup_progress_header.dart`) — **DECISION CHANGE**
      (2026-08-19). Pehle step-number-based tha (Step 1/2/3 of 3 = 33/67/100%, aur "yeh
      normal hai" confirm kiya gaya tha ek pichle pass mein). Ab **form-completion-based**
      hai — percent aur bar us current step ke apne fields ki completion dikhate hain
      (Identity: gender+age, 2 fields; Stats: height+weight, 2 fields; Goal: 1 field),
      "Step X of 3" label alag/step-number-based hi rehta hai. `_UserSetupScreenState`
      text-controllers pe listener lagate hain taake typing ke sath progress bar live
      update ho.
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
