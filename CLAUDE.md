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

## Explicitly REJECTED Approaches (Don't Suggest These Again)

- ❌ YOLOv8-cls — purana SDS document mein tha, hum EfficientNet use kar rahe hain
- ❌ ARCore/ARKit spatial scanning — reject kiya, phone-hardware dependent tha
- ❌ Depth Anything V2 + coin calibration — reject kiya, unreliable/arbitrary calibration nikla
- ❌ Live real-time video AI overlay — hamara pipeline static photo capture → backend analyze karta hai (2-3 sec), live-frame detection NAHI hai. Figma ke "Live AI Camera Viewfinder" screen ka UI concept rakhna hai, lekin "live detection" wala real-time overlay backend se match nahi karta — Capture → Analyzing → Result flow use hoga.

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
Log(camera) | NutriBot(placeholder) | Profile]

## Design Quality Bar (Zaroori)

Figma screenshots (`/design`) **base/starting point** hain, final polish nahi.
Jab Flutter mein banayein: spacing consistency fix karo, proper visual hierarchy,
smooth micro-interactions/animations, polished component states (loading, empty,
error) — Figma se ache dikhne chahiye, copy-paste nahi. Har screen banate waqt
"kya yeh production-app jaisa lag raha hai?" test lagana hai, sirf "kya yeh
wireframe match karta hai" nahi.

## Result Screen (Analyze Ke Baad — Figma Mein Nahi Thi, Yeh Spec Hai)

```
[Captured photo thumbnail]
[Dish Name]  (e.g. "Chicken Biryani")
[Estimated Weight]: XXXg   [badge: "Plate-calibrated" ya "Estimated"]
Calories: XXX kcal
Carbs: XXg | Protein: XXg | Fats: XXg
[Edit Weight Manually] [Log This Meal] [Retake Photo]
```
Isay bhi Figma-level design polish ke sath banana hai, baaki screens jaisa hi.

## Open Items (Still Need Deciding)

- [ ] Macros (protein/carbs/fat) reference values — abhi sirf calories/100g researched hai, yeh Phase 2 mein add karni hain
- [ ] Image hosting service confirm (Cloudinary — purane doc mein tha, verify karna hai)

## Status Tracker

- [x] Classification model trained
- [x] UNet trained
- [x] Weight-estimation approach finalized (hybrid)
- [x] Phase 0 — Project scaffolding (Flutter frontend/ + Provider, Node backend/, Python ml_service/, git + GitHub remote, folder structure)
- [x] Phase 1 — Backend foundation (User/MealLog/FoodNutrition schemas, JWT+bcrypt auth API with signup/login/forgot-password/reset-password, input validation, rate-limiting)
- [x] Phase 2 — ML inference API (`POST /analyze` in ml_service/: EfficientNet-B0 classify -> UNet segment -> Hough-circle plate detect -> portion lookup -> nutrition calc)
- [ ] Backend setup (Node backend still needs to call ml_service's /analyze endpoint — that's Phase 4)
- [ ] Frontend screens (Flutter)
- [ ] Frontend-backend integration
- [ ] Testing
