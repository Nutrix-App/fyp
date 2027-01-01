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
- **Nutrition Insights** — rule-based suggestion cards from logged meals vs. goals (see "Rule-Based Nutrition Insights" section below)

**NutriBot chatbot — REAL hai ab (2026-09-11), koi bottom-nav tab nahi.**
Pehle "future feature, UI shell only, bottom-nav tab" tha — ab yeh ek real
**Gemini-2.5-flash-backed RAG chatbot** hai (user ke apne real logged-meals
se retrieval), poori app mein ek **persistent floating chat-bubble** (right
edge, lower-third) se accessible, jo tap karne par ek 80%-height bottom-sheet
overlay kholta hai. Bottom-nav ki purani "NutriBot" slot ab **"Exercise"**
placeholder tab hai (future feature, abhi UI-only). Dekho "NutriBot Becomes
a Real Gemini-RAG Chatbot + Global Floating Chat Bubble" section neeche.

**Nutrition Insights ≠ NutriBot's replacement.** Teammate ne pehle NutriBot ko Insights se replace kar diya
tha (commit `8dc20d1`), lekin **2026-09-08 ko restructure hua**: Insights ab
**Home dashboard ka ek section** hai (top-2 cards + "See all"), jahan se poori list ek **standalone
route** ki tarah khulti hai — koi bottom-nav tab nahi (NutriBot bhi ab tab nahi hai, upar dekho).
Dekho "Rule-Based Nutrition Insights" + "Insights: Home-Section + Standalone Route" sections.

## Tech Stack (Confirmed — Purane SDS document se DIFFERENT hai, woh outdated hai)

| Layer | Technology |
|---|---|
| Frontend | Flutter |
| State Management | **Provider** |
| Backend (main API) | **Node.js / Express** — auth, MongoDB, business logic, routing |
| ML Inference | **Python (FastAPI)** — separate microservice, PyTorch models yahan load hote hain. (Yeh split isliye hai kyunke trained models .pth/PyTorch mein hain — Python mein load karna sabse reliable hai). **UPDATE (2026-09-12)**: Flutter app ab **Node-proxied** `POST /api/meals/analyze` call karta hai (JWT auth + rate-limit ke peeche, kyunke ml_service ka apna auth nahi hai), jo internally ml_service ke real `POST /analyze` ko forward karta hai — dekho "Node → ml_service Proxy" section neeche. (Purana direct Flutter→ml_service path, `AnalyzeService`, **2026-12-12 ko delete** ho gaya — backup zip mein hai, dekho "47-Class Classifier + U-Net v2..." section.) |
| Database | MongoDB Atlas |
| NutriBot chat (RAG) | **Google Gemini** (`@google/genai` SDK, **`gemini-3.6-flash`** — `gemini-2.5-flash` retired mid-session, dekho live-verification note below) — called server-side from `backend/services/geminiClient.js`, two calls per message (intent-classify + reply-generate). `GEMINI_API_KEY` in `backend/.env`. Dekho "NutriBot Becomes a Real Gemini-RAG Chatbot + Global Floating Chat Bubble" section. |
| Classification Model | EfficientNet-B0 (timm), **47 classes** (46 dishes + `other` catch-all), temperature **T 0.685**, threshold **0.82** (dono checkpoint se runtime pe). Checkpoint ke recorded test metrics: accuracy **92.1%**, macro-F1 0.930. **2026-12-12 se** — dekho "47-Class Classifier + U-Net v2 + Photo-Suggests-User-Confirms Portions" section. (Purana 11-class model, 90.12%, backup ho kar replace hua.) |
| Segmentation Model | SMP UNet **v2** — **efficientnet-b0** encoder, input **512**, threshold **0.45**, non-food fine-tune (2026-12-04), test food IoU **0.944**. Not-food gate 0.03 + Rule A 0.95. (Purana ResNet34, 91.85% IoU, backup ho kar replace hua.) |
| Weight Estimation | **"Photo suggests, user confirms"** — whole-image mask coverage vs dish ke apne cut-offs → small/medium/large → dish ke portion-sawal ka suggested jawab (pieces / katori-ya-plate / chamach), user Confirm & Log pe ek tap mein confirm karta hai. Plate-ellipse ab portion decide nahi karta (sirf report ke liye `plate_detected`/`food_ratio`). |
| Auth | JWT + bcrypt |
| Image hosting | Cloudinary (TBD — confirm in Phase 1) |
| Camera/Image Capture | **`camera` package (2026-12-25 se)** — Scan Food screen pe live preview, asli torch, flip; Gallery ke liye `image_picker`. (Pehle `camera` jaan-boojh kar nahi tha; user ne live camera + gallery wala design approve kiya, dekho "Scan Food — Live Camera + Gallery".) |
| Exercise-timer coach | `audioplayers` — music loop + recorded coach clips (male/female) timer ke second pe, dekho "Workout Coach — Timer Ke Saath Sync". (`flutter_tts` 2026-12-24 ko hata diya.) |

## Explicitly REJECTED Approaches (Don't Suggest These Again)

- ❌ YOLOv8-cls — purana SDS document mein tha, hum EfficientNet use kar rahe hain
- ❌ ARCore/ARKit spatial scanning — reject kiya, phone-hardware dependent tha
- ❌ Depth Anything V2 + coin calibration — reject kiya, unreliable/arbitrary calibration nikla
- ❌ Live real-time video AI overlay — hamara pipeline static photo capture → backend analyze karta hai (2-3 sec), live-frame detection NAHI hai. Figma ke "Live AI Camera Viewfinder" screen ka UI concept rakhna hai, lekin "live detection" wala real-time overlay backend se match nahi karta — Capture → Analyzing → Result flow use hoga.
  **Ban chuka hai:** `log_screen.dart` (capture, scan-frame visual, koi live dish-label/kcal overlay nahi) →
  `analyzing_screen.dart` (simulated 2.5s delay) → `confirm_log_screen.dart` (captured photo asli hoti hai,
  analysis data abhi bhi dummy). Camera access `image_picker` package se hai (single-shot capture/pick,
  `camera` package ka live-preview jaanbojh kar avoid kiya — hamari pipeline ko uski zaroorat nahi).
  **UPDATE (2026-12-25):** ab Scan Food pe `camera` package ka live preview hai (sirf preview, koi live AI
  overlay nahi — yeh rejection ab bhi qaim hai). Dekho "Scan Food — Live Camera + Gallery".
- ❌ Plate-ellipse area-ratio se portion — plate detector 97% photos pe "plate found" bolta hai (close-ups
  bhi, jahan plate dikhti hi nahi), isliye ellipse portion ke liye trust nahi (2026-12-12).
- ❌ "Rule B" (weak mask + low confidence → reject) — har tested value (0.05/0.07/0.10) pe real dish
  photos reject hui (1/3/4) aur zyada se zyada 1 not-food pakdi; U-Net README ka apna acceptance-rule
  kehta hai aise mein drop karo (2026-12-12).

## Weight/Calorie Estimation — Kaise Kaam Karta Hai

**UPDATE (2026-12-12) — yeh flow ab current hai.** Neeche "Phase 2 mein confirm hui
implementation details" purane 10/11-class + plate-ratio pipeline ki history hai; poori
nayi detail "47-Class Classifier + U-Net v2 + Photo-Suggests-User-Confirms Portions"
section mein hai.

```
Image → EfficientNet-B0, 47 classes (T 0.685; top-1 "others" ya conf < 0.82 → "other")
      → U-Net v2 (512, threshold 0.45) → 256×256 food mask
      → coverage = mask.sum() / mask.size  (poori image)
            coverage < 0.03 → 422 "no food"  (Rule A: supported dish + conf ≥ 0.95 → medium, mask_uncertain)
      → dish ke apne cut-offs (25th / 75th percentile) → small / medium / large
      → portion_type ka suggested jawab: pieces | katori-ya-plate | chamach
      → grams (CSV ke gram units, 1 plate = PLATE_IN_KATORI × katori) × per_100g → result
      → app mein user portion confirm/badal sakta hai (grams + kcal live update)
(detect_plate abhi bhi chalta hai, lekin sirf plate_detected/food_ratio report ke liye.)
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
- **Portion-tier methodology (2026-09-09)**: `reference_data.py` mein har dish ka
  **`medium`** gram-value authoritative "standard serving" hai (unchanged). **`small`
  aur `large` ab hand-estimated nahi** — Swedish Food Agency (Livsmedelsverket)
  portion-approach ke **50% / 100% / 150%** tier-scheme se derive hote hain
  (`small = round(medium * 0.5)`, `large = round(medium * 1.5)`) via `_tiers()`
  helper. Yehi 0.5x/1.5x scheme ek 2024 peer-reviewed food-portion / nutrition-
  estimation study mein bhi use hua hai — is se portion-tiers **research-backed**
  hain, arbitrary nahi. Applies to all 10 dishes (`other` ka koi entry nahi).
  Naye values (S/M/L): biryani 150/300/450, aloo_gobi & aloo_mutter 88/175/262,
  bhindi & bhutta & mutton_chops 75/150/225, gulab_jamun 32/65/98, gajar_ka_halwa
  50/100/150, chicken_wings 90/180/270, chicken_roast 100/200/300. FYP report mein
  Swedish Food Agency + 2024 study cite karo.
  (Frontend `dummy_food_data.dart` ka apna alag 0.6x/1.6x scheme hai — woh throwaway
  dummy-food-DB hai, `reference_data.py` se unrelated. **Phase 5 mein isay bhi is
  Swedish-Food-Agency 0.5/1.5 formula pe laana hai** — Open Items section mein
  explicitly tracked.)
- `/analyze` response mein `confidence` field bhi hai (0-100) — classification
  model ka softmax probability of the predicted class, Confirm & Log screen ke
  "XX% Match" badge ke liye add kiya gaya.

Reference weight/calorie table research-based hai (Pakistani/South-Asian nutrition
sources se), exact-measured dataset nahi — yeh disclosed limitation hai, documented
honi chahiye FYP report mein.

## Design Source

**(2027-01-01: `/design` folder hata diya, app ban chuki hai; screenshots git history mein hain.)**
Figma design `/design` folder mein screenshots ke tor par tha. Isi ko base bana kar
Flutter widgets banane hain — improve karna hai (spacing/hierarchy/consistency),
lekin overall structure/flow same rakhna hai jo Figma mein hai.

## App Flow (Confirmed Order)

Splash (2s auto-skip) → Onboarding (3 screens) → Signup/Login/Forgot-Password →
User Setup (Identity → Stats → Goal) → Home Dashboard → [Bottom nav: Home | History |
"+" (choice menu: Scan Food / Log Manually) | Exercise | Profile]

Sab screens (Flutter) ban chuki hain aur ab zyadatar real backend se connected hain (dekho
Status Tracker). Central **"+"** FAB ek choice-sheet deta hai — "Scan Food (Photo)" (camera
flow) ya "Log Manually" (`manual_log_screen.dart`, dummy). **Exercise** bottom-nav tab hai
— ab ek poora "Home Workout, No Equipment"-style feature (challenge packages,
personalized daily plan, body-part/goal browsing, guided timer, custom-plan
builder — dekho "Exercise Tab — Full Home-Workout Feature" section). **NutriBot** ab tab nahi hai — ek global
**floating chat-bubble** hai (real Gemini-RAG chatbot, poori app mein accessible). **Nutrition
Insights** bhi tab nahi — Home Dashboard pe ek section hai (top-2 cards + "See all" → poori
list standalone route ki tarah, Back-arrow se seedha Home). Dekho "Bottom-Nav "+" Choice Menu
+ Manual Log Screen" + "Insights: Home-Section + Standalone Route" + "NutriBot Becomes a Real
Gemini-RAG Chatbot + Global Floating Chat Bubble" sections.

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

- [x] **Phase 5 — Real Food Database → apply Swedish Food Agency portion
      formula.** `ml_service/config/reference_data.py` ki portion-tiers ab
      formalized hain — `medium` = authoritative standard serving, `small =
      round(medium * 0.5)`, `large = round(medium * 1.5)` (Swedish Food
      Agency 50/100/150 scheme, research-backed; dekho "Weight/Calorie
      Estimation" section). **LEKIN** frontend ka `dummy_food_data.dart`
      abhi apna alag 0.6x/1.6x scheme use karta hai (throwaway dummy DB).
      Jab Manual Log ki Food-Database real backend/API se connect hogi
      (Phase 5), tab **wahan bhi wahi 0.5x/1.0x/1.5x formula apply karni
      hai** — `dummy_food_data.dart` ki 0.6/1.6 ratios ko replace karo,
      taake dono jagah (analyze pipeline + manual log) consistent
      research-backed tiers rahein.
      **UPDATE (2026-12-13):** `dummy_food_data.dart` delete ho gaya. Manual Log
      ab 2,488 asli foods (per 100 g, grams) use karta hai, aur 46 photo dishes
      ke liye wahi CSV portion sawal — 0.6/1.6 tiers ab kahin nahi. Dekho
      "Manual Log — Real Food List" section.
      **UPDATE (2026-12-13):** NutriBot bhi isi list pe hai — teeno ab ek hi data.
- [x] Macros (protein/carbs/fat) reference values — **ho gaya (2026-12-12)**: 46 photo dishes ki carbs/protein/fat
      `NutriX_Dish_Data_Final.csv` se (har dish ka source), Manual Log ki 2,488 foods xlsx se. 3 dishes proxy
      values pe hain (aloo keema, chicken white karahi, mutanjan) — report mein disclose.
- [x] Image hosting — **DECISION (2026-12-14): Cloudinary nahi**, profile photo MongoDB mein (`ProfilePhoto` collection)
- [x] Profile & Settings screens abhi bhi zyadatar Provider-backed dummy
      data pe hain, lekin Theme toggle ab **functional hai** (2026-08-22,
      dekho "Profile Photo, Dark Theme, Change Email/Password Backend,
      History Per-Day Status Fix" section) — `AppTheme.dark` +
      `shared_preferences` persistence se `ThemeMode` genuinely badalta
      hai app-wide, `Switch`/`ElevatedButton`/`Scaffold` defaults dark ho
      jate hain. **Gap flagged**: har screen apne `AppColors.*` constants
      directly hardcode karti hai (`Theme.of(context)` use nahi karti,
      established pre-existing pattern), isliye poori app abhi visually
      dark nahi dikhti — per-screen retrofit future kaam hai.
- [x] User Setup — Stats step (`user_setup_screen.dart`) aur Profile → Edit Stats
      (`stats_edit_screen.dart`) — dono ka cm/ft-in aur kg/lb unit toggle ab **real
      hai** (2026-08-18 bug-fix pass) — dono units mein input le sakte hain, canonical
      cm/kg mein hamesha convert hota hai (User.js schema isi format ki expect karta
      hai). Pehle "coming soon" visual-only tha, ab nahi. Dono screens same
      cm/inch aur kg/lb conversion constants use karte hain, alag-alag UI pattern ke
      sath (Setup Stats: always-visible text fields; Edit Stats: tap-to-edit dialog).
- [x] Figma ke Profile-related screens mein email inconsistent tha (`Profile & Settings.png`
      mein "scheeza.wellness@email.com", `Account and Secuirity.png`/`Change Email.png` mein
      "alex.design@example.com") — dummy data mein pehla wala consistently use kiya hai
      sab jagah. **Ab bematlab (2026-12-25):** Profile ab account ki asli email backend se dikhata hai.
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
- [x] "Apple" sign-in button — **REMOVE ho gaya** (2026-08-19). Signup/Login
      dono screens ka `SocialAuthRow` widget pehle Google + Apple do buttons
      dikhata tha (dono hi dummy — "coming soon" snackbar). Apple button
      hata diya kyunke Sign in with Apple ke liye paid ($99/year) Apple
      Developer account chahiye, jo FYP-scope se bahar hai. Sirf "Google"
      button bacha hai, ab full-width (`SizedBox(width: double.infinity)`
      mein wrap, pehle do buttons ek `Row` mein `Expanded` se half-half
      the).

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
  (`proteinGoalG`/`carbsGoalG`/`fatsGoalG` — **2026-08-20 se** `health_
  metrics.dart`'s `calculateMacroGoals()` (50/20/30 split) se apne dummy
  `goalKcal` (2000) se derive hote hain, Home Dashboard ke goals se same
  formula/same input ki wajah se numerically match karte hain, lekin
  actual cross-Provider wiring ab bhi nahi hai — har screen apni dummy
  data self-contained rakhta hai jaisa established pattern hai. Pehle yeh
  literal hardcoded 120g/250g/70g the, `calorieGoal` se bilkul disconnect —
  see "Macro Goal Targets" section neeche).
- `calculateWeeklyNutrientAverages()` 7 dino ka average nikalta hai har
  macro ke liye. Agar average apne daily-goal ka **80% se kam** ho
  (`lowNutrientThreshold`), woh nutrient "consistently low" flag hota hai.
- `nutrientInsightMessage()` ek plain-English summary banata hai un
  nutrients ke liye jo low hain — `null` agar kuch bhi low nahi (tab card
  hide rehta hai, hamesha visible nahi).
- **History screen** pe "Weekly Progress" card ke turant baad ek subtle
  card dikhta hai (agar koi deficiency ho) — `AppColors.warning` tinted
  background, info-icon, "NUTRIENT INSIGHT" label. Dummy week mein protein
  deliberately low rakha (65g avg vs 100g target, ~65%) taake feature
  dummy-data pe bhi demonstrate ho sake; carbs/fats apne goals ke qareeb
  hain (flag nahi hote).
- Phase 4 mein `days` list real logged-meals se aayegi, formula khud-ba-khud
  kaam karega — koi extra logic nahi likhni hogi.

## Macro Goal Targets (Carbs/Protein/Fats Grams) — Bug Fix

**Fix ho gaya (2026-08-20).** Home Dashboard ke macro-progress-bars
(Carbs/Protein/Fats, jaise "70 / 120g") apne **goal** (denominator) ke
liye pehle literal hardcoded constants use kar rahe thay
(`UserDashboardData.dummy()` mein `carbsGoalG: 250, proteinGoalG: 120,
fatsGoalG: 70`) — `copyWith()` mein in teeno fields ke liye koi parameter
hi nahi tha, isliye `DashboardProvider.setCalorieGoal()` (jo real,
user-specific `calorieGoal` set karta hai — User Setup/Home-load/Edit
Stats teeno jagah se) sirf `calorieGoal` khud update karta tha, macro
goals hamesha 2000-kcal-wale dummy scenario pe frozen reh jaate — chahe
user ka asal calorie goal 800 ho ya 6000, Home hamesha same "250g/120g/
70g" dikhata tha.

**Fix**: naya `lib/utils/health_metrics.dart`'s `calculateMacroGoals(int
calorieGoal) -> MacroGoals` — fixed **50/20/30 carbs/protein/fat calorie
split** (carbs/protein = 4 kcal/g, fat = 9 kcal/g):
```
carbsGoalG   = round(calorieGoal * 0.50 / 4)
proteinGoalG = round(calorieGoal * 0.20 / 4)
fatsGoalG    = round(calorieGoal * 0.30 / 9)
```
Yeh ek general-purpose split hai, per-user personalized nahi (koi
macro-preference input abhi exist nahi karta) — sirf `calorieGoal` se
proportional banata hai jo pehle bilkul nahi tha.

- `UserDashboardData.copyWith()` mein `carbsGoalG`/`proteinGoalG`/
  `fatsGoalG` ab proper nullable parameters hain (pehle missing the,
  bare field-name unconditionally `this.field` resolve karta tha).
- `DashboardProvider.setCalorieGoal(int kcal)` ab `calculateMacroGoals(kcal)`
  call karta hai aur teeno macro goals bhi recompute kar ke `copyWith()`
  ko deta hai — isi ek jagah se User Setup/Home-load/Edit-Stats teeno
  paths automatically consistent ho gaye (koi alag call-site update nahi
  karni padi).
- `UserDashboardData.dummy()` aur `HistoryData.dummy()` (jo pehle bhi
  hardcoded 120/250/70 the) dono ab apne dummy `calorieGoal`/`goalKcal`
  (2000) pe `calculateMacroGoals()` apply karte hain — is se dummy values
  thoda badal gaye: proteinGoalG 120→100, fatsGoalG 70→67 (carbsGoalG
  250→250, coincidentally same). Isi wajah se `home_screen_test.dart`
  aur `history_screen_test.dart` ke kuch literal-value assertions update
  karni padin (Nutrient Insight ka "120g target" text bhi "100g target"
  ho gaya).
- Naya `test/health_metrics_test.dart`'s `calculateMacroGoals` group —
  known-input exact values, do alag calorieGoals different outputs dete
  hain (fixed-value bug regression check), aur ek "implied kcal from
  grams roughly equals calorieGoal" round-trip test.

**HistoryProvider abhi bhi** koi `setCalorieGoal`-jaisa method nahi
rakhta (History screen data-fetch abhi bhi poori tarah dummy hai, jaisa
Status Tracker mein already flagged) — is task ne sirf `HistoryData.
dummy()` ko internally-consistent banaya (apne khud ke dummy `goalKcal`
se), koi live cross-wiring add nahi ki (woh scope mein nahi tha).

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

## Phase 4 (Shuru) — Auth Screens Real Backend Se Connect

**Add ho gaya (2026-08-19).** Signup/Login/Forgot-Password/Reset-Password —
inke sirf yehi 4 flows Phase 4 mein connect hue hain (User Setup ka
`PUT /api/users/setup` abhi bhi dummy/Provider-only hai, jaan-boojh kar
touch nahi kiya — woh alag task hai).

- `lib/config/api_config.dart` — `ApiConfig.baseUrl` (`http://localhost:5000`),
  ek jagah se change karne ke liye (deploy ya Android-emulator ke `10.0.2.2`
  jaisa host badalna ho to).
- `lib/services/auth_service.dart` — `AuthService` (`http` package, injectable
  `http.Client` taake tests `package:http/testing.dart`'s `MockClient` de
  sakein), `signup()`/`login()`/`forgotPassword()`/`resetPassword()`.
  Errors `AuthException(message)` throw karte hain — `message` hamesha
  seedha user ko dikhane layak hai: backend ka apna `message` field
  (401 "Invalid email or password", 409 duplicate-email, 429 rate-limit,
  400 reset "Invalid or expired OTP") ya 400 validation-failure ka pehla
  field-specific `errors[0].msg`, ya network/timeout/malformed-response ke
  liye generic fallback ("Could not connect to the server...").
- `lib/services/token_storage.dart` — `TokenStorage` abstract interface +
  `SecureTokenStorage` (flutter_secure_storage-backed) impl. Screens mein
  injectable (`TokenStorage?` constructor param) taake widget tests real
  secure-storage platform-channel na chuein (jo `flutter test` mein
  available nahi hai) — tests `test/support/fake_token_storage.dart`'s
  in-memory `FakeTokenStorage` use karte hain.
- `lib/widgets/loading_button_child.dart` — chhota shared widget, button
  ke label ko spinner se swap karta hai jab `isLoading` true ho (Signup/
  Login/Forgot-Password ke 4 submit buttons — Send OTP/Reset Password
  dono — isay use karte hain).
- **SignupScreen/LoginScreen** dono ab `AuthService?`/`TokenStorage?`
  optional constructor params lete hain (production mein default real
  instances, tests mein mock/fake inject hote hain) — same pattern jo
  Reminders/Profile jaisi screens mein pehle se establish hai testability
  ke liye.
  - Signup success: token save hota hai, `UserSetupScreen` pe navigate
    (fresh account ka `isSetupComplete` hamesha false hota hai).
  - Login success: token save hota hai, phir `response.isSetupComplete`
    ke hisab se branch — `true` → `HomeScreen` (`pushAndRemoveUntil`, stack
    clear, taake back-button se wapas Login pe na aa sake), `false` →
    `UserSetupScreen` (`pushReplacement`).
- **ForgotPasswordScreen** — email step `forgotPassword()` call karta hai
  (backend ka generic "If that email is registered..." message SnackBar
  mein dikha kar reset step pe advance), reset step `resetPassword()` call
  karta hai. Success par screen **pop** hoti hai (jahan se push hui thi,
  waha wapis — typically Login) — lekin yeh `PopScope(canPop: _step ==
  _Step.email)` ke through guarded hai (hardware-back ke liye already
  tha), isliye seedha `Navigator.pop()` reset-step se kaam nahi karta.
  Fix: pehle `_step` ko `.email` pe set karo (`canPop` true ho jaye),
  phir `WidgetsBinding.instance.addPostFrameCallback` mein pop karo —
  taake pop tabhi fire ho jab woh rebuild land ho chuka ho jisne `canPop`
  ko true kiya.
- **Tests**: `test/services/auth_service_test.dart` (naya, 10 tests) —
  `MockClient` se signup/login/forgot-password/reset-password ke success
  aur error paths (409, 400-validation, 401, network-failure, malformed-
  JSON, invalid-OTP). Teeno screen-test files (`signup_screen_test.dart`,
  `login_screen_test.dart`, `forgot_password_screen_test.dart`) update
  hue — purane "Backend integration comes in Phase 4" placeholder-text
  assertions hata kar real success/error/loading-spinner assertions se
  replace kiye, `MockClient`-backed `AuthService` aur `FakeTokenStorage`
  inject karte hain. `login_screen_test.dart` ko `MultiProvider`
  (Dashboard/History/Profile Providers) mein wrap karna pada kyunke
  `isSetupComplete: true` path `HomeScreen` render karta hai, jo un
  Providers ko `context.watch` karta hai.
- **Live smoke-test** (2026-08-19, backend `node index.js` chalate hue):
  signup → 201 + token, duplicate-signup → 409, login (sahi password) →
  200 + token, login (galat password) → 401 generic message — sab
  expected shape/status ke sath match hue.
- **SMTP gap — RESOLVED (2026-08-19).** Pehle live smoke-test mein
  `forgot-password` ne 500 diya tha (`SMTP_HOST`/`SMTP_USER`/`SMTP_PASS`
  set nahi thay, `connect ECONNREFUSED 127.0.0.1:587`). User ne Gmail
  app-password se `.env` update kiya (`SMTP_HOST=smtp.gmail.com`,
  `SMTP_USER=nutrixapp.fyp@gmail.com`), backend restart kiya — poora
  forgot/reset-password flow end-to-end live-verify hua (real OTP email
  deliver hua — spam folder mein mila —, `reset-password` us OTP se
  successful hua, naye password se login hua, purane password se login
  401 reject hua). Ek OTP expire (10-min window) ho gaya tha retry-attempt
  ke darmiyan delay ki wajah se — woh bug nahi tha, expected behavior.

## Google Sign-In (Android + iOS)

**Add ho gaya (2026-08-19).** Signup/Login dono screens ka "Google" button
ab functional hai (pehle "coming soon" snackbar dikhata tha). "Apple"
button poori tarah hata diya gaya hai (`social_auth_row.dart` se) — Sign
in with Apple ke liye paid ($99/year) Apple Developer account chahiye,
FYP-scope se bahar.

**Frontend:**
- `google_sign_in: ^6.2.2` package add kiya (resolved 6.3.0 — v7 jaanbojh
  kar avoid kiya via caret-constraint, uska API surface bohot different
  hai).
- `lib/services/google_auth_service.dart` — naya `GoogleAuthService`
  abstract interface + `RealGoogleAuthService` impl, taake widget tests
  real plugin (jo platform-channel maangta hai, `flutter test` mein
  available nahi) ke bajaye fake inject kar sakein — `TokenStorage`/
  `AuthService` jaisa hi established injection pattern. `signIn()` Google
  ka interactive flow chalata hai, `serverClientId` (Web Client ID,
  `ApiConfig.googleWebClientId`) pass karta hai taake idToken har platform
  (Android/iOS/web) pe milay, phir sirf idToken return karta hai (ya
  `null` agar user ne cancel kiya — yeh error nahi hai, koi banner nahi
  dikhta).
- `AuthService.googleSignIn({idToken})` naya method — `POST
  /api/auth/google-signin` ko idToken bhejta hai, normal `AuthResponse`
  return karta hai (same shape jo signup/login se aati hai).
- **Signup aur Login dono** screens mein wire hua — dono ke apne
  `_onGoogleSignInPressed()` hain jo `GoogleAuthService.signIn()` →
  `AuthService.googleSignIn()` → `TokenStorage.saveToken()` →
  `_navigateAfterAuth()` chain follow karte hain. `_navigateAfterAuth()`
  dono screens mein shared helper hai (Signup mein bhi ab yehi
  `isSetupComplete`-based branch use hoti hai email/password success ke
  liye bhi) — kyunke Google sign-in Signup screen se bhi ek **existing**
  (already-set-up) account pe land ho sakta hai, isliye "fresh signup =
  hamesha Setup" wala purana assumption safe nahi raha.
- **Do independent loading-flags per screen** (`_isLoading` email/password
  ke liye, `_isGoogleLoading` Google ke liye) — sirf jis button ko press
  kiya gaya woh apna spinner dikhata hai, doosra sirf disable hota hai
  (spin nahi karta). Pehle ek hi shared `_isLoading` tha jo dono buttons
  ko spin kara deta tha chahe sirf ek action chal raha ho — bug tha,
  test likhte waqt pakड़ा gaya (`CircularProgressIndicator` do widgets
  mil rahe thay jaha ek expected tha).
- `SocialAuthRow` widget ab do params leta hai: `isLoading` (iska apna
  Google-request in-flight hai, spinner dikhao) aur `isDisabled` (koi
  *doosra* action chal raha hai, sirf disable karo spin mat karo).
- `lib/widgets/loading_button_child.dart` mein optional `color` param add
  hua (default white, `ElevatedButton` ke filled style ke liye) — Google
  button ka `OutlinedButton` light-background hai, isliye `AppColors.
  textPrimary` (dark) spinner-color pass hoti hai warna white spinner
  invisible hota.

**iOS config**: `ios/Runner/Info.plist` mein `GIDClientID` key (iOS
Client-ID) + `CFBundleURLTypes` mein reversed-client-id URL scheme
(`com.googleusercontent.apps.878338227333-...`) add kiye,
google_sign_in package docs ke mutabiq. **Sirf config-level verify hua**
— Mac na hone ki wajah se iOS build/run nahi ho saka is machine se.

**Backend** (`backend/`):
- `google-auth-library` npm install kiya. `backend/models/User.js` mein
  `password` ab optional hai (`required: function() { return
  !this.googleId; }` — Google-signin users ke paas password nahi hota),
  naya `googleId` field (`unique: true, sparse: true` — sparse isliye
  taake multiple password-only users, jinki `googleId: null` hai, unique
  index pe collide na karein).
- `authController.js`'s `login()` mein guard add kiya — `!user.password`
  (Google-only account) ko bhi generic "Invalid email or password" hi
  deta hai (wrong-password jaisa), warna `bcrypt.compare(password,
  undefined)` crash karta.
- Naya `googleSignin` controller (`POST /api/auth/google-signin`) —
  `google-auth-library`'s `OAuth2Client.verifyIdToken()` se idToken
  verify karta hai (audience = `GOOGLE_WEB_CLIENT_ID` env var — **Web**
  Client ID, kyunke Flutter side `serverClientId` isi ko pass karta hai,
  isliye idToken ka `aud` claim hamesha yehi hota hai, platform se
  independent). `googleId` se user dhoondta hai; na mile to naya user
  create karta hai. **DECISION CHANGE (2026-08-22)** — pehle yaha "simple
  rakho" wala approach tha: agar wohi email pehle se ek password-based
  account pe registered hoti, accounts link NAHI hote thay, naya insert
  MongoDB ke unique-email index se reject ho kar 409 "...log in with your
  password instead" deta tha. **User ne live-testing mein isay confusing
  paya** (pehle se hi apna account tha, phir bhi Google se login nahi ho
  raha tha) — ab account-linking implement ki gayi hai: agar `googleId`
  se match na mile, `email` se existing user dhoondte hain — agar mile
  (matlab pehle password se signup kiya tha), usi document mein `googleId`
  set kar ke save kar dete hain (naya user nahi banate), `password` field
  untouched rehta hai (isliye purana email/password login bhi kaam karta
  rehta hai). Agar email se bhi koi match na mile, tabhi naya user create
  hota hai. 409 duplicate-key path ab practically unreachable hai (sirf
  ek genuine concurrent-race mein hi lagta), lekin error-handling wahi
  hai (safety net). Naya `backend/tests/googleSignin.routes.test.js`
  (4 tests, `google-auth-library` ka `jest.mock`) — naya-user-create,
  existing-password-account-se-link, dusri baar same-email pe login se
  wohi linked account reuse hona (duplicate na banna), invalid-token 401.
- `backend/.env` mein `GOOGLE_WEB_CLIENT_ID` add hui.
- `google-services.json` **zaroorat nahi padi** — `google_sign_in`
  package (Firebase Auth se alag) Android pe seedha Google Cloud
  Console-registered OAuth client (package + SHA1 match) use karta hai,
  Firebase setup ki zaroorat nahi. User ne already Android OAuth client
  bana rakha tha (`com.nutrix.nutrix` ke liye), aur is session mein
  `./gradlew signingReport` se debug SHA1 nikaal kar console mein add
  karne ke liye di thi.

**Tests**: `test/services/auth_service_test.dart` mein 3 naye
`googleSignIn` tests (success, 409 duplicate-account, 401 invalid-token).
`test/support/fake_google_auth_service.dart` naya — `GoogleAuthService`
ka fake (`.returning(idToken)` / `.cancelled()` / `.throwing(exception)`
factory constructors). `signup_screen_test.dart`/`login_screen_test.dart`
dono mein naya "Google sign-in" test group (success → Setup/Home branch
dono, user-cancel → koi error nahi, backend-error → banner, spinner sirf
Google button pe, doosra button disabled-not-spinning). Dono screens ke
`wrap()` helpers ab `MultiProvider` (Dashboard/History/Profile) mein
wrap hain kyunke Google-success `HomeScreen` render kar sakta hai
(Signup screen se bhi, agar Google account pehle se set-up hai).

Android-side `flutter build apk --debug` se build-verify hua (naya
dependency compile hota hai, koi Gradle/config error nahi).

**Chrome/web — DECISION + BUG FIX (2026-08-20).** User ne khud dono
platforms pe live-test kiya (Android emulator, phir Chrome). Chrome pe
Google button tap karte hi ek uncaught `AssertionError` aaya:
`google_sign_in_web` `serverClientId` ko bilkul ignore karta hai (web
plugin ka apna limitation, docs mein likha hai) aur `clientId` na milne
par assert() fail hota hai — is se button chup-chaap spinner se wapis
normal ho jata tha, koi error-banner nahi dikhta tha (silent failure,
`AssertionError` `PlatformException` nahi hai isliye purana `on
PlatformException catch` isay pakadta hi nahi tha).

Fix (`lib/services/google_auth_service.dart`): `GoogleSignIn(...)` mein
ab `clientId: kIsWeb ? ApiConfig.googleWebClientId : null` bhi pass hota
hai (Web Client ID hi reuse kiya — is app ke Cloud Console setup mein
yehi sahi value hai). Catch bhi broaden kiya — `on PlatformException`
ke baad ek generic `catch (e)` bhi add hua taake koi bhi anjaan
plugin-error (AssertionError sameet) hamesha ek clean, catchable
`AuthException` bane, kabhi unhandled/silent na rahe.

**Fir bhi — DECISION**: yeh fix sirf "clean error dikhna" guarantee
karta hai, "Chrome pe Google sign-in kaam karna" nahi. `clientId` set
hone ke baad bhi, Google Identity Services (GIS) web SDK ka `signIn()`
sirf `accessToken` deta hai, `idToken` kabhi nahi (yeh fundamental web-
platform limitation hai, plugin bug nahi — humara backend idToken hi
verify karta hai). Isliye Chrome pe ab expected/clean behavior yeh hai:
"Could not get a Google sign-in token. Please try again." banner dikhta
hai — crash nahi, silent-fail nahi, lekin poora sign-in bhi complete
nahi hota. **Android emulator hi hai jaha yeh flow genuinely end-to-end
complete ho sakta hai** (`google_sign_in_android` ka `signIn()` asli
idToken deta hai) — is session mein Android emulator pe successfully
launch/install hua, user ne wahi flow test kiya.

Agar future mein Chrome/web pe bhi genuinely-working Google sign-in
chahiye ho, woh alag/bara kaam hai: `web/index.html` mein
`google-signin-client_id` meta-tag, Cloud Console mein localhost
Authorized JavaScript origins, aur `signInSilently` +
`google_sign_in_web`'s `renderButton()` widget (custom button ki jagah)
use karna hoga — abhi scope mein nahi tha.

> **⚠️ SUPERSEDED (2026-12-22):** Google ka iframe wala button phones/DevTools mein kat jata ya chhup jata tha, hata diya. Ab har platform pe hamara apna button hai — dekho "Google Sign-In — Apna Button Har Platform Pe".

**UPDATE (2026-12-14) — Chrome/web pe ab Google ka apna button.** User ka faisla:
web pe hamare "Google" button ki jagah Google ka official "Sign in with Google"
button (Android/iOS pe hamara button waisa hi). Backend nahi badla — is button se
asli **ID token** milta hai (`aud` = wahi Web Client ID).
- `GoogleAuthService` mein 2 naye members: `webButton({dark, signup})` (web pe
  `google_sign_in_web`'s `renderButton()`, baaki jagah `null`) aur `webIdTokens`
  (`GoogleSignIn.onCurrentUserChanged` → idToken; web ke ilawa kabhi emit nahi).
  Button `google_web_button_web.dart` mein hai, conditional import
  (`if (dart.library.js_interop)`) se — mobile build mein `_stub.dart`.
  `google_sign_in_web: ^0.12.4+4` ab direct dependency (wahi version).
- Web pe `serverClientId` ab nahi bheja jata (web plugin isay assert se rokta hai).
- Login/Signup `initState` mein `webIdTokens` sunte hain → wahi backend call
  (`_runGoogleSignIn`). Sirf **upar wali screen** react karti hai
  (`ModalRoute.isCurrent`), kyunke Signup Login ke upar ho sakti hai aur dono ek hi
  Google event sunti hain. Backend call ke dauran button ki jagah spinner.
- **Zaroori (Cloud Console):** Web Client ID ke "Authorized JavaScript origins"
  mein `http://localhost:8080` (aur `http://localhost`) hona chahiye, warna Google
  ka button nahi chalega. App isi liye `flutter run -d chrome --web-port 8080` se
  chalani hai (fixed port).
- iOS abhi bhi sirf config (Mac nahi).
- Tests: Login +6 web tests, Signup +2 (`FakeGoogleAuthService.web()` +
  `emitWebIdToken`), full suite **704 pass**, analyze clean.

## User Setup + Home Dashboard Real Backend Se Connect

**Add ho gaya (2026-08-20).** Phase 4 ka agla hissa — `PUT /api/users/setup`
(User Setup ka "Complete Setup") aur `GET /api/users/me` (Home Dashboard load)
dono wire ho gaye. User Setup/Auth screens ke established pattern
(`AuthService`-jaisa injectable-`http.Client`, `AuthException`,
loading-flag + `AuthErrorBanner`) hi reuse hua.

- **`lib/services/user_service.dart`** — naya `UserService`, do methods:
  `getMe({token})` aur `updateSetup({token, ...fields})`. Dono
  `Authorization: Bearer <token>` header bhejte hain (`AuthService` ki
  tarah, farq sirf itna hai ke yeh authenticated endpoints hain). Errors
  wahi `AuthException` throw karte hain (reuse kiya, naya exception-type
  nahi banaya — dono services conceptually "authenticated API call fail
  hui" hi represent karte hain). `UserProfileData` model backend ke
  `user` object ko mirror karta hai — Setup-se-pehle ke fields
  (gender/age/height/weight/activityLevel/goal/targetWeight) sab
  nullable hain (fresh account mein null hote hain jab tak Setup
  complete na ho).
- **User Setup (`_onCompleteSetup`)** — ab async hai: `updateSetup()` call
  karta hai, phir (jaisa pehle tha) LOCAL typed-in values se hi
  `ProfileProvider.updateStats()`/`.updateSetupInfo()` aur
  `DashboardProvider.setCalorieGoal()` update karta hai — backend ka
  response reparse nahi karna padta kyunke woh wahi values echo karta hai
  jo bheji thin. **Purana "Setup Complete (Demo)" `AlertDialog` poori
  tarah hata diya gaya** — success par seedha `HomeScreen` navigate hota
  hai (`pushAndRemoveUntil`, jaisa pehle "OK" dabane par hota tha).
  Loading-spinner (`LoadingButtonChild`) aur error-banner
  (`AuthErrorBanner`, "Complete Setup" button ke upar) add hue.
- **Home Dashboard** — `HomeScreen` `StatelessWidget` se `StatefulWidget`
  ban gaya, `initState` mein `GET /api/users/me` call karta hai
  (`_loadProfile()`). Teen states: loading (`CircularProgressIndicator`,
  poori screen), error (message + "Retry" button, jo dobara fetch karta
  hai), ya loaded (normal dashboard). Success par
  `ProfileProvider.applyBackendProfile()` (naya method — poora profile ek
  saath apply karta hai) aur `DashboardProvider.setUserName()` +
  `.setCalorieGoal()` (agar zaroori stats — height/weight/target/age/
  gender/goal — sab non-null hain, warna calorie-goal update skip hota
  hai, dummy-seeded value hi rehta hai — safe null-guard, kyunke app-flow
  mein Home tak pohochne se pehle Setup already-complete hona chahiye,
  lekin defensive rehna sahi tha).
  **Scope note**: sirf `userName` aur `calorieGoal` real data se aate
  hain — `caloriesConsumed`/macros/`meals` abhi bhi
  `DashboardProvider`'s dummy seed se hain, kyunke un ke liye meal-log
  history/aggregation ka alag backend endpoint chahiye jo abhi
  exist nahi karta (separate future Phase-4 kaam, is task ka scope nahi
  tha — user ne khud "naam, calorie-goal, waghera" bola tha, poori
  dashboard nahi).
- **DI chain — Signup/Login/UserSetup sab `HomeScreen`/`UserSetupScreen`
  navigate karte waqt apni `userService`/`tokenStorage` instances forward
  karte hain** (naya `UserService?` param teeno auth screens mein add
  hua, sirf forwarding ke liye — khud in screens ki apni logic isay use
  nahi karti). Yeh zaroori tha taake production mein bhi ek hi consistent
  DI chain rahe (`SecureTokenStorage` technically OS-level shared store
  hai isliye multiple instances bhi kaam kar jaate, lekin `FakeTokenStorage`
  tests mein instance-scoped hai — bina forwarding ke, Login/Signup/Setup
  ke baad khulne wala Home apna khud ka DEFAULT `UserService()`/
  `SecureTokenStorage()` bana leta jo tests mein real-network/platform-
  channel-call attempt karta aur hang/fail ho jata).

**BUG FIX (2026-08-20) — googleId unique-index collision, signup crash
kar raha tha.** Live end-to-end verify karte waqt (is task ke live smoke-
test ke dauran) pakra gaya: `backend/models/User.js`'s `googleId: {
type: String, default: null, unique: true, sparse: true }` — Mongoose ka
`default: null` har naye (non-Google) user ko `googleId: null`
EXPLICITLY set kar deta tha. `sparse: true` sirf un documents ko unique-
index se exclude karta hai jin mein field bilkul ABSENT ho — explicit
`null` bhi ek "value" count hota hai MongoDB ke liye, isliye do
non-Google users banate hi `E11000 duplicate key error ... dup key: {
googleId: null }` aata tha (poora signup hi crash ho jata, 500 error).
Fix: `default: null` hata diya (`googleId: { type: String, unique: true,
sparse: true }`) — ab field genuinely absent rehta hai non-Google users
ke liye, sparse index sahi se kaam karta hai. Existing DB mein jo
documents already `googleId: null` explicit set the (is bug ke wajah se
create hue) unhe ek one-off migration script se `$unset` kiya gaya
(`updateMany({googleId: null}, {$unset: {googleId: ''}})`). Live-verify
kiya: teen consecutive signups ab successfully ho rahe hain (pehle 2nd
signup hi fail ho jata tha).

## Session Persistence, Setup-State Routing, Sign Out Fix, Account Deletion

**Add ho gaya (2026-08-20).** Pehle `SplashScreen` hamesha unconditionally
`OnboardingScreen` pe jata tha, chahe user pehle se logged-in ho ya na ho —
matlab har app-restart pe dobara Login karna padta tha (token secure
storage mein save toh hota tha, lekin kabhi read/use nahi hota tha
startup pe). `_confirmSignOut()` bhi token clear nahi karta tha. Account
deletion feature bilkul exist nahi karta tha (UI dummy "Backend
integration comes in Phase 4" snackbar dikhata tha).

**SplashScreen — routing logic:**
`_decideNextScreen()` (naya, `_goToOnboarding()` ki jagah) — same 2s
timer/animation ke baad chalta hai:
1. `TokenStorage.readToken()` — token nahi mila → `OnboardingScreen`.
2. Token mila → `UserService.getMe(token)` call karta hai (validate +
   fresh setup-state ek hi call mein):
   - `AuthException` with `statusCode == 401` (token expire/invalid) →
     `TokenStorage.deleteToken()` → `OnboardingScreen`.
   - Koi aur error (network down, 500, timeout) → token ko **chhu nahi**
     (ho sakta hai abhi bhi valid ho, sirf server temporarily
     unreachable hai) → phir bhi safe fallback ke tor par
     `OnboardingScreen`.
   - Success, `isSetupComplete == false` → `UserSetupScreen` (resume,
     `userService`/`tokenStorage` forward karte hue).
   - Success, `isSetupComplete == true` → `HomeScreen` (same forwarding).

**`AuthException` mein naya `statusCode` field** (nullable `int`) —
`AuthService`/`UserService` dono ke error-throw sites ab
`statusCode: response.statusCode` pass karte hain jahan asal HTTP
response mila ho (401/409/500 waghera); network/timeout/parse-failure
paths mein `null` hi rehta hai (koi response nahi mila jis se status
liya ja sake). Yehi field Splash ko 401-vs-baaki-errors distinguish
karne deta hai.

**Sign Out fix** (`profile_screen.dart`): `_confirmSignOut()` ab
`TokenStorage.deleteToken()` call karta hai `LoginScreen` navigate karne
se pehle — pehle yeh missing tha, stale JWT secure storage mein reh
jata tha.

**Account Deletion feature** (naya, `profile_screen.dart`'s already-
maujood "Delete Account" row wire kiya, jo pehle sirf dummy snackbar
dikhata tha):
- Confirm-dialog ke baad ek non-dismissible loading-spinner dialog dikhta
  hai jab tak request chal rahi ho.
- Success: `TokenStorage.deleteToken()` + `ProfileProvider.reset()` +
  `DashboardProvider.reset()` (dono providers mein naya `reset()` method
  — `.dummy()` factory pe wapis, taake deleted account ka data isi
  app-session mein agle sign-in tak leak na kare) → `SignupScreen`
  navigate (`Login` nahi, kyunke account ab exist hi nahi karta).
- Failure: SnackBar mein error message, token/providers untouched, koi
  navigation nahi.
- `ProfileScreen` ab `userService`/`tokenStorage` optional constructor
  params leta hai (Sign-Out aur Delete-Account dono ke liye) — baaki
  screens (Home/History/NutriBot) jo `ProfileScreen()` push karte hain
  unhe forward karne ki zaroorat nahi padi, kyunke ProfileScreen khud
  koi eager-fetch nahi karta (Home ki tarah) — sirf button-press par hi
  service use hoti hai, isliye production mein default
  `SecureTokenStorage()` (OS-level shared store) hamesha sahi kaam karta
  hai bina forwarding ke bhi.

**Backend:**
- `DELETE /api/users/me` (naya, `protect` middleware) — `userController.js`'s
  `deleteMe`: pehle `MealLog.deleteMany({ user: userId })` (sirf yehi
  collection User ko reference karta hai — `FoodNutrition` ek global
  reference table hai, per-user nahi, isliye cascade ki zaroorat nahi),
  phir `User.findByIdAndDelete(userId)`. Meal-log photos sirf URL
  reference hain (`MealLog.imageUrl`), koi actual image-storage
  integration abhi exist nahi karta (Cloudinary abhi unconfirmed hai —
  CLAUDE.md mein already flagged), isliye us taraf se cleanup karne ko
  kuch nahi tha.
- **BUG FIX (isi audit ke dauran mila)**: `getMe` controller pehle
  `res.json({ user: req.user })` seedha bhej deta tha — poora Mongoose
  document (minus password) leak hota tha client tak, jisme
  `resetPasswordOTP` (hashed OTP), `__v`, `googleId`, aur `_id` (`id`
  nahi!) shamil the. Flutter side ka `UserProfileData.fromJson` `id`
  field expect karta hai (jo `updateSetup`'s response mein already
  explicit tha) — `getMe` se hamesha empty string milta (dormant bug,
  abhi kahin `UserProfileData.id` use nahi hota tha isliye asar nahi
  para). Fix: `getMe` ab `updateSetup` jaisa hi explicit field-list
  return karta hai — consistent shape, koi internal-field leak nahi.

**Live end-to-end verify kiya** (backend restart ke baad): signup → GET
/me (naya clean shape confirm) → DELETE /me → GET /me dobara (401 "user
not found") → same credentials se login (401 "Invalid email or
password") — sab expected. MealLog cascade-delete bhi manually verify
kiya (ek test MealLog document seedha DB mein insert kiya kyunke
meal-logging API abhi exist nahi karta, phir account delete kiya, count
1→0 confirm hua, User document bhi poori tarah gone).

**Tests**: `test/splash_screen_test.dart` (naya, 6 tests — no-token,
setup-complete→Home, setup-incomplete→Setup, 401→clear+Onboarding,
network-failure→Onboarding-no-clear, 500→Onboarding-no-clear).
`test/profile_screen_test.dart` mein Delete-Account/Sign-Out tests
rewrite hue (purana "Phase 4" dummy-text test hata diya) — confirm-
required, success (token clear + providers reset + Signup navigate),
backend-error (SnackBar + no-navigate), aur Sign-Out cancel bhi cover
karte hain. `auth_service_test.dart`/`user_service_test.dart` mein
`statusCode` aur `deleteAccount` ke naye tests add hue.

## Meal Logging Backend + Dashboard Integration

**Add ho gaya (2026-08-20).** Home Dashboard ka `caloriesConsumed`/macros/
`Today's Meals` pehle `DashboardProvider`'s hardcoded dummy data se aata
tha (koi meal-log endpoint hi nahi tha). Ab poori tarah real hai — ek
meal `Confirm & Log` se save hoti hai, aur Home usay `GET /api/meals` se
fetch karta hai.

**FoodNutrition collection — audit finding (check kiya, assume nahi
kiya).** Task ne explicitly puchha tha ke ek `FoodNutrition` collection
already MongoDB mein maujood thi (account-deletion audit mein pehle
dikhi thi) — kya woh `reference_data.py` se overlap karti hai. Live
Atlas cluster query kiya: `foodnutritions` collection **empty hai (0
docs)**, aur poori backend codebase mein `require(...FoodNutrition...)`
sirf model-file ke andar hi hai, kahin aur nahi. Matlab yeh dead/unused
code hai — kabhi wire hi nahi hua, `ml_service/config/reference_data.py`
hi asal source-of-truth hai. Delete nahi kiya (yeh is task ka call nahi
tha), lekin future cleanup ke liye flag kiya hua hai.

**MealLog schema** (`backend/models/MealLog.js`) — `userId` (indexed,
required), `dishName`, `confidence`, `portionSize` (enum
small/medium/large, required), `foodRatio`, `plateDetected`,
`estimatedGrams` (required), `calories` (required), `protein`/`carbs`/
`fats`, `mealType` (enum breakfast/lunch/dinner/snack, required —
**task-spec se deliberate addition**, spec ki field-list mein nahi tha,
lekin Confirm & Log screen already meal-type collect karti hai aur Home
ke per-meal-type cards ko iske bina populate nahi kiya ja sakta),
`imageUrl`, `isManuallyAdjusted` (default false), `loggedAt` (default
now, indexed). Compound index `(userId, loggedAt)`.

**Nutrition values immutable snapshot hain** — jaise task ne kaha,
calculate hone ke baad kabhi recompute nahi hoti (na `PATCH` pe, na
kisi read pe) — jo values save hui woh permanently wahi rehti hain.

**PKT timezone decision** (`backend/utils/pktDate.js`) — "today's
meals" ka day-boundary **PKT (UTC+5, fixed, no DST)** se decide hota
hai, UTC se nahi (project Pakistan-targeted hai). `loggedAt` khud normal
UTC `Date` hi rehta hai (koi schema change nahi) — sirf query-range
construction PKT-aware hai (`pktDayRange(dateStr)` ek PKT calendar-day
ko sahi UTC instant-range mein convert karta hai). Write aur read dono
isi logic se consistent hain (verified: ek meal `23:59:59 PKT` pe aur
ek `00:00:01 PKT` pe — dono apne sahi din mein aate hain, Jest tests aur
live curl dono se confirm kiya).

**Endpoints** (`backend/routes/mealRoutes.js` + `mealController.js`,
sab `protect` middleware ke peeche, response `id` field use karta hai
`_id` ki jagah, `__v` hata diya):
- `POST /api/meals` — dishName/portionSize/estimatedGrams/calories
  validate karta hai, created meal return karta hai.
- `GET /api/meals?date=YYYY-MM-DD` — omit ho to aaj (PKT) default,
  `{ meals: [...], totals: {calories, protein, carbs, fats} }` return
  karta hai.
- `DELETE /api/meals/:id` — ownership check, dusre user ki meal ke liye
  **404 deta hai, 403 nahi** (established pattern, `deleteMe`/account-
  deletion se — taake IDs enumerate na ho sakein).
- `PATCH /api/meals/:id` — dish/portion correction ke liye,
  `isManuallyAdjusted = true` set karta hai. **Decision**: Node
  ml_service ka `reference_data.py` call nahi kar sakta (alag language/
  process), isliye recalculated values **client se accept** hoti hain
  (Flutter side `dishReferenceData` const map se, jaisa Confirm & Log
  screen ka dish-correction feature already karta hai) — backend sirf
  persist karta hai, dobara calculate nahi karta.

**ml_service `/analyze` response extension** (`ml_service/services/
analyze.py`) — `portion_size`/`food_ratio`/`plate_detected` fields add
hue response mein (values already internally compute ho rahi thin,
sirf return nahi ho rahi thin) — **additive-only change**, classification/
segmentation/plate-detection/nutrition-math ka koi logic nahi chheda.

**`app.js`/`index.js` refactor** — Express app ab `app.js` mein hai
(no `.listen()`/`connectDB()`), `index.js` sirf thin bootstrapper hai.
Yeh isliye kiya taake Jest/Supertest `app.js` ko real server start kiye
bina test kar sakein (`mongodb-memory-server` ke sath). Live-verified
refactor ke baad bhi sab endpoints identically kaam kar rahe hain.

**Backend tests** — naya test-infra (`jest`, `mongodb-memory-server`,
`supertest` add hue, pehle koi backend test hi nahi tha).
`tests/mealLog.model.test.js` (schema validation) +
`tests/meals.routes.test.js` (sab 4 endpoints, auth-failures, ownership
checks, PKT-boundary edge cases, account-deletion cascade regression) —
**45/45 pass**.

**Frontend — MealService** (`lib/services/meal_service.dart`) —
`AuthService`/`UserService` jaisa hi pattern (injectable `http.Client`,
`AuthException` with `statusCode`). `logMeal()`/`getMealsForDate()`/
`deleteMeal()`/`updateMeal()`.

**Frontend — Dashboard refresh** — `HomeScreen._loadDashboard()` (pehle
`_loadProfile()` tha) ab `GET /api/users/me` ke baad `GET /api/meals`
bhi fetch karta hai, `meal_aggregation.dart`'s `aggregateMealCards()`
(pure function, `health_metrics.dart`/`nutrient_insight.dart` jaisa
pattern) se 4 fixed meal-type cards banata hai. Loading/error+Retry
state HomeScreen ke apne `_isLoading`/`_errorMessage` mein hi hai
(`DashboardProvider` passive data-holder hi rehta hai, jaisa har doosra
provider is codebase mein) — task ke "loading/error states" requirement
ko isi tarah satisfy kiya.

**`recommendedKcal` per-meal-type** — koi real backend concept nahi hai
is ke liye abhi. Client-side fixed proportional split hai
(`calorieGoal` ka 20/30/35/15% — Breakfast/Lunch/Dinner/Snack),
purani dummy-data ke exact same ratios preserve karta hai — explicit
design decision, kyunke koi per-meal-type budget backend mein exist
nahi karta.

**Achievement message** — `applyMealsForToday()` real data load hone
par purana static "Great job..." achievement banner hamesha clear kar
deta hai (`clearAchievementMessage: true`). Koi real achievement-system
nahi hai abhi, isliye woh hardcoded claim unconditionally dikhana
misleading hota.

**Cross-screen refresh mechanism** — `ConfirmLogScreen` meal log karne
ke baad sirf `Navigator.popUntil((route) => route.isFirst)` karta hai;
`HomeScreen` Flutter ka standard `RouteAware`/`RouteObserver` pattern
use karta hai (`routeObserver`, `lib/navigation/route_names.dart` mein
define hua, `main.dart`'s `MaterialApp.navigatorObservers` mein wired)
— `didPopNext()` fire hote hi `_loadDashboard()` dobara chalta hai.
Isi wajah se naya-logged meal aur updated totals **app-restart ke
bina** dikhte hain, chahe Home tak wapis kisi bhi route se aaya ho.

**Confirm & Log screen** — `_confirmAndLog()` ab real
`MealService.logMeal()` call karta hai (confidence/foodRatio/
plateDetected sab pass hote hain, kuch bhi drop nahi hota), loading
spinner (button ke andar) aur error banner (`AuthErrorBanner`) ke
sath. Purana "Backend integration comes in Phase 4" snackbar poori
tarah hata diya gaya.

**Live end-to-end verification (2026-08-20)** — throwaway test-account
se poora cycle curl se chalaya: signup → POST meal → GET shows it with
correct totals → PATCH (isManuallyAdjusted becomes true, fields update)
→ DELETE → GET confirms gone → account delete → confirm token 401'd →
MongoDB directly query kiya, us user ki 0 MealLogs bachi (cascade
verified). Flutter side: `flutter analyze` clean, poori `flutter test`
suite (283 tests) pass.

**Frontend tests** — `meal_service_test.dart` (10 tests), `meal_
aggregation_test.dart` (7 tests), `test/support/fake_meal_service.dart`
(naya test-double, `fakeUserService`/`fakeGoogleAuthService` jaisa
pattern). `home_screen_test.dart` mein poori tarah rewrite hui — purani
dummy-data assertions (760 kcal, 145/250g carbs, static achievement
banner) hata di gayin kyunke ab real `mealService`-driven data hai; naya
fixed 2-meal fixture (Breakfast 350kcal + Lunch 600kcal) use karta hai
jo purane dummy meal-card numbers (400/350, 600/600, 700/-, 300/-)
reproduce karta hai taake minimal-disruption rahe. `GET /api/meals
wiring` group naya add hua (error+Retry, aur `RouteAware`/`didPopNext`
refresh-on-return behavior). `splash_screen_test.dart`/
`login_screen_test.dart`/`signup_screen_test.dart`/
`user_setup_screen_test.dart`/`bottom_nav_navigation_test.dart` sab mein
`mealService` param thread kiya (established `userService`/
`tokenStorage` injection pattern follow karte hue) taake koi bhi test
jo Home tak pahunchti hai real network call pe hang na ho.
`confirm_log_screen_test.dart` mein purana "shows info snackbar" test
replace ho gaya real logging-behavior tests se (success→pops to root +
exact POST-body assertion, loading spinner, backend-error banner,
missing-token handling).

## Plate Detection — Hough Circle Se Ellipse-Fit Pe Switch

**Fix ho gaya (2026-08-20).** `ml_service/services/plate_detection.py`
pehle `cv2.HoughCircles()` use karta tha — jo sirf actual **circles**
dhoondta hai. Yeh sirf perfectly top-down (seedha upar se) li gayi photo
ke liye kaam karta tha; koi bhi angled/perspective shot mein round plate
**oval/ellipse** dikhti hai (jaisa camera se dekha jaye), aur Hough Circle
uska koi tareeqa nahi tha match karne ka — plate detect hi nahi hota tha,
har angled photo `"estimated"` (whole-image ratio) fallback pe chali
jaati thi, `"plate_calibrated"` (zyada accurate, plate-relative ratio)
kabhi milta hi nahi tha real-world non-top-down photos ke liye.

**Naya approach** (`detect_plate()` poori tarah rewrite hui):
1. `cv2.adaptiveThreshold()` (Gaussian, block=21, C=5) — uneven lighting
   (plate ke ek taraf shadow, doosri taraf bright) ko ek single global
   threshold se behtar handle karta hai.
2. `cv2.findContours()` (`RETR_LIST` — outer aur inner rim dono contours
   candidate ban sakte hain, `CHAIN_APPROX_SIMPLE`).
3. Har contour (jis mein kam-az-kam 5 points hon, `cv2.fitEllipse()` ki
   minimum requirement) pe `cv2.fitEllipse()` try hota hai —
   `cv2.error` (degenerate/collinear point set) per us contour ko skip
   kiya jata hai, crash nahi hota.
4. Har candidate ellipse teen heuristic filters se guzarta hai (koi bhi
   real test-images se abhi tune nahi hue — `reference_data.py`'s
   `get_portion_grams()` thresholds jaisa hi flagged/pending-tuning
   caveat, Phase 5 kaam hai):
   - **Area** frame ka 8%-95% ke beech ho (`_MIN_AREA_FRACTION`/
     `_MAX_AREA_FRACTION`) — bohot chhota (noise) ya poora frame
     (boundary hi nahi) reject.
   - **Center offset** frame-center se 35% se zyada door na ho
     (`_MAX_CENTER_OFFSET_FRACTION`) — corner artifacts reject.
   - **Roundness** (minor/major axis ratio) kam-az-kam 0.4 ho
     (`_MIN_ROUNDNESS`) — bohot elongated/degenerate slivers (edges,
     text, shadows) reject, lekin genuinely-angled plates (jo
     legitimately elongated ellipse dikhti hain) allow karta hai.
   Sab filters pass karne walon mein se **sabse bara area** wala best
   candidate maana jata hai.
5. Sab candidates reject ho jayein (ya koi contour hi na mile) to
   `detect_plate()` `None` return karta hai — `analyze.py` ka pehle-se
   maujood `if plate is not None / else` fallback (whole-image ratio,
   `method_used="estimated"`) automatically trigger hota hai. **Koi
   crash nahi** — na `detect_plate()` mein, na `analyze.py` mein.

**Return-shape change**: pehle `{"center_x", "center_y", "radius",
"size"}` (circle) tha, ab `{"center", "axes", "angle", "area", "size"}`
(ellipse — `axes` semi-major/semi-minor pair hai, `angle` ke sath paired
rehta hai taake `plate_mask()` ka `cv2.ellipse()` call geometrically
sahi rahe). `analyze.py` is dict ko opaque treat karta hai (`is not
None` check + `plate_mask()` ko pass karta hai) — sirf `plate_pixels`
calc ki line update hui.

**Deliberate design decision — `plate_pixels` closed-form area se aata
hai, mask-pixel-count se nahi.** `analyze.py`'s `plate_pixels` ab
`plate["area"]` (closed-form `pi * semi_major * semi_minor`) use karta
hai, `plate_mask(plate).sum()` (rasterized-mask pixel-count) ki jagah —
`food_pixels` (numerator) abhi bhi rasterized mask se hi aata hai
(food-segmentation-mask ke sath pixel-by-pixel intersection ke liye
zaroori hai), sirf denominator formula-based hai. Live verify kiya:
synthetic shapes pe dono values ~1% ke andar match karte hain, lekin
real photo (angled bowl shot) pe **19.5% farq** dikha (mask-sum
28305 vs closed-form area 35170.7) — real-photo contours synthetic
shapes jitni clean nahi hotin, isliye rasterized count kaafi off ho
sakta hai. Closed-form formula is discrepancy ko avoid karta hai, isi
liye deliberately choose kiya gaya (task-spec mein explicitly yehi
manga gaya tha).

**Verification** (`test_plate_detection.py`, throwaway script, repo
mein commit nahi hui — sirf is session ke liye scratchpad mein thi):
- Synthetic near-circular ellipse (top-down simulation) → correctly
  detected, roundness ~1.00.
- Synthetic elongated ellipse (angled-photo simulation, semi-axes
  100x55) → correctly detected as elongated (roundness 0.59) — **yehi
  exact case hai jo purana Hough-circle approach detect nahi kar pata
  tha**, ab hoti hai.
- Random-noise image (no plate) → `None`, koi crash nahi — fallback
  path confirm hui.
- **Real photo**: `ml_service/test-image/test_iamge.jpg` (repo mein
  already maujood ek angled-shot bowl photo — potato/peas curry, aloo
  mutter jaisi dikhti hai) pe plate correctly detect hui, ellipse
  significantly elongated (roundness 0.53) — confirm karta hai ke
  angled real photos ab genuinely kaam karti hain, sirf synthetic
  shapes pe nahi.
- Full `analyze_image()` pipeline ek baar (predict_dish/predict_mask
  monkeypatched, trained models load kiye bina) usi real photo pe chalai
  — `method_used: "plate_calibrated"`, koi crash nahi, sensible
  `food_ratio` (0.4292) mila.

**Gap flagged, explicitly asked**: task spec mein "gulab jamun, aloo
mutter test-images" verify karne ko kaha gaya tha — repo mein **koi
gulab jamun test-image nahi mili** (sirf ek hi real test-image maujood
hai, `test-image/test_iamge.jpg`, jo aloo-mutter-jaisi hai). Isliye gulab
jamun pe real-photo verification nahi ho saki — agar zaroori ho to user
se ek gulab jamun photo supply karwani hogi future verification ke liye.

## Camera/Log Flow → ml_service Connect

**Add ho gaya (2026-08-20).** Camera capture → Analyzing → Confirm & Log
flow ab poori tarah real hai — pehle poora flow mock tha
(`dummyAnalysisResult` hardcoded constant), `Analyzing` screen ka 2.5s
delay bhi simulated tha, koi real network call nahi thi (yeh gap
explicitly confirm kiya gaya tha is session ke ek pehle "ml_service
connectivity investigation" mein).

**Architecture decision — DEVIATION FLAGGED**: task-spec ne explicitly
kaha "image ko ml_service ke POST /analyze endpoint pe bhejo" — matlab
**Flutter app seedha ml_service ko call karta hai**, Node backend ko
bypass karke. Yeh Tech Stack table ki purani line se deviate karta hai
(jo kehti thi "Node backend internally call karta hai") — us line ko
upar correct kar diya gaya hai. Practically farq nahi parta kyunke woh
purani line kabhi implement hi nahi hui thi (dead `ML_SERVICE_URL` env
var, koi Node→ml_service call kabhi nahi thi — confirm kiya gaya tha is
session ke connectivity-investigation mein), lekin **flag kar rahe hain
taake yeh silent-drift na lage** — agar future mein Node-proxied
architecture chahiye ho (e.g. auth/rate-limiting ml_service call pe
lagani ho, ya ml_service ka URL client se hide karna ho), woh alag task
hai.

**`lib/config/api_config.dart`** — naya `ApiConfig.mlServiceBaseUrl`
(`http://192.168.1.107:8000`) — same LAN-IP jo `baseUrl` (Node) use
karta hai, alag port (8000, ml_service ka apna). Physical-device testing
ke liye same caveat jo `baseUrl` ka hai.

**`lib/services/analyze_service.dart`** (naya) — `AnalyzeService`,
established pattern follow karta hai (`AuthService`/`UserService`/
`MealService` jaisa): injectable `http.Client`, `AuthException` reuse
kiya (naya exception-type nahi banaya, jaisa `MealService`/`UserService`
bhi karte hain — "API call fail hui" hi represent karta hai, auth-specific
nahi). `analyzeImage(Uint8List)` — `http.MultipartRequest` se image
`multipart/form-data` mein POST karta hai (`file` field), koi Bearer
token nahi (ml_service ka apna auth nahi hai). **Error-shape farq**:
Node backend `{message, errors}` deta hai, lekin FastAPI ka
`HTTPException` default `{detail: "..."}` deta hai — `AnalyzeService`
ka apna `_errorMessage()` isi `detail` field ko parse karta hai (Node
services ke `message`-based parser se alag).

**`lib/models/analysis_result.dart`** — naya `AnalysisResult.fromJson()`
factory, ml_service ke real `/analyze` response (snake_case keys:
`dish`, `weight_grams`, `calories`, `carbs`, `protein`, `fats`,
`method_used`, `source`, `confidence`, `portion_size`, `food_ratio`)
parse karta hai. Naya `minConfidenceForResult` const (40.0) —
**heuristic, real photos se abhi tune nahi hua** (reference_data.py ke
`get_portion_grams()` thresholds aur plate_detection.py ke filters jaisa
hi flagged/pending-tuning caveat). Zaroori tha kyunke ml_service ka
`predict_dish()` **kabhi "not food" nahi bolta** — hamesha apne 10 fixed
classes mein se ek best-guess deta hai, chahe photo mein koi supported
dish ho ya na ho. Isliye "koi food detect na ho" ka koi real backend
signal exist nahi karta — low-confidence hi sirf available proxy hai.

**`lib/screens/analyzing_screen.dart`** (rewrite) — purana simulated
2.5s `Future.delayed` hata diya, ab `AnalyzeService.analyzeImage()`
real call karta hai `initState()` se. Teen states:
- **Loading** — purani "AI ANALYZING..." badge UI unchanged.
- **Success (confidence >= 40%)** — `ConfirmLogScreen(imageBytes:,
  initialResult: result)` pe `pushReplacement` (Analyzing screen ko
  stack se hata deta hai, back-button se wapis Analyzing pe na aaye).
- **Error** (backend down, unreadable image, ya low-confidence) — naya
  `_AnalysisErrorCard` widget (dark-themed, existing photo-overlay ke
  sath consistent) — error message + "Retry" (`_runAnalysis()` dobara)
  + "Back" (`Navigator.pop()`, LogScreen pe wapis, dobara photo lene ke
  liye) buttons. **Koi crash nahi** — `AuthException` catch hoti hai,
  aur low-confidence case explicitly check hoti hai (crash/exception
  nahi, bas ek alag branch).

**`POST /api/meals` — ALREADY EXISTED, naya endpoint nahi banaya.**
Task-spec ne poochha tha "check karo... agar nahi hai to banao" —
verify kiya (`backend/routes/mealRoutes.js` mein already tha, pichle
"Meal Logging Backend + Dashboard Integration" task se, 2026-08-20 ka hi
ek pehla pass) — poori tarah functional hai, koi naya kaam nahi kiya.
"Confirm & Log" button bhi already `MealService.logMeal()` se wired tha
usi pehle pass mein — is task ne sirf uska INPUT (real `AnalysisResult`
vs dummy) badla, button ki apni wiring untouched hai.

**Tests**: `test/services/analyze_service_test.dart` (naya, 4 tests —
multipart-request shape + full-response parsing, FastAPI `detail`-shape
400 error, generic-message 500, network-failure). `test/
analyzing_screen_test.dart` (naya, 7 tests — loading badge, high-
confidence success navigates with real data, low-confidence shows error
without navigating, backend-down shows clear error/no-crash, 400
unreadable-image shows specific detail message, Retry-after-failure
succeeds, Back pops to camera). `test/support/fake_analyze_service.dart`
(naya test-double, established `fakeMealService`/`fakeUserService`
pattern). Poori suite (296 tests) pass, `flutter analyze` clean.

**Live end-to-end verification (2026-08-20)** — real ml_service server
(`uvicorn`) + real Node backend dono chala kar poora chain curl se test
kiya: `POST /analyze` (real test-image/test_iamge.jpg) → real result
(`aloo_mutter`, 99.6% confidence, `plate_calibrated`, 250g/275kcal) →
usi result se `POST /api/meals` (throwaway test-account) → `GET
/api/meals` confirm karta hai sahi totals ke sath → account delete
(cleanup). Sab expected shape/values ke sath match hua, koi manual
Flutter-app run zaroori nahi tha kyunke poori chain (ml_service se
Node tak) independently curl se verify ho gayi — Flutter side ka apna
hissa (AnalyzeService → MealService) already unit/widget-tested hai.

## Out-of-Scope-Dish Misclassification — Investigation + Tier-1 Fix

**Investigate + fix ho gaya (2026-08-20).** User ne khud manual testing
mein pakda — apne curated 12-image out-of-scope test-set (haleem, plain
pulao, motichoor laddu, paneer jamun, rasgulla, sooji halwa — koi bhi in
10 supported classes mein nahi hai) pe app **haleem ko biryani** aur
**paneer-jamun/rasgulla/laddu ko gulab jamun** bata raha tha.

**Root cause verify kiya real data se** (guess nahi, actual classifier
run kiya sab 12 images pe): `predict_dish()` (`ml_service/services/
inference.py`) mein **koi "not food"/"unknown dish" class exist nahi
karta** — softmax hamesha apne fixed 10 classes mein se ek best-guess
force-pick karta hai, chahe photo mein koi supported dish ho ya bilkul
kuch aur. Results:

| Actual dish | Predicted | Confidence |
|---|---|---|
| Haleem (x3) | **biryani** | 95.9%, 90.7%, 57.2% |
| Haleem (x1) | aloo_mutter | 66.0% |
| Plain chicken pulao (x2) | **biryani** | 99.8%, 99.9% |
| Motichoor laddu | **gulab_jamun** | 100.0% |
| Paneer jamun (pink) | **gulab_jamun** | 93.3% |
| Rasgulla | **gulab_jamun** | 99.9% |
| Sooji halwa (x3) | aloo_mutter / gajar_ka_halwa | 94.8%, 96.0%, 96.5% |

**Critical finding — confidence-threshold approach (jo pichle task mein
banaya gaya tha, `minConfidenceForResult = 40.0`) is problem ko catch
NAHI karta.** 11 of these 12 misclassifications 57%+ confidence pe aate
hain — kayi 90-100% pe. Model out-of-scope dishes pe **confidently
galat** hota hai, uncertain nahi. Top-2 softmax margin bhi try kiya
(kya model do classes ke beech "torn" tha) — usme bhi koi farq nahi
mila (confident-right aur confident-wrong dono ~90-99pt margins dikhate
hain). Yeh well-known deep-learning phenomenon hai (overconfidence on
out-of-distribution inputs) — koi bug nahi, expected behavior hai closed-
set classifiers ka bina explicit "other" class ke.

**Related, separate finding**: isi investigation mein ek GENUINE
in-scope image (`Aloo_Mutter_6.jpg` — clear, well-lit, textbook aloo
mutter photo) bhi **gulab_jamun** (68.6%) predict hui, sahi
`aloo_mutter` sirf 28.3% pe doosre number pe tha. Yeh out-of-scope
problem se alag hai — real accuracy gap hai kisi in-scope photos pe bhi,
flagged for FYP report/future retraining discussion, is task ka scope
nahi tha ise fix karna.

**Tier 1 — "Is there food in this photo at all?" — FIXED, free, koi
retraining nahi.** `predict_mask()` (UNet segmentation) ka whole-image
food-pixel-coverage already ek strong, already-computed signal nikla:
4 genuinely non-food images (`design/` folder ke app UI screenshots) pe
coverage **0.00%** har baar, aur 5 real food photos (in-scope aur
out-of-scope dono) pe **13-38%** har baar — clean separation, spot-
checked real data se (large dataset pe validated nahi, same pending-
tuning caveat jo project ke baaki heuristic thresholds ka hai).

`ml_service/services/analyze.py` mein naya `NOT_FOOD_MASK_COVERAGE_
THRESHOLD = 0.03` (3%) — agar `mask.sum()/mask.size` isse kam ho,
`HTTPException(422, detail="No food detected in this photo. Please
take a clear photo of a plate of food.")` raise hoti hai, classification
onward (plate-detect, nutrition-calc) skip ho jata hai. **Flutter side
koi naya code nahi likhna para** — `AnalyzeService`/`AnalyzingScreen`
ka pehle se bana error-handling (pichle task se) 422 ko generically
handle kar leta hai (`AuthException` + `_AnalysisErrorCard` UI, Retry/
Back). Naya test add hua (`analyzing_screen_test.dart`, "a photo with
no food in it (422)...") is exact scenario ko explicitly lock karta hai.
Live-verify kiya real HTTP endpoint se: non-food screenshot → 422 sahi
message ke sath; haleem (real food, out-of-scope) → still 200 (Tier 1
sahi se sirf "no food" case pe trigger hota hai, real-food-wrong-dish
case ko through jaane deta hai, jo Tier 2 ka scope hai).

**Tier 2 — "Food hai, lekin supported 10 mein se nahi" — UNSOLVED, user
se decision chahiye.** Confidence/margin dono proven-unreliable hain is
ke liye (upar dekho). Reliable fix ke liye **training data/embeddings
is repo mein available nahi** (koi training notebook/dataset checked-in
nahi hai — models kahin aur train hue thay) — isliye embedding-distance
/Mahalanobis-style OOD detection is session mein feasible nahi tha.
Asal/correct fix: classifier ko ek 11th **"other"** class ke sath
retrain/fine-tune karna, negative examples use karke (yehi haleem/
laddu/rasgulla/pulao photos jo already `test-image/` mein hain, exactly
is purpose ke liye acha starting set hain) — lekin yeh naya training
data, training pipeline (jo is repo mein nahi hai), retraining time, aur
re-evaluation maangta hai — is session ka scope nahi, **user se explicit
go-ahead chahiye** agar yeh pursue karna ho (data-collection + retrain +
re-evaluate, alag task).

**Filhal ka safety net**: `ConfirmLogScreen`'s existing "Not right?
Change dish" manual-correction picker (pichle "Confirm & Log Screen"
task se) hi Tier-2-miss ka real fallback hai — user result dekh kar
khud correct kar sakta hai. `minConfidenceForResult` (40%) unchanged
chhoda — genuinely-low-confidence cases (chahe rare hon) ke liye abhi
bhi kaam ka hai, sirf iske "OOD-detection" wale intended-use ko yahan
explicitly disprove kiya gaya hai data se.

**Tests**: `analyzing_screen_test.dart` mein naya 422/"no food" test
(8 tests total ab is file mein). Poori suite (297 tests) pass,
`flutter analyze` clean.

## Over-Goal Visual Warnings + Reminder Delete

**Add ho gaya (2026-08-21).** User ne live Android build test karte waqt
teen UX gaps flag kiye:

- Home ka `CalorieRing` negative "Remaining" (e.g. "-228") dikhata tha
  jab consumed calorieGoal se zyada ho jaye — confusing/alarming.
  **Fix**: ab `"228 kcal Over"` red text mein dikhta hai, ring bhi red ho
  jata hai (`calorie_ring.dart`).
- Koi over-limit visual signal nahi tha per-meal-card ya poori-day-total
  level pe. **Fix**: `MealCard` (meal_card.dart) ab red border + red
  kcal-number dikhata hai jab us meal-type ka `loggedKcal` apne
  `recommendedKcal` se zyada ho; Home Dashboard (home_screen.dart) mein
  naya warning banner ("You've exceeded today's calorie goal by X kcal")
  jab `caloriesConsumed > calorieGoal`.
- Reminders screen mein sirf enable/disable tha, delete ka koi tareeqa
  nahi. **Fix**: swipe-to-delete (`Dismissible`, confirm-dialog, red
  delete-background) + naya `ProfileProvider.removeReminder(id)`.

## History Screen Real Backend Se Connect

**Add ho gaya (2026-08-21).** History screen (Weekly Progress chart,
Recent Logs, Nutrient Insight) pehle 100% static/dummy thi
(`HistoryData.dummy()`) — kabhi real logged meals se wire nahi hui thi
(CLAUDE.md mein already flagged tha).

**Backend — naya endpoint, `GET /api/meals` extend nahi kiya:**
`GET /api/meals/history?days=7` (naya, `backend/controllers/
mealController.js`'s `getMealsHistory`) — flat list of every meal
logged in the last N PKT calendar days (default 7, oldest-first), same
clean response shape (`toResponse()`) jo `GET /api/meals` already use
karta hai, bas no `totals` (History khud per-day group/sum karta hai
client-side, Home ke `aggregateMealCards()` jaisa hi pattern). `days`
query-param validated 1-31 (`express-validator`). Naya `pktLastNDaysRange(days)`
helper (`backend/utils/pktDate.js`) — existing `pktDayRange()` ka
multi-day extension, same PKT-fixed-offset logic reuse karta hai. Route
`/history` explicitly `/`-route se pehle register kiya (Express order-
matching safety, though no real collision risk existed).

**Frontend — koi naya provider-shape nahi, existing pattern reuse kiya:**
- `MealService.getMealsHistory({token, days})` naya method
  (`meal_service.dart`) — `MealLogEntry.loggedAt` parsing ab `.toUtc()`
  rakhta hai (`.toLocal()` ki jagah) kyunke History PKT calendar-days
  mein group karta hai, jo device ke local-timezone se independent,
  fixed UTC+5 offset maangta hai.
- Naya `lib/utils/pkt_date.dart` — Dart-side mirror of
  `backend/utils/pktDate.js` (fixed UTC+5, no DST). `pktDayKey()`,
  `pktDayLabel()` (M/T/W...), `pktFullDateLabel()` ("Monday, May 15"),
  `todayPktDayKey()`.
- Naya `lib/utils/history_aggregation.dart`'s `buildHistoryData()` — pure
  function, `meal_aggregation.dart`'s `aggregateMealCards()` jaisa
  design: flat `MealLogEntry` list + real calorie/macro goals leta hai,
  `HistoryData` banata hai (per-day chart entries, per-meal Recent Logs
  entries, weekly average). **Streak logic**: ek din "healthy streak" mein
  tabhi count hota hai jab us din **kam-az-kam ek meal logged ho AND**
  goal exceed na hua ho — zero-meal (nothing-logged) din streak ko break
  karte hain, extend nahi (warna nahi-track-kiya-din bhi "healthy" count
  ho jata, misleading). `_minStreakDays = 3` (dummy data ke "4 days"
  jaisa hi threshold).
- **`LogEntry` model mein naya required `dishName` field add hua** —
  pehle Recent Logs per-DAY summary tha ("Monday, May 15" / "1800 kcal"),
  ab **per-MEAL** hai (task-spec ne explicitly "dish-naam, date,
  calories, status" manga tha). `LogEntryCard` (widget) ab dishName
  primary bold text, dateLabel secondary muted text, statusText teesri
  line.
- `HistoryData.dummy()` **poori tarah hata diya** — naya
  `HistoryData.empty()` sirf ek loading-state placeholder hai (zero
  values, kabhi actually render nahi hota kyunke HistoryScreen apna
  loading-spinner state pehle dikhata hai).
- `HistoryProvider` ab bhi passive data-holder hai (`setData()`, naya
  `reset()` account-deletion ke liye — `DashboardProvider.reset()` jaisa
  pattern, `profile_screen.dart`'s delete-account flow mein wire kiya) —
  loading/error state `HistoryScreen` khud rakhta hai (`_isLoading`/
  `_errorMessage`), Home Dashboard jaisa established pattern.
- `HistoryScreen` `StatelessWidget` se `StatefulWidget` ban gaya —
  `initState` mein `GET /api/meals/history` call karta hai, `RouteAware`/
  `routeObserver` se refetch karta hai jab koi pushed route (Log ->
  Analyzing -> Confirm & Log) pop ho kar History pe wapis aaye (Home ke
  `didPopNext` pattern ka hi reuse). Real calorie/macro goals **re-fetch
  nahi karta** — seedha `DashboardProvider.data` se read karta hai (jo
  Home load karte waqt already populate ho chuka hota hai app-flow mein).
- **Nutrient Insight** (`utils/nutrient_insight.dart`) — koi code change
  nahi lagi, kyunke woh already `days: List<DailyCalorieEntry>` lene wala
  pure function tha; ab `data.days` real `buildHistoryData()` se aata hai
  to insight automatically real data pe calculate hoti hai.

**DI-chain gap mila aur fix kiya (History ke eager-fetch ki wajah se):**
History ab `initState` mein network call karta hai (Home jaisa), jo turant
ek naya issue expose kar gaya — History **7 alag screens se push hoti
hai** (Home, Profile, Reminders, NutriBot, Account & Security, Change
Email, Stats Edit), aur pehle sirf Home ke paas hi `mealService`/
`tokenStorage` injectable params thay. Widget-tests mein jo bhi path se
History reach hoti (e.g. Home → NutriBot → History), default real
`SecureTokenStorage()`/`MealService()` platform-channel/network call try
karte, jo `flutter test` mein hang ho kar `pumpAndSettle timed out`
deta (17 tests fail hue is wajah se). **Fix**: `mealService`/
`tokenStorage` optional constructor params ab in saari 7+ screens
(HistoryScreen khud, aur unke connected saare NutriBot/Profile/Reminders/
AccountSecurity/ChangeEmail/StatsEdit pushes) mein forward hote hain —
same DI-chain convention jo pehle sirf Home/Setup ke liye establish
hui thi (dekho "User Setup + Home Dashboard Real Backend Se Connect"
section), ab poori bottom-nav graph mein consistently lagi hai.

**Tests**: Backend `tests/meals.routes.test.js` mein naya `GET /api/meals/history`
describe-block (5 tests — default 7-day window oldest-first, custom
`?days=`, ownership isolation, out-of-range `?days=` 400, no-token 401;
poori suite 50/50 pass). Frontend `test/history_screen_test.dart`
poori tarah rewrite hui (dummy-data assertions se real-`fakeMealService`-
driven assertions) — loading spinner, weekly-average calculation, per-
meal Recent-Logs (dish/date/kcal/status), filter, empty-week, Nutrient
Insight, missing-token/backend-error+Retry, nav. Poori frontend suite
(300 tests) pass, `flutter analyze` clean.

## Confirm & Log — Low-Confidence Warning

**Add ho gaya (2026-08-21).** Confirm & Log screen pe dish-name ke neeche,
agar classifier ka confidence `lowConfidenceThreshold` (75%) se kam ho —
lekin `minConfidenceForResult` (40%) ka gate already paar kar chuka ho,
warna woh analyzing-screen pe hi reject ho jata — ek subtle warning-banner
dikhta hai: "Yeh prediction kam-confident hai — agar dish galat lage to
'Edit' button se sahi dish select kar lein." (`AppColors.warning`-tinted,
info-icon, existing pencil/Edit dish-correction feature ki taraf point
karta hai). **Purely UI hai** — ml_service mein koi change nahi, sirf
`AnalysisResult.confidence` (jo `/analyze` response mein already tha)
check hota hai frontend pe.

Banner sirf `!_isManuallyCorrected` hone par dikhta hai — user ne khud
dish correct kar di ho (`_pickDish` se), to purani confidence ab
irrelevant hai (jaisa "Manually selected" badge bhi isi wajah se
confidence % ki jagah dikhta hai), isliye warning bhi automatically hat
jati hai.

Naya `lowConfidenceThreshold = 75.0` const (`analysis_result.dart`,
`minConfidenceForResult` ke sath) — same "pending-tuning caveat" jo
project ke baaki heuristic thresholds ka hai.

`test/confirm_log_screen_test.dart` mein 3 naye tests — high-confidence
result pe hidden, low-confidence (55%) result pe dikhta hai, aur manual
dish-correction ke baad hat jata hai.

## Profile Photo, Dark Theme, Change Email/Password Backend, History Per-Day Status Fix

**Add ho gaya (2026-08-22).** Char alag-alag fixes, ek session mein.

**1. Profile photo upload — local-state only, koi backend/Cloudinary
storage nahi.** Profile screen ke camera-badge (`profile_screen.dart`,
photo ke upar chhota camera-icon) pehle sirf "coming soon" snackbar
dikhata tha. Ab tap karne par ek bottom sheet khulta hai ("Take Photo"
"/" "Choose from Gallery") — `image_picker` package use kiya (already
dependency thi, camera/log flow `log_screen.dart` mein already isi
tarah use ho rahi thi). Picked image `ProfileProvider._photoBytes`
(`Uint8List?`) mein store hoti hai — purely local in-memory state,
`setProfilePhoto()`/`clearProfilePhoto()` methods (naye). Avatar
(`CircleAvatar` + `MemoryImage`) ab initials ki jagah dikhta hai jab
photo set ho. **Koi backend upload nahi** — Cloudinary abhi bhi
unconfirmed hai (CLAUDE.md mein already flagged), isliye yeh
intentionally app-restart survive nahi karta (`ProfileProvider.reset()`
bhi ise clear karta hai, account-deletion pe).

**2. Dark/Light theme — functional, lekin poori app theme-aware nahi
hai (gap flagged).** `theme/app_theme.dart` mein naya `AppTheme.dark`
(dark `ColorScheme`, dark `AppBarTheme`) — `theme/app_colors.dart` mein
naye dark-palette constants (`darkBackground`/`darkSurface`/
`darkTextPrimary`/`darkTextSecondary`/`darkBorder`). `main.dart`'s
`MaterialApp` ab `darkTheme: AppTheme.dark` aur
`themeMode: profile.darkTheme ? ThemeMode.dark : ThemeMode.light` pass
karta hai (`Consumer<ProfileProvider>` se wrapped, taake toggle flip
hote hi rebuild ho). Naya `shared_preferences` dependency (pubspec.yaml)
— `ProfileProvider.setDarkTheme()` ab fire-and-forget persist karta hai
(`nutrix_dark_theme` key), aur `loadPersistedTheme()` app-start pe
(`main.dart`'s `ProfileProvider()..loadPersistedTheme()`) restore karta
hai, taake choice app-restart survive kare.

**Flagged gap — DECISION**: is task ka scope `ThemeData`-level
infrastructure tha (Scaffold/AppBar/button/input theming via
`Theme.of(context)`/`colorScheme`), lekin **codebase ki har screen
apne colors `AppColors.background`/`AppColors.textPrimary` waghera se
directly hardcode karti hai** (`Theme.of(context)` use nahi karti) —
yeh established pattern hai poore project mein (dekho har screen ka
`AppColors.` import). Iska matlab: toggle flip karne par `ThemeMode`
genuinely badalta hai aur `MaterialApp`-level widgets (default
`Scaffold` background jahan explicitly override na ho, system dialogs,
`Switch`/`ElevatedButton` ka theme-driven styling) dark ho jate hain,
lekin per-screen hardcoded `AppColors.background`/`.surface`/
`.textPrimary` references retint nahi hote — poori app visually dark
nahi dikhti abhi. Har screen ko `Theme.of(context)`-driven banana ek
bara retrofit hai (dozens of files), is session ka scope nahi tha —
**future kaam ke liye flag kiya hua hai**. Infrastructure (dark
`ThemeData`, persistence, provider-wiring) poori tarah ready hai, agli
step sirf per-screen color-references ko theme-aware banana hai.

**3. Change Email / Change Password — real backend se connect.**
Verify kiya (assume nahi) — `backend/routes/userRoutes.js` mein pehle
sirf `/me` (GET/DELETE) aur `/setup` (PUT) thay, email/password-change
ke liye kuch nahi tha.

Backend (`backend/controllers/userController.js`):
- `PUT /api/users/email` (`changeEmail`) — `{currentPassword, newEmail}`
  body, `bcrypt.compare` se current password verify, naya email kisi
  aur account ka nahi (409 agar taken), success par `getMe`/`updateSetup`
  jaisa clean `user` shape return karta hai. Google-only account
  (`!user.password`) ko `authController.login()`'s guard jaisa hi 400
  deta hai (bcrypt.compare kabhi `undefined` nahi dekhta).
- `PUT /api/users/password` (`changePassword`) — same current-password
  verify, `bcrypt.hash` (12 rounds, signup/reset-password jaisa
  `SALT_ROUNDS`) naya password, save. Success message hi return hota
  hai (koi user object nahi — email ki tarah kuch change-visible nahi
  hai client ko dikhane ko).
- `userRoutes.js`: dono routes `protect` middleware ke peeche,
  express-validator (`newEmail` valid-email + normalize, `newPassword`
  min-8 — signup/reset-password ke `isLength({min: 8})` se consistent
  rakha, purane `min: 6` draft ko upgrade kiya).

Frontend:
- `UserService.changeEmail()`/`.changePassword()` naye methods — same
  injectable/`AuthException`-with-`statusCode` pattern jo `getMe`/
  `updateSetup`/`deleteAccount` already follow karte hain.
- **`ChangeEmailScreen` rewrite** — purana `provider.updateEmail()` +
  hardcoded "Backend integration comes in Phase 4" snackbar hata diya.
  Ab real `UserService.changeEmail()` call karta hai (loading spinner
  `LoadingButtonChild`, error `AuthErrorBanner` — `forgot_password_
  screen.dart`/`stats_edit_screen.dart` jaisa established pattern),
  success par backend-returned email se `ProfileProvider.updateEmail()`
  update karta hai, phir pop.
- **`ChangePasswordScreen` — naya screen** (task-spec ne explicitly
  poocha tha "search karo, likely Account & Security ke neeche" — verify
  kiya, `account_security_screen.dart`'s "Change Password" row pehle sirf
  `_comingSoon()` call karta tha, koi dedicated screen exist nahi karta
  thi). `ChangeEmailScreen` jaisa hi structure/pattern — current/new/
  confirm-password fields, client-side min-8 + match validation, phir
  `UserService.changePassword()`.
- **DI-chain**: `userService` naya optional param `AccountSecurityScreen`
  mein add hua (pehle sirf `mealService`/`tokenStorage` thay), `Change
  Email`/`Change Password` dono navigations ko forward karta hai;
  `ProfileScreen` bhi apna `userService` (already tha, Delete-Account ke
  liye) ab `AccountSecurityScreen` ko forward karta hai — established
  DI-forwarding convention (dekho "History Screen Real Backend Se
  Connect" section) ka hi extension.

**4. History screen "Limit Exceeded" per-day status bug — INVESTIGATED,
bug not found (already correct).** Task-brief ne flag kiya tha ke
`history_aggregation.dart`'s `buildHistoryData()` shaayad per-meal
status ko us meal ki apni calories vs goal se compute kar raha hoga,
day-total ki bajaye. Code carefully trace kiya: `_dailyEntryFor()`
har din ke saare meals ki calories **sum** kar ke `exceededGoal` decide
karta hai (day-level), aur `_logEntryFor()` per-meal `LogEntry` banate
waqt apna `exceeded` flag **`dailyEntryByDay[day]?.exceededGoal`** se
leta hai — meal ki apni individual `calories` field is decision mein
kahin use nahi hoti. Matlab yeh already sahi implemented hai: agar ek
din do meals hain (600+600=1200, goal 1000), dono ko "Limit Exceeded"
milta hai chahe koi bhi individual meal akela 1000 se kam ho — exactly
jo spec maang rahi thi.

Koi code-change nahi kiya (kyunke koi bug nahi mila) — is claim ko lock
karne ke liye naya `test/history_aggregation_test.dart` add kiya (2
tests): ek jo exactly upar wala 600+600 scenario check karta hai (dono
meals "Limit Exceeded", per-meal calories khud goal se kam hone ke
bawajood), aur ek jo confirm karta hai ke ek din ka "over" status
doosre din ke meals ko affect nahi karta (per-day isolation).

**Tests**: Backend `backend/tests/user.routes.test.js` (naya, 11 tests)
— changeEmail/changePassword dono ke success, wrong-password (401),
duplicate-email (409), validation-failure (400), Google-only-account
(400), no-token (401) paths. Poori backend suite (3 suites, 61 tests)
pass. Frontend: `profile_screen_test.dart`/`account_security_screen_
test.dart`/`change_email_screen_test.dart` update hue (purane
"coming soon" assertions real-behavior assertions se replace kiye —
photo-picker sheet, Change Password navigation, real changeEmail
success/error paths via naya `fake_user_service.dart` URL-path routing).
Naya `history_aggregation_test.dart`. Poori frontend suite (308 tests)
pass, `flutter analyze` clean.

## Onboarding Overflow Fix, Real Dark-Theme Retint, Success-Feedback Banners, Top-Corner Avatar Photo, 2FA/Biometrics Removal

**Add ho gaya (2026-08-22).** Live Android-emulator testing mein user ne 6
gaps flag kiye is session ke pichle kaam (photo-upload/dark-theme/change-
email-password/history-bug) ke baad:

1. **CRITICAL BUG — onboarding RenderFlex overflow, FIXED.**
   `onboarding_screen.dart`'s header `Row` ('NutriX' logo + 'Skip' button)
   37px overflow kar raha tha (bare `Text('NutriX', style:
   AppTextStyles.logo)` — fixed-width text, koi shrink-mechanism nahi).
   Fix: `Text` ko `Flexible` mein wrap kiya + `overflow: TextOverflow.
   ellipsis` — ab constrained-width mein bhi crash/overflow nahi hota.

2. **Dark-theme — GENUINELY dark ab, pehle sirf `ThemeData`-level tha.**
   Pichle pass mein `AppTheme.dark` bana tha (dark `ColorScheme`), lekin
   CLAUDE.md mein hi flag kiya gaya tha ke "most screens still hardcode
   `AppColors.*` directly" — matlab Scaffold/Card backgrounds har jagah
   light-hardcoded reh gaye thay, toggle sirf switch-track jaisi chhoti
   cheezon pe asar dalta tha. **Fix**: `app_colors.dart` mein naya
   brightness-aware helper-set add hua — `AppColors.scaffoldBg(context)`/
   `surfaceOf(context)`/`cardOf(context)`/`textPrimaryOf(context)`/
   `textSecondaryOf(context)`/`textMutedOf(context)`/`borderOf(context)`
   (`Theme.of(context).brightness` check karte hain, dark-mode mein naye
   `darkCard`/`darkTextMuted` constants bhi add hue). Purane light-only
   `AppColors.background`/`.textPrimary` waghera constants **hataye nahi
   gaye** (backward-compat ke liye, aur kuch jagah genuinely brightness-
   independent hain — jaise brand-colored buttons) — sirf structural
   surface/text colors ko naye `*Of(context)` calls se replace kiya gaya.

   **Scope**: Sab primary-visible screens retint hui — Onboarding, Login,
   Signup, Forgot Password, User Setup, Splash, Confirm & Log, Home
   Dashboard, History, Profile (+ uske cards/dividers/buttons), Change
   Email, Change Password. Baaki screens (Reminders, Stats Edit, NutriBot
   UI-shell, waghera) is pass mein touch nahi hui — unke Scaffold apne-
   aap `ThemeData.scaffoldBackgroundColor` se dark ho jate hain (koi
   explicit override nahi tha unme), lekin unke andar ke Card/Container
   colors abhi bhi light-hardcoded hain agar koi hon — **flagged gap**
   agar future mein poori-app 100% consistent dark chahiye ho.

3. **Change-Password success-feedback — noticeable ban gaya.** Pehle
   default plain-text `SnackBar` thi, jo `Navigator.pop()` ke turant baad
   aati thi — practically invisible (screen hi badal jati thi). Ab: green
   (`0xFF16A34A`) floating `SnackBar`, check-circle icon + bold "Password
   updated successfully" text, rounded shape, aur `pop()` se pehle 900ms
   ka chhota delay (`Future.delayed`) taake user isay dekh sake screen
   badalne se pehle.

4. **Change-Email success-feedback — same treatment.** Identical green
   floating-SnackBar pattern ("Email updated successfully"), same 900ms
   pre-pop delay.

5. **Profile-photo — top-right corner avatar bug, FIXED.** Root cause:
   `profile_screen.dart`'s header `Row` mein top-right `InitialsAvatar
   (name: profile.name)` call **`photoBytes` parameter pass hi nahi karta
   tha** — sirf bade center-avatar (`CircleAvatar` + `MemoryImage`) photo
   update reflect karta tha, top-corner wala hamesha initials-only rehta.
   Fix: `InitialsAvatar(name: profile.name, photoBytes: provider.
   photoBytes)` — ab dono jagah (top-corner + center) same selected-photo
   dikhti hai, `ProfileProvider._photoBytes` se hi dono source hote hain.

6. **Two-Factor Authentication / Face ID-Biometrics — poori tarah
   removed.** Sirf UI row nahi hataya — poora dead-code-chain hataya:
   `account_security_screen.dart`'s do `SettingsRow`s (Switch-toggles),
   `UserProfile` model ke `twoFactorEnabled`/`biometricsEnabled` fields
   (constructor, `copyWith`, `.dummy()` factory), aur `ProfileProvider`'s
   `setTwoFactorEnabled`/`setBiometricsEnabled` methods — sab hata diye.
   Yeh kabhi bhi backend-backed nahi thay (pure dummy-state UI toggles),
   ab bilkul exist nahi karte. Grep se confirm kiya koi aur reference
   nahi bacha.

**Tests**: `account_security_screen_test.dart`, `profile_screen_test.dart`,
aur `bottom_nav_navigation_test.dart` mein 2FA/Biometrics assertions
hata kar 'Change Password' jaisi neutral assertions se replace kiye.
Poori frontend suite chalai — **306/309 pass**; baaki 3 (`history_screen_
test.dart`'s "Weekly Average"/"Gulab Jamun"/"Within target range"
assertions) **pre-existing date-dependent flake nikle** — unmodified
`master` pe bhi identically fail hote hain (`git stash` se verify kiya),
is session ke kisi change se unka koi taluq nahi — is task ka scope nahi
tha inhe fix karna. `flutter analyze` clean.

## Chrome/Web — Analyzing-Screen Error-Card "Retry" Button Crash

**Bug fix (2026-08-22).** Live Chrome-web testing (emulator is session mein
baar-baar instable ho raha tha, isliye `flutter run -d chrome` pe shift
hue) mein ek real crash mila jab analyze-fail hone par error-card ka
"Retry" button render hota — `BoxConstraints forces an infinite width`
assertion, poori screen render-crash ho jati (mouse-tracker/hit-test
cascading exceptions bhi saath aate, jaisa CLAUDE.md ke onboarding-
overflow bug mein pehle bhi dekha gaya tha).

**Root cause**: `AppTheme`'s app-wide `ElevatedButtonThemeData` har
`ElevatedButton` ke liye `minimumSize: Size.fromHeight(52)` set karta hai
(full-width primary-action buttons — Login/Signup/Confirm&Log waghera —
ke liye design kiya gaya tha). `Size.fromHeight(52)` implicitly
**infinite minimum-width** maangta hai. `analyzing_screen.dart`'s
`_AnalysisErrorCard` mein yeh "Retry" button ek **`Row`** ke andar
"Back" button ke sath side-by-side tha — `Row` apne non-`Expanded`
children ko unbounded max-width deta hai, jo is infinite-minimum-width
requirement se directly clash karta hai → layout-crash. (Column-based
single-button error-states — Home Dashboard/History screen ke apne
"Retry" buttons — is bug se safe hain, kyunke Column apne children ko
bounded/finite width deta hai; sirf Row-mein-side-by-side wala case
affected tha.)

**Fix**: `ElevatedButton(onPressed: onRetry, ...)` ko explicit
`style: ElevatedButton.styleFrom(minimumSize: const Size(64, 44))` diya
gaya — ab yeh app-wide theme ka infinite-width default inherit nahi
karta, sirf is ek button ke liye finite override hai. Poori codebase
grep ki — koi aur jagah `ElevatedButton` `Row` ke andar side-by-side
nahi tha (sab ya to Column-based single-button hain, ya already full-
width standalone), isliye yeh isolated fix hi kaafi tha.

`flutter analyze` clean, `analyzing_screen_test.dart` (8 tests) pass.
**Note**: yeh specifically ek Flutter-web layout-constraint quirk hai
(Chrome pe reproduce hui) — widget-tests (jo default test-renderer pe
chalte hain, web-renderer pe nahi) is bug ko catch nahi kar paye, isliye
yeh sirf live Chrome-testing se hi mila.

## Dark-Theme Color-Scheme Revamp + Privacy & Data / Legal Additions

**Add ho gaya (2026-08-22).** User ne pehle-wala dark-theme pass dekh kar
kaha "achi nahi lagi" — feedback tha ke color-scheme improve karni hai.
User se explicitly poocha gaya (mood-preference): **"rich charcoal + warm
green accent"** choose kiya gaya (baaki options thay: true-black OLED-
style, navy-tinted).

**Dark palette revise hui** (`app_colors.dart`):
- `darkBackground` `#121417` → `#15171A` (warmer charcoal, flat-black
  jaisa nahi).
- `darkCard` `#23262B` → `#22262B` (minor), naya `darkCardElevated`
  (`#2A2F35`) add hua — dialogs/bottom-sheets (cards-on-cards) ke liye,
  taake unka depth `darkCard` se bhi zyada distinct ho.
- **Naya `primaryOnDark` (`#34C685`)** — light-mode ka brand green
  (`#12805C`) dark backgrounds pe muddy/dull dikhta hai, isliye dark-mode
  mein ek brighter accent-green use hota hai. Naya `AppColors.accentOf
  (context)` helper (`primaryOnDark` dark mein, `primary` light mein) —
  jahan bhi "accent color" chahiye ho (switches, selected-chips, icons)
  wahan ab yehi call hota hai, plain `AppColors.primary` nahi.
- `darkTextSecondary`/`darkTextMuted` thodi brighten hui (`#9CA3AF`→
  `#A8AFB8`, naya muted `#767E88`) — behtar readability contrast ke liye
  warm background ke against.

**`AppTheme.dark` ab in-depth theme hai**, sirf `ColorScheme.fromSeed`
nahi:
- `colorScheme` seed ab `primaryOnDark` se (pehle plain `primary` se —
  Switch/Slider/etc jaise Material-default-driven widgets bhi ab
  brighter accent use karte hain).
- `cardColor`/`dividerColor` explicitly set hue.
- Naya `dialogTheme`/`bottomSheetTheme` (`darkCardElevated` background) —
  bottom-sheets (Reminders' "Add Reminder", Confirm & Log's dish-picker,
  History's filter-sheet, waghera) ab genuinely dark render hote hain,
  pehle white/light hi rehte thay kyunke `BottomSheetThemeData` set hi
  nahi tha.
- Naya `switchTheme` — selected-Switch ab `primaryOnDark` use karta hai
  automatically, isliye har `Switch` widget se manual `activeTrackColor:
  AppColors.primary` hata diya gaya (Profile's Theme-toggle, Reminders'
  per-reminder toggle) — theme-level default hi ab sahi color deta hai,
  duplicate/inconsistent per-widget overrides hatane ka side-benefit
  bhi mila.
- `ElevatedButton`'s dark-mode `foregroundColor` bhi adjust hui
  (`#0B1210`, dark text) kyunke brighter `primaryOnDark` background pe
  plain white text ka contrast kam tha.

**`SettingsRow` widget (shared — Profile/Account & Security/Reminders
sab isay use karte hain) ab fully theme-aware hai** — `iconBackgroundColor`/
`iconColor`/`titleColor` params pehle non-null light-hardcoded defaults
thay, ab `Color?` (nullable) hain aur `build()` ke andar resolve hote
hain (`isDark` check se `darkCardElevated`/`accentOf(context)`/
`textPrimaryOf(context)` ki taraf fallback). Explicit-color call-sites
(jaise Delete-Account row ka `AppColors.error`) unaffected hain — sirf
default-color wale rows (jo pehle hardcoded light the) ab dark mein sahi
dikhte hain. `SettingsChevron` bhi isi tarah `textMutedOf(context)` use
karta hai ab.

**`reminders_screen.dart` bhi retint hui** (Scaffold bg, header, section-
labels, per-reminder card, meal-type-chips ka selected/unselected state,
Add-Reminder bottom-sheet ke labels/time-picker-tile) — pichle dark-theme
pass mein yeh screen touch nahi hui thi.

**Profile → Account & Security mein 2 naye additions** (user ne khud
"Privacy & data controls" aur "Terms and Conditions" maange thay is
session ke ek pehle AskUserQuestion mein):

1. **"PRIVACY & DATA" section** (naya, "DATA" section ka rename +
   extend) — naya **"Clear Cached Data"** row sabse pehle. **Genuinely
   functional hai** (dummy-snackbar nahi) — `PaintingBinding.instance.
   imageCache.clear()` + `.clearLiveImages()` call karta hai (Flutter ka
   apna in-memory image-cache), phir confirmation SnackBar. "Export
   Personal Data"/"Delete Account" (already the) unchanged rahe.

2. **Naya "LEGAL" section** — "Terms & Conditions" aur "Privacy Policy"
   rows, dono ek shared naye `lib/screens/legal_document_screen.dart`
   (`LegalDocumentScreen`, `title`/`body` params — do alag-alag near-
   identical screens banane ki bajaye ek generic reader) pe navigate
   karte hain. **Content placeholder hai** — `termsAndConditionsText`/
   `privacyPolicyText` consts (same file) mein likha hua reasonable-
   sounding legal-copy hai jo app ke actual data-practices (health-
   profile/meal-logs/photos/Google-signin/bcrypt-hashing/export-delete)
   ko accurately describe karta hai, lekin **koi legal-counsel-reviewed
   text nahi hai** — production release se pehle real legal-team se
   review/replace karwana zaroori hai, yeh explicitly flag kiya gaya hai
   file ke apne comment mein bhi.

**User ne khud kaha "aur bhi cheezain dalni jiska ideas tum doga"** —
baaki 3 options jo pehle diye gaye thay (Units & Language preference,
granular Notification-preferences, Help & Support section) abhi
implement nahi hue, sirf discuss hue — future kaam ke liye open hain,
user decide karega kab pursue karna hai.

**Tests**: Poori frontend suite (309 tests) chalai — **306 pass**, baaki
3 wahi pre-existing `history_screen_test.dart` date-dependent flake hain
jo pichle section mein already documented/verified hain (is session ke
kisi change se unrelated). `flutter analyze` clean.

## Dark-Theme Sweep Round 2 + Photo-Everywhere + Terms on Profile

**Add ho gaya (2026-08-22, same session ka follow-up).** Pichle dark-
theme pass ke baad user ne live-testing mein 3 gaps aur flag kiye:
"white cards nahi hone chahiye dark theme mein", "black font bhi nahi
hona chahiye", aur "profile-photo har page ke top-corner-gole mein bhi
dikhni chahiye (jahan set hai)".

**Root cause**: pichla pass sirf kuch high-traffic screens (Home,
History, Profile, Confirm&Log, auth-forms ke Scaffold-level) tak
mehdood tha — poori app mein `AppColors.background`/`.textPrimary`
waghera light-hardcoded constants abhi bhi bohot jagah reh gaye thay,
khaas kar **shared widgets** (jo har screen pe render hote hain) mein.

**Comprehensive sweep ki gayi** — codebase-wide grep se saari baaki
non-adaptive color-usages dhoondh kar `*Of(context)`/`accentOf(context)`
helpers se replace kiya:

- **`app_bottom_nav.dart`** — poori app mein har screen ke neeche
  dikhne wali bottom-nav-bar khud white thi (`color: AppColors.
  background`) — yehi sabse zyada-visible "white card in dark theme"
  complaint ka root tha. Ab `cardOf(context)`, selected/unselected icon-
  color bhi `accentOf`/`textMutedOf`.
- **`app_text_field.dart`** (har form ka shared input-widget — Signup/
  Login/Setup/Change-Email/Change-Password sab isay use karte hain) —
  label/input-text/hint/focused-border sab ab theme-aware. Fill-color
  dark mein `darkCardElevated` (surface se zyada distinct, "raised"
  field jaisa dikhta hai).
- **`meal_card.dart`** (Home Dashboard ke per-meal cards),
  **`log_entry_card.dart`**/**`weekly_progress_chart.dart`** (History),
  **`calorie_ring.dart`**/**`macro_progress_bar.dart`** (Home) — sab
  retint hue.
- **`settings_row.dart`** (Profile/Account&Security/Reminders ka shared
  row-widget) — default icon/title colors ab nullable + context-resolved.
- **`selection_card.dart`** (User Setup ki Gender/Goal/Activity-Level
  cards), **`setup_progress_header.dart`**, **`social_auth_row.dart`**
  (Google-button + OR-divider) — retint hue.
- Baaki screens jo pehle miss hui thin: `stats_edit_screen.dart`,
  `confirm_log_screen.dart`, `nutribot_screen.dart` (chat-bubbles bhi),
  `user_setup_screen.dart`'s section-labels/unit-toggle, `signup_screen.
  dart`'s form-card.

**Photo-everywhere fix** — root cause: `InitialsAvatar` widget khud
sahi tha (`photoBytes` param already support karta tha, Profile screen
ke sirf 2 avatars [top-corner + center] isay use kar rahe thay), lekin
**5 aur jagah** top-corner avatar ya to `InitialsAvatar(name: ...)`
bina `photoBytes` ke call ho raha tha, ya seedha `CircleAvatar` +
initial-letter hardcoded tha (InitialsAvatar bypass kar ke) — Home,
History, Account & Security (`CircleAvatar` → `InitialsAvatar` convert
kiya), NutriBot, Reminders. Sab ab `photoBytes:` pass karte hain
(`ProfileProvider.photoBytes` se) — jahan bhi photo set ho, sab 6 jagah
(Profile ke 2 + yeh 5) consistently dikhti hai ab.

**Profile page pe "Terms & Conditions" bhi add hui** — pehle sirf
Account & Security mein thi. Ab "PREFERENCES & ACCOUNT" section mein
"About NutriX" se pehle ek naya row hai, wahi shared
`LegalDocumentScreen` pe navigate karta hai (duplicate content nahi,
sirf ek aur entry-point).

**Tests**: 3 test files (`account_security_screen_test.dart`,
`home_screen_test.dart`, `history_screen_test.dart`) mein top-bar-avatar
finder `find.byType(CircleAvatar)` → `find.byType(InitialsAvatar)`
update kiya (Account & Security ka avatar ab `InitialsAvatar` hai, purana
`CircleAvatar` nahi). Poori suite (309 tests) — **306 pass**, baaki 3
wahi pehle se documented `history_screen_test.dart` date-flake hain.
`flutter analyze` clean.

**Gap jo abhi bhi bacha hai (flagged, not fixed)**: `selection_card.dart`
ke jaise kuch bohot chhote/decorative accents (e.g. text-field ke
visibility-eye-icon, Signup/Login/Forgot-Password mein) abhi bhi
`AppColors.textMuted` (light-only) use karte hain — inka contrast dark
mode mein thora kam hai lekin unreadable nahi (mid-gray hai), isliye
low-priority chhoda gaya time-budget ke andar.

## 11-Class Retrained Classifier + Out-of-Scope `other` Handling

> **⚠️ SUPERSEDED (2026-12-12).** Yeh 11-class model ab 47-class model se replace ho
> chuka hai (purani file backup ke tor par `models/` mein rakhi hai). `LOW_CONFIDENCE_THRESHOLD
> = 0.65` bhi hat gaya. Current behaviour ke liye "47-Class Classifier + U-Net v2 +
> Photo-Suggests-User-Confirms Portions" section dekho. Neeche ke numbers history/report ke
> liye rakhe hain.

**Add ho gaya (2026-09-03.)** Classification model purane 10-class se naye
**retrained 11-class** model se replace ho gaya — 10 original dishes +
ek **`other`** catch-all class jo out-of-scope food (haleem, pulao,
laddu, rasgulla, sooji-halwa waghera — jo supported 10 mein nahi) ke liye
retrain hui hai. Yeh "Out-of-Scope-Dish Misclassification" section ke
**Tier 2** ("food hai lekin supported nahi") ka asal fix hai, jo pehle
UNSOLVED tha (confidence/margin heuristics proven-unreliable the) —
retrain hi sahi rasta tha, ab ho gaya.

**Naya model**: `ml_service/models/Nutrix_EfficientNetB0_final.pth`.
Checkpoint-format purane model se **DIFFERENT** hai — bare state_dict nahi,
ek **dict**: `{"model_state_dict", "class_names", "num_classes":11,
"image_size":224, "test_accuracy":0.9012, ...}`. Test accuracy **90.12%**
(purani 94.86% se thodi kam — `other` class add hone se task genuinely
harder, expected trade-off).

**Class list (checkpoint ke exact order mein)**:
`['alo mutter', 'aloo gobi', 'bhindi', 'bhutta', 'biryani',
'chicken roast', 'chicken wings', 'gajar ka halwa', 'gulab jamun',
'mutton chop', 'other']`.

### ml_service changes

- **`services/model_loader.py`** — `load_classification_model()` ab
  checkpoint-dict handle karta hai: weights `checkpoint["model_state_dict"]`
  se, class-list `checkpoint["class_names"]` se (aur `num_classes`
  bhi checkpoint se) — **kuch bhi hardcode nahi**, taake future retrain
  (aur classes / reorder) bina is file ko chhue kaam kare. Naya
  `get_classification_class_names()` accessor — runtime source-of-truth
  yehi hai, `class_mapping.py`'s `CLASS_NAMES` sirf human-readable mirror.
- **`config/class_mapping.py`** — `CLASS_NAMES` ab 11 (upar wali list),
  `CLASS_NAME_MAPPING` mein `"other" -> "other"` identity-mapping add hui
  (koi `reference_data.py` entry nahi). `predict_dish()` ab
  `CLASS_NAME_MAPPING.get(raw, raw)` use karta hai (KeyError-safe for
  future labels).
- **`config/reference_data.py`** — `other` ke liye **koi entry nahi**
  (deliberately) — generic category hai, nutrition-info exist nahi karti.
- **`services/inference.py`** — `predict_dish()` class-names ab
  `get_classification_class_names()` (checkpoint) se leta hai, `CLASS_NAMES`
  import hata diya. `"other"` predict hone par `dish_key == "other"`
  return karta hai.
- **`services/analyze.py`** — do naye branches:
  1. **`dish_key == "other"`** → poora weight/portion/nutrition pipeline
     **skip**, special response return:
     `{"dish": "other", "is_recognized": false, "message": "Yeh khana
     humari supported 10 dishes mein se nahi hai. Weight/calories
     estimate nahi ki ja sakti. Aap 'Edit' button se manually koi
     supported-dish select kar sakte hain agar yeh unmein se
     milti-julti ho."}` — **koi `weight_grams`/`calories`/macros nahi**.
  2. **Specific dish predict hui lekin `confidence < 0.65`
     (`LOW_CONFIDENCE_THRESHOLD`)** → normal result, plus ek extra
     `"low_confidence": true` flag. Yeh isliye ke model kabhi-kabhi
     out-of-scope dish (haleem, aloo-gobi) ko kisi specific class mein
     **confidently-galat** predict karta hai `other` ke bajaye —
     confidence-score hi is uncertainty ka partial signal hai. 0.65
     starting value hai, same pending-tuning caveat jo project ke baaki
     heuristic thresholds ka hai.
  - Normal recognized response mein ab `"is_recognized": true` bhi hai
    (consistency ke liye). `NOT_FOOD_MASK_COVERAGE_THRESHOLD` (0.03 →
    422 "no food") wala Tier-1 check **pehle** chalta hai, uske baad
    `other` check — dono independent.

### Frontend changes

- **`models/analysis_result.dart`** — `AnalysisResult` mein 3 naye
  optional fields: `isRecognized` (default `true`), `lowConfidence`
  (default `false`), `message` (nullable). `fromJson` `is_recognized`/
  `low_confidence`/`message` parse karta hai (absent `is_recognized` →
  `true`, legacy-response-safe). `DishNutritionPer100g` mein naya
  `mediumPortionG` field (reference_data.py's `portions_g["medium"]` ka
  mirror) — sirf tab use hota hai jab user ek **unrecognized** result ke
  liye manually dish pick kare (koi weight-estimate hi nahi tha us case
  mein, isliye dish ki typical medium serving fallback). `recalculateForDish()`
  ab unrecognized→recognized transition handle karta hai (weight =
  `mediumPortionG`, `methodUsed = "estimated"`, `portionSize = "medium"`,
  `isRecognized = true`).
- **`screens/analyzing_screen.dart`** — `!result.isRecognized` (`other`)
  case pe confidence-gate **skip**, seedha `ConfirmLogScreen` pe navigate
  (woh screen "not recognized" card dikhata hai) — error nahi.
  **UPDATE (2026-09-08, dekho "Analyzing-Screen Error/Uncertain-Flow
  Redesign" section)**: `low_confidence: true` (ya `< minConfidenceForResult`)
  wale results ab `ConfirmLogScreen` pe nahi jaate — Analyzing screen hi
  ek "uncertain-result" decision-card mein transition karta hai.
- **`screens/confirm_log_screen.dart`** — do naye states:
  - **Unrecognized (`is_recognized: false`)**: dish-name ki jagah "Yeh
    khana pehchana nahi ja saka" heading, ek warning-tinted message card,
    aur ek prominent full-width **"Select Dish Manually"** button (`_pickDish`
    kholta hai). MEAL TYPE / Estimated Weight / nutrients card / "Confirm &
    Log" button sab **hidden** jab tak dish pick na ho (kyunke log karne
    layak nutrition data hi nahi). Dish pick karte hi normal flow (medium
    portion weight + "Manually selected" badge + Confirm & Log) aa jata hai.
  - **Soft low-confidence banner (65-75% band)**: `_result.lowConfidence
    || confidence < lowConfidenceThreshold` par dish-name ke neeche ek
    subtle banner. **2026-09-08 ke baad**: `low_confidence: true` (<65%)
    wale results yahan pahunchte hi nahi (Analyzing screen intercept kar
    leta hai), isliye yeh banner ab sirf 65-75% "soft uncertain" band ke
    liye fire hota hai (jahan backend flag nahi lagta lekin frontend
    threshold se neeche hai). Manual correction ke baad hat jata hai.
    Widget khud defensive rehta hai — agar koi `low_confidence` result
    seedha diya jaye to banner phir bhi render hota hai.

### Verification

- `flutter analyze` clean, poori frontend suite **321 tests pass** (naye:
  `analysis_result_test.dart` fromJson/other/low_confidence parsing +
  unrecognized→medium-portion recalc; `analyzing_screen_test.dart`
  unrecognized-navigates-not-errors; `confirm_log_screen_test.dart`
  not-recognized card + manual-pick-yields-usable-result + backend
  `low_confidence` flag warning).
- **ml_service live-verified** (`uvicorn`, real `POST /analyze`):
  - 10 in-scope test-images: 9/10 sahi class (`Bhindi_1.jpg` → `aloo_mutter`
    36.1% — misclassified lekin sahi tarah se `low_confidence: true`
    flagged). Notably `Aloo_Mutter_6.jpg` (jo purane model mein
    `gulab_jamun` predict hoti thi — "Out-of-Scope" section mein flagged
    tha) ab sahi `aloo_mutter` (91.8%).
  - `testimage31.jpg`/`testimage43.jpg` (low-res wings-jaisi images) →
    real `{"dish":"other","is_recognized":false,"message":...}` response,
    full HTTP pipeline se — `other` branch end-to-end confirm hua.
  - Non-food screenshot (`design/Login Screen.png`) → abhi bhi 422 "No
    food detected" (Tier-1 mask-coverage check untouched).
  - Monkeypatch-based unit-check: `predict_dish → ("other", 0.88)` →
    sirf `{dish, is_recognized:false, message}`; `→ ("biryani", 0.51)` →
    `low_confidence: true`; `→ ("biryani", 0.97)` → koi `low_confidence`
    key nahi.

### Out-of-scope batch evaluation (2026-09-07) — FYP report numbers

User ne images `test-image/` mein daal di, batch-test chala kar hit-rate
nikaala. **Do alag cheezein test hui**, distinction zaroori hai:

**(A) 3 newly-added images** (`interior-design-*.jpg`,
`modern-dining-set-*.jpg`, `modern-minimalist-interior-*.jpg`) — yeh
**interior-design / dining-room stock photos hain (table+chairs, lamp,
gamla — koi khana nahi)**. Yeh `other`-class nahi, **Tier-1 "no food"
guard** test karti hain. Result: **3/3 (100%) → HTTP 422 "No food
detected"** — koi bogus dish/calorie output nahi, koi crash nahi.

**(B) Out-of-scope FOOD set** — user ka purana curated set jo pehle se
`test-image/` mein `testimage32`–`testimage43` ke naam se pada tha
(har image visually identify ki gayi): haleem ×4, chicken pulao ×2,
motichoor laddu, paneer jamun, sooji/atta halwa ×2, rasgulla — total
**12 OOD dishes**. Yeh actual `other`-head test karta hai:

| model output | count | % |
|---|---|---|
| `other` (is_recognized:false) outright | 9 / 12 | **75.0%** |
| specific dish lekin `low_confidence: true` flag | 2 / 12 | **16.7%** |
| **caught (user ko warning/reject dikhta hai)** | **11 / 12** | **91.7%** |
| silently accepted as real dish (no flag) | 1 / 12 | **8.3%** |

- `low_confidence`-flagged 2: paneer jamun → `gulab_jamun` @ 44.5%,
  sooji halwa → `gajar_ka_halwa` @ 60.5% (dono < 65% threshold).
- Silent miss 1: **chicken pulao → `biryani` @ 75.9%** (threshold se
  upar, koi flag nahi) — yeh pehle se documented failure-mode hai
  (pulao/biryani visual overlap), retrain-set mein aur pulao negatives
  chahiye.
- (`testimage7` = potato+peas curry jo aloo-mutter jaisi dikhti hai →
  `other`; ambiguous ke user ne isay OOD file kiya ya in-scope, isliye
  counts se bahar rakha.)

**Cost side — in-scope false positives** (report completeness ke liye):
10 supported dishes ki 28 unique test-images pe `other`-head ne **4 clear
in-scope dishes galat reject** kiye — `Aloo_Gobi_14.jpg` (clear aloo
gobi), `Mutton_Chops_13.jpg` (Western-plated grilled lamb chops),
`chickenbiryani2.jpg` + `wings2.jpg` (dono low-res stock images).
In-scope `other` false-positive rate ≈ **4/28 ≈ 14.3%**; is image-set pe
top-1 accuracy ≈ **23/28 ≈ 82%** (model-card ka 90.12% apne held-out set
pe hai — yeh folder low-res/atypical stock images ki taraf skewed hai).

Batch script: scratchpad `batch_ood.py` (repo mein commit nahi — throwaway),
raw per-image output `batch_ood_results.json`.

## Analyzing-Screen Error/Uncertain-Flow Redesign

**Add ho gaya (2026-09-08).** `analyzing_screen.dart` ke non-loading
states redesign hue — pehle sirf ek generic error-card tha (message +
Retry + Back), aur `low_confidence` results seedha Confirm & Log pe jaake
wahan ek banner dikhate the. Ab teen distinct end-states hain, sab isi
screen pe (koi navigation nahi except ek usable result pe):

1. **Non-food / error state** (`_errorMessage != null` — 422 "no food",
   server-down, 400 unreadable-image, koi bhi `AuthException`):
   - **Top-right "X"** (`Icons.close_rounded`, `LogScreen` jaisa
     `_CircleIconButton` style) — poore capture-flow se bahar:
     `Navigator.popUntil((r) => r.isFirst)` (wahi gesture jo Confirm &
     Log post-log exit karta hai).
   - **"Back" button HATA diya** — uski jagah do buttons: **"Log
     Manually"** (left, `OutlinedButton`) aur **"Retry"** (right,
     `ElevatedButton`).

2. **Uncertain-result state** (naya — `_uncertainResult != null`): jab
   `result.isRecognized && (result.lowConfidence || result.confidence <
   minConfidenceForResult)` ho. **Confirm & Log pe navigate NAHI hota** —
   yeh ek decision-screen hai, result-screen nahi:
   - Model ka guess + confidence explicitly: *"Humein laga yeh
     \"{DishName}\" ho sakta hai, lekin sirf {N}% confidence hai."*
   - Explanation: *"Yeh prediction kaafi confident nahi hai — behtar hoga
     aap dobara saaf photo lein, ya khana manually log karein."*
   - Buttons: **"Retry"** + **"Log Manually"**. **Koi "Confirm & Log"
     nahi, koi editable weight/macros nahi.**
   - Top-right "X" yahan bhi hai (same exit-flow gesture).

3. Warna: recognized dish → `ConfirmLogScreen` (unchanged); `"other"`
   (`is_recognized:false`) → `ConfirmLogScreen` ka "not recognized" card
   (unchanged).

**Shared widgets** (dono cards ke liye): `_OverlayCard` (dark translucent
shell), `_OverlayActions` (Log-Manually + Retry Row, wahi
`minimumSize` override jo pichle Chrome layout-crash fix mein aaya tha).

**`lib/screens/log_manually_screen.dart`** (naya) — **placeholder**.
`_goToLogManually()` isi pe `pushReplacement` karta hai. AppBar "Log
Manually" + centered "Manual logging coming soon" message. Poora
manual-entry form (dish picker + weight + macros) alag, abhi-design-nahi-hua
kaam hai — yeh sirf navigation-hook hai taake button ke paas jaane ki
jagah ho.

**Interaction with Confirm & Log's soft banner**: `low_confidence` sirf
<65% par lagta hai (ml_service), aur ab woh Analyzing screen pe hi
intercept ho jata hai — isliye Confirm & Log ka
"kam-confident hai" banner ab practically sirf **65-75% band** ke liye
fire hota hai (backend flag nahi, lekin frontend `lowConfidenceThreshold`
75 se neeche). Woh banner-code + uske tests defensively rakhe hue hain
(agar koi `low_confidence` result seedha ConfirmLogScreen ko diya jaye to
bhi sane render ho).

**Tests**: `analyzing_screen_test.dart` — naye/updated: backend-flag →
uncertain-card (not Confirm & Log), below-floor-confidence (no flag) →
uncertain-card, "Log Manually" → placeholder (dono uncertain aur
no-food se), top-right X → exits flow (uncertain aur error dono se),
"Back" ab kahin nahi. `confirm_log_screen_test.dart` — low-confidence
tests ab 70% (65-75% soft band) use karte hain, aur `low_confidence`
flag wala test "defensive render" ke tor par re-framed.
`flutter analyze` clean; poori suite **322 pass, 3 fail** — teeno fails
`history_screen_test.dart` ke pre-existing date-dependent flakes hain
(`git stash` se verify kiya: clean `master` pe bhi identically fail hote
hain, is change se unrelated).

## Home "+" Quick-Add — Meal-Type Context Carry-Forward

**Add ho gaya (2026-09-08).** Home Dashboard ke "Today's Meals" mein har
meal-card (Breakfast/Lunch/Dinner/Snack) ka "+" quick-add button ab apna
meal-type poore capture-flow mein carry karta hai. Pehle chahe "Lunch"
ke "+" se flow start ho, Confirm & Log pe "Meal Type" hamesha hardcoded
`'dinner'` default pe hota tha — user ko manually badalna padta tha.

**Thread**: navigation-constructor-arguments se (koi provider-state nahi —
yeh transient per-flow context hai):
`MealCard.onAddPressed` → `LogScreen(mealType:)` →
`AnalyzingScreen(mealType:)` → `ConfirmLogScreen(initialMealType:)`.

- **`models/meal_entry.dart`** — naya required `mealType` field (lowercase
  key, `MealLog.js` enum se match). `meal_aggregation.dart`'s
  `aggregateMealCards()` isay `_mealTypeOrder` se set karta hai;
  `user_dashboard_data.dart` ka dummy `.meals` bhi update hua.
- **`home_screen.dart`** — meal-card `onAddPressed` ab
  `LogScreen(mealType: meal.mealType)` push karta hai. **Bottom-nav ka
  generic camera-FAB `const LogScreen()` hi rehta hai** (koi mealType) —
  us case mein Confirm & Log ka historic `'dinner'` default (`_defaultMealType`)
  unchanged.
- **`log_screen.dart` / `analyzing_screen.dart`** — naya optional
  `String? mealType` param, aage forward karte hain.
- **`confirm_log_screen.dart`** — naya `initialMealType` param.
  `_mealType` ab `late` hai, `initState` mein set hota hai:
  `_mealTypes.containsKey(widget.initialMealType) ? widget.initialMealType!
  : _defaultMealType` (unrecognized value → safe fallback). Chip-select UI
  aur "Confirm & Log" ka backend `mealType` payload — dono is initial
  value se chalte hain, user chahe to phir bhi badal sakta hai.

**Tests**: `meal_aggregation_test.dart` — 4 cards ka `mealType`
breakfast/lunch/dinner/snack order. `confirm_log_screen_test.dart` — har
4 types ke liye `initialMealType: X` → wahi chip pre-selected (baaki
`AppColors.surface`), + null → Dinner default, + unrecognized → Dinner
fallback. `home_screen_test.dart` — Dinner/Snack "+" → pushed `LogScreen`
ka `.mealType` sahi; empty-meals fixture se saare 4 cards ke "+" apne-apne
type carry karte hain. `analyzing_screen_test.dart` — `mealType: 'breakfast'`
poore Analyzing→ConfirmLog thread se Breakfast chip pre-selected land hota
hai. `flutter analyze` clean; suite **331 pass, 3 fail** (wahi
pre-existing `history_screen_test.dart` date-flakes).

## History "Limit Exceeded" — Per-Meal Chronological Refinement

**Refine ho gaya (2026-09-08).** Pehle History "Recent Logs" mein
**pura din** hi flag hota tha — jis din ka total calorie-goal cross kare,
us din ki **har** meal "Limit Exceeded" (red) dikhti thi (dekho pichla
"...History Per-Day Status Fix" — woh cumulative-day-total fix tha).
Ab per-meal, chronological:

`history_aggregation.dart`'s `buildHistoryData()` mein har din ke meals
ko **`loggedAt` order** (chronological, stable tiebreak on original
index) mein walk karte hain, ek running-total maintain karte hue.
Jis meal pe `running > calorieGoal` ho jaye — woh **crossing meal** —
usay aur **us ke baad usi din log hui saari meals** ko `overLimitMealIds`
set mein daal dete hain. Crossing se **pehle** ki meals normal
(`LogStatus.withinRange` / `streak`) rehti hain.

- `_logEntryFor()` ab `dailyEntryByDay[day].exceededGoal` (day-level) ki
  jagah `overLimitMealIds.contains(meal.id)` (per-meal) dekhta hai.
- `DailyCalorieEntry.exceededGoal` (day-level) **unchanged** — woh abhi
  bhi weekly-chart bars aur "Healthy streak" break-logic ke liye use
  hota hai (sahi hai — streak day-level concept hai).
- Koi widget change nahi — `LogEntryCard` pehle se `LogStatus.limitExceeded`
  → `AppColors.error` (red accent + kcal + "Limit Exceeded" text) aur
  `withinRange` → green accent render karta hai. Sirf per-meal `status`
  ab sahi set hota hai.

**Tests** (`history_aggregation_test.dart`, purana 2-test group naye
5-test group se replace): 4 meals (300/300/500/200, goal 1000) → #3
crosses, #3+#4 red, #1+#2 normal; single meal jo akela goal cross kare →
red; jo din cross na kare → koi red nahi; out-of-order `loggedAt` phir
bhi chronological process hota hai; sibling-day isolation.
`flutter analyze` clean; suite **334 pass, 3 fail** (wahi pre-existing
`history_screen_test.dart` date-flakes — `git stash` se verify kiya,
clean `master` pe bhi fail; is change se unrelated).

## Rule-Based Nutrition Insights (Replaced NutriBot Tab)

> **⚠️ FRONTEND STRUCTURE SUPERSEDED (2026-09-08, same day).** Yeh section as-written
> teammate ke original commit (`8dc20d1`) ko describe karta hai jisme NutriBot tab ko
> Insights tab se replace kiya gaya tha. Baad mein restructure hua — **NutriBot tab
> wapas aa gaya, Insights ab tab nahi**. Neeche wali "Insights: Home-Section +
> Standalone Route (NutriBot Tab Restored)" section authoritative hai frontend
> structure ke liye. **Backend (yeh section ka "### Backend" part) unchanged aur
> valid hai** — `/api/insights`, `healthMetrics.js`, `insightRules.js`, 116 tests.

**Ban gaya (2026-09-08).** NutriBot chat placeholder (chat bubbles + hardcoded reply)
ko poori tarah **replace** kar diya ek **rule-based nutrition Insights feature** se —
koi LLM/AI/chat nahi, sirf if-else threshold rules logged meals pe. FYP core feature,
1-month deadline ke hisab se jaan-boojh kar simple + defensible rakha.

**Decisions (user, 2026-09-08):** goal-math Node mein port; messages **English**;
~~NutriBot tab → "Insights" tab **plus** Home dashboard pe ek section~~ → **restructured**:
NutriBot tab restored, Insights sirf Home section + standalone route.

### Backend (Node/Express)

- **`backend/utils/healthMetrics.js`** — `frontend/lib/utils/health_metrics.dart` ka
  server-side port: Mifflin-St Jeor BMR, activity factors, `calculateCalorieGoal`
  (target-weight-gap tiered adjustment, 800-6000 clamp), `calculateMacroGoals`
  (50/20/30 split), `goalsForUser(user)` → `{calorieGoal, carbs/protein/fatsGoalG}` ya
  `null` agar setup incomplete. **Dono ports sync mein rehne chahiye** (same formulas/
  constants/rounding).
- **`backend/utils/insightRules.js`** — pure `buildInsights({goals, todayTotals,
  todayMealCount, weekDays, nowPktHour})` → cards `[{id, type, nutrient, message}]`.
  `type` ∈ `warning | suggestion | positive | prompt`. Order: warning→suggestion→
  prompt→positive, max 5 cards. Rules (sab real logged data se — sirf calories +
  protein + carbs + fats, kyunke MealLog/`reference_data.py` mein micros nahi):
  - **today:** calories >105% goal (`calories-over`); protein <80% goal (`protein-low`)
    ya ≥100% (`protein-goal-met`); carbs/fats >120% goal (`carbs-high`/`fats-high`);
    shaam ≥20:00 PKT + calories <60% goal (`calories-low-evening`); aaj koi meal nahi
    (`no-meals-today`).
  - **7-day trend** (≥3 logged days): avg protein <80% (`protein-trend-low`, `protein-low`
    ko supersede karta hai); avg calories >110% (`calories-trend-over`, supersedes
    `calories-over`). <3 logged days → `logging-sparse`.
  - guards: `goals == null` → `setup-incomplete`; bilkul koi data nahi → `no-data`.
- **`GET /api/insights`** (`insightsController.js` + `insightsRoutes.js`, `app.js` mein
  mounted, `protect` middleware) — MealLog se aaj + last 7 PKT din uthata hai (wahi
  query shape jo `mealController`), rules chalata hai. Response: `{insights, goals,
  todayTotals, generatedAt}`. Koi params nahi — sab authenticated user ke apne
  profile + logs se derive hota hai.
- Tests: `healthMetrics.test.js` (Dart suite ke expected values mirror), `insightRules.test.js`,
  `insights.routes.test.js` (supertest + in-memory Mongo). Backend suite: **116 pass**.

### Frontend (Flutter, Provider)

- **`models/insight.dart`** — `Insight` (id/type/message/nutrient), `NutritionGoals`,
  `NutritionTotals`, `InsightsResult`. `chat_message.dart` **delete** ho gaya.
- **`services/insights_service.dart`** — `AnalyzeService`/`MealService` wala pattern
  (injectable `http.Client`, Bearer token, `AuthException` with `statusCode`).
- **`providers/insights_provider.dart`** — `InsightsProvider` (ChangeNotifier), khud
  fetch karta hai (`load()` / `ensureLoaded()` / `topInsights(n)`), `main.dart`
  MultiProvider mein registered. Service + TokenStorage injectable (tests ke liye).
- **`screens/insights_screen.dart`** — `nutribot_screen.dart` ki jagah. Card list,
  pull-to-refresh, loading/empty/error states. Har open pe `load()` (insights time-
  sensitive hain). Bottom nav + FAB same layout.
- **`widgets/insight_card.dart`** — shared card, icon+tint `InsightType` se (warning=red,
  suggestion/positive=green, prompt=blue). `compact` flag Home section ke liye.
- **`widgets/app_bottom_nav.dart`** — `AppTab.nutriBot` → `AppTab.insights`,
  `onNutriBotTap` → `onInsightsTap`, label "NutriBot"→"Insights", icon
  `smart_toy_outlined`→`lightbulb_outline_rounded`. 8 screens (home/history/profile/
  reminders/account_security/change_email/change_password/stats_edit) updated.
- **Home dashboard** — achievement banner ke baad ek "Insights" section (top 2 cards +
  "See all" agar 2 se zyada). `_loadDashboard()` fire-and-forget `InsightsProvider.load()`
  karta hai (didPopNext pe bhi → meal log ke baad refresh).
- **Onboarding** page 2 copy "Your AI Dietitian"/NutriBot → "Smart Nutrition Insights".
- Tests: naya `insights_screen_test.dart` + `services/insights_service_test.dart` +
  `support/fake_insights_service.dart`; `nutribot_screen_test.dart` delete;
  `bottom_nav_navigation_test.dart` / `home_screen_test.dart` / `onboarding_screen_test.dart`
  updated. `flutter analyze` clean. Feature-touched + new test files: **all pass** (58).
  Full suite: 327 pass / 14 fail — 14 fail **pre-existing** (SDK dep-drift: `history_screen_test`
  x3 + `login/signup/user_setup/stats_edit` Google-sign-in/spinner/unit-toggle),
  `git stash` se clean HEAD pe verify kiya, is feature se unrelated.

### Future (agar time ho)

- Micronutrient rules (iron, fiber) — pehle `reference_data.py` ko per-dish micro values
  se extend karna hoga; abhi sirf kcal+3 macros track hote hain.
- ChatLog-style persistence (insights history) — abhi har call fresh compute hota hai.

## Insights: Home-Section + Standalone Route (NutriBot Tab Restored)

**Restructure (2026-09-08).** Teammate ke `8dc20d1` merge ke baad user ne DONO
features chahe, lekin alag structure mein: NutriBot bhi, Insights bhi — **magar
Insights bottom-nav tab nahi**.

### 1. NutriBot restored
`nutribot_screen.dart`, `models/chat_message.dart`, `test/nutribot_screen_test.dart`
git history se (`8dc20d1^` = `54223d2`) waise hi restore kiye jaise pehle the —
UI-shell only (chat bubbles, suggested prompts, input bar, hardcoded
`_staticReply`), koi backend/LLM nahi.

### 2. Insights backend — SAB RAKHA, kuch delete nahi
`/api/insights`, `insightsController.js`, `insightsRoutes.js`, `healthMetrics.js`,
`insightRules.js`, teeno backend test files — untouched. **116 backend tests pass.**

### 3. Bottom-nav wapas 5 original tabs
`app_bottom_nav.dart` `54223d2` pe revert: `AppTab.nutriBot` / `onNutriBotTap` /
`Icons.smart_toy_outlined` / label "NutriBot" wapas. `AppTab.insights` /
`onInsightsTap` gone. 8 nav-bar screens (`account_security` / `change_email` /
`change_password` / `history` / `profile` / `reminders` / `stats_edit` /
`onboarding_screen`) `54223d2` pe revert → dobara `NutriBotScreen` pe navigate karte
hain. Onboarding page-2 copy wapas "Your AI Dietitian" / NutriBot wording pe.

### 4. Home "Insights" section — RAKHA
`home_screen.dart` mein teammate ka Insights section (achievement banner ke baad,
`InsightsProvider.topInsights(2)` + "See all" agar `insights.length > 2`) as-is
raha. `_loadDashboard()` ka `unawaited(context.read<InsightsProvider>().load())`
bhi raha (didPopNext pe refresh). Sirf bottom-nav callback `onInsightsTap` →
`onNutriBotTap` (→ `NutriBotScreen`) revert hua. `main.dart` ka `InsightsProvider`
MultiProvider registration raha.

### 5. InsightsScreen — ab standalone route, tab nahi
`insights_screen.dart` rewrite: **`AppBottomNav` + camera-FAB hata diye** (tab
affordances the), top-bar avatar bhi hata diya. Ab top-bar = **Back-arrow
(`Icons.arrow_back_rounded`) + "Insights" title**. Back-arrow `Navigator.of(context).pop()`
karta hai — screen hamesha exactly ek push deep hoti hai (Home ke "See all" se),
isliye pop seedha Home Dashboard pe le jata hai, beech mein kuch nahi. Card list /
pull-to-refresh / loading-empty-error states / `initState` `load()` — sab bache.
Home ka "See all" `_push(context, InsightsScreen(...))` (PageRouteBuilder fade)
karta hai — wahi standalone-push.

### Tests
- `nutribot_screen_test.dart` restored (6 tests).
- `bottom_nav_navigation_test.dart` / `onboarding_screen_test.dart` `54223d2` pe
  revert, phir `bottom_nav` mein `InsightsProvider` (fake) wiring re-add (Home ab
  usay eager-load karta hai).
- **6 test files ko `InsightsProvider` (fake-backed) chahiye** jahan woh HomeScreen
  render karti hain — `home_screen_test`, `bottom_nav_navigation_test`,
  `login_screen_test`, `signup_screen_test`, `splash_screen_test`,
  `user_setup_screen_test` — sabme add kiya. (Teammate ne sirf pehle 2 update kiye
  the, baaki 4 uske commit pe toot rahe the.)
- `insights_screen_test.dart`: "avatar → Profile" test hata kar "Back-arrow pops
  straight back to launcher" test; header ab `findsOneWidget` (nav-label gaya).
- `home_screen_test.dart`: naya group — Insights section top-2 + "See all" dikhta
  hai, "See all" standalone list kholta hai (3rd card + Back-arrow visible), Back
  se seedha Home (`Hi Scheeza!`). Nav-test wapas NutriBot pe.
- `flutter analyze` clean; **full frontend suite 350 pass, 0 fail** (aaj ke run pe
  purane 3 `history_screen_test` date-flakes bhi pass); **backend 116 pass**.

## Bottom-Nav "+" Choice Menu + Manual Log Screen (dummy)

**Add ho gaya (2026-09-08).** Central bottom-nav FAB ab seedha camera nahi kholta —
pehle ek choice-menu deता hai. Aur ek naya **Manual Log** screen ban gaya (dummy
data pe — koi dataset/backend abhi nahi).

### FAB → choice sheet (`lib/widgets/log_choice_sheet.dart`)

- Naya `LogChoiceFab` widget — FAB icon ab `Icons.camera_alt_rounded` se **`Icons.add_rounded`** (plain "+").
- Tap → `showLogChoiceSheet(context, {mealType})` — History ke filter-sheet jaisa
  hi `showModalBottomSheet` (rounded-top, `SafeArea > Column(min)`, `AppTextStyles.heading`
  title "Add a meal") — 2 `ListTile` options:
  - **"Scan Food (Photo)"** (camera icon) → `LogScreen(mealType:)` push (existing camera flow).
  - **"Log Manually"** (pencil icon) → `ManualLogScreen(mealType:)` push.
- **Meal-type carry-forward**: Home Dashboard ke meal-card "+" (jaise "Lunch" ka)
  ab `showLogChoiceSheet(context, mealType: meal.mealType)` call karta hai (pehle
  seedha `LogScreen` push karta tha) — user Scan chune ya Manual, dono paths mein
  `mealType` navigation-argument se aage jata hai.
- Sab **9 nav-bar screens** (home / history / profile / reminders / account_security /
  change_email / change_password / stats_edit / nutribot) ka purana inline
  `FloatingActionButton(...camera...)` → `const LogChoiceFab()` (unka `import
  'log_screen.dart'` bhi `log_choice_sheet.dart` se replace hua).

### `lib/screens/manual_log_screen.dart` — REDESIGNED (multi-item cart, 2026-09-08)

Pehla version single-dish (search → 1 dish → grams → snackbar) tha. **Poora
redesign** — multi-item cart + browse/discovery UI. Sab **dummy-data se**
(`lib/data/dummy_food_data.dart`), "Log This Meal" abhi bhi sirf snackbar.
`log_manually_screen.dart` placeholder pehle hi delete ho chuka tha;
`LogManuallyScreen` → `ManualLogScreen` (constructor `{super.key, this.mealType}`
unchanged — `analyzing_screen.dart` / `log_choice_sheet.dart` waise hi use karte
hain).

**`lib/data/dummy_food_data.dart` (naya)** — real food-DB / `GET /api/foods` ka
stand-in, alag file taake baad mein swap asaan ho:
- `DummyFood` — `{name, category, emoji, cal/carbs/protein/fatsPer100g,
  portionUnit ("plate"/"katori"/"piece"/"cup"/"glass"), gramsPerPortion}` +
  computed getters `caloriesPerPortion` etc (`per100g * gramsPerPortion / 100`).
- `dummyFoods` — 24 dishes across 6 `foodCategories` (Curries/Rice/Sweets/
  Snacks/Drinks/Breads).
- `recentlyLoggedNames` / `frequentlyUsedNames` — dummy name-lists (sab
  `dummyFoods` mein maujood).
- **`suggestedMealSlot(DateTime)`** — pure, unit-tested: 04–10:59 breakfast,
  11–15:59 lunch, 16–21:59 dinner, warna snack. `suggestionsForSlot(slot)` →
  2-3 curated `DummyFood`.
- **`CartLine {DummyFood food; int quantity}`** + `MealTotals` +
  **`mealTotalsFor(List<CartLine>)`** — pure total-math, unit-tested.

**Browse state** (`_addingItem || _cart.isEmpty`):
- Header "Log Manually" + Back-arrow.
- `AppTextField` search ("Khana ka naam likhein...", controller-listener typeahead).
- Jab search-empty **aur** koi category selected na ho ("discovery" mode):
  **RECENTLY LOGGED** + **FREQUENTLY USED** horizontal quick-add pills (tap → cart),
  aur **"SUGGESTED FOR <Meal>"** horizontal `_FoodCard` row (`suggestedMealSlot`
  ya `widget.mealType` se).
- **CATEGORIES** — horizontal `MealTypeChip` row (6 categories), tap-toggle (dobara
  tap → clear).
- **Results** — 2-column `GridView` of `_FoodCard` (emoji + name + "N kcal / unit"),
  search-text **AND** category se filtered. Empty → "No dishes match your search."

**Cart state ("Confirm Your Meal")**:
- Header "Confirm Your Meal" + "N items".
- **ADDED ITEMS** — har `CartLine` ke liye ek **`AddedItemCard`** (reusable widget,
  `lib/widgets/added_item_card.dart`, ab `StatefulWidget`): emoji + name + line-kcal
  + `✕` remove, **plus** ek **plate-size selector (Small / Medium / Large chips)**
  aur ek **editable grams `TextField`** (`suffixText: 'g'`).
- **`CartLine {food, size, grams}`** — add karne pe default `size='medium'`,
  `grams = food.gramsForSize('medium')` (= `gramsPerPortion`). Sizes derive:
  `smallG = round(mediumG*0.6)`, `largeG = round(mediumG*1.6)`,
  `largeMaxG = round(mediumG*2.2)` (reference_data.py ke small/medium/large tiers
  ka pattern).
- **Size chip tap** → `grams` us size ke default pe snap.
- **Grams manually edit** (`onChanged`) → `portionFitForGrams(food, grams)` (pure,
  midpoints between tiers) se re-classify:
  - fit != current size (aur exceedsLarge nahi) → selector **auto-switch** us size
    pe + floating **SnackBar** "This looks like a `<Small/Medium/Large>` portion"
    (3s, `hideCurrentSnackBar` pehle).
  - `grams > largeMaxG` → SnackBar "This exceeds our Large portion size", size
    Large pe **clamp**, lekin user ki grams **honour** (sirf informational).
  - fit == current size → koi hint nahi.
- **"+ Add Another Item"** → browse (cart preserved).
- **MEAL TYPE** — `MealTypeChip` row; init `widget.mealType ?? suggestedMealSlot(now)`.
- **Meal Total** card — `mealTotalsFor(_cart)` (grams-based) se calories + macros,
  **live** jab size/grams/item badle.
- **"Log This Meal"** → snackbar only ("Manual logging isn't connected to the
  backend yet." — **English**, purani Roman-Urdu string swap hui).

Same dish dobara add → **no-op** (already cart mein hai; size/grams card pe edit
karo, nayi row nahi banti).

### Language note

App standard = **English** (dekho "messages **English**" decision, 2026-09-08).
Manual Log ki search-placeholder ("Khana ka naam likhein..." → **"Search food..."**)
aur log-meal snackbar ab English. Baaki Roman-Urdu strings (out-of-scope card
"Yeh khana...", low-confidence card "confident nahi hai") user ne explicitly
Roman-Urdu maangi thin — woh waise hi hain.

### Shared widget: `lib/widgets/meal_type_chip.dart` (naya)

`confirm_log_screen.dart` ka private `_MealTypeChip` + `_mealTypes` map yahan
extract hue — `MealTypeChip` + `kMealTypeLabels`. `confirm_log_screen.dart` ab
inhi ko use karta hai (behaviour/look identical). `reminders_screen.dart` ka apna
`_MealTypeChip` abhi chhoda (out of scope).

### Navigation — Manual Log ab 3 jagah se

1. Bottom-nav "+" menu ka "Log Manually".
2. Analyzing-screen ka non-food (422) error-card ka "Log Manually" (pehle
   placeholder tha).
3. Analyzing-screen ka low-confidence "uncertain-result" card ka "Log Manually"
   (pehle placeholder tha).
Teeno `ManualLogScreen(mealType: ...)` par jaate hain — error/uncertain paths
`AnalyzingScreen.mealType` forward karte hain (`pushReplacement`), FAB-menu
navigation-argument se.

### Tests

- `dummy_food_data_test.dart` (17): `suggestedMealSlot` har hour-band +
  boundaries; data integrity (har food ki known category, har category mein ≥1
  food, quick-add/suggestion names sab resolve, suggestionsForSlot 2-3);
  per-portion math + `mealTotalsFor` (single, scaled, multi-line, empty).
- `manual_log_screen_test.dart` (24, rewrite): browse renders (search/quick-add/
  suggestion/categories/grid); search filters grid + hides discovery; category
  chip filters + toggle-clears; "Suggested for" follows `mealType` arg; dish →
  cart at Medium with that weight; **Small/Large chip snaps grams + total**;
  **grams-edit into Large band → auto-switch + "looks like a Large portion" hint**;
  **Small-band edit → auto-switch to Small**; **grams > largeMax → "exceeds our
  Large portion size", clamp to Large, keep grams**; in-range edit → no hint;
  multi-item total + `✕` remove; last-item remove → browse; same-dish-again → no
  dup; "Add Another Item" keeps cart; meal-type from arg / clock / chip-switch;
  "Log This Meal" snackbar; quick-add chip → cart; Back-arrow pops.
- `home_screen_test.dart`: naya "+" choice-sheet group — FAB opens sheet, FAB→Scan
  (mealType null), FAB→Manual, meal-card→Scan (carries card's mealType),
  meal-card→Manual (carries mealType), all-4-cards→Scan loop. (Purane direct
  meal-card→LogScreen tests replace hue; FAB→camera test hata.)
- `analyzing_screen_test.dart`: "Log Manually" tests ab `ManualLogScreen` (search
  hint) assert karte hain, `Manual logging coming soon` nahi.
- `history_screen_test.dart`: FAB test ab choice-sheet options assert karta hai.
- `flutter analyze` clean; **full frontend suite 390 pass / 3 fail** — teeno fail
  wahi pre-existing `history_screen_test.dart` date-flakes (`git stash` se clean
  HEAD pe bhi fail, is change se unrelated); **backend 116 pass** (untouched).

## Analyzing-Screen: Out-of-Scope ("other") State — Distinct from Non-Food

**Add ho gaya (2026-09-08).** `analyzing_screen.dart` ab **4th end-state** rakhta
hai. Pehle `is_recognized: false` ("other") result `ConfirmLogScreen` pe jaata tha
(uska "Yeh khana pehchana nahi ja saka" card) — ab Analyzing screen par hi ruk
jaata hai, apne card ke saath.

`_runAnalysis()` mein sabse pehle: `if (!result.isRecognized) { setState(() =>
_outOfScope = true); return; }` — Confirm & Log tak pahunchta hi nahi.

**Do error-card variants, ab explicitly alag** (dono `_OverlayCard` shell reuse
karte hain, `_OverlayActions` bhi):

| | Non-food (422 / server-down / bad-image) | **Out-of-scope ("other")** |
|---|---|---|
| card | `_AnalysisErrorCard` | **`_OutOfScopeCard` (naya)** |
| icon | `error_outline_rounded` (red) | `no_meals_rounded` (amber/warning) |
| message | backend `detail` ("No food detected in this photo…") | **"Yeh khana humari supported dishes mein se nahi hai."** |
| buttons | **Log Manually + Retry** (2) + top-right dismiss **X** = 3 elements | **Log Manually + Cancel** (2 elements, **koi Retry nahi, koi X nahi**) |
| "Retry" kyun / kyun nahi | photo dobara le sakte ho | out-of-scope dish ki property hai, dobara-photo same "other" dega |
| 2nd button action | `_runAnalysis()` (re-analyze) | `_exitFlow()` = `popUntil((r) => r.isFirst)` → seedha Home, poora capture-stack clear |

`_OverlayActions` ab `onRetry` **ya** `onCancel` leta hai (exactly one, assert) —
label us hisaab se "Retry"/"Cancel". `showChrome` (top-right X) sirf
`_errorMessage != null || _uncertainResult != null` par — out-of-scope pe **nahi**.

Low-confidence "uncertain" card unchanged (Log Manually + Retry + X). "Log
Manually" teeno error-ish states se `ManualLogScreen(mealType: widget.mealType)`
(`pushReplacement`).

**ConfirmLogScreen ka `!isRecognized` handling + uske 2 tests defensive chhode**
(ab app-flow se unreachable, lekin widget-level intact — low-confidence banner ki
tarah).

**Tests** (`analyzing_screen_test.dart`, naya "out-of-scope" group, 4): "other" →
out-of-scope message + exactly [Log Manually, Cancel], **no Retry / no X / no
Confirm & Log**; "Log Manually" → `ManualLogScreen`; "Cancel" → pops to launcher
root; aur ek contrast-test ke non-food (422) abhi bhi Retry + X + Log Manually
(3 elements) rakhta hai. Purana "other → Confirm & Log not-recognized card" test
replace hua. `flutter analyze` clean; **full frontend suite 366 pass, 0 fail**;
backend untouched (116 pass).

## Analyzing-Screen "Retry" → Back to Camera Screen

**Fix ho gaya (2026-09-08).** Non-food error-card aur low-confidence
"uncertain"-card ke **"Retry"** button ka behaviour badla.

- **Pehle**: "Retry" `_runAnalysis()` ko dobara call karta tha — matlab wahi
  purani `imageBytes` par phir se `POST /analyze`. Non-food image pe yeh hamesha
  wahi 422 dobara deता tha (confusing — kuch "retry" nahi hota tha, same error).
- **Ab**: naya `_backToCamera()` = **`Navigator.of(context).pop()`** — Analyzing
  route pop ho kar neeche wali **`LogScreen`** (scan-frame UI, capture button)
  reveal ho jati hai. User pehle camera-screen dekhta hai, phir khud capture-button
  dabata hai — **seedha file-picker nahi khulta**. Plain `pop()` isliye ke Analyzing
  route hamesha `LogScreen._capture()` se hi push hoti hai (stack: `… → LogScreen →
  AnalyzingScreen`), to pop clean hai — stack mein purani Analyzing screen nahi
  rehti.
- Dono jagah (error-card `_AnalysisErrorCard` + uncertain-card `_UncertainResultCard`)
  ka `onRetry` ab `_backToCamera`. Out-of-scope card mein Retry hai hi nahi
  (Log Manually + Cancel). Top-right X (`_exitFlow`, `popUntil(isFirst)`) aur
  "Log Manually" (`pushReplacement(ManualLogScreen)`) unchanged.

**Tests** (`analyzing_screen_test.dart`): purana "Retry succeeds after an initial
failure" (jo re-analyze assume karta tha) hataya. Naya group — `LogScreen →
AnalyzingScreen` stack (`navigatorKey` se), phir "Retry" → `LogScreen` visible
("Nutrition Scan" + "Center the dish inside the frame"), `AnalyzingScreen` stack
se gone; non-food aur low-confidence dono ke liye. `flutter analyze` clean;
**full frontend suite 367 pass, 0 fail**; backend untouched (116 pass).

## NutriBot Becomes a Real Gemini-RAG Chatbot + Global Floating Chat Bubble (Bottom-Nav "NutriBot" → "Exercise")

**Add ho gaya (2026-09-11).** Do bare structural changes ek saath: (1) NutriBot
bottom-nav **tab poori tarah hata di gayi**, uski jagah ek **"Exercise"
placeholder tab** aa gayi (future feature, abhi sirf "coming soon"); (2) NutriBot
khud ab **ek real, Gemini-backed RAG chatbot** hai, jo poori app mein ek
**persistent floating chat-bubble** se accessible hai (koi screen/tab nahi).

### Decisions (user se confirm kiye, 2026-09-10)

- **Bubble position**: right edge, **lower-third** (fixed, draggable nahi).
- **Bubble reach**: sirf **main app screens** (Home/History/Exercise/Profile +
  poora Log→Analyzing→Confirm&Log capture-flow) — Splash/Onboarding/Signup/
  Login/Forgot-Password/User-Setup par **nahi** dikhti (login se pehle
  `/api/chat` beykar hai, JWT-protected hai).
  **UPDATE (2026-12-28):** ab bubble sirf un screens pe hai jin pe bottom nav ho (Home, History,
  Exercise, Profile, Reminders...). Log/Scan, Analyzing, Confirm & Log, Manual Log, Export, timer pe nahi —
  dekho "UX Audit Fixes" section.
- **Overlay mechanism**: `showModalBottomSheet(isScrollControlled: true)`,
  `FractionallySizedBox(heightFactor: 0.8)` — upar 20% dim scrim tap-to-close
  (default modal-barrier behavior). Conversation-history list isi sheet ke
  andar **in-place swap** hoti hai (chat-view ↔ history-view), koi alag route
  nahi.
- **Gemini SDK**: naya **`@google/genai`** (purana `@google/generative-ai`
  ab deprecated hai). Model: **`gemini-2.5-flash`**. **Do Gemini calls per
  message**: (1) intent + entity classify (JSON mode), (2) retrieved-context
  ke sath final reply generate — task-spec ke mutabiq (single function-calling
  call ki bajaye, taake retrieval-dispatch explicit/testable rahe).

### PART A — Bottom-Nav "Exercise" Placeholder

- `app_bottom_nav.dart`'s `AppTab.nutriBot` → `AppTab.exercise`,
  `onNutriBotTap` → `onExerciseTap`, icon `smart_toy_outlined` →
  `fitness_center_rounded`, label "NutriBot" → "Exercise".
- Naya `lib/screens/exercise_screen.dart` — same Scaffold/bottom-nav/FAB
  pattern jo baaki tab-screens follow karte hain, body mein sirf ek centered
  "Exercise feature coming soon" message + icon. Koi backend/logic nahi.
- Purana `lib/screens/nutribot_screen.dart` (aur `lib/models/chat_message.dart`,
  jo sirf usi ke liye tha) **poori tarah delete** — uska chat-UI content ab
  floating-bubble-overlay mein move ho gaya hai (neeche dekho). Saare 9 screens
  jo `NutriBotScreen` push karte thay (Home/History/Profile/Reminders/Account
  & Security/Change Email/Change Password/Stats Edit) ab `ExerciseScreen` push
  karte hain, same DI-forwarding pattern (`mealService`/`tokenStorage`) ke sath.

### PART B — Floating Chat Bubble (Frontend Architecture)

**Root-level Stack** (`main.dart`): `MaterialApp`'s `builder:` param ab
`ChatBubbleHost(child:)` return karta hai — `ChatBubbleHost` (naya,
`lib/widgets/floating_chat_bubble.dart`) ek `Stack([child, _FloatingChatBubble()])`
hai, jo poori app (Navigator sameet) ke **upar** overlay hoti hai. `builder`
ka context `MultiProvider` ke **neeche** hai (providers `MaterialApp` se upar
`main.dart` mein already declared hain), isliye bubble providers access kar
sakti hai — lekin **Navigator ke upar** hai, isliye `showModalBottomSheet`
lagane ke liye ek naya `lib/navigation/route_names.dart`'s
**`appNavigatorKey`** (`GlobalKey<NavigatorState>`) use hota hai
(`MaterialApp(navigatorKey: appNavigatorKey)`), jiska `.currentContext`
Navigator + providers dono ke neeche hota hai.

**Visibility gating** — same file mein naya **`chatBubbleVisible`**
(`ValueNotifier<bool>`), globally toggled (koi route-name-sniffing nahi,
explicit hai):
- `true` set hota hai jahan bhi `HomeScreen` navigator-root banti hai
  (`pushAndRemoveUntil`) — Login/Signup ka `_navigateAfterAuth()`,
  UserSetup ka "Complete Setup", aur Splash ka `_decideNextScreen()`
  (`isSetupComplete` ke hisab se).
- `false` set hota hai Splash ke Onboarding/401-fallback paths par, aur
  Profile screen ke Sign-Out/Delete-Account par (jab wapis Login/Signup
  jaati hai) — saath hi `ChatProvider.reset()` bhi call hota hai (stale
  chat kisi doosre account mein na leak ho, `DashboardProvider`/
  `HistoryProvider`/`ProfileProvider.reset()` jaisa hi pattern).
- Bubble khud bhi `ChatProvider.overlayOpen` true hone par chhup jaati hai
  (jab sheet khud khuli ho, bubble redundant hai).

**Bubble widget**: 56px circle, `AppColors.primary`, `Icons.forum_rounded`,
`Positioned(right: 16, bottom: height*0.22 clamped [96,260])` — "right edge,
lower-third". Tap → `showChatSheet(appNavigatorKey.currentContext!)`.

**`lib/widgets/chat_sheet.dart`**'s `showChatSheet(context)` — `ChatProvider`
capture karta hai (`context.read`), `setOverlayOpen(true)`, phir
`showModalBottomSheet(isScrollControlled: true, useSafeArea: true,
backgroundColor: transparent, barrierColor: dim-black)` jisme
`FractionallySizedBox(heightFactor: 0.8)` ke andar ek `ChangeNotifierProvider
.value(value: chatProvider, child: _ChatSheet())` hai (same instance
explicitly re-provide kiya gaya modal-route subtree mein — bulletproof,
route-tree ke upar-wale provider par depend nahi karna padta). `finally`
block mein `setOverlayOpen(false)`.

`_ChatSheet` (StatefulWidget, local `enum _View { chat, history }`):
- **Chat view**: header (online-dot + "NutriBot" title, "New Chat"
  icon-button, "History" icon-button, Close "X"), suggested-prompt chips
  (sirf jab conversation fresh ho — `messages.length <= 1`), message-list
  (`ListView.builder`, auto-scroll-to-bottom on new message), "NutriBot is
  thinking…" typing-bubble jab `isSending`, inline error-banner + Retry
  jab `sendError`, input-bar (TextField + send-button, disabled while
  sending).
- **History view**: back-arrow → chat-view, `ChatProvider.history` list
  (title + last-message-preview + relative-date "Today"/"Yesterday"/"Nd
  ago"/`d/m`), tap → `openConversation(id)` phir wapas chat-view pe switch.
  Loading/error/empty states.

**`lib/providers/chat_provider.dart`** — naya `ChatProvider` (ChangeNotifier,
`ChatService`/`TokenStorage` injectable, `InsightsProvider` jaisa hi pattern),
`main.dart`'s `MultiProvider` mein registered:
- `messages` (current conversation, seeded ek client-only greeting bubble se
  — kabhi persist nahi hoti, sirf UI-affordance hai),
  `conversationId`, `isSending`/`sendError`.
- `history` (`List<ChatConversationSummary>`), `isLoadingHistory`/
  `historyError`.
- `overlayOpen` (bool) — task-spec ka "overlay-open/close-state" requirement,
  `setOverlayOpen()` se manage hota hai.
- `sendMessage(text)` — optimistic user-bubble turant append, phir
  `ChatService.sendMessage()` (POST /api/chat), success par bot-reply append
  + `conversationId` store + background `loadHistory(silent: true)` (naya
  thread history-list mein turant reflect ho). Failure par `sendError` (user
  ka message **retained** rehta hai, hataya nahi jata) — `retryLastMessage()`
  usi trailing user-turn ko dobara bhejta hai.
- `startNewChat()` — messages/conversationId/error reset, fresh greeting.
- `loadHistory()` / `openConversation(id)` — `ChatService` se fetch.
- `reset()` — sign-out/account-deletion ke liye (upar dekho).

**`lib/services/chat_service.dart`** — `AuthService`/`MealService`/
`InsightsService` jaisa hi established pattern (injectable `http.Client`,
`AuthException`-with-`statusCode`, Bearer-token). Timeout **40s** (baaki
services ke 15s se zyada — backend do Gemini-calls sequentially karta hai,
zyada time lagta hai). `sendMessage()`/`listConversations()`/
`getConversation()`.

**`lib/models/chat.dart`** — `ChatRole` enum, `ChatMessageModel`,
`ChatConversationSummary`, `ChatConversationDetail`, `ChatSendResult` —
backend ke response-shapes ke exact mirrors.

**Suggested prompts** — MealLog-based real-features highlight karte hain
(task-spec ke mutabiq): "Aaj kaisa raha?", "Is hafte ka pattern dikhao",
"Pichle hafte kitni baar biryani khaya?".

### PART C — Gemini RAG Backend (Node)

**`@google/genai`** npm-installed. `backend/.env`/`.env.example` mein naya
`GEMINI_API_KEY=` placeholder (user khud daalegi — is session mein set
nahi kiya gaya).

**`backend/services/geminiClient.js`** (naya) — thin wrapper, `MODEL =
'gemini-3.6-flash'` fixed constant (originally `gemini-2.5-flash`, corrected
during live-verification — dekho neeche). `generateJson({system, prompt})`
(`responseMimeType: 'application/json'`, ek retry agar model accidentally
```json fence lapet de) aur `generateText({system, prompt})`. Client
lazy-init hota hai (`GEMINI_API_KEY` missing hone par `err.code =
'GEMINI_NOT_CONFIGURED'` throw karta hai, jab tak koi actual call na ho —
module-load pe crash nahi karta). **Isolated module hai specifically taake
tests `jest.mock('../services/geminiClient')` kar sakein** — koi test kabhi
real Gemini API call nahi karta.

**`backend/services/chatService.js`** (naya) — poora RAG pipeline:
- **Intent taxonomy** (8, task-spec ke exact list se): `lookup` /
  `progress-summary` / `budget-suggestion` / `comparison` / `swap` /
  `pattern-insight` / `history-query` / `general-chitchat`. **2026-09-11
  ko 2 aur add hue** — `app_help` aur `profile_update` (10 total ab) —
  dekho "NutriBot: App-Help Knowledge + Confirmed Profile-Update via Chat"
  section neeche.
- **`classifyIntent(message, history)`** — Gemini call #1, JSON-mode.
  **Kabhi throw nahi karta** — classify-failure `general-chitchat` fallback
  pe girta hai (log-warn ke sath), taake ek transient Gemini blip poori
  turn crash na kare.
- **Retrieval functions** (sab `MealLog` se REAL data, ek dummy):
  - `getMealLogSummary(userId, range)` — totals/macros/mealCount/
    loggedDays/dailyAverageCalories for a date-range.
  - `getMealLogPattern(userId, weeks=4)` — weekday-vs-weekend calorie
    average + coarse trend (`rising`/`falling`/`steady`/`"not enough
    data"` agar <4 logged days), PKT calendar-day bucketing (`pktDate.js`
    reuse kiya, weekend = Saturday/Sunday in PKT).
  - `queryMealHistory(userId, {dishNames, range})` — dynamic:
    dish-name-substring filter (case-insensitive regex `$or`) + date-range
    → count/totalCalories/highestCalorieMeal/capped-meal-list. "Kitni baar
    X khaya", "sabse zyada calorie wali meal" jaisi queries isi se answer
    hoti hain.
  - **`searchFoodDatabase(query)` — ABHI DUMMY** (`backend/utils/
    foodDatabase.js`, 20 hardcoded Pakistani/South-Asian dishes,
    per-serving cal/macros). `// TODO: replace with real FoodDatabase
    query when the nutrition dataset is integrated` comment file mein
    explicitly hai. **Open Items mein bhi tracked** (neeche dekho).
- **`gatherContext(userId, classification)`** — intent ke hisab se dispatch
  karta hai retrieval-functions ko (lookup/comparison/swap → food-DB
  lookup; progress-summary/budget-suggestion → mealLogSummary; pattern-
  insight → mealLogPattern; history-query → queryMealHistory;
  general-chitchat → koi retrieval nahi, sirf `needsMealData` flag ho to
  halka today-summary).
- **`generateReply({message, context, history})`** — Gemini call #2,
  system-prompt exactly task-spec ke mutabiq: friendly Roman-Urdu/English-
  mix, sirf retrieved-context se answer karo (numbers invent mat karo),
  koi restrictive/extreme-diet-advice nahi, koi medical-diagnosis nahi,
  disordered-eating-jaisi baat pe gently professional-help ki taraf
  redirect (koi diet-advice nahi). **Throw karta hai** agar Gemini fail ho
  (controller isay 502 mein convert karta hai) — reply-generation ka blip
  silently-swallow nahi hota jaisa classify ka hota hai, kyunke bina reply
  ke turn ka koi matlab nahi.
- **`respondToMessage({userId, message, history})`** — poora orchestration:
  classify → gather → generate → `{reply, classification, context}`.

**`backend/models/ChatConversation.js`** (naya) — `{userId (indexed), title,
messages: [{sender: enum[user,bot], text, timestamp}], timestamps}`. Compound
index `(userId, updatedAt: -1)` (conversation-list query shape).

**`backend/controllers/chatController.js`** + **`backend/routes/chatRoutes.js`**
(naya, `app.js` mein `/api/chat` par mounted, sab `protect`-guarded):
- **`POST /api/chat`** `{message, conversationId?}` → `{reply,
  conversationId}`. `conversationId` na diya jaye to naya `ChatConversation`
  banta hai (title = first-user-message truncated to 48 chars, "…" suffix
  agar lamba ho). Ownership-check `findOwnedConversation` (meal/account-
  deletion jaisa hi **404, not 403**, pattern — belongs-to-someone-else aur
  doesn't-exist identical dikhte hain). **User message aur bot-reply dono
  tabhi persist hote hain jab Gemini reply successfully generate ho jaye**
  (agar Gemini fail ho, kuch bhi save nahi hota — conversation clean rehti
  hai, user retry kar sakta hai). Errors: `GEMINI_NOT_CONFIGURED` → 503
  ("NutriBot is not configured on the server yet"); koi aur Gemini-failure
  → 502 (generic "couldn't respond" message, user-facing-safe).
- **`GET /api/chat/conversations`** — list `{id, title, lastMessagePreview,
  messageCount, updatedAt}`, newest-first, max 50.
- **`GET /api/chat/conversations/:id`** — full `{id, title, messages: [...]}`
  ownership-checked.

### Tests

**Backend** (`backend/tests/chatService.test.js` — 27 tests, `backend/tests/
chat.routes.test.js` sameet): retrieval-functions real in-memory MongoDB se
(getMealLogSummary/getMealLogPattern/queryMealHistory/searchFoodDatabase —
sum/count/max/weekday-weekend-split/cross-user-isolation), `classifyIntent`
normalize + fallback-on-failure (mocked `geminiClient`), `gatherContext`
dispatch-per-intent, full `respondToMessage` pipeline. Route-tests
(`jest.mock('../services/geminiClient')`, googleSignin.routes.test.js jaisa
pattern): 401/400-validation, new-vs-continued conversation, ownership 404,
**502 par kuch persist nahi hota** (explicitly tested), 503 not-configured,
history-list newest-first + per-user-isolation, single-conversation fetch +
404. **Backend suite: 143/143 pass** (116 purane + 27 naye).

**Frontend**: `test/services/chat_service_test.dart` (10 — request-shape/
parsing/error-mapping), `test/chat_provider_test.dart` (16 — send/append,
missing-token error, backend-failure error, retry, new-chat reset, history-
load, conversation-open/switch, overlay-toggle, full reset), `test/
chat_sheet_test.dart` (11 — open shows greeting+prompts, scrim-tap-closes,
X-closes, suggested-prompt send + typing-indicator, input-bar send, New Chat
reset, History list + empty-state + back-arrow, conversation-switch loads
messages, send-failure shows Retry), `test/floating_chat_bubble_test.dart`
(4 — hidden-by-default, shows-on-`chatBubbleVisible`, hides-while-overlay-
open, tap-opens-sheet), `test/exercise_screen_test.dart` (2). `test/
support/fake_chat_service.dart` (naya test-double). `test/
nutribot_screen_test.dart` **delete** (screen khud delete ho gayi).
`bottom_nav_navigation_test.dart`/`home_screen_test.dart`/
`profile_screen_test.dart` mein NutriBot→Exercise renames + `ChatProvider`
wiring jahan zaroori tha (Profile ke Sign-Out/Delete-Account tests).
`flutter analyze` clean; **full frontend suite 443 pass, 0 fail**.

### Live verification (2026-09-11, user ne GEMINI_API_KEY add ki)

**Model-name fix — `gemini-2.5-flash` ab available nahi hai.** Pehla real
`POST /api/chat` call **502** deta tha — backend-log mein live Gemini-API ka
apna 404 tha: `"This model models/gemini-2.5-flash is no longer available
to new users. Please update your code to use models/gemini-3.6-flash..."`.
`geminiClient.js`'s `MODEL` constant **`gemini-3.6-flash`** pe update kiya
(same fast/cheap flash-tier, bas naam badla) — backend restart ke baad
turant kaam kar gaya. **Note for future**: Google ke flash-tier model-names
periodically rotate hote hain, agar dobara 404 mile to yehi ek jagah
(`geminiClient.js`'s `MODEL`) update karni hai.

**End-to-end real verified** (throwaway test-account, real MongoDB Atlas,
real Gemini — koi mock nahi): signup → 2 meals log kiye (Chicken Biryani
495kcal lunch, Gulab Jamun 100kcal snack) → `POST /api/chat {"message":
"Aaj kaisa raha?"}` → **200**, genuine Gemini reply jo **exact-sahi real
totals** quote karta hai (595 kcal, protein 28g/carbs 75g/fats 22g, dono
dish-names + meal-types sahi) — matlab retrieval → context → Gemini-prompt
chain sahi data pass kar rahi hai, hallucinate nahi kar rahi. `GET /api/chat/
conversations` aur `GET /api/chat/conversations/:id` dono sahi data dete
hain (title = first-message truncated, preview = last-message). Follow-up
message **same conversationId** ke sath ("Kitni baar biryani khaya maine?")
→ `history-query` intent sahi classify hua, `queryMealHistory()` se real
"1 baar, 495 kcal, 11 September" answer aaya — **dynamic dish-filtered
retrieval bhi live-confirmed**. Koi API-error, crash, ya malformed-response
nahi mila poore flow mein.

**Bug mila aur fix kiya isi verification ke dauran**: `DELETE /api/users/me`
(`userController.js`'s `deleteMe`) `MealLog` to cascade-delete karta tha
lekin **naya `ChatConversation` collection add karna bhool gaye the** — is
session mein add kiya gaya (`ChatConversation.deleteMany({ userId })`, same
pattern `MealLog` jaisa), warna deleted accounts ka chat-history orphaned
reh jata database mein. Naya test `meals.routes.test.js`'s
"account-deletion cascade regression" describe-block mein add hua
(cross-user isolation bhi check karta hai). Live-verify bhi kiya (test-
account delete → token turant 401 → backend suite **144/144 pass**, purana
143 + yeh naya test).

## NutriBot: App-Help Knowledge + Confirmed Profile-Update via Chat

**Add ho gaya (2026-09-11, same-day follow-up).** NutriBot mein 2 naye
intents — `app_help` aur `profile_update` — poori tarah backend
(`chatService.js`) mein, koi frontend-code-change nahi lagi (dekho neeche
"Kyun koi frontend change nahi lagi").

### 1. `app_help` — App-Features Ki Static Knowledge

`REPLY_SYSTEM` (Gemini call #2 ka system-prompt) mein ab ek naya
**`APP_FEATURES_KNOWLEDGE`** block permanently shamil hai — NutriX ke
har major feature (photo-classification pipeline, Manual Log, Home
Dashboard, History, Nutrition Insights, NutriBot khud, Exercise-placeholder,
Profile) ka short summary, CLAUDE.md se hi derive kiya gaya. Jab classifier
message ko `app_help` bolta hai (e.g. "photo se food kaise scan hota hai?",
"Insights kya hain?"), `gatherContext()` **koi retrieval nahi karta**
(`case 'app_help': break;` — context sirf `{intent: 'app_help'}` rehta
hai) — reply poori tarah is static-knowledge-block se generate hoti hai,
kabhi MealLog query nahi hoti is intent ke liye. Task-spec ke exact mutabiq:
"koi database-retrieval nahi chahiye is case mein, sirf static-knowledge".

**Maintenance note**: jab bhi koi user-facing feature meaningfully badle,
`APP_FEATURES_KNOWLEDGE` ko bhi CLAUDE.md ke sath sync rakhna hai — warna
NutriBot purani/galat feature-info dega.

### 2. `profile_update` — Multi-Turn Confirmed Profile-Change

**Design decision — yeh flow LLM-controlled NAHI hai end-to-end.** Gemini
ka kaam sirf **detect + extract** karna hai (call #1: intent = `profile_update`,
`updateField` + `updateValue` — already canonical-unit mein normalized,
e.g. "1.75m" → height 175). **Jo bhi actually decide karta hai ke update
ho ya na ho — bounds-validation, confirm/cancel state-machine, aur
confirm/applied/cancelled messages ka exact wording — sab plain
deterministic Node-code hai**, LLM se nahi. Isi wajah se "jab tak user
explicitly confirm na kare koi update nahi hota" ek genuine guarantee hai,
model ke "hopefully behave karega" pe depend nahi karta. (Yeh spec ke
"MANDATORY confirmation-step" requirement ko satisfy karne ka most-robust
tareeqa tha — deterministic templates kabhi mis-worded nahi ho sakte.)

**Flow** (`backend/services/chatService.js` mein sab, `backend/controllers/
chatController.js` orchestrate karta hai):

1. User: "Mera weight 70kg kar do" → Gemini call #1 detect karta hai
   `{intent: 'profile_update', updateField: 'weight', updateValue: 70}`.
2. `validateProfileUpdate(field, value, user)` — same bounds jo Setup
   screen enforce karta hai (dekho "Age/Height/Weight realistic bounds"
   decision upar): **age 1-120, height min-50cm (no max), weight/
   targetWeight 20-300kg**; `activityLevel`/`goal` apne enum-values
   (`sedentary/light/moderate/active`, `lose_weight/maintain_weight/
   gain_weight`) ke against check hote hain. Invalid ho to **turant reject**
   — koi confirmation offer nahi hoti, koi `pendingConfirmation` set nahi
   hota, reply clear reason deti hai (e.g. "weight must be 20-300"). Valid
   ho to **`ChatConversation.pendingConfirmation`** (naya schema-field,
   `{field, oldValue, newValue}`) is thread par set hota hai, aur bot ek
   deterministic-template confirmation-question deti hai: *"Confirm karein:
   **weight (kg)** ko **65** se **70** update karna chahte hain? ('haan'
   ya 'nahi' bolein)"*. **Koi Gemini call #2 nahi lagti is turn ke liye**
   (template already exact hai) — cheaper aur guaranteed-correct-wording
   dono.
3. **Agla message — pendingConfirmation exist karne par — intent-
   classification ko poori tarah bypass karta hai.** `chatController.js`'s
   `postChat()` sabse pehle check karta hai `convo.pendingConfirmation` —
   agar set hai, seedha `handleConfirmationResponse()` chalta hai
   (**koi Gemini call bilkul nahi**, na classify na generate) —
   `classifyConfirmResponse(message)` (keyword-based, exact-word-match on
   tokenized-text taake "normal" jaisa word galti se "no" match na kare)
   `'yes'` / `'no'` / `'unclear'` return karta hai:
   - **'yes'** → `applyProfileFields(user, {[field]: newValue})` (naya
     `backend/utils/applyProfileFields.js` — **PUT /api/users/setup wale
     `updateSetup` controller se shared helper hai**, literal HTTP self-call
     nahi — same save-logic + `isSetupComplete` recompute dono jagah se
     guaranteed-consistent) → user-doc genuinely update + save hota hai,
     `pendingConfirmation = null`, reply: *"Done! weight (kg) ko 70 par
     update kar diya hai."*
   - **'no'** → koi update nahi, `pendingConfirmation = null`, reply:
     *"Theek hai, update nahi kiya."*
   - **'unclear'** (e.g. user ne kuch aur pooch liya beech mein) →
     `pendingConfirmation` **wahi ka wahi rehta hai** (thread state
     persist), bot dobara pooch leti hai — taake ek ambiguous/unrelated
     message ko galti se naya-unrelated-query na samjha jaye (task-spec
     ka explicit concern), aur na hi silently-cancel ho jaye.

**`ChatConversation` model** mein naya `pendingConfirmation` sub-schema
(`{field (enum), oldValue (Mixed), newValue (Mixed)}`, default `null`) —
DB mein persist hota hai isliye multi-turn state conversationId ke through
naturally survive karta hai, koi in-memory/session state nahi chahiye.

**Kyun koi frontend change nahi lagi**: `ChatProvider.sendMessage()` already
`conversationId` ko current-conversation ke liye consistently pass karta
tha (pichle NutriBot task se) — yehi exact mechanism hai jo profile_update
ke multi-turn confirmation ko kaam karne deta hai. Chat-UI generically
jo bhi `reply` text aata hai wahi bubble mein render karti hai, isliye
confirmation-question/applied/cancelled messages bina kisi UI-change ke
sahi dikhti hain.

### Tests

`backend/tests/chatService.test.js` mein 3 naye describe-blocks (26 tests):
`app_help` (no-retrieval + static-knowledge-in-system-prompt asserted),
`validateProfileUpdate` (valid/rounds-age/out-of-bounds-har-field/no-upper-
height-bound/enum-valid-case-insensitive/enum-invalid/non-numeric/
unrecognized-field/null-field), `classifyConfirmResponse` (yes/no/unclear
variants, **aur ek regression-guard test ke "normal" jaisa word "no"
substring-match se galat-negative na bane**), `respondToMessage —
profile_update` (valid → confirmation-prompt + pendingUpdate + koi
`generateText` call nahi; invalid → rejection + koi pendingUpdate nahi),
`handleConfirmationResponse` (yes → applies + persists + koi Gemini call
nahi; no → cancels; unclear → pending rehta hai). `backend/tests/
chat.routes.test.js` mein 2 naye describe-blocks (real HTTP + real DB +
mocked-Gemini): `app_help` route-test, aur `profile_update` ka **poora
multi-turn flow real endpoints se** — detect→confirm-prompt→user-confirms
→DB-mein-genuinely-update (aur beech mein DB-check karke confirm kiya ke
confirm se PEHLE update nahi hua tha), cancel-case (DB unchanged), invalid-
value (turant reject, koi confirmation nahi), aur ek ambiguous-reply-
multi-turn-state-tracking test (pending persist hota hai, classify dobara
call nahi hoti, phir aakhir mein "haan confirm" se apply hota hai).
**Backend suite: 187/187 pass** (144 purane + 43 naye).

Frontend: koi naya test nahi lagi (koi frontend-code-change nahi thi) —
`flutter analyze` clean, **443/443 pass** unchanged.

### Live Verification (real Gemini, real MongoDB Atlas, no mocks)

User ne khud `GEMINI_API_KEY` confirm ki thi, is task mein backend restart
kar ke live-verify kiya (throwaway test-account, real setup-stats
weight=65):
- **(a) "App kaise kaam karti hai?"** → genuine Gemini reply, Photo Log +
  Manual Log + Home Dashboard sahi tarah explain kiye (`APP_FEATURES_
  KNOWLEDGE` se grounded, sahi).
- **(b) "Mera weight 70kg kar do"** → *"Confirm karein: weight (kg) ko 65
  se 70 update karna chahte hain?"* — is point pe `GET /api/users/me` se
  verify kiya weight **abhi bhi 65 hai** (koi premature update nahi).
- **(c) "haan"** → *"Done! weight (kg) ko 70 par update kar diya hai."* —
  `GET /api/users/me` se dobara verify kiya, **weight genuinely 70 ho
  chuka tha** (yehi endpoint Profile-screen bhi use karta hai, isliye
  Profile mein bhi yehi dikhta — Chrome-GUI se literally click nahi kiya
  ja saka is session mein, koi browser-automation-tool available nahi
  tha, lekin backend-level yeh **exact wahi code-path hai** jo chat-bubble
  se trigger hota).
- Cancel-path bhi live-check kiya: "Mera height 300 cm kar do" →
  confirm-prompt → **"nahi yaar"** → *"Theek hai, update nahi kiya."* →
  `GET /api/users/me` se confirm kiya height **165 hi raha** (unchanged).
- Test-account cleanup (`DELETE /api/users/me`) bhi kiya, server stop
  kiya.

## Open Items (Update) — Chat Food-Database Bhi Dummy Hai

**Add ho gaya (2026-09-11).** `backend/utils/foodDatabase.js`'s
`searchFoodDatabase()` (NutriBot ke "lookup"/"comparison"/"swap" intents ke
liye) **ek chhoti hardcoded 20-dish list hai**, `ml_service/config/
reference_data.py` se **unrelated/unsynced** — same tarah ka gap jo
`dummy_food_data.dart` (Manual Log) ka already tracked hai (dekho "Phase 5 —
Real Food Database" Open Item upar). Jab real Food-Database backend/API
bane (Phase 5), **teeno jagah** (`reference_data.py`, `dummy_food_data.dart`,
`foodDatabase.js`) ko ek hi consistent source se point karna hoga — abhi
teeno independent/hardcoded hain.

## Confirm & Log — Smart-Editable "Estimated Weight" (Plate-Size + Grams, Manual-Log-Pattern Reuse)

> **⚠️ SUPERSEDED (2026-12-12).** Small/Medium/Large chips + grams editor ki jagah ab
> `PortionQuestion` widget hai (pieces / katori-ya-plate / chamach). `plate_size.dart`,
> `plate_size_editor.dart` aur `plate_size_test.dart` delete ho gaye (backup zip mein hain).
> Dekho "47-Class Classifier + U-Net v2 + Photo-Suggests-User-Confirms Portions" section.

**Add ho gaya (2026-09-11).** Confirm & Log screen ka "Estimated Weight" row
pehle sirf static text tha (`'${weightGrams}g'`) — ab Manual Log jaisa hi
smart-editable hai: Small/Medium/Large chips + editable-grams field + +/-
stepper, sab kuch us dish ke **real Swedish-Food-Agency tiers** se, dummy
Manual-Log-scheme se nahi.

- **Backend ka `portion_size` auto-pre-select hota hai** — koi naya code
  nahi laga, `PlateSizeEditor`'s `selectedSize: _result.portionSize` seedha
  `AnalysisResult.fromJson()`'s `portion_size` field se aata hai (ml_service
  jo bhi guess kare, wahi chip automatically selected dikhti hai).
- Naya **`lib/utils/plate_size.dart`** — Manual Log ke `portionFitForGrams()`
  ka **algorithm-level analogue** (midpoint-boundary classification), lekin
  `DummyFood`'s 0.6x/1.6x/2.2x scheme se **generalize** kiya gaya, kisi bhi
  teen tier-grams (small/medium/large) ke against kaam karta hai —
  `PlateFit` enum, `plateFitForGrams()`, `gramsForPlateSize()`. **Koi naya
  hardcoded-range nahi** — "exceeds Large" ki boundary bhi purely arithmetic
  se derive hoti hai: chunke Swedish tiers evenly-spaced hain (small→medium
  aur medium→large dono 0.5x medium ka gap), ek "extrapolated next tier"
  (`large + (large - medium)`) nikal kar uska Large-ke-sath midpoint le liya
  — yehi task-spec ka "range = [previous-tier-boundary, next-tier-boundary]"
  hai, literally implement kiya.
- `models/analysis_result.dart`'s `DishNutritionPer100g` mein ab
  `smallPortionG`/`largePortionG` bhi hain (pehle sirf `mediumPortionG`) —
  saare 10 dishes ke liye **`reference_data.py`'s `_tiers()` output ke exact
  values** (biryani 150/300/450, aloo_gobi/aloo_mutter 88/175/262, bhindi/
  bhutta/mutton_chops 75/150/225, gulab_jamun 32/65/98, gajar_ka_halwa
  50/100/150, chicken_wings 90/180/270, chicken_roast 100/200/300 — CLAUDE.md
  ke "Weight/Calorie Estimation" section se already-documented values, sirf
  Dart-side mirror mein add kiye). Naya `recalculateForWeight()` — same
  per_100g × weight/100 math jo `recalculateForDish()`/`calculate_nutrition()`
  already karte hain, bas dish-identity constant rakhta hai, sirf weight
  badalta hai.
- Naya **`lib/widgets/plate_size_editor.dart`** (`PlateSizeEditor`) —
  Manual Log ke `AddedItemCard` jaisa hi interaction-pattern (`MealTypeChip`
  size-chips + debounced numeric `TextField`), lekin `CartLine`/`DummyFood`
  se independent — generic/reusable widget, future mein Manual Log khud bhi
  isay adopt kar sakta hai Phase-5-unification ke baad. **+/- stepper bhi
  naya hai** (10g per tap) — Manual Log mein nahi tha, is task ki apni
  requirement thi.
- `_ConfirmLogScreenState`'s `_onPlateSizeSelected()`/`_onGramsEdited()` —
  Manual Log ke `_selectSize()`/`_editGrams()` ka exact structural mirror:
  chip-tap → us tier ke grams pe snap + recalculate; grams-edit →
  `plateFitForGrams()` se re-classify → doosri tier ke range mein ho to
  selector **auto-switch** + floating SnackBar hint ("This looks like a
  Large portion"); Large-ceiling se bhi zyada ho to selector **Large pe
  clamp** (grams honour hoti hain, change nahi hoti) + "This exceeds our
  Large portion size" hint. Har edit `_manualCalories` override clear karta
  hai (stale na rahe) aur naya `_isWeightManuallyAdjusted` flag set karta
  hai — "Confirm & Log" ka `isManuallyAdjusted` payload ab isay bhi include
  karta hai (pehle sirf dish-correction/calorie-edit count hote thay).
  Dish manually badalne par (`_pickDish`) yeh flag reset ho jata hai (naya
  dish apna fresh AI-determined weight leke aata hai).

**Tests**: naya `test/plate_size_test.dart` (8 — tier-boundary
classification, exceeds-Large derivation, ek unevenly-spaced-tiers
defensive-case). `test/confirm_log_screen_test.dart` mein naya group (11
tests) — backend `portion_size` se auto-select (small/medium/large teeno),
chip-tap se snap+recalculate, manual grams-edit se recalculate, +/-
stepper, doosri-tier mein auto-switch + hint (Large aur Small dono
directions), exceeds-Large case, in-range-edit mein koi hint nahi,
aur `isManuallyAdjusted` payload check. Purane weight-display assertions
(`'300g'` jaisi) ko `'300'` (grams-field ke andar) + chip-selection checks
se update kiya (`analyzing_screen_test.dart` mein bhi ek jagah), aur dish-
picker-search test ko `.last` TextField-finder chahiye hua (ab base-screen
pe permanently ek grams-TextField maujood rehta hai, jo pehle nahi tha).
`flutter analyze` clean, **full frontend suite 462 pass, 0 fail** (backend
untouched, is task mein koi backend-change nahi lagi).

**Live-verified**: real `POST /analyze` (ml_service, `Gulab_Jamun_2.jpg`) →
`{"portion_size":"large","weight_grams":98,...}` — exactly `dishReferenceData
['gulab_jamun'].largePortionG` (98) se match karta hai, confirm karta hai
ke ml_service aur Dart-side tiers genuinely consistent hain. Poora Chrome-
click-through is session mein possible nahi tha (koi browser-automation
tool available nahi), lekin widget-tests `ConfirmLogScreen` ko real-shaped
`AnalysisResult` ke sath directly exercise karte hain — same code-path jo
real `/analyze` response se chalta.

## NutriBot — Humanized + Language-Mirroring Replies, English Greeting

**Add ho gaya (2026-09-11, same-day follow-up).** User-feedback: "NutriBot
ka response bohot robotic hai", "jis language mein poochun usi mein jawab
aana chahiye", "starting message English mein ho".

- `backend/services/chatService.js`'s **`REPLY_SYSTEM`** (Gemini call #2 ka
  system-prompt) mein 2 naye guidance-points add hue:
  - **Language mirroring**: user jis language/script mein likhe (English,
    Roman-Urdu, Urdu script, waghera), NutriBot usi mein reply de — pehle
    hardcoded "Roman-Urdu/English mix" instruction tha, ab dynamic hai.
  - **Sound human, not robotic**: warm/casual tone, stiff-corporate-
    templated phrasing avoid, reply-opening mein natural variation (har
    baar same pattern se shuru na ho), halka casual filler allowed
    (overdo nahi).
- `frontend/lib/providers/chat_provider.dart`'s client-only greeting-bubble
  (`_greeting`) Roman-Urdu se **English** mein badal diya ("Hi! I'm
  NutriBot. Ask me anything about your logged meals...") — yeh message
  kabhi Gemini se round-trip nahi hoti (pure client-side seed), isliye
  is decision se independent hai ke conversation aage kis language mein
  chalti hai.
- **Deliberately UNCHANGED**: `profile_update` confirmation-flow ke
  deterministic-template messages (`Confirm karein...`/`Done!...`/`Theek
  hai, update nahi kiya.`) — woh jaan-boojh kar Gemini-generated nahi hain
  (correctness-guarantee ke liye, dekho "NutriBot: App-Help Knowledge +
  Confirmed Profile-Update via Chat" section), isliye language-mirroring
  unpe apply nahi hoti abhi — future polish ke liye flagged, is task ka
  scope nahi tha.

**Tests**: koi naya assertion `REPLY_SYSTEM`'s exact wording pe depend nahi
karta tha, isliye backend suite unaffected (**187/187 pass**). Frontend:
`test/chat_sheet_test.dart` ke 2 greeting-text assertions Roman-Urdu se
English pe update kiye. `flutter analyze` clean, **462/462 pass**.

**Live-verified real Gemini se** (throwaway test-account): English message
("Hey, how are you doing today?") → poori tarah English, warm/conversational
reply ("Hey! I'm doing great, thanks for asking...", follow-up question
ke sath — robotic nahi lagta). Roman-Urdu message ("yar aaj mera din kesa
raha nutrition k lehaz se?") → poori tarah Roman-Urdu reply, sahi tarah
bataya ke aaj koi meal log nahi hui (real data-check, invent nahi kiya).
Test-account cleanup kiya.

## Confirm & Log: Calories Read-Only + NutriBot Bubble/Overlay UI Fixes

**Add ho gaya (2026-09-12).** User ne live-testing mein 3 gaps flag kiye
pichle "Confirm & Log Smart-Editable Weight" aur "NutriBot Floating Bubble"
kaam ke baad:

### 1. Confirm & Log — Calories/Macros Ab Fully Read-Only

"Total Nutrients Estimated" card ke "kcal" ke paas jo pencil/edit-icon tha
(`_editCalories()` dialog kholta tha, manual override deta tha) **poori
tarah hata diya gaya**. Ab calories **hamesha** `_result.calories` se seedha
render hoti hain — grams (Estimated Weight editor se) badalne par
`recalculateForWeight()` khud calories/protein/carbs/fats sab recompute kar
deta hai, koi alag manual-calorie-override path nahi bacha. Protein/Carbs/
Fats ka pehle bhi koi edit-icon nahi tha (`_MacroLabel` sirf display),
isliye sirf calories-icon hi remove karna tha.

`_manualCalories` field + `_editCalories()` method + unka `AlertDialog`
poori tarah delete — `isManuallyAdjusted` payload ab sirf
`_isManuallyCorrected || _isWeightManuallyAdjusted` (dish-correction ya
weight-edit) check karta hai, calorie-override wala OR-branch gaya.

**Test**: purana "editing calories via the pencil icon overrides the
total" test hataya (feature khud gone), naya "calories/macros are
read-only — no edit icon on the nutrients card" test — confirm karta hai
sirf EK `edit_rounded` icon bacha hai (dish-pencil), `'Edit calories'`
dialog kabhi nahi khulta.

### 2. Floating Chat-Bubble — Bottom-Nav Se Upar, Proper Spacing

`floating_chat_bubble.dart`'s bottom-offset formula update hui — floor
`96.0` se **`104.0`** (nav-clearance `76` + naya `gap` `28`) ho gaya, aur
device ka apna bottom-safe-area-inset (`MediaQuery.padding.bottom`) bhi
additively include hua (gesture-nav/notch phones ke liye). Isse bubble
consistently bottom-nav-bar se ek visible gap ke sath float karta hai,
overlap-jaisa nahi lagta.

### 3. Chat-Overlay — Bottom-Sheet Se Bilkul Naya "True-Centered-Modal" Design

**Pehle**: `showModalBottomSheet(FractionallySizedBox(heightFactor: 0.8))`
— poori-width, sirf top-corners rounded, bottom-nav-bar tak cover kar
deta tha (default modal-barrier full-screen hota hai).

**Ab** (`chat_sheet.dart` poora rewrite): `showChatSheet()` ab koi
Navigator-route (`showDialog`/`showModalBottomSheet`) use nahi karta —
apna khud ka **`OverlayEntry`** manage karta hai, direct `Overlay.insert()`
se. Isi wajah se:
- **Equal margin har-side** — ek `Padding(all: 24)` seedha card ko wrap
  karta hai, koi `Center`+`ConstrainedBox` nahi (jo asymmetric gaps de
  sakta tha) — card jitni jagah bachti hai wahi fill karta hai, isliye
  4-taraf margin literally exact-equal hai by construction.
- **Bottom-nav hamesha visible + tappable** — overlay ka `Positioned.fill`
  ek `bottom: _bottomNavClearance + safeAreaBottom` (76 + safe-area) reserve
  karta hai jahan **kuch bhi paint nahi hota** (na dim-barrier, na card) —
  is strip mein koi widget hi nahi hai is overlay ki taraf se, isliye
  hit-testing seedha neeche wale asal bottom-nav tak fall-through hoti hai,
  woh genuinely dabaya ja sakta hai. Yeh ek routed-dialog (`showDialog`
  waghera) se possible nahi tha — uska barrier hamesha ek single full-
  screen widget hota hai, usme se ek specific-rectangle "carve out" karke
  neeche transparent-aur-interactive chhodna structurally mushkil hai.
- **Rounded corners sab-taraf se** — `Material(borderRadius:
  BorderRadius.circular(24))` (pehle sirf `vertical(top:...)` tha, drag-
  handle bhi hata diya — woh bottom-sheet ka affordance tha, centered-
  dialog ke liye irrelevant).

**Bug mila aur fix kiya isi rework ke dauran**: pehla draft ek top-level
`OverlayEntry? _activeChatOverlay` static-variable se "already open" guard
karta tha — **widget-tests mein yeh state test-runs ke beech leak ho raha
tha** (pehla test kabhi sheet close nahi karta, isliye static non-null reh
jata, aur HAR baad wala test `showChatSheet()` ko no-op treat karta —
resulting mein sirf pehla test pass hota, baaki 10 fail). Fix: guard ab
`ChatProvider.overlayOpen` (per-provider-instance state, jo har test mein
naturally fresh hota hai) se hota hai, koi bare top-level static nahi.
Isi tarah ek doosra bug bhi mila: production call-site
(`floating_chat_bubble.dart`) `appNavigatorKey.currentContext` (Navigator
ka apna element — uske Overlay ka ANCESTOR hai, descendant nahi) se
`Overlay.of(context)` call kar raha tha, jo "No Overlay widget found"
crash deta — fix: `NavigatorState.overlay` getter directly use kiya
(`appNavigatorKey.currentState.overlay`), koi ancestor-search nahi chahiye.
`showChatSheet()` ab optional `overlay` param leta hai isi ke liye —
test-harness (jiska context genuinely Overlay ke descendant mein hota
hai) omit kar sakta hai, production call-site explicitly pass karta hai.

**Tests**: `chat_sheet_test.dart` (11 tests, sab pehle se the) — koi naya
test nahi laga, sirf underlying bugs fix hone se sab pass hone lage.
`floating_chat_bubble_test.dart` ka "tapping the bubble opens the chat
sheet" test bhi ab pass hota hai (pehle Overlay-crash se fail tha).

**Chrome click-through is session mein bhi possible nahi hua** (koi
browser-automation tool available nahi, jaisa pichle "Confirm & Log
Smart-Editable Weight" section mein bhi flag kiya gaya tha) — `flutter run
-d chrome` background mein relaunch kiya taake user khud interactively
test kar sake, lekin verification widget-tests (upar) se hi hui hai, jo
in exact widget-trees/interactions ko directly exercise karte hain.

`flutter analyze` clean; **full frontend suite 462 pass, 0 fail** (backend
untouched — is task mein koi backend-change nahi lagi).

## Node → ml_service Proxy (`POST /api/meals/analyze`) — Auth + Rate-Limit In Front of ml_service

> **UPDATE (2026-12-12):** neeche jis "dormant" direct path (`AnalyzeService`,
> `fake_analyze_service.dart`, `analyze_service_test.dart`, `ApiConfig.mlServiceBaseUrl`)
> ka zikr hai, woh ab **delete** ho chuka hai (backup zip mein). Sirf Node-proxied path bacha hai.

**Add ho gaya (2026-09-12).** Task-brief ka CURRENT STATE claim ("AnalyzingScreen
mein dummyAnalysisResult hardcoded hai, real API call nahi ho rahi") **factually
galat nikla** — `analyzing_screen.dart` pehle se hi real `AnalyzeService.
analyzeImage()` (direct Flutter → ml_service) call kar raha tha, koi dummy/delay
nahi tha (dekho "Camera/Log Flow → ml_service Connect" section, live-verified
2026-08-20). Yeh discrepancy user ko surface ki gayi (`AskUserQuestion` se) —
user ka jawab: **"Rate-limiting/auth ml_service call pe lagani hai"** — matlab
asal wajah yeh thi ke `ml_service`'s `/analyze` ka apna koi auth/rate-limit nahi
hai, aur woh JWT ke peeche laana chahte thay. Isi confirmation ke baad kaam
proceed hua.

**Architecture — ab DO paths exist, dono jaan-boojh kar:**
1. **Direct** (purana, `AnalyzeService` → ml_service seedha) — ab **dormant**,
   koi screen isay call nahi karti, lekin file delete nahi ki gayi (dormant
   rakha, jaisa `dummy_food_data.dart` jaisi files bhi purani rakhi jaati hain).
2. **Node-proxied** (naya, is task ka asal kaam) — `AnalyzingScreen` ab isi ko
   use karta hai. `POST /api/meals/analyze` (`backend/routes/mealRoutes.js`) →
   `protect` (JWT) → `analyzeLimiter` (20 req/15min, naya
   `backend/middleware/rateLimiter.js` entry) → `uploadSinglePhoto('photo')`
   (naya `backend/middleware/upload.js`, multer memory-storage, 10MB limit,
   image-mimetype-only `fileFilter`) → `mealController.js`'s naya
   `analyzePhoto` controller → naya `backend/services/mlServiceClient.js`'s
   `forwardToMlService()` (Node's native `fetch`/`FormData`/`Blob` — Node
   25.9.0 ships these via undici, koi axios/node-fetch/form-data package
   add nahi ki) forwards the file to ml_service's real `/analyze` (field
   renamed `photo` → `file`, jo ml_service expect karta hai) aur ml_service ka
   response (status + body) **verbatim** client ko return karta hai — koi
   transformation nahi, chahe success ho ya ml_service ka apna
   `HTTPException`-shaped error (400/422). ml_service unreachable/misconfigured
   hone par hi Node apna khud ka `503 {message: "..."}` deta hai — yeh ek
   alag failure-class hai jo ml_service kabhi khud nahi deta.

**Flutter side**: `MealService` mein naya `analyzePhoto({token, imageBytes})`
method — `AnalyzeService.analyzeImage()` ka multipart-shape mirror, bas
`Authorization: Bearer <token>` header ke sath aur `/api/meals/analyze`
(Node base URL) ko target karta hai. `AnalyzingScreen` ab `MealService`/
`TokenStorage` optional constructor params leta hai (`ConfirmLogScreen` jaisa
established DI pattern) — `_runAnalysis()` pehle `TokenStorage.readToken()`
karta hai (missing token → clean "You need to be logged in..." error-card,
crash nahi), phir `MealService.analyzePhoto()` call karta hai.
Error-parsing dual-shape-aware hai (`_analyzeErrorMessage()`) — Node ke apne
errors `{message}` shape mein aate hain (401/400-missing-file/503), ml_service
ke pass-through errors `{detail}` shape mein (400-bad-image/422-no-food) —
dono cover hote hain.

**Backend tests** (`backend/tests/mealAnalyze.routes.test.js`, naya, 8 tests,
`jest.mock('../services/mlServiceClient')` — koi real network call kabhi
nahi): 401 no-token, 400 no-file, 400 non-image file, 200 success verbatim
pass-through (aur forwarded buffer/mimetype/filename assert), 422 pass-through
unchanged, 400 pass-through unchanged, 503 on `ML_SERVICE_UNAVAILABLE`, aur
ek genuinely-unexpected error 500 hi surface karta hai (503 mein silently
swallow nahi hota). **Backend suite: 195/195 pass** (187 purane + 8 naye).

**Frontend tests**: `test/services/meal_service_test.dart`'s naya
`analyzePhoto` group (5 tests) — multipart-shape + full-response parsing,
ml_service `detail`-shape 422, Node `message`-shape 503, 401, network-failure.
`test/analyzing_screen_test.dart` — saare existing fakes (`fakeAnalyzeService`
waghera) `MealService`-backed naye fakes se replace hue
(`test/support/fake_meal_service.dart`'s naye `analyzeMealService()`/
`unrecognizedAnalyzeMealService()`/`lowConfidenceAnalyzeMealService()`/
`failingAnalyzeMealService()`), har test ab `tokenStorage: FakeTokenStorage()
..savedToken = 'fake-token'` inject karta hai, aur ek naya "no token in
storage" test add hua. `test/support/fake_analyze_service.dart` (purana,
`AnalyzeService`-based) ab dormant hai — koi test isay import nahi karta,
lekin delete nahi kiya (`AnalyzeService` khud dormant hai, uske apne
`test/services/analyze_service_test.dart` unit-tests abhi bhi pass hote hain).

`flutter analyze` clean; **full frontend suite 468 pass, 0 fail**.

**Step 3 verify kiya (ConfirmLogScreen)**: `dummyAnalysisResult` ab bhi
`_ConfirmLogScreenState.initState()` mein ek fallback hai (`widget.
initialResult ?? dummyAnalysisResult`) — lekin yeh **sirf tab** use hota hai
jab screen `initialResult` diye bina direct/preview-mode mein khuli ho.
`AnalyzingScreen` hamesha real `AnalysisResult` (Node-proxy se) pass karta hai
— real flow mein koi dummy value kabhi nahi feed hoti dish/weight/calories/
macros mein.

**Correction on the task's premise**: task ne kaha tha "dummyAnalysisResult
removed — document karo" — yeh galat premise thi, kabhi hataya nahi gaya
kyunke woh kabhi real-flow mein tha hi nahi (upar dekho). Is task ne sirf
naya Node-proxy path add kiya aur `AnalyzingScreen` ko us par switch kiya.

## Exercise Tab — Full Home-Workout Feature (No Equipment)

> **⚠️ SUPERSEDED (2026-12-16).** Challenges, "Your Plan Today" ka alag logic, body part /
> goal screens aur Custom Plan Builder hata diye gaye. Dekho "Exercise — Ek Plan" section.

**Add ho gaya (2026-09-12).** Bottom-nav "Exercise" tab pehle sirf ek
"coming soon" placeholder thi (dekho "NutriBot Becomes a Real Gemini-RAG
Chatbot..." section — us waqt yeh explicitly future-feature flag hui thi).
Ab ek poora, "Home Workout — No Equipment"-style full-featured workout
experience hai, user ke apne profile data (gender/age/goal — `ProfileProvider`
se, jo backend `User.js`/HealthMetrics se aata hai) se personalized. **Koi
backend/API involved nahi** — sab exercise data local/hardcoded hai, task-spec
ke explicit requirement ke mutabiq.

### Data layer — `lib/data/exercise_data.dart`

**64 exercises**, 8 body parts × 8 har ek (Abs & Core, Arms, Chest, Back,
Legs & Glutes, Shoulders, Full Body, Cardio), beginner/intermediate/advanced
mein mixed. Har `Exercise` mein `name`/`bodyPart`/`level`/`duration`/`rest`/
`instructions`/`commonMistakes`/`musclesWorked`/`goal`/`suitableGender`/
`minAge`/`maxAge`/`lowImpact` hain — `id` ek getter hai (`name` se derive
hota hai), taake har jagah manually id-tracking na karni pade.

**Evidence base (ACSM-grounded, code-comments mein documented)**:
- Compound, multi-joint bodyweight moves (push-ups/squats/lunges/dips) ko
  `build_muscle` goal ke liye prioritize kiya — ACSM resistance-training
  guidance compound lifts ko hypertrophy/strength ke liye favor karti hai.
- `burn_fat`-tagged exercises higher-rep/shorter-rest, cardio-dominant hain
  (jumping jacks, burpees, mountain climbers, high knees) — HIIT work:rest
  ratios se consistent.
- `Exercise.lowImpact` flag — koi jumping/plyometric loading nahi. Har
  jump-based move ka same body-part list mein ek low-impact alternative
  hai (Jumping Jacks -> Marching in Place, High Knees -> Standing Toe Taps,
  Butt Kicks -> Step Touch, Jump/Squat variants -> unke non-jump base
  version) — ACSM 40+/joint-sensitive users ke liye reduced-impact options
  recommend karta hai.
- **Koi exercise gender-restricted nahi** (bodyweight training ACSM ke
  mutabiq gender-specific nahi hoti) — gender sirf personalization mein
  *emphasis* badalta hai (neeche dekho), individual exercises available
  rehte hain sabke liye.

**6 Challenge Packages** (`ChallengePackage` class, `challengePackages`
list) — Full Body Blast, Core Crusher, Upper Body Power, Fat Burner HIIT,
Flexibility & Stretch, Beginner Kickstart. Har package apna `pool`
(relevant body-parts/goal se filtered `allExercises`) rakhta hai, aur
`_generatePlan()` **30-day day-by-day plan** generate karta hai — 4
exercises/day, cycling through the pool, **har 7th din rest day** (ACSM:
programmed recovery 30-day continuous program mein adaptation support
karta hai, overtraining-risk kam karta hai). "Flexibility & Stretch" ka
pool `full_body`-tagged low-impact stretch/mobility exercises se aata hai
(Cat-Cow, Child's Pose, Hip Flexor Stretch, waghera — inhi exercises se
`full_body` body-part bhi apna 8-exercise quota poora karta hai).

### Personalization — `lib/utils/exercise_personalization.dart`

- **`intensityLevelForAge(age)`** — age < 25 -> `advanced` (higher intensity
  allowed), 25-40 -> `intermediate` (moderate), age > 40 -> `beginner`
  (joint-friendly/low-impact) — task-spec ke exact age-bands.
- **`workoutTimingForLevel(level)`** — beginner 25s work/30s rest (task-spec
  ke "20-30 sec" range ka midpoint), intermediate 40s/20s, advanced 60s/15s.
- **`personalizedPlanToday()`** — "Your Plan Today" card ke liye: goal se
  body-part emphasis (`gain_weight` -> chest/back/legs/arms/shoulders
  compound work; `lose_weight` -> cardio/full_body/abs; maintain ->
  balanced mix), gender se emphasis widen (female -> `legs` add — glute/core
  emphasis; male -> `chest` add — upper-body/compound emphasis — **exclusion
  nahi, sirf weighting**, koi exercise kisi gender ke liye hide nahi hoti),
  age se level-filter + (`age > 40` par) low-impact-only preference jab
  kaafi options available hon. Pure/deterministic function — HealthMetrics/
  `ProfileProvider` se `gender`/`age`/`goal` read karke caller pass karta
  hai, kabhi hardcode nahi.

### Providers (task-spec ke explicit requirement ke mutabiq)

- **`ExerciseProvider`** (`lib/providers/exercise_provider.dart`) — active
  challenge progress (`ChallengeProgress` per challenge-id: `startedAt` +
  `completedDays` set, `currentDay()` next-incomplete-day compute karta
  hai) aur saved custom plans (`CustomPlan` list, "Build Your Own Plan" se).
  In-memory only (baaki providers jaisa hi pattern, koi backend abhi nahi)
  — `reset()` `main.dart`'s app-wide `MultiProvider` mein registered hai,
  aur `profile_screen.dart`'s Sign-Out **aur** Delete-Account dono flows
  mein call hota hai (`ChatProvider.reset()` jaisa hi treatment — is data
  ka koi backend-refetch nahi hota jo stale state ko naturally overwrite
  kar de, isliye dono jagah explicit reset zaroori tha).
- **`WorkoutSessionProvider`** (`lib/providers/workout_session_provider.dart`)
  — active-timer state machine: `WorkoutPhase` enum (`idle/ready/working/
  resting/complete`), current exercise/set index, remaining seconds,
  paused-flag. **Pure/testable design**: `tick()` method har second UI se
  call hota hai (`Timer.periodic` se) — `tick()` khud real-time pe depend
  nahi karta, isliye tests real timers ke bina direct `tick()` calls se
  poori state-machine verify kar sakte hain (dekho neeche Tests section).
  Voice cues (`TtsService.speak()`) state-machine ke andar hi sahi moment
  pe fire hote hain — "Get ready!" (start), "Go!" (ready->working), halfway
  cue, last-5-seconds countdown ("5"/"4"/.../"1"), "Great job! Rest now."
  (work->rest), "Next up: [name]" (rest -> next exercise), "Great job!
  Workout complete." (session end). **Screen-scoped, not app-wide** —
  `WorkoutTimerScreen` apna khud ka instance banata hai (`sessionProvider`
  injectable param tests ke liye) taake har naya workout clean state se
  shuru ho, stale cross-session state na ho.

### TTS — `flutter_tts` (task-spec ka option, `text_to_speech` se zyada
maintained/stable nikla)

`pubspec.yaml` mein `flutter_tts: ^4.2.0` add hui. `lib/services/
tts_service.dart`'s `TtsService` abstract interface + `RealTtsService`
(real `FlutterTts` wrapper) — established injectable-service pattern
(`TokenStorage`/`AuthService` jaisa) taake `WorkoutSessionProvider` ke
unit-tests real platform-channel TTS ko kabhi na chuein (`FakeTtsService`
tests mein spoken-phrases record karta hai).

### Screens

- **`exercise_screen.dart`** (poori tarah rewrite) — hub, 6 sections ek
  hi scrollable page mein: Challenge Packages (horizontal scroll cards,
  har ek apna color/icon/tagline/duration ya `Day N/30` agar started),
  Your Plan Today (personalized card + Start button), Train by Body Part
  (2-column grid, 8 cards), Train by Goal (horizontal 3 cards, 🔥/💪/🏃
  emoji task-spec ke exact mutabiq), "Build Your Own Plan" button.
  Bottom-nav/FAB scaffolding (mealService/tokenStorage DI-forwarding)
  unchanged rehta hai.
- **`challenge_detail_screen.dart`** — 30-day day-by-day list (rest-days
  marked), "Start Challenge" button, per-day "Go"/"Redo" (unlocked jab
  tak `day <= currentDay`), day-complete hone par `ExerciseProvider.
  completeDay()`.
- **`body_part_workouts_screen.dart`** — `DefaultTabController` + `TabBar`
  ([Beginner] [Intermediate] [Advanced]), har tab us body-part/level ki
  exercise-list.
- **`goal_workouts_screen.dart`** — curated 5-6 exercise list for a goal.
- **`exercise_detail_screen.dart`** — "How to do it": numbered
  instructions, common-mistakes (✕ bullets), muscles-worked chips, "Start
  Exercise" button -> `WorkoutTimerScreen`. `queue` param poori session
  (single exercise, challenge-day, ya custom/personalized plan) carry
  karta hai — dikhne wali instructions sirf `exercise` (usually
  `queue.first`) ki hoti hain.
- **`workout_timer_screen.dart`** — circular countdown (`CircularProgressIndicator`
  ke upar overlaid remaining-seconds text), current set/exercise, rotating
  motivational text (`motivationalMessages`, pure `elapsed ~/ 4` index se
  computed — koi extra state nahi), Pause/Resume + (resting hote hue)
  Skip Rest buttons, workout-complete end-screen.
- **`custom_plan_builder_screen.dart`** — body-part `FilterChip` multi-select,
  difficulty/duration `ChoiceChip`s, gender/age read-only fields (Profile
  se), "Generate Plan" (duration-se-exercise-count heuristic:
  work+rest×3-sets se per-exercise seconds nikaal kar total-duration ko
  divide karta hai, 3-12 clamp), generated list (Save/Start), aur "Your
  Saved Plans" (`ExerciseProvider.customPlans`, tap se start/re-access —
  task-spec ka "dobara access ho" requirement).

### Tests

`test/exercise_data_test.dart` (13) — 60+ exercises, har body-part/level
covered, har body-part mein 8+ exercises + mixed levels, non-empty
instructions/mistakes/muscles, valid bodyPart/level/goal values, unique
ids, high-impact-has-low-impact-alternative check, `exercisesForGoal`,
ChallengePackage pool/30-day-plan/rest-day generation. `test/
exercise_personalization_test.dart` (16) — age-band mapping, per-level
timing, goal-body-part mapping, full `personalizedPlanToday()` scenarios
(young-male-losing-weight, 45-year-old-low-impact-only, female-legs-emphasis,
age-range-respected, deterministic, never-empty). `test/
exercise_provider_test.dart` (12) — challenge start/complete/current-day/
isolation/notify, custom-plan save/delete, `reset()`. `test/
workout_session_provider_test.dart` (14) — ready->working->resting->next-
set->next-exercise->complete full state-machine walk (hand-computed tick
counts, all passed first try), halfway/countdown/next-exercise TTS cues,
pause/resume, skipRest, reset — sab `tick()` ko directly call karte hain
(no real `Timer`, isliye fast+deterministic). `test/exercise_screen_test.dart`
(rewrite, 7) — sections render, saare 6 challenge-packages horizontal-scroll
se milte hain (`dragUntilVisible`, tall-viewport pattern
`home_screen_test.dart` jaisa), 8 body-part cards, challenge-tap/body-part-tap/
custom-plan-builder-tap navigation, avatar->Profile.
`bottom_nav_navigation_test.dart`/`home_screen_test.dart` ka purana
`exerciseMarker`/assertion ("Exercise feature coming soon") naye hub ke
"Challenge Packages" heading se replace hua. `profile_screen_test.dart` mein
`ExerciseProvider` MultiProvider mein add hui (Sign-Out/Delete-Account ab
isay `context.read` karte hain).

**Backend** — `backend/services/chatService.js`'s `APP_FEATURES_KNOWLEDGE`
(NutriBot ke `app_help` intent ke liye static knowledge, dekho "NutriBot:
App-Help Knowledge..." section) update hui — Exercise tab ki purani "not
built yet" line ab poore feature ka accurate summary hai, taake NutriBot
users ko is baare mein sahi jawab de (us section ke apne "Maintenance
note" ke mutabiq: jab feature meaningfully badle, isay CLAUDE.md ke sath
sync rakhna hai). Backend suite unaffected (195/195 pass — koi logic-change
nahi, sirf ek prompt-string).

`flutter analyze` clean; **full frontend suite 528 pass, 0 fail** (468
purane + 60 naye). Backend **195/195 pass**.

## Confirm & Log — "+ Add More Food" (Multi-Item Meal, Scan or Manual)

**Add ho gaya (2026-09-16).** User ne bola: jab koi photo se ek dish log kar
raha ho, usay usi meal mein **aur khana add** karne ka bhi option milna
chahiye — camera se scan kar ke bhi, aur manually bhi.

`confirm_log_screen.dart` ab primary (photo-analyzed) dish ke sath-sath ek
**"+ Add More Food"** button rakhta hai — tap karne par ek choice-sheet
khulti hai (`log_choice_sheet.dart`'s "Scan Food (Photo)" / "Log Manually"
options ka hi visual pattern, apna separate private copy — is sheet ke
options/copy thoda alag hain isliye share nahi kiya):

- **"Scan Food (Photo)"** — `AnalyzingScreen`/`LogScreen` ki poori
  navigation/state-machine ko reuse **nahi** kiya (unki 60+ tests
  ko touch kiye bina, aur unka "X"/"Cancel" jaisa exit-flow logic
  `popUntil(isFirst)` is add-more context mein galat hota — poori stack
  clear kar deta, jabke yahan sirf ConfirmLogScreen pe wapis aana hai).
  Iski jagah seedha `image_picker` se photo liya jata hai, aur wahi
  `MealService.analyzePhoto()` (Node-proxied, dekho "Node → ml_service
  Proxy" section) directly call hota hai — chhota inline loading-spinner
  button pe, koi separate screen navigate nahi hoti. Result recognized ho
  to `_extraItems` list mein add ho jata hai; unrecognized ("other") ho to
  SnackBar se bataya jata hai "Log Manually" try karne ko (add nahi hota).
- **"Log Manually"** — Manual Log ke `dummy_food_data.dart` (`dummyFoods`,
  24 dishes) se hi ek searchable bottom-sheet — `confirm_log_screen.dart`'s
  apne existing `_pickDish()` dish-picker jaisa hi UI pattern (search field +
  filtered `ListView`), lekin source `dishReferenceData` (10 supported
  dishes) ki jagah `dummyFoods` (24 dishes) hai. Pick karte hi Medium
  portion pe seedha add ho jata hai (`CartLine(food)` se) — resize-editing
  scope mein nahi rakhi (time-budget), sirf remove (✕) kiya ja sakta hai.

**Data model**: naya local `_ExtraFoodItem` (dono sources — scanned
`AnalysisResult` aur manual `CartLine` — se ek uniform shape mein convert
hota hai, taake "Additional Items" list aur log-loop ko source-branching na
karni pade). "ADDITIONAL ITEMS" section extra items ki list dikhata hai
(naam + grams + kcal + ✕ remove), aur jab bhi extras hon ek "Logging N
items · X kcal total" summary line "+ Add More Food" ke neeche dikhti hai.

**Backend — koi schema-change nahi.** `MealLog` single-dish-per-document
hai (koi "meal with multiple dishes" concept exist nahi karta) — isliye
"Confirm & Log" ab primary dish ke liye ek `POST /api/meals` ke baad,
**har extra item ke liye bhi apna alag `POST /api/meals`** call karta hai
(sab same `mealType`, sequential awaits). Yeh ek deliberate modeling
choice hai (backend badalne ki zaroorat nahi thi) — Home/History dono
already per-meal-type multiple entries ko sahi se aggregate karte hain,
isliye ek "meal" jo 3 alag dishes se bana ho woh 3 separate `MealLog`
documents ke tor par dikhta/count hota hai (per-item breakdown hi milta
hai, ek-combined-total-row nahi — accepted trade-off).

**Tests**: `test/confirm_log_screen_test.dart` mein naya "+ Add More Food"
group (6 tests) — choice-sheet options dikhna, "Log Manually" se item add
hona (naam/grams/kcal + "Logging 2 items" summary), search filter karna,
remove se list/summary clear hona, multiple items ek-ek kar ke add hona,
aur "Confirm & Log" par primary + saare extra items ke liye alag-alag
`POST /api/meals` calls verify hona (dish-names + grams + `isManuallyAdjusted:
true` extras ke liye). "Scan Food (Photo)" ka real-camera path tests mein
exercise nahi hua — `image_picker`'s platform-channel `flutter test` mein
available nahi hai, `log_screen_test.dart` bhi isi wajah se apne capture-
button ko tap nahi karta — established pattern hai, is task ne bhi wahi
follow kiya. `flutter analyze` clean; **full frontend suite 534 pass, 0
fail** (528 purane + 6 naye). Backend untouched (195/195 pass, is task
mein koi backend-change nahi lagi).

## Out-of-Scope/Low-Confidence Cards English + Out-of-Scope Card Redesign + Streak Icon Fix

**Add ho gaya (2026-09-17).** User ne live-testing mein 3 gaps flag kiye:

1. **Out-of-scope aur low-confidence messages ab English mein hain**, Roman-
   Urdu ki jagah — `analyzing_screen.dart` ke `_OutOfScopeCard`
   ("This isn't one of our supported dishes.") aur `_UncertainResultCard`
   (guess + "This prediction isn't confident enough..."), plus
   `confirm_log_screen.dart`'s defensive/unreachable-in-real-flow fallback
   strings (not-recognized heading, fallback message, low-confidence
   nudge banner) — sab consistency ke liye English kiye gaye, chahe woh
   real-flow mein kabhi trigger na hon.

2. **Out-of-scope card redesign — [Log Manually] + [Retry] ab, [Cancel]
   nahi, aur icon/dismiss-X dono red.** Pehle is card mein sirf [Log
   Manually]/[Cancel] the, koi Retry nahi (dekho "Analyzing-Screen:
   Out-of-Scope..." section — purana reasoning tha "out-of-scope dish ki
   property hai, retry se same 'other' aayega") aur koi top-right dismiss-X
   nahi tha. User ne explicitly yeh redesign maanga:
   - Card ka icon ab `Icons.cancel_rounded` (red cross, `AppColors.error`)
     hai — purana amber `no_meals_rounded` icon replace hua.
   - Doosra button ab **"Retry"** hai ("Cancel" ki jagah), `_backToCamera`
     behavior ke sath (same jaisa non-food/uncertain cards ka Retry —
     `LogScreen` pe wapis, scan-frame se dobara photo lo) — sirf label-
     change nahi, actual retry-behavior bhi.
   - Top-right dismiss-**X** ab is card pe bhi dikhta hai (`showChrome`
     mein `_outOfScope` add kiya), aur **red** hai (baaki cards ka X white
     hai) — poore capture-flow se exit karne ka tareeqa (`popUntil(isFirst)`,
     unchanged behavior, sirf ab out-of-scope se bhi accessible hai).
   `_CircleIconButton` mein naya optional `color` param add hua (default
   white) isi ke liye.

3. **Home Dashboard's Weekly-Consistency streak — 🔥 emoji ki jagah ab
   real `Icon`.** `weekly_consistency_card.dart`'s streak label pehle
   literal `'🔥 $streak-Day Streak'` string thi — user ke live-test
   environment mein emoji render nahi ho raha tha (khaali tofu-box dikh
   raha tha, screenshot se confirm hua). Fix: `Icons.
   local_fire_department_rounded` (Row mein Text ke sath) — Material icons
   hamesha reliably render hote hain, emoji glyphs system/font-dependent
   hain. Same pattern jo is app mein pehle bhi establish hai (Goal cards
   ka 🔥/💪/🏃 emoji abhi bhi wahan hai kyunke task-spec ne explicitly
   emoji maange thay — yahan koi aisi requirement nahi thi, isliye reliable
   Icon choose kiya).

**Tests**: `test/analyzing_screen_test.dart`'s out-of-scope group rewrite
hua (naye assertions: red cross icon + color check, "Retry" text, red
dismiss-X + color check, dismiss-X se exit) — "confident nahi" jaisi
Roman-Urdu substring-checks bhi English strings pe update hue.
`test/confirm_log_screen_test.dart` ke defensive-path assertions
(not-recognized heading, low-confidence nudge banner text) English pe
update hue. `test/home_screen_test.dart`'s streak assertion ab plain text
+ `Icons.local_fire_department_rounded` check karta hai, emoji nahi.

`flutter analyze` clean; **full frontend suite 534 pass, 0 fail**
(koi naya test count nahi badla — sirf existing assertions/behavior
update hue, koi naya scenario nahi tha add karne ko). Backend untouched.

## Dish-Edit-Pencil Confidence Gate, Humanized NutriBot, Missed-Main-Meal Insight, Barcode Scanning

**Add ho gaya (2026-09-17).** Chaar alag-alag items ek session mein.

### 1. Confirm & Log — dish-name pencil hides once the AI is confident

`confirm_log_screen.dart`'s dish-name row ka Edit-pencil (jo `_pickDish()`
manual-correction sheet kholta hai) pehle **hamesha** dikhta tha, chahe
confidence kitni bhi high ho. Ab ek naya `showEditDish` guard:
```dart
final showEditDish =
    !recognized || _isManuallyCorrected || _result.confidence < lowConfidenceThreshold;
```
Matlab: unrecognized ("other") result, ek already-manually-corrected result
(dobara correct karne ka option chahiye), ya genuinely low-confidence
(`< lowConfidenceThreshold`, 75%) result — teeno cases mein pencil dikhta
hai. High-confidence (>=75%) result par **hidden** — high-confidence
prediction ko second-guess karne ka invite nahi dena chahiye. Calories/
macros ka pehle se hi koi edit-icon nahi tha (dekho "Confirm & Log: Calories
Read-Only" section) — yeh sirf dish-name pencil ke liye tha.

`test/confirm_log_screen_test.dart` mein naya group ("dish-correction
pencil — hidden once the AI is confident enough", 5 tests) — high-confidence
hides it, low-confidence (60%) shows it, dish-correction/search/no-op tests
`lowConfidenceBiryani` (60%) fixture se rewrite hue (pehle default 92%
fixture use karte thay, jo ab khud pencil hide kar deta).

### 2. NutriBot — Home dashboard ke liye ek naya "missed main meal" Insight

**In-app Insight card** approach chosen (user se `AskUserQuestion` se confirm
kiya — ek naya real OS push-notification system banane ki bajaye, existing
rule-based Insights system reuse kiya, dekho "Rule-Based Nutrition Insights"
section).

`backend/utils/insightRules.js` mein naya rule — agar user ne breakfast/
lunch/dinner mein se koi ek (ya zyada) us meal ke typical window ke baad tak
nahi log kiya, ek `missed-main-meal` (`type: 'prompt'`) card banta hai,
English mein: *"Looks like you haven't logged breakfast today. Regular
meals help keep your energy and metabolism steady, so try not to skip
them."* (ya multiple missed meals ho to "breakfast, lunch or dinner" jaisa
join). Window-thresholds: breakfast 11am, lunch 4pm, dinner 9pm PKT (naye
`MISSED_BREAKFAST_HOUR_PKT`/`MISSED_LUNCH_HOUR_PKT`/`MISSED_DINNER_HOUR_PKT`
consts). Sirf tab check hota hai jab **kam-az-kam ek meal already logged ho
aaj** (`todayMealCount > 0`) — ek totally-empty day already `no-meals-today`
card se cover hota hai (upar dekho, "Rule-Based Nutrition Insights" section),
usay duplicate/redundant nahi karna tha.

`buildInsights()` ka signature naya optional `todayMealTypes` param leta hai
(`string[]`, default `[]`) — `insightsController.js`'s `getInsights()` ab
`todayMeals.map((meal) => meal.mealType)` isay pass karta hai.

**Tests**: `insightRules.test.js`'s default `run()` fixture ko `todayMealTypes:
['breakfast','lunch','dinner']` diya (taake baaki saare pehle-se-maujood
tests is naye rule se spuriously affect na hon), naya "missed main meal"
describe-block (6 tests) — window-not-passed-yet no-card, missing-past-window
names-it, logged-means-no-card, multiple-missed-meals joined message,
partial-missed (sirf dinner naam aata hai), aur empty-day `no-meals-today`
ke sath collide nahi karta. **Backend suite: 201/201 pass** (195 purane + 6
naye).

### 3. NutriBot ka apna app-help knowledge (Barcode Scan) — abhi update nahi ki

Note: `backend/services/chatService.js`'s `APP_FEATURES_KNOWLEDGE` block
(NutriBot ke `app_help` intent ke liye, dekho "NutriBot: App-Help Knowledge"
section) is task mein Barcode-Scan feature ke liye update **nahi** kiya gaya
— future maintenance-pass mein isay bhi sync karna hai (us section ka apna
"jab feature meaningfully badle, CLAUDE.md ke sath sync rakho" note).

### 4. Barcode Scanning — "+" choice sheet ka 3rd option

Task-spec ek generic barcode-scanning brief tha jo galat assumptions kar
raha tha (ek "FoodItem" model, ek single "Food Log Screen" jisme Manual-
Entry/Image-Scan button-row ho) — na koi `FoodItem` model exist karta hai,
na koi aisa button-row (asal flow: bottom-nav "+" `showLogChoiceSheet()`,
`log_choice_sheet.dart`, "Scan Food (Photo)"/"Log Manually" `ListTile`s).
User se `AskUserQuestion` se confirm kiya: (a) "Barcode Scan" isi choice-
sheet ka 3rd option ban jaye, (b) OpenFoodFacts data existing `DummyFood`
model pe map ho (naya model nahi), (c) caching `shared_preferences` se ho
(already project dependency).

- **`pubspec.yaml`**: `mobile_scanner: ^5.0.0` (resolved 5.2.3).
- **Android**: `AndroidManifest.xml` mein `<uses-permission
  android:name="android.permission.CAMERA" />` add hui (check kiya, pehle
  se nahi thi).
- **iOS**: `Info.plist` mein `NSCameraUsageDescription` **already** thi
  (photo-analysis feature ke liye) — koi change nahi laga (task-spec ke
  apne "only if not already present" rule ke mutabiq).
- **`lib/screens/barcode_scanner_screen.dart`** (naya) — full-screen
  `MobileScanner`, green rounded-rectangle scan-overlay + "Place barcode
  within the frame" text, AppBar torch-toggle (`MobileScannerController`'s
  `ValueListenableBuilder<MobileScannerState>`), boolean `_handled` flag
  double-trigger se bachata hai, success par `Navigator.pop(barcode)`.
  Camera-permission-denied (ya koi bhi scanner-error) `errorBuilder` se
  ek clean message-card dikhata hai, crash nahi.
- **`lib/services/barcode_service.dart`** (naya) — `BarcodeService.lookup
  (barcode)` Open Food Facts (`GET https://world.openfoodfacts.org/api/v0/
  product/{barcode}.json`, no API key) call karta hai, response ko
  `DummyFood` pe map karta hai (`product_name`→name, `energy-kcal_100g`/
  `proteins_100g`/`carbohydrates_100g`/`fat_100g`→macros, missing → 0,
  category `'Scanned'`). `status != 1`, missing/empty name, ya poori tarah
  empty `nutriments` (non-food heuristic) → `null` (not-found — spec ke
  "non-food = not-found" instruction ke mutabiq, dono cases collapse ho kar
  same `null` return karte hain, koi distinguishing signal spec khud nahi
  deta tha). Network-timeout/connection-failure/malformed-JSON →
  `BarcodeLookupException` (readable message). Result `shared_preferences`
  mein cache hota hai (`barcode_cache_v1_<barcode>` key) — dobara wahi
  barcode scan karne pe instant, koi re-fetch nahi. Cache read/write dono
  try/catch mein wrapped (corrupted-cache ya SharedPreferences-unavailable
  environment mein bhi lookup crash nahi karta, sirf re-fetch/no-cache pe
  fall back karta hai).
- **`lib/screens/manual_log_screen.dart`** — naya optional `initialFood`
  param — diya jaye to screen seedha "Confirm Your Meal" cart-state pe
  khulti hai (us food ke sath pre-added), warna normal browse-state.
- **`lib/widgets/log_choice_sheet.dart`** — 3rd `_ChoiceTile` ("Barcode
  Scan", `Icons.qr_code_scanner_rounded`). Naya
  `runBarcodeLookupFlow(context, {barcode, mealType, barcodeService})`
  (public — testability ke liye split kiya `_runBarcodeFlow` se, jo sirf
  scanner-screen push karta hai phir isay call karta hai): loading-dialog
  → `BarcodeService.lookup()` → found → `ManualLogScreen(initialFood:)`;
  not-found/non-food (dono `null`) → SnackBar "Product not found. Please
  enter details manually." → plain `ManualLogScreen`; lookup-exception →
  SnackBar us exception ke message ke sath, koi navigation nahi.
  `LogChoiceFab`/`showLogChoiceSheet()` dono ab optional `BarcodeService?`
  param lete hain (established DI pattern, tests ke liye).

**Tests**: `test/services/barcode_service_test.dart` (naya, 6 — found-
mapping-with-missing-macro-defaults, status-0-not-found, no-name-not-found,
empty-nutriments-not-found, network-failure-exception, malformed-JSON-
exception). `test/manual_log_screen_test.dart` mein naya `initialFood` group
(2 — lands-on-cart-pre-added, no-initialFood-still-browse). `test/widgets/
log_choice_sheet_test.dart` (naya, 3 — found→ManualLog-with-food, not-found→
SnackBar+plain-ManualLog, exception→SnackBar-no-navigation) — `runBarcode
LookupFlow()` ko directly test karta hai (real camera-screen ko drive karne
ki zaroorat nahi, jo platform-channel maangta hai). **Gotcha mila aur fix
kiya**: teeno tests same barcode use kar rahe thay — `shared_preferences`'
test-mock plugin isi test-process ke andar tests ke beech state persist
karta hai, isliye 2nd test 1st test ka cached result padh raha tha (uska
apna mocked HTTP response kabhi hit hi nahi hota tha) — ismein ek genuine
hang paida ho gaya (`pumpAndSettle` kabhi settle nahi hota, kyunke wrong
branch ka UI render ho raha tha jo expected finder se match nahi karta,
retry-loop indefinitely chalta raha). Fix: `setUp(() =>
SharedPreferences.setMockInitialValues({}))` + har test apna alag barcode
number use karta hai — **yeh established pattern hai future kisi bhi test
ke liye jo `BarcodeService`/`shared_preferences`-backed cache chuye**, is
codebase mein pehli baar `setMockInitialValues` use hua hai.
`test/home_screen_test.dart`/`test/history_screen_test.dart` ke FAB-sheet
tests mein "Barcode Scan" text-assertion add hui.

**Scope note**: `barcode_scanner_screen.dart` ka apna dedicated smoke-test
nahi likha gaya — `mobile_scanner`'s real camera-widget platform-channel
maangta hai jo `flutter test` mein available nahi, aur ek meaningful mock
setup (method+event channel dono) is task ke time-budget se bahar tha.
Iski jagah `runBarcodeLookupFlow()` ko seedha test kiya (upar dekho), jo
scanner-ke-baad ka poora lookup/routing/error-handling logic cover karta
hai — sirf camera-widget ka apna rendering untested reh gaya (visually
verify karne ke liye ek real device/emulator chahiye hoga).

`flutter analyze` clean; **full frontend suite 544 pass, 3 fail** (pre-
existing `history_screen_test.dart` date-flakes, is session se unrelated,
dekho upar "Onboarding Overflow Fix..." section mein pehli baar documented).
Backend **201/201 pass**.

## Pending Items (Full-Project Audit, 2026-11-30)

> Poore project ka audit kiya gaya (code + CLAUDE.md). Neeche saari cheezein jo
> abhi adhoori/dummy hain. Jab koi item ho jaye, `[x]` karo aur relevant section
> mein detail likho.

- [x] **Manual Log meal save nahi karta — HIGHEST PRIORITY.** **Ho gaya
      (2026-12-13)** — har item ke liye `POST /api/meals` (`entryMethod:
      'manual'`), Barcode bhi isi se save hota hai. Dekho "Manual Log — Real
      Food List" section. (Purani detail:) `_logMeal()` sirf snackbar dikhata tha
      ("Manual logging isn't connected to the backend yet."). Isay
      `MealService.logMeal()` (`POST /api/meals`) se wire karna hai — har
      `CartLine` ke liye ek MealLog (Confirm & Log ke "+ Add More Food" jaisa
      pattern), selected `mealType` ke sath, success par Home pe wapis.
      **Barcode Scan flow bhi isi pe khatam hota hai**, isliye woh bhi abhi
      kuch save nahi karta — yeh fix dono ko solve karega.
- [x] **Teen alag food databases, unsynced** — **ho gaya (2026-12-13)**: NutriBot
      bhi ab `ManualFood` parhta hai (dekho "Commit cb7586b ke baad: NutriBot Food
      List, Language, Dark Theme, History Test" section). Purani detail: — `ml_service/config/
      reference_data.py` (analyze pipeline — **2026-12-12 se
      `NutriX_Dish_Data_Final.csv` se, 46 dishes**; Dart ka `dishReferenceData`
      isi ka mirror hai, test CSV se check karta hai),
      Manual Log ka `ManualFood` collection (**2026-12-13 se**
      `final_consolidated_dataset.xlsx` se, 2,488 foods; 46 photo dishes CSV
      se match karti hain — `dummy_food_data.dart` delete ho gaya) aur
      `backend/utils/foodDatabase.js` (NutriBot, 20 dishes). Baaki:
      NutriBot ko bhi `ManualFood` pe point karna.
- [x] **Unused `FoodNutrition` model/collection** — `backend/models/FoodNutrition.js`
      **delete** (2026-12-12, backup zip mein). Atlas ki khaali collection ko
      chheda nahi gaya.
- [x] **Reminders sirf local UI-state hain** — ho gaya (2026-12-13), ab account mein
      save + phone notification (dekho "Meal Reminders — Backend + Phone Notifications").
- [x] **Profile photo local-only** — ho gaya (2026-12-14), ab MongoDB mein save hoti hai
      (dekho "Profile Photo — MongoDB Mein Save"). `MealLog.imageUrl` abhi bhi populate
      nahi hota (khane ki photos save nahi hotin) — **DECISION (2026-12-14): yeh
      kaam nahi karna**, photos sirf analysis ke liye; report mein likhna hai (dekho
      "FYP Report Mein Kya Likhna Hai").
- [x] **"Export Personal Data"** — ho gaya (2026-12-14) as **Export Report** (PDF,
      download + email; 2026-12-23 se seedha Downloads + kam history pe bhi report). Dekho "Export Report — Diet PDF" section. Diseases abhi nahi.
- [x] **Terms & Conditions / Privacy Policy** — ho gaya (2026-12-15). Asli text
      `legal_document_screen.dart` mein, app ke asal behaviour se (photos save
      nahi, kya store hota hai, Gemini / Atlas / Gmail / Open Food Facts, delete
      account). Team ne likha, lawyer ne review nahi kiya. Data ka tareeqa badle
      to text aur "Last updated" date bhi badlo.
- [x] **Gemini API ki umar ki shart** — ho gaya (2026-12-15), app 18+ only. Dekho
      "18+ Only" section. (Free/paid Gemini key check nahi hua; Privacy Policy mein
      free tier wali baat likhi hai.)
- [x] **NutriBot `APP_FEATURES_KNOWLEDGE` outdated** — ho gaya (2026-12-13), Barcode
      Scan, "+ Add More Food", food lookup aur Monthly Plan add hue. — `backend/services/
      chatService.js` mein Barcode Scan feature (aur "+ Add More Food") ka
      zikr nahi hai. CLAUDE.md ke sath sync karna hai.
- [x] **NutriBot profile-update confirmation templates** — ho gaya (2026-12-13),
      ab English ya Roman Urdu (user ke apne alfaaz se). (`Confirm
      karein...`/`Done!...`/`Theek hai...`) hamesha Roman-Urdu hain —
      language-mirroring in pe apply nahi hoti.
- [x] **Dark theme incomplete** — ho gaya (2026-12-13), dekho naya section. — kuch chhote accents (password eye-icon
      waghera) abhi bhi light-only `AppColors.textMuted` use karte hain;
      Exercise ki naye screens ka bhi dark-mode audit karna hai.
- [~] **Heuristic thresholds** — 2026-12-12 ko gate 0.03 + Rule A 0.95
      2,558 photos pe measure hue, aur fixed 0.15/0.30 ki jagah per-dish
      coverage cut-offs (~38 photos/dish) aa gaye; `LOW_CONFIDENCE_THRESHOLD`
      hat gaya. Baaki: cut-offs weighed Pakistani photos se check karne hain,
      `PLATE_IN_KATORI = 2` andaza hai, frontend `minConfidenceForResult` (40%)
      / `lowConfidenceThreshold` (75%) abhi purane hain.
- [ ] **Classifier weaknesses** — (11-class model ke numbers; 47-class model
      mein pulao apni class hai aur biryani/pulao look-alike pair
      `alternative_dish` deta hai) pulao → biryani silent-miss (75.9%), aur
      in-scope `other` false-positive ~14% (4/28). Retrain-set mein aur
      pulao negatives + in-scope variety chahiye. Gulab jamun ki real
      test-image bhi repo mein nahi hai.
- [x] **Macros reference values** — ho gaya (2026-12-12): `reference_data.py` CSV se banta hai, har
      dish ke macros + source; 3 proxy dishes (aloo keema, chicken white karahi, mutanjan) report mein.
- [~] **Google Sign-In on Chrome/web** — 2026-12-14 se web pe Google ka apna
      button (ID token deta hai), code + tests ho gaye; Chrome mein asli login
      user ne check karna hai (Cloud Console origin `http://localhost:8080`).
      iOS sirf config-level verified hai (Mac nahi tha).
- [ ] **Untested on real device**: `barcode_scanner_screen.dart` (camera
      widget), Exercise timer TTS, NutriBot centered-overlay — sab widget-tests
      se hi verify hue, real device/emulator click-through baaki.
- [x] **3 flaky `history_screen_test.dart` tests** — ho gaya (2026-12-13), wajah
      PKT vs UTC tareekh thi. (date-dependent) — fix
      karne hain taake suite fully green ho.
- [x] **Exercise data local-only** — ho gaya (2026-12-13), ab account mein save hota hai
      (dekho "Exercise Progress — Backend Mein Save" section). Purani detail: — challenge progress / custom plans
      `ExerciseProvider` in-memory hain, restart pe reset ho jate hain
      (backend persistence nahi).
- [x] **Dormant code cleanup** — `AnalyzeService` + test/fake, `plate_size*`,
      `ApiConfig.mlServiceBaseUrl`, `FoodNutrition.js` delete (2026-12-12),
      backup: `Desktop/NutriX_unused_code_backup_2026-12-12.zip`.
      `dummyAnalysisResult` preview-fallback abhi bhi hai (jaan-boojh kar).
- [x] **Uncommitted local changes** — commit `cb7586b` (2026-12-13); LAN IP
      `.104` pehle hi `e788c8d` mein tha. Purani detail: — `api_config.dart` (LAN IP
      `192.168.1.107` → `.104`), `backend/package-lock.json`,
      `frontend/pubspec.lock`. IP machine-specific hai — commit se pehle
      decide karo (ideally env/config-driven banao).
- [x] **Food list cross-check — FINAL (2026-12-15).** User: `final_consolidated_dataset.xlsx`
      updated aur cross-verified hai, yehi final hai. Check: 2,488 rows, koi duplicate naam
      nahi, Atlas se 100% match (naya import zaroori nahi), `NutriX_Macros_Check.xlsx` ki
      175 nayi values lagi hui hain (un mein 48 ka bharosa "Kamzor"). Report mein disclose:
      79 rows ki kcal unke macros (4C+4P+9F) se kaafi kam (mostly soups/sauces), 2 rows 0 kcal
      (paani), 1,305 rows bina source.

- [x] **Diseases / health conditions (diabetes, BP) — NAHI banani.** User ka faisla
      (2026-12-16): feature bilkul khatam; app koi bimari collect nahi karti. Dobara
      suggest mat karo. (Terms ka "doctor se poochein" wala disclaimer rehta hai.)

- [ ] **Gemini free tier = 20 requests/din** (gemini-3.6-flash, pooray project ke liye;
      2026-12-16 ko 429 se pata chala). Har NutriBot message 1-2 requests. Demo/deploy se
      pehle: billing enable karo ya kam limit wala plan socho. Quota khatam ho to chat
      "couldn't respond" dikhati hai.
- [x] **Folder ki safai (2027-01-01, user ke kehne pe).** Hata diya (sab git history mein hai, commit `81a6806`
      tak): `master_prompt.md`, `phases.md`, `NutriX_App_47_Classes_Prompt.md`, root ki 3 mp3, `exercise_animations/`
      (app `frontend/assets/exercise_motion/` use karti hai), `design/`, `frontend/tool/`, aur `frontend/macos|linux|windows`
      (app sirf Android / iOS / web hai). Phase 3/4 report files Recycle Bin mein. Purane `.pth` backups
      (`ml_service/models/`) nahi chhede, woh git mein nahi hain.
- [ ] **Testing phase** — Status Tracker ka aakhri item; end-to-end manual
      QA + FYP report ke liye final evaluation numbers.
      - Help & Support se ek test message bhejo aur check karo ke
        nutrixapp.fyp@gmail.com inbox mein aaya (asli email abhi nahi bheji gayi).

## Status Tracker

- [x] Classification model trained — **47-class (46 dishes + `other`), integrate 2026-12-12** (pehle 11-class, 90.12%, 2026-09-03), dekho "47-Class Classifier + U-Net v2..." section
- [x] UNet trained — **v2 (efficientnet-b0, non-food fine-tune 2026-12-04), integrate 2026-12-12**
- [x] Weight-estimation approach finalized — **ab "photo suggests, user confirms"** (2026-12-12; pehle hybrid plate-ratio)
- [x] Phase 0 — Project scaffolding (Flutter frontend/ + Provider, Node backend/, Python ml_service/, git + GitHub remote, folder structure)
- [x] Phase 1 — Backend foundation (User/MealLog/FoodNutrition schemas, JWT+bcrypt auth API with signup/login/forgot-password/reset-password, input validation, rate-limiting)
- [x] Phase 2 — ML inference API (`POST /analyze` in ml_service/: EfficientNet-B0 classify -> UNet segment -> ellipse-fit plate detect -> portion lookup -> nutrition calc)
- [x] Phase 3 — Frontend screens (Flutter): Splash, Onboarding, Signup/Login/Forgot-Password,
      User Setup, Home Dashboard, History, Camera capture (Log -> Analyzing -> Confirm & Log),
      Profile & Settings (+ Reminders, Account & Security, Change Email, Stats Edit). Sab
      Provider-backed dummy/static data pe bani thin, koi backend call nahi. (NutriBot us waqt
      abhi ek UI-shell nav-tab thi — ab real Gemini-RAG chatbot + floating bubble hai, dekho
      neeche wali bullet.)
- [x] Backend setup — **UPDATE (2026-09-12)**: Node backend ab ml_service ko
      internally call karta hai (`POST /api/meals/analyze` proxy, JWT auth +
      rate-limit ke liye) — Flutter isi Node-proxied path se photo bhejta
      hai ab, dekho "Node → ml_service Proxy" section above. Purana direct
      Flutter→ml_service path (`AnalyzeService`) dormant hai.
- [x] Frontend-backend integration (**poora, 2026-12-25:** reminders, profile photo, exercise progress bhi ab backend pe; 2FA/biometrics hata diye) — Signup/Login/Google-Sign-In/Forgot-
      Password/Reset-Password/User-Setup/Home-Dashboard-load/Session-
      Persistence(Splash-routing)/Sign-Out/Account-Deletion/Meal-Logging
      (POST-GET-PATCH-DELETE /api/meals + Home Dashboard consumption
      data)/Camera-Log-Flow (real `POST /analyze` -> Confirm & Log ->
      real meal-log persist) connected (2026-08-19/20, see "Phase 4
      (Shuru)", "User Setup + Home Dashboard Real Backend Se Connect",
      "Session Persistence, Setup-State Routing, Sign Out Fix, Account
      Deletion", "Meal Logging Backend + Dashboard Integration",
      "Camera/Log Flow → ml_service Connect", "History Screen Real
      Backend Se Connect", aur "Profile Photo, Dark Theme, Change
      Email/Password Backend, History Per-Day Status Fix" sections
      above). **Update (2026-08-22)**: Change Email/Change Password ab
      real backend se connect hain (`PUT /api/users/email` /
      `PUT /api/users/password`, naye endpoints). **Update (2026-09-12)**:
      Camera-Log-Flow ab Node-proxied hai (`POST /api/meals/analyze`, JWT +
      rate-limit) — dekho "Node → ml_service Proxy" section above. Baaki
      abhi dummy hain: 2FA/biometrics/reminders (backend mein exist hi nahi
      karte abhi), profile-photo upload (local-state only, no Cloudinary/
      backend storage — see below).
- [x] **Nutrition Insights feature (2026-09-08)** — rule-based suggestion cards.
      `GET /api/insights` (Node), `healthMetrics.js` + `insightRules.js` utils,
      `InsightsService`/`InsightsProvider`/`InsightsScreen`/`InsightCard` (Flutter).
      No LLM. **Structure**: Insights is a Home Dashboard section (top-2 +
      "See all") that opens the full list as a standalone route (Back-arrow
      → Home) — no bottom-nav tab. Dekho "Insights: Home-Section + Standalone
      Route" section above.
- [x] **NutriBot → real Gemini-RAG chatbot + global floating chat bubble
      (2026-09-11)**. Bottom-nav "NutriBot" tab **hata di gayi**, uski jagah
      "Exercise" placeholder tab (future feature, UI-only). NutriBot ab
      poori app mein ek persistent floating bubble se ek 80%-height overlay
      kholti hai (`showModalBottomSheet`), `@google/genai` (`gemini-2.5-
      flash`) se do-call RAG pipeline (classify-intent → retrieve-real-
      MealLog-data → generate-reply), `POST /api/chat` +
      `GET /api/chat/conversations[/:id]` (JWT-protected), conversation-
      history MongoDB mein persist hoti hai. `searchFoodDatabase()` abhi
      dummy hai (Phase 5 Open Item, dekho upar). Dekho "NutriBot Becomes a
      Real Gemini-RAG Chatbot + Global Floating Chat Bubble" section above.
- [x] **Exercise tab — full home-workout feature (2026-09-12)**. Bottom-nav
      "Exercise" placeholder replaced with a complete "Home Workout, No
      Equipment"-style feature: 6 challenge packages (30-day plans),
      profile-personalized daily plan (gender/age/goal-driven), 8 body-part
      workout lists (3 difficulty tabs each), goal-based curated workouts,
      a guided exercise timer (circular countdown + `flutter_tts` voice
      cues), and a custom-plan builder. 64 ACSM-grounded exercises, all
      local/hardcoded (no backend). `ExerciseProvider` +
      `WorkoutSessionProvider`. Dekho "Exercise Tab — Full Home-Workout
      Feature (No Equipment)" section above.
- [ ] Testing

## Exercise — 30-Day Monthly Plan (Light / Moderate / Heavy)

**v1 (2026-12-09), v2 redesign (2026-12-12)** — Scheeza ki feedback ke baad: v1 mein din
pe sirf "5 exercises" likha tha (kaunsi, yeh nahi), bottom-nav nahi tha, aur plan baaki
Exercise features se connected nahi tha. v2 teeno fix karta hai. Existing feature extend
kiya hai, kuch replace nahi.

- **Logic — `lib/utils/monthly_plan.dart`** (pure, tested):
  - `suggestPlanLevel()`: score = activity (0-3) + BMI adj (obese -2, overweight/underweight -1)
    + age adj (>40 -1, >55 -2) → <=1 Light, 2 Moderate, >=3 Heavy. Reasons UI pe chips hain.
  - `generateMonthlyPlan()`: Light 3 / Moderate 4 / Heavy 5 workout days per week, 4/5/6
    exercises per day (week 3+ mein +1). Body parts `emphasizedBodyParts(goal, gender)` se
    rotate (wahi helper jo "Your Plan Today" use karta hai — `exercise_personalization.dart`).
    Plan ka apna level pehle; sirf ±1 level fallback (Light mein advanced kabhi nahi, Heavy mein
    beginner kabhi nahi). Stretches (`isStretch`: Stretch/Pose/Flow) workout mein nahi aate —
    rest day ki "active recovery" mein aate hain. Low-impact only: Light ya age>40 ya BMI>=30.
  - `estimatedMinutes()` timer ke mutabiq (exercises × 3 sets × (work+rest)).
    `estimatedKcal()` = MET × kg × hours (Compendium calisthenics: 2.8 / 3.8 / 8.0) — estimate.
- **State — `ExerciseProvider`**: `chosenLevel` (null = auto), started, completed days.
  **SharedPreferences mein persist** (app restart survive karta hai, theme jaisa
  fire-and-forget pattern), `loadPersistedMonthlyPlan()` `main.dart` mein. `reset()`
  (sign-out/delete) saved data bhi clear karta hai. Level badalne par progress reset —
  progress ho to confirm-dialog.
- **Completion bug-fix**: `WorkoutTimerScreen`/`ExerciseDetailScreen` mein naya optional
  `onComplete` — sirf tab fire hota hai jab timer poora ho (X dabane par nahi). Monthly plan
  isi se din complete karta hai. (Challenge packages abhi bhi purana "return = complete"
  pattern use karte hain — unchanged chhoda, chaho to wahan bhi `onComplete` laga sakte ho.)
- **UI**:
  - `monthly_plan_screen.dart` — bottom-nav + FAB (Exercise tab selected, DI forwarding),
    hero banner (level, progress ring, next workout + Start), "Why this level" card,
    level chips, Week 1-5 sections, har din pe exercises ke naam + minutes, NEXT badge, lock.
  - `plan_day_screen.dart` (naya) — din ki exact exercises (3 × Ns, body part, low impact),
    minutes, ≈kcal, exercise tap → existing `ExerciseDetailScreen` (how-to), Start Workout →
    existing timer; future days locked; rest day pe stretches.
  - `exercise_screen.dart` — top pe monthly banner (progress bar); plan start hone ke baad
    **"Your Plan Today" monthly plan ka agla din dikhata hai** (dono kabhi alag nahi bolte).
  - `home_screen.dart` — minimal preview row (aaj ka focus + exercise names + minutes).
- **Tests**: `monthly_plan_test.dart` (30 — suggestion, level rules, no stretches,
  har goal×level×age×BMI×gender combo mein poore din, estimates, persistence),
  `monthly_plan_screen_test.dart` (12 — nav, hero, names, confirm-dialog, day screen,
  lock, rest day, timer `onComplete` fire/no-fire, hub connection). Home tak pohnchne wale
  test wrappers mein `ExerciseProvider` zaroori hai.
- **Known (pre-existing, not touched)**: `app_bottom_nav.dart` aur `body_part_card.dart`
  test-font (Ahem) ke saath 360px se kam width pe overflow report karte hain — har screen pe,
  is feature se pehle bhi. Real fonts ke saath 400px pe visually check kiya, theek hai.
  **UPDATE (2026-12-14):** bottom nav theek ho gaya — Chrome ki patli window mein bhi
  65px overflow aa raha tha. Ab har item `Expanded` (barabar hissa) + `FittedBox`
  (scaleDown), beech mein "+" ke liye 64px. `test/widgets/app_bottom_nav_test.dart`
  240/320/400/1200px pe check karta hai (purane code pe 240 aur 320 fail hote the).
  `body_part_card.dart` abhi bhi waisa hi hai.

## 47-Class Classifier + U-Net v2 + Photo-Suggests-User-Confirms Portions

**Integrate ho gaya (2026-12-12), abhi commit nahi hua.** Spec: root ki
`NutriX_App_47_Classes_Prompt.md`. Woh file, aur root ki `.pth`, U-Net zip,
`NutriX_Dish_Data_Final.csv` aur `final_consolidated_dataset.xlsx` pehle untracked thin;
**2026-12-24 ko user ke kehne pe commit ho gayin** (CSV, `final_consolidated_dataset.xlsx`, prompt md aur `exercise_animations/`). Jo files app mein use nahi hotin (`NutriX_Fixed_Rows_v2/v3.xlsx`, `NutriX_Macros_Check.xlsx`, `NutriX_Saari_Food_List_Cross_Check_Updated.xlsx`, U-Net zip) folder se hata kar `Desktop/NutriX_backups/unused_datasets_2026-12-24/` mein rakhi, commit nahi hotin. Kuch bhi retrain nahi hua; CSV aur
xlsx kabhi edit nahi hote.

### Classifier — 47 classes (Part A)

- File: `ml_service/models/NutriX_EfficientNetB0_47_last_20261209_1542_CHECK.pth`
  (SHA-256 check kiya). Purana 11-class model `Nutrix_EfficientNetB0_final_old_11class.pth`
  ke naam se backup rakha, delete nahi kiya.
- timm `efficientnet_b0`, **47 classes = 46 dishes + `others`** (key `other`).
  `model_kwargs` (drop 0.3, drop_path 0.2), `strict=True`. `torch.load(weights_only=False)`
  zaroori hai (checkpoint mein numpy values hain) — safe sirf isliye ke file hamari
  apni hai aur SHA check hoti hai.
- **Temperature T = 0.685** (`softmax(logits / T)`), **threshold 0.82**: top-1
  `others` **ya** confidence < 0.82 → `"other"`. T, threshold, class list aur
  `show_two_names_pairs` checkpoint se runtime pe parhe jaate hain, hardcode nahi.
  Loader startup pe check karta hai ke checkpoint ki class list = `CLASS_NAMES`
  (`config/class_mapping.py`, raw name → key, jaise `"gajar_ka_ halwa"` →
  `gajar_ka_halwa`, `"kaju_katliii"` → `kaju_katli`).
- Preprocessing training jaisi: EXIF transpose → transparent background white pe →
  RGB → `Resize(256)` (short side) → `CenterCrop(224)` → ImageNet mean/std. Purana
  `Resize((224, 224))` stretch is model ke liye galat tha.
- **sajji** class nahi hai (dropped). **Mantu** photos `others` mein sikhaye gaye.
  **mutton_chop** naye model mein nahi — `reference_data.py` mein `mutton_chops`
  legacy entry sirf purane logged meals dikhane ke liye rakhi hai. Eval mein: mantu
  38/38 → `other`; sajji 37 → chicken_roast 18, other 16, champain 2, chicken_tikka 1.
- Checkpoint ke apne recorded metrics (test): accuracy **92.1%**, macro-F1 0.930;
  app-rule ke saath (0.82 threshold): 89.0% sahi naam, 9.0% "other", 2.0% galat naam.
  cut.rar holdout: accuracy 83.1%.
- `inference.py` mein naya `predict_dish_with_top3()` → `(key, confidence, top3)`;
  `predict_dish()` wahi `(key, confidence)` deta hai.

### U-Net v2 (Part B)

- `ml_service/models/unet_v2_best_model.pth` — non-food fine-tune (2026-12-04).
  Purana ResNet34 model `best_unet_model_old_resnet34_pre_v2.pth` backup.
  `inference_config.json`, `metrics.json`, `history.json`, `before.json` saath rakhe.
- `smp.Unet("efficientnet-b0", encoder_weights=None, classes=1)`, `weights_only=True`,
  `strict=True`. Input **512×512** stretch, ImageNet norm, sigmoid threshold **0.45**,
  phir mask NEAREST se **256×256** (analyze.py / plate_detection.py yehi expect karte hain).
- `metrics.json` (test): food IoU **0.944** normal, 0.919 gray, 0.939 dark.

### analyze.py rules (Part C) — dono naye models saath, 2,558 photos

| Photo set | Photos | Result |
|---|---|---|
| v2 test split | 1,434 food, 15 not-food | Gate ne 10 food reject kiye. Saare 15 not-food reject. |
| `eval_only` | 551 food look-alikes | Gate ne 1 reject kiya. |
| `cut.rar` | 528 food, 20 not-food | Gate ne 3 food reject kiye. 1 not-food gate paar (cutlery, 5.1% mask), lekin classifier ne `other` kaha. |
| Synthetic (white/black/grey/noise/2 khaali plates/menu text/flat colours) | 10 | Sab reject. |

Headline: 46 dishes ki **1,746** real photos mein gate ne sirf **3** reject kiye
(fried_egg, kulfi, boiled_Egg — sab safed khane); not-food photos jinhe dish ka
naam aur calories mili: **0 / 45**. Part D (`ml_service/scripts/eval_47_unet_v2.py`,
runtime ka asli `predict_dish`/`predict_mask`) ne bilkul yehi numbers dobara diye.

- `NOT_FOOD_MASK_COVERAGE_THRESHOLD = 0.03` — unchanged, comment mein naye numbers.
- **Rule A (0.95)**: coverage < 0.03, lekin supported dish aur confidence ≥ 0.95 →
  422 nahi; medium portion, `method_used: "classifier_only"`, `mask_uncertain: true`,
  `plate_detected: false`. 0.95 kyun: 2 real dishes bachin, 0 not-food guzra; 0.80-0.90
  pe ek khaali plate `gulab_jamun` (0.949) ban gayi.
- **Rule B nahi lagaya** (dekho Rejected Approaches).
- `LOW_CONFIDENCE_THRESHOLD = 0.65` **hata diya** (0.82 se neeche sab already `other`
  hai). Ab: named dish ka runner-up agar `show_two_names_pairs` ka pair ho (biryani/pulao,
  nihari/paye, ...) aur uski prob ≥ 0.10 → `low_confidence: true` + `alternative_dish`.
- `other` message ab "supported 46 dishes". Low confidence se aaya `other` (top-1 asal
  dish thi) → `suggestions`: ≥ 0.10 prob wali zyada se zyada 3 dishes.
- Naye optional keys: `mask_uncertain`, `alternative_dish`, `suggestions`; naye
  `method_used`: `"classifier_only"`, `"photo_suggested"`. Purane keys sab wahi.

### Portion logic — "photo suggests, user confirms" (Part C2)

**Kyun badla:** dataset photos pe whole-image coverage ka median 34% hai aur dish se
dish bohot farq hai (kulfi 12%, mutanjan 56%). Purane fixed 0.15/0.30 cut-offs ne
**59%** photos "large" bana di thin. Plate detector 97% photos pe "plate found" kehta
hai (close-ups bhi), isliye ellipse trust nahi. Ek photo mein scale/depth nahi hota —
isliye app portion **suggest** karti hai aur user **ek tap mein confirm** karta hai.

- `coverage = mask.sum() / mask.size` (poora 256×256 mask). Dish ke apne cut-offs
  (`coverage_small_below` / `coverage_large_above` = us dish ke 25th / 75th percentile,
  v2 U-Net se ~38 photos per dish) → small / medium / large (`get_portion_tier()`).
- 3 portion types:

  | portion_type | Dishes | App ka sawal | Suggested (small/medium/large) |
  |---|---|---|---|
  | `pieces` | 19 | "Kitne pieces?" (½ steps, 0.5–10) | 1 / 1 / 2 |
  | `katori` | 26 | "Katori ya Plate?" phir amount | katori ½ / 1 / 1½ — plate ¼ / ½ / ¾ |
  | `chamach` | 1 (hari chutney) | "Kitne chamach?" (1–6) | 1 / 1 / 2 |

- **`PLATE_IN_KATORI = 2`** — ek **andaza** hai, measurement nahi: 26 cm plate pe
  1.5–2 cm teh ≈ 470–630 ml, 1 katori = 1 cup = 240 ml. Ek hi named constant hai
  (`reference_data.py`, Dart mein `kPlateInKatori`) taake baad mein ek jagah badle.
- Container har meal pe poocha jaata hai; default = **usi dish ke liye user ki pichli
  choice** (device pe, `PortionPreferences`, key `portion_container_v1_<dish>`), warna
  CSV ka `default_container` (biryani, pulao, fried rice, mutanjan → plate; baaki katori).
- Response ke naye keys: `portion_type`, `portion_suggestion` (`{"pieces": 2}`,
  `{"chamach": 1}`, `{"container": "katori", "amount": 1}`), `portion_units` (dish ke
  gram units). `weight_grams`/calories/macros suggestion se; `portion_size` = tier.
  `detect_plate` abhi bhi chalta hai — `plate_detected`/`food_ratio` sirf report ke liye.
- Misaal: nihari 1 katori = 240 g, ½ plate = 240 g, poori plate = 480 g; boiled egg
  2 = 100 g; hari chutney 2 chamach = 30 g.

**Data:** `reference_data.py` ab `NutriX_Dish_Data_Final.csv` se bana hai (46 dishes
+ legacy `mutton_chops`), har number bilkul copy (round nahi kiya);
`tests/test_reference_data.py` har number CSV se check karta hai. Sources (har dish
ka `source`/`source_link` mein): Pakistani lab studies (Khan et al. 2019, Progress in
Nutrition; Bibi et al. 2024, Sarhad J. Agriculture), USDA FoodData Central, UK CoFID
(McCance & Widdowson), brand pack labels, aur secondary sites (FatSecret, Clearcals).
Purani 9 dishes ki nutrition wahi hai. Proxy values (CSV ka `verify_note` batata hai):
aloo keema (kachalo qeema), chicken white karahi (Arise app, unverified), mutanjan
(zarda), gajar halwa ki katori weight (generic halwa), champain (lamb loin chop),
chicken tikka (tandoori chicken). FYP report mein yeh limitation disclose karni hai.
**Aloo shimla mirch aur phirni ki values verified hain** — proxy nahi, asli dish ki
value `final_consolidated_dataset.xlsx` se (aloo shimla mirch: row 37, "Potato capsicum
(Shimla mirch aloo)", 125.53 kcal / 8.72 C / 1.41 P / 9.33 F per 100g). Dono jagah —
`ml_service/config/reference_data.py` aur Flutter ka `dishReferenceData` — yehi value hai.

### Flutter + Node (Part E)

- **Confirm & Log**: "Portion" section mein naya `PortionQuestion` widget
  (`lib/widgets/portion_question.dart`) — dish ke `portion_type` ka sawal, suggestion
  pre-selected, grams + kcal live (`'1½ katori ≈ 360g · 396 kcal'`). Purana
  Small/Medium/Large + grams editor hata diya.
- `alternative_dish` → "This could also be X." banner + "Switch to X";
  `mask_uncertain` → "Mask theek nahi bana, portion confirm karein" note. Dish picker
  mein alternative/suggestions pehle ("Likely match"), phir saari 46.
- **Analyzing**: sirf `confidence < minConfidenceForResult` (40) uncertain card pe;
  look-alike result Confirm & Log pe jaata hai (banner ke saath). `other` card pe
  `suggestions` buttons ("Is it one of these?") — tap → Confirm & Log, "Manually selected".
- `models/analysis_result.dart`: `dishReferenceData` 46 entries (CSV ka mirror,
  `test/analysis_result_test.dart` CSV se check karta hai), `PortionAnswer`,
  `gramsForPortion()`, `recalculateForPortion()`, `dishDisplayName()`.
- **Node** `MealLog`: optional `portionType` + `suggestedPortion` / `confirmedPortion`
  (`{unit: piece|katori|plate|chamach, amount, grams}`), validators; purane logs ke
  liye GET mein `null`. Extra items ("+ Add More Food") bhi portionType + suggestion
  bhejte hain. NutriBot `APP_FEATURES_KNOWLEDGE` ab "47 classes" aur portion sawal batata hai.

### Cleanup (2026-12-12)

Unused code delete kiya, pehle backup zip banaya:
`Desktop/NutriX_unused_code_backup_2026-12-12.zip` — `plate_size.dart`,
`plate_size_editor.dart`, `plate_size_test.dart`, `analyze_service.dart` +
test + fake, `ApiConfig.mlServiceBaseUrl`, `backend/models/FoodNutrition.js`.
Atlas ki `foodnutritions` collection aur purane `.pth` backups ko chheda nahi.

### Tests (Part F)

- **ml_service pytest — 120 pass**: `test_reference_data.py` (CSV match),
  `test_analyze.py` (models mocked: gate 422, Rule A, 0.94 → 422, `others` message,
  low confidence → `suggestions`, pair → `alternative_dish`, normal dish keys),
  `test_portions.py` (per-dish tiers, grams, `PLATE_IN_KATORI`), `test_real_models.py`
  (checkpoint class list = spec ka section 3, har key ka REFERENCE_DATA, dono asli
  models ka smoke test `Gulab_Jamun_2.jpg` pe — file na ho to skip).
- **Flutter — 590 pass**, `flutter analyze` clean.
- **Node jest — 213 pass** (naya `tests/mealPortions.routes.test.js`, 12 tests).
  Jest ke liye `mongoose` **9.9.3** aur `mongodb-memory-server` **11.2.0** exact pin
  kiye — `e788c8d` ke update ke baad 9.13.1 + 11.4.0 saath mein in-memory DB start
  nahi karte the ("Missing required sub-document 'driver'"), 151 tests gir rahe the.
  **UPDATE (2026-12-14):** mongoose ab **9.13.4** hai (security fix) — asal wajah mili
  aur `tests/testDb.js` mein theek hui, dekho "Security Alerts Fix" section.

### Future work

- U-Net ke liye noise augmentation.
- `PLATE_IN_KATORI` asli plates pe paani ke test se measure karna.
- Weighed (tole hue) Pakistani khane ki photos se per-dish cut-offs check karna.
- Asli scale ke liye reference object (card) ya depth.
- Ek asli "not food" class (abhi not-food sirf mask gate + `others` se pakda jaata hai).
- Manual Log (Part H): ho gaya — dekho "Manual Log — Real Food List" section neeche.

## Manual Log — Real Food List (2,488 Foods, Part H)

**Add ho gaya (2026-12-13), abhi commit nahi hua.** Manual Log ab dummy list ki
jagah `final_consolidated_dataset.xlsx` ke **2,488 foods** use karta hai, aur meal
asli mein save hoti hai (`POST /api/meals`). Pehle `_logMeal()` sirf snackbar
dikhata tha. Barcode Scan bhi isi screen pe khatam hota hai, isliye woh bhi ab save
karta hai. xlsx ab git mein hai (2026-12-24), aur sirf user ke kehne pe edit hoti hai (dekho neeche
"Fixed Rows v3").

### Backend

- **`backend/models/ManualFood.js`** — xlsx ki har row ek document (2,488). Values
  **per 100 g**, bilkul copy (round ya "fix" nahi kiye). `dishName`, `urduName` (Roman
  Urdu), calories/carbs/protein/fats, `matchedDataset` (source — **1,322 rows mein
  khaali**), `matchType` (Exact/Close/Proxy), `nutrixKey`. Jin rows ka `nutrixKey` hai
  woh 46 photo dishes hain — unki values `NutriX_Dish_Data_Final.csv` se match karti hain.
- **`backend/scripts/import_manual_foods.js`** — xlsx parhta hai (pehle `exceljs`,
  **2026-12-14 se** apna `scripts/xlsxReader.js` — `fflate` devDependency), `dishName` pe upsert. Atlas mein chalaya: **2,488 documents**.
  Dobara chalane pe sirf badli hui rows update hoti hain (isliye schema mein timestamps
  nahi).
- **`GET /api/foods/search?q=`** (`foodController.js` + `foodRoutes.js`, `protect`) —
  `dishName` aur `urduName` dono mein search, case ignore. Ranking: exact naam, phir
  shuru mein, phir kisi lafz ke shuru mein, phir kahin bhi; same rank pe photo dish
  pehle. Zyada se zyada 30 results. Khaali query → 46 photo dishes.
- **`MealLog`** mein naye optional fields: `entryMethod` (`photo` | `manual`, default
  `photo`) aur `foodId` (ManualFood ka id). Manual entry ke liye `portionSize` zaroori
  nahi, aur calories **0** ho sakti hain (food list mein paani aur soda water 0 kcal
  hain). Photo entry ke liye purane rules wahi hain.
- NutriBot ka `APP_FEATURES_KNOWLEDGE` Manual Log ka naya tareeqa batata hai.
  **`backend/utils/foodDatabase.js` (NutriBot ki 20-dish lookup list) ko chheda nahi**
  — woh abhi bhi alag hai.

### Flutter

- `lib/data/dummy_food_data.dart` (24 dummy dishes, 0.6x/1.6x tiers) aur uska test
  **delete** (backup: `Desktop/NutriX_PartH_before_backup_2026-12-13.zip`).
  `suggestedMealSlot()` bina badle `lib/utils/meal_slot.dart` mein gaya.
- **`models/manual_food.dart`** — `ManualFood` (per 100 g), `ManualNutrition`
  (grams × per-100 g / 100, photo path wali rounding), `ManualLogLine`, `manualTotals()`.
- **`services/food_service.dart`** — `FoodService.search()` (Bearer token,
  `AuthException`, baaki services jaisa pattern).
- **`widgets/food_search_panel.dart`** — search field ("Search food (English or Roman
  Urdu)..."), 300 ms debounce, khaali query pe "PHOTO DISHES", warna "RESULTS"; loading /
  error + Retry / "No foods match" states. Har result: Roman Urdu naam, English naam,
  "N kcal / 100 g", photo dish ho to "Photo dish" badge.
- **`widgets/added_item_card.dart`** (rewrite):
  - **Photo dish** → wahi `PortionQuestion` jo Confirm & Log mein hai (pieces /
    katori-ya-plate / chamach), medium suggestion se shuru. Is se photo aur manual dono
    raste ek dish ke liye ek jaisi calories dete hain.
  - **Baaki foods** → "Kitne grams?" field + 50/100/150/200/250 g chips, default 100 g.
- **Katori/plate yaad rehti hai** — photo path wali `PortionPreferences` key
  (`portion_container_v1_<dish>`) Manual Log bhi parhta aur likhta hai. Dono raste ek hi
  yaad share karte hain; user ne khud portion badla ho to yaad uspe overwrite nahi hoti.
- **`screens/manual_log_screen.dart`** (rewrite) — search → "Confirm Your Meal" (items,
  "Add Another Item", MEAL TYPE, Meal Total) → **"Log This Meal"** har item ke liye ek
  `MealService.logManualLine()` (`entryMethod: 'manual'`, `foodId`, grams, nutrition;
  photo dish ke liye `portionType` + `confirmedPortion`) → Home pe wapis. Error →
  banner, screen wahin rehti hai. **Retry pe duplicate nahi banta:** items ek ek kar ke
  save hote hain; jo save ho gaye woh list se nikal jaate hain aur banner batata hai
  "N of M items saved — tap Log This Meal to save the rest.", phir retry sirf baaki
  items bhejta hai.
- **Barcode** (`barcode_service.dart`) — Open Food Facts product ab `ManualFood` (per
  100 g) banta hai; cache key `barcode_cache_v2_` (purana v1 format alag tha).
- **Confirm & Log "+ Add More Food" → "Log Manually"** ab wahi 2,488-food search kholta
  hai (`FoodSearchPanel`), aur extra items `AddedItemCard` se edit hote hain.
- **Confirm & Log retry bhi duplicate-free** — main dish save hone ke baad (`_mainLogged`)
  retry use dobara nahi bhejta, saved extra items list se nikal jaate hain, aur main dish
  ki editing (dish, "Switch to", portion, meal type) band ho jaati hai, kyunke woh
  badlaav ab save nahi hota. Main dish hi fail ho to retry sab kuch bhejta hai.
- DI: `FoodService`/`TokenStorage` Home, Analyzing, `LogChoiceFab`,
  `showLogChoiceSheet`, `runBarcodeLookupFlow` se forward hote hain (tests mein asli
  secure storage na chhuein).
- `AppTextField` mein `onChanged` + `autofocus` params.

### Confirm & Log photo fix

Ooper ki photo sirf beech mein ek patli patti dikhti thi aur back button bhi beech mein
aa jaata tha — 200-high `SizedBox` ki chaurai nahi thi (center-aligned Column mein).
`width: double.infinity` lagaya (commit `20a2d2f` se yeh bug tha).

### Tests

- Node: **237 pass** (`tests/manualFoods.test.js` — import, search ranking, manual
  logging, 0 kcal paani, photo dish ka manual entry).
- Flutter: `flutter analyze` clean; **602 / 602 pass** (2026-12-13). `history_screen_test.dart`
  ke 3 purane date-flakes kuch dino fail hote hain (date pe depend, bina badle repo pe bhi).
  Naye: `manual_food_test.dart`, `meal_slot_test.dart`, `services/food_service_test.dart`,
  `support/fake_food_service.dart`; `manual_log_screen_test.dart` rewrite. Retry tests
  (`flakyMealService` — chuni hui POST fail): Manual Log 1, Confirm & Log 2.

### Baaki / dhyan dene wali baatein

- xlsx ki **37 rows** mein calories unke macros (4·C + 4·P + 9·F) se kaafi kam hain, aur
  **2 rows** 0 kcal hain (paani, soda water). Values jaan-boojh kar nahi badli (xlsx
  source hai) — FYP report mein limitation ke taur pe likho.
- 1,322 foods ka koi source nahi — report mein disclose karna hai.
- NutriBot ka `foodDatabase.js` abhi bhi alag 20-dish list hai.

### Fixed Rows v3 (2026-12-13)

User ki `NutriX_Fixed_Rows_v3.xlsx` (144 rows jinka Roman Urdu naam English naam se
mel nahi khata tha) se dataset theek kiya. Backup pehle liya:
`Desktop/NutriX_backups/final_consolidated_dataset_before_fixed_rows_v2_2026-12-13.xlsx`.
- **124 rows** ka `standard_urdu_name` naya. Kcal sirf 2 rows ki badli: 1887 (Baja Fish Taco
  Platter, 162.98 → 207.5 = 4C+4P+9F) aur 2018 (Tropical Tomato Bruschetta, 1.74 → 111, C/P/F
  15.3/3.3/3.4, Norway Matvaretabellen). Dono ka `matched_dataset`/`reference_item`/`notes`
  bhara, is liye khaali-source rows 1322 → **1320** (test update hua).
- **20 rows jaan-boojh kar chhodi, user ki final values ka intezar:** English-naam badalne ki
  tajweez wali 9 (1847, 1328, 1458, 1601, 1646, 1679, 1844, 2026, 2063 — 1847 ka naya naam
  row 1843 se takrata hai), row 2218 ("Kam", 53.85 kcal), aur 10 rows jinke macros kcal se
  25%+ zyada dete hain (1387, 2021, 1895, 2271, 1326, 2345, 2172, 1763, 2024, 2142).
- English `dish_name` badalna = import nayi entry banayega aur purani Atlas mein reh jayegi
  (import `dishName` pe upsert karta hai) — naam badle to purani entries bhi hatani hongi.
- Atlas mein dobara import **abhi nahi hua**.

### Full Cross-Check (2026-12-15)

User ki `NutriX_Saari_Food_List_Cross_Check_Updated.xlsx` dataset pe lagayi: **358** Roman
Urdu naam, **1** English naam (row 1625 -> "Salty Savory Beef Millet Skillet") aur **175**
rows ki kcal (source aur bharosa har row ke `notes` mein). Phir `NutriX_Macros_Check.xlsx` se un 175 rows ke carbs/protein/fat aur source bhi lag
gaye (bina-source rows 1320 -> **1305**). **Atlas re-import ho gaya** (650 docs badle, row 1625
ka naam Atlas mein rename kiya taake duplicate na bane); Atlas aur xlsx 2,488/2,488 match.
Manual Log aur NutriBot yahin se parhte hain. Photo dishes (CSV) nahi badli. Backups:
`Desktop/NutriX_backups/` (`..._before_crosscheck_...`, `..._before_macros_...`, aur Atlas
ka `manual_foods_backup_2026-12-14T...json`). Node 339 tests pass.

## Commit cb7586b ke baad: NutriBot Food List, Language, Dark Theme, History Test

**Ho gaya (2026-12-13), abhi commit nahi hua.**

- **NutriBot ab 2,488 foods wali list parhta hai.** Naya `backend/utils/foodSearch.js`
  (`searchManualFoods`) — Manual Log ki search (ranking same) yahan move hui,
  `foodController.js` bhi isi ko use karta hai (Manual Log ke results bilkul
  wahi). NutriBot ka `searchFoodDatabase()` (chatService) ab async hai aur
  `{name, urduName, per100g, source}` deta hai; jumla na mile to har lafz wala
  match ("jamun gulab" → Gulab Jamun), zyada se zyada 5. Gemini ko note: values
  **per 100 g** hain, serving size invent na kare. `utils/foodDatabase.js`
  (20-dish dummy) **delete**. Kyunke NutriBot database se parhta hai, xlsx ka
  re-import NutriBot ke jawab bhi khud badal dega. Atlas pe read-only check kiya
  (biryani / gulab jamun / meethi lassi / nihari theek, "xyz food" → kuch nahi).
  **Note:** is machine pe Node ka SRV DNS lookup (`querySrv ESERVFAIL`) kabhi fail
  hota hai jabke `nslookup` chalta hai — script mein `dns.setServers(['192.168.1.1'])`
  se chala. Backend server mein bhi yehi aaye to yahi wajah hai.
- **App-help info** (`APP_FEATURES_KNOWLEDGE`): Barcode Scan, "+ Add More Food",
  NutriBot ka food lookup, aur 30-day Monthly Plan add hue.
- **Profile-update messages ab English ya Roman Urdu** — `detectReplyLanguage()`
  (deterministic word lists, Gemini nahi): Roman Urdu alfaaz → Roman Urdu, English
  alfaaz → English, Urdu script → Roman Urdu (sab se qareeb template), aur sirf
  "ok"/"confirm" jaisa jawab → original request ki zubaan. Woh zubaan
  `ChatConversation.pendingConfirmation.language` (`'en' | 'roman'`, default
  `'roman'`) mein save hoti hai. Roman Urdu wording bilkul purani hai.
- **Dark theme:** `AppTextStyles.headingOf/bodyOf/taglineOf(context)` naye helpers —
  const styles light-mode colors rakhte the, isliye 26 files (Home ka "Hi ...!",
  Exercise headings, auth screens, sheets) mein dark mode pe dark-on-dark text tha.
  Sab call-sites ab `*Of(context)`. Saath mein password/email field icons,
  forgot-password "Secure / 24/7 Support", Confirm & Log aur Manual Log ke macro
  labels, `MealTypeChip`, `DotsIndicator`, splash progress bar → `*Of(context)`.
  Jaan-boojh kar nahi badle: Confirm & Log ka photo ke upar gol back-button (dono
  themes mein safed), workout timer (dono mein kaala), onboarding illustrations
  (decorative mockups). Naya `test/app_text_styles_test.dart` (3).
- **History test fix:** `history_screen_test.dart` UTC tareekh se din banata tha,
  app PKT din use karti hai — 00:00-05:00 PKT ke beech "aaj" ka meal kal pe aur
  6-din-purana meal 7-din window se bahar chala jata tha. Ab test PKT din pe 12:00
  PKT (07:00 UTC) use karta hai (`home_screen_test` ka consistency fixture pehle se
  yehi karta tha).
- **Tests:** Node **250 pass** (naye: food list search 5, English/language 7);
  Flutter `flutter analyze` clean, **605 pass**; ml_service untouched (120).

## Exercise Progress — Backend Mein Save

**Ho gaya (2026-12-13), abhi commit nahi hua.** User ka faisla: challenges, custom
plans **aur** 30-din ka Monthly Plan — teeno account (MongoDB) mein save hon, phone
mein nahi.

- **Backend:** naya `models/ExerciseProgress.js` (ek document per user —
  `challenges[] {challengeId, startedAt, completedDays}`, `customPlans[] {planId,
  title, bodyParts, level, durationMinutes, exerciseIds, createdAt}`, `monthlyPlan
  {level|null, startedAt, completedDays}`). Exercise library khud app mein hi hai,
  backend sirf ids rakhta hai. `routes/exerciseRoutes.js` (`/api/exercise`, sab
  `protect`): `GET /progress`, `POST /challenges/:id/start`, `POST
  /challenges/:id/days/:day` (1-60), `POST /custom-plans` (same planId = replace),
  `DELETE /custom-plans/:planId` (doosre user ka = 404), `PUT /monthly-plan` (poora
  plan replace; level light/moderate/heavy/null, days 1-31). Har write poora progress
  wapas deta hai. `DELETE /api/users/me` ab `ExerciseProgress` bhi delete karta hai.
- **Flutter:** `models/saved_exercise_progress.dart`, `services/exercise_service.dart`
  (InsightsService jaisa pattern). `ExerciseProvider({service, tokenStorage})` —
  **service ke bina sirf memory** (zyadatar widget tests isi tarah chalte hain),
  `main.dart` real `ExerciseService` + `SecureTokenStorage` deta hai. Har change
  screen pe turant, phir backend ko; fail ho to **change wapas** aur method `false`
  deta hai → screens `saveOrWarn()` (`widgets/exercise_save_feedback.dart`) se
  SnackBar "Couldn't save your progress..." dikhate hain. `load()` Home se
  (`ensureLoaded()`, session mein ek dafa; `reset()` ke baad dobara). Load ke dauran
  koi change ho to dobara fetch (`_revision`). Load fail → Exercise tab pe banner +
  Retry. Custom plan ki koi exercise library se hat jaye to skip.
- **Purana phone wala Monthly Plan:** pehli `load()` pe agar account mein monthly plan
  khaali ho aur phone (shared_preferences, purane keys) mein ho, to account mein
  chala jata hai; account mein pehle se ho to account jeetta hai. Dono surat mein
  phone ki copy mita di jati hai.
- **Tests:** Node `tests/exercise.routes.test.js` (12) → **262 pass**. Flutter: naya
  `test/services/exercise_service_test.dart` (5), `exercise_provider_test.dart` mein
  "saved to the account" group (10), `exercise_screen_test.dart` mein 3 (load banner
  + Retry, offline start undo + message, online save), `support/fake_exercise_service.dart`;
  `monthly_plan_test.dart` ke purane shared_preferences tests hata diye → **621 pass**,
  `flutter analyze` clean.
- **Live check (Atlas):** temporary account → saare endpoints → `GET /progress` mein
  sab wapas aaya → account delete → Atlas mein `ExerciseProgress` 0 documents.

## Meal Reminders — Backend + Phone Notifications

**Ho gaya (2026-12-13), abhi commit nahi hua.** User ka faisla: reminders account
mein save hon **aur** phone pe notification bajay; naye account ko 4 reminders
milein, **sab OFF**.

- **Backend:** `models/ReminderList.js` (ek document per user, `reminders[]
  {mealType breakfast/lunch/dinner/snack, hour 0-23, minute 0-59, enabled}`,
  zyada se zyada 20). `routes/reminderRoutes.js` (`/api/reminders`, sab `protect`):
  `GET /` (pehli dafa defaults bana deta hai — breakfast 8:30, lunch 13:00, snack
  16:00, dinner 19:30, sab off), `POST /` (naya reminder, default ON, `createdId`
  wapas), `PATCH /:id` (enabled/hour/minute), `DELETE /:id` (doosre user ka = 404).
  Har jawab poori list, time ke hisaab se sorted. `DELETE /api/users/me` ab
  `ReminderList` bhi delete karta hai. NutriBot ka `APP_FEATURES_KNOWLEDGE` bhi
  reminders batata hai.
- **Notifications:** `flutter_local_notifications` 20.1.0 + `timezone` +
  `flutter_timezone`. `services/reminder_notifications.dart` — interface
  `ReminderNotifications` + `LocalReminderNotifications` (sirf Android/iOS; web/desktop
  pe kuch nahi karta). Har change ke baad saari notifications cancel kar ke har ON
  reminder ki ek **daily** notification ("Time for lunch" / "Log your lunch in NutriX
  to stay on track.") lagti hai — `inexactAllowWhileIdle`, is liye exact-alarm
  permission nahi chahiye, lekin Android kuch minute late de sakta hai. Phone ka
  timezone na mile to `Asia/Karachi`. Permission sirf tab maangi jaati hai jab user
  koi reminder ON kare (ya naya add kare).
  - Android: `build.gradle.kts` mein core library desugaring (`desugar_jdk_libs
    2.1.4`), `AndroidManifest.xml` mein `RECEIVE_BOOT_COMPLETED` + plugin ke 2
    receivers (phone restart ke baad reminders wapas lag jaate hain).
  - iOS: `AppDelegate.swift` mein `UNUserNotificationCenter` delegate — **sirf
    config, test nahi hua** (Mac nahi).
- **Flutter:** `MealReminder` ab `{id, mealType, hour, minute, enabled}` (+ `name`,
  `icon`, `timeLabel` getters); `services/reminder_service.dart`;
  `providers/reminders_provider.dart` (ExerciseProvider jaisa: service ke bina sirf
  memory, 4 default off reminders se). Change screen pe turant, save fail ho to
  wapas + SnackBar "Couldn't save your reminder...". Save ho gaya lekin phone ne
  notifications block ki hon to SnackBar "Reminder saved, but notifications are off
  for NutriX...". Home pe `ensureLoaded()` (is se har app-start pe phone ki
  notifications account se dobara lagti hain), Reminders screen pe bhi. Load fail →
  banner + Retry. Sign-out / Delete Account → `reset()` list saaf + saari
  notifications cancel. Reminders ab `UserProfile`/`ProfileProvider` mein nahi.
  Label "Snacks" ab "Snack" (backend enum `snack`).
- **Tests:** Node `tests/reminders.routes.test.js` (9) → **271 pass**. Flutter:
  `reminders_screen_test.dart` rewrite (14), `reminders_provider_test.dart` (11),
  `services/reminder_service_test.dart` (5), `support/fake_reminder_service.dart`
  (fake backend + fake notifications); Home tak jaane wale test wrappers mein
  `RemindersProvider()` → **644 pass**, `flutter analyze` clean.
- **Live check (Atlas):** temporary account → GET (4 off defaults) → PATCH → POST →
  DELETE → account delete → 401, aur Atlas mein bina user wale `ReminderList` 0.
- **Real phone pe notification abhi test nahi hui** — emulator/phone pe check karna
  baaki (D items).

## Profile Photo — MongoDB Mein Save

**Ho gaya (2026-12-14), abhi commit nahi hua.** User ka faisla: photo **MongoDB**
mein, Cloudinary nahi (koi naya account/key nahi chahiye).

- **Backend:** `models/ProfilePhoto.js` — alag collection (User document mein nahi,
  taake `/api/users/me` halka rahe), ek photo per user: `{userId unique, data Buffer,
  contentType}`. `controllers/profilePhotoController.js`, routes `userRoutes.js` mein
  (`protect`):
  - `PUT /api/users/me/photo` (multipart field `photo`, max **2MB**) — upsert.
  - `GET /api/users/me/photo` — image bytes (`Content-Type` + `nosniff`), ya 404.
  - `DELETE /api/users/me/photo`.
  Type file ke **pehle bytes** se pakda jata hai (client ka header nahi): sirf
  JPEG/PNG/WebP/GIF; SVG ya kuch aur → 400 (SVG mein script ho sakta hai).
  `middleware/upload.js` ka `uploadSinglePhoto(field, {maxBytes})` ab limit leta hai
  (default 10MB, meal analyze waisa hi). `DELETE /api/users/me` photo bhi delete
  karta hai.
- **Flutter:** `UserService.uploadProfilePhoto/getProfilePhoto/deleteProfilePhoto` +
  `imageMediaType()` (bytes se type). Profile ka camera badge: Take Photo / Choose
  from Gallery / **Remove Photo** (sirf jab photo ho). `pickResizedPhoto()` photo ko
  **512px, JPEG 80%** tak chhota karta hai. Spinner → backend save → tabhi screen pe
  nayi photo; fail → purani photo rehti hai + SnackBar "Couldn't save your photo. ...".
  `ProfileScreen.photoPicker` param tests ke liye (image_picker platform channel).
  Home `getMe` ke baad photo **ek dafa per session** laata hai
  (`ProfileProvider.photoFetched`); fail ho to initials, agli dafa Home pe dobara
  koshish. Sign-out → `forgetProfilePhoto()` (agle user ki apni photo aaye);
  Delete Account → `reset()`. NutriBot ka `APP_FEATURES_KNOWLEDGE` bhi photo batata hai.
- **Tests:** Node `tests/profilePhoto.routes.test.js` (12) → **283 pass**. Flutter:
  `user_service_test.dart` (+6), `profile_screen_test.dart` (+4, sign-out test
  extended), `home_screen_test.dart` (+2), `support/tiny_image.dart` (asli 1x1 PNG),
  `fake_user_service.dart` mein `FakePhotoStore` → **656 pass**, analyze clean.
- **Live check (Atlas):** temporary account → GET 404 → PUT 62KB JPEG → GET wahi bytes
  wapas (`image/jpeg`, `nosniff`) → SVG 400 → account delete → Atlas mein bina user
  wali photo 0.
- Asli phone pe camera/gallery se upload abhi test nahi hua (D items).

## Date of Birth + Birthday Wish

**Ho gaya (2026-12-14), abhi commit nahi hua.** Setup ab typed "AGE" ki jagah
**DATE OF BIRTH** poochta hai; umar har saal khud barhti hai, aur birthday pe
wish milti hai.

- **Backend:**
  - `User.dateOfBirth` (Date, default null). Naya `utils/age.js`:
    `parseDateOnly` ("YYYY-MM-DD", galat tareekh jaise 2001-02-30 → null),
    `ageFromDob` (PKT "aaj" se; 29 Feb wale ki umar 1 Mar ko barhti hai),
    `effectiveAge(user)` (DOB ho to us se, warna purana `age`), `dateOfBirthError`.
  - `PUT /api/users/setup` optional `dateOfBirth` leta hai — diya ho to wahi
    jeetta hai, typed `age` ignore. Naya `PUT /api/users/birthday`
    `{dateOfBirth}`. Validation: future nahi, umar 1-120.
  - Responses (`getMe`/`updateSetup`/`changeEmail`/`updateBirthday`) ek shared
    `toUserResponse()` se: `age` = effective age, `dateOfBirth` = "YYYY-MM-DD" ya null.
  - `healthMetrics.goalsForUser` (Insights) effective age use karta hai;
    `applyProfileFields` har save pe `age` DOB se refresh karta hai.
  - NutriBot: DOB saved ho to chat se age badalna mana —
    "Your age is worked out from your date of birth... edit your Birthday in
    Profile." (English / Roman Urdu). `APP_FEATURES_KNOWLEDGE` birthday batata hai.
  - Purane age-only accounts waise hi chalte hain.
- **Flutter:**
  - `lib/utils/birthday.dart` — `ageOn`, `isBirthdayOn` (29 Feb → 28 Feb
    non-leap saal mein), `nextBirthdayWishAt` (birthday pe 9:00),
    `dateOfBirthError`, `formatDateOfBirth` ("14 Dec 2000"), `firstNameOf`.
  - `widgets/date_of_birth_picker.dart` — `DateOfBirthPicker` typedef +
    `showDateOfBirthPicker` (year-list se khulta hai, umar 1-120 range).
    Setup aur Profile dono injectable picker lete hain (tests fake dete hain).
  - **Setup:** read-only "DATE OF BIRTH" field (`AppTextField` mein naye
    `readOnly`/`onTap`), progress mein count, 13 se kam umar pe wahi minor notice.
    Complete Setup → `dateOfBirth` backend ko, phir notification permission
    ek dafa maang kar birthday wish schedule.
  - **Profile:** "Birthday" row (date ya "Add your birthday") → picker →
    `updateBirthday` → profile update + wish schedule (permission ke saath).
    Notifications blocked hon to "Birthday saved, but notifications are off...".
  - **Home:** getMe ke baad `syncBirthday` (bina prompt) — har app-open pe
    phone ki wish account se match. Birthday wale din Home pe "Happy
    Birthday, {first name}!" card (cake icon).
  - **Notification:** `ReminderNotifications.scheduleBirthday()`, id **1000**,
    yearly (`DateTimeComponents.dateAndTime`); 29 Feb wala ek dafa schedule hota
    hai (28 Feb non-leap mein) aur app khulne pe agla saal lag jata hai.
    `scheduleAll` ab sirf meal-reminder ids 0-19 cancel karta hai (pehle
    `cancelAll` tha, jo wish bhi mita deta). Sign-out/delete → `cancelAll` sab saaf.
- **Tests:** Node `tests/birthday.routes.test.js` (14) → **297 pass**. Flutter:
  `birthday_test.dart`, `user_service_test` (+4), `reminders_provider_test` (+4),
  `profile_screen_test` (+5), `home_screen_test` (+4), `user_setup_screen_test`
  (age tests DOB picker pe rewrite, +3) → **683 pass**, analyze clean.
- **Live check (Atlas):** setup DOB 2000-12-14 + typed age 99 → age 26 (aaj
  birthday); future aur 2001-02-30 → 400; birthday 1990-06-01 → age 36;
  Insights calorie goal age 36 se (1774); account delete → 401.
- Asli phone pe birthday notification abhi test nahi hui (D items).

## Export Report — Diet PDF (Download + Email)

**Ho gaya (2026-12-14), abhi commit nahi hua.** Account & Security ka purana
"Export Personal Data" (coming soon) ab **Export Report** hai; Profile pe bhi
ek "Export Report" row hai.

- **User ke faisle (2026-12-14, diseases ab cancel — 2026-12-16):** periods Last 7 days / Last 30 days / Last
  12 months. **Month/year ki shart pehli logged meal se** (account banne se
  nahi): month = kam-az-kam 30 din ki history (pehli meal ka din aur aaj dono
  shamil), year = 365. **Week hamesha** milta hai (bina meals ke bhi). Koi meal
  na ho to month/year pe "You haven't logged any meals yet...". **Download +
  Email dono.** **Diseases (diabetes/BP) abhi nahi** — end pe decide (Pending
  Items mein).
- **Backend:** PDF server pe banti hai (dono raste same file) — `pdfkit`
  **0.20.x** (0.21 ka fontkit 3 sirf ES module hai, Jest load nahi kar pata).
  - `services/reportService.js`: `historyError()`, `buildReport()` (pure —
    profile, age (DOB se), BMI, goals (`goalsForUser`), totals, average per
    logged day, days over goal, meal-type split, top 10 foods (naam case/space
    ignore), day by day, year mein month by month, har meal PKT time ke saath),
    `prepareReport()` (DB se), `renderReportPdf()` (A4, green header, tables
    har page pe header ke saath, footer "estimates, not medical advice" +
    page numbers; Latin-1 se bahar ke characters "?" ban jate hain).
  - `GET /api/reports/export?period=week|month|year` → `application/pdf`,
    `Content-Disposition: attachment; filename="NutriX_Report_Last_7_days_<date>.pdf"`.
  - `POST /api/reports/email {period}` → sirf **account ki apni email** pe
    (request ka koi `to` ignore), `sendEmail` ab `attachments` leta hai.
    SMTP fail → 502 "...use Download instead". Limit: 5 emails/hour per IP
    (`reportEmailLimiter`).
  - Kam history → **422** + message; galat period → 400.
- **Flutter:** `services/report_service.dart` (`ReportPeriod`, `downloadReport`,
  `emailReport`, 60s timeout), `screens/export_report_screen.dart` (period
  cards, "What's inside", error banner, Download PDF + Email to me, ek waqt
  mein ek action). Download → **`share_plus`** share menu (Files/Drive/
  WhatsApp mein save ya bhejna); injectable `ReportSaver` tests ke liye.
  NutriBot `APP_FEATURES_KNOWLEDGE` mein bhi.
- **Tests:** Node `tests/reports.routes.test.js` (20) → **317 pass**. Flutter
  `services/report_service_test.dart` (5), `export_report_screen_test.dart` (7),
  Account & Security + Profile tests → **696 pass**, analyze clean.
- **Live check (Atlas):** bina meals month → "haven't logged any meals";
  2 meals ke baad week → 200 PDF (rendered aur dekha), month/year → 422
  "(1 day)". Isi check mein lambi email profile mein overlap ho rahi thi —
  rows ab text ke hisaab se lambi hoti hain. **Asli email send live test
  nahi kiya** (throwaway account ka address fake tha) — apne account se
  "Email to me" try karna hai; phone pe share menu bhi (D items).

## Security Alerts Fix (Dependencies)

**Ho gaya (2026-12-14).** GitHub security alerts ke liye teeno hisson ke packages
check kiye (`gh` CLI is machine pe nahi, isliye alerts seedha nahi parhe — local
`npm audit` aur OSV database se check kiya). Ab **teeno mein 0 known vulnerabilities**.

- **Backend (npm audit: 29 → 0):**
  - `mongoose` 9.9.3 → **9.13.4** (critical). Jest mein driver 7.9 `os` ko dynamic
    `import()` se load karta hai jo Jest mein fail hota hai → "Missing required
    sub-document 'driver'". Fix sirf `tests/testDb.js` mein:
    `mongoose.connect(uri, { runtimeAdapters: { os } })`. App code nahi badla.
  - `nodemailer` 9 → **10.6.7** (high). Asli SMTP se PDF attachment wali email bhej
    kar check kiya.
  - `exceljs` **hata diya** (high, `unzipper` ki wajah se). Uski jagah apna chhota
    `scripts/xlsxReader.js` (`fflate` devDependency) — sirf pehli sheet parhta hai.
    Asli `final_consolidated_dataset.xlsx` pe purane aur naye reader ka result
    match kiya: 2,488 rows, 0 farq (xlsx sirf parhi, badli nahi).
  - jest aur nodemon ke andar `glob`/`minimatch` (moderate, sirf dev tools) —
    `package.json` mein `overrides`: glob `^14.0.6`, minimatch `^11.0.8`. Jest
    coverage ke saath aur nodemon ka watch/ignore dono check kiye.
- **ml_service (OSV):** `pillow` 12.3.0 → **13.0.0** (60+ advisories, image decoding
  mein heap overflow — zaroori, kyunke users ki photos yahi kholta hai), `certifi` →
  **2026.11.20**, `filelock` → **4.5.3**. `pip check` theek, pytest **120 pass**
  (asli models ke saath). Dusri machine pe: `pip install -r requirements.txt`.
- **Flutter (OSV, 103 packages):** koi masla nahi.
- **Tests:** Node **317 pass**, ml_service **120 pass**.
- GitHub ke alerts push ke baad khud band ho jate hain (Dependabot dobara scan karta
  hai). Android gradle dependencies check nahi kin (koi local tool nahi).

## Units (Setup Wali Choice Yaad) + Edit Stats Ab Account Mein Save

**Ho gaya (2026-12-14), abhi commit nahi hua.** User ke faisle: height aur weight
ki units **alag alag** (height cm / ft-in, weight kg / lb; target weight hamesha
weight wali unit), **account mein save** (MongoDB), Export Report PDF bhi inhi
units mein. Saath mein Edit Stats ka Save theek kiya — pehle sirf "Looks good!
Backend integration comes in Phase 4." dikhata tha, kuch save nahi hota tha.

- **Backend:**
  - `User.heightUnit` (`cm` | `ftin`, default `cm`), `User.weightUnit` (`kg` | `lb`,
    default `kg`), `User.customCalorieGoal` (Number, default null = AUTO). Numbers
    hamesha cm/kg mein hi save hote hain — unit sirf dikhane/type karne ke liye.
  - `PUT /api/users/setup` (sab fields optional) units aur `customCalorieGoal` leta hai;
    `customCalorieGoal: null` bhejna = AUTO wapis, key na bhejna = jaisa tha waisa.
    Validation: unit enum, goal 800-6000 (`MIN/MAX_CALORIE_GOAL`), round hota hai.
  - `healthMetrics.goalsForUser` custom goal ho to wahi (macros 50/20/30 usi se) —
    Insights aur report dono isi se.
  - Naya `utils/units.js` (`formatHeight` → "168 cm" ya `5' 6" (168 cm)`,
    `formatWeight` → "65 kg" ya "143.3 lb (65 kg)"); report ki profile rows inhi se.
- **Flutter:**
  - Naya `lib/utils/units.dart` (`HeightUnit`, `WeightUnit`, `formatHeight`,
    `weightNumber`, `formatWeight`); `UserProfile` + `UserProfileData` mein units +
    `customCalorieGoal`; `ProfileProvider.applyBackendProfile` custom goal bhi
    lagata hai, naya `setUnits()`.
  - **Setup** apni FT/IN / LB toggle wali choice backend ko bhejta hai.
  - **Profile:** naya "Units" row (Birthday ke baad) → `units_sheet.dart`
    (chips + Save) → `UserService.updateUnits` → "Units saved." / "Couldn't save
    your units. ...". Stat boxes (Height / Weight / Target) chuni hui unit mein;
    lambi values ("158.7 lb") box mein `FittedBox` se chhoti ho jati hain (pehle
    overflow karti thin).
  - **Edit Stats** units profile se shuru karta hai; target weight ki toggle ab
    weight wali hi hai (ek badlo to dono cards badalte hain). Save → `UserService.updateStats`
    (height, weight, target, units, `customCalorieGoal` — AUTO pe null) → profile
    + Home goal update → "Your stats are saved." → wapis. Fail → screen pe rehta hai,
    "Couldn't save your stats. ...". Naya `userService` param (Profile forward karta hai).
  - **Home** `getMe` ke baad custom goal ho to wahi calorie goal.
- **Tests:** Node `tests/units.routes.test.js` (11) → **328 pass**. Flutter:
  `units_test.dart` (4), `user_service_test` (+4), `stats_edit_screen_test`
  (save tests rewrite + units, +3), `profile_screen_test` (+3), `user_setup_screen_test`
  (+1), `home_screen_test` (+1) → **725 pass**, analyze clean.

## Notification Settings (Master Switch + Meal Reminders + Birthday Wish)

**Ho gaya (2026-12-14), abhi commit nahi hua.** Profile -> **Notifications** (naya row,
Reminders se pehle; subtitle "On" / "Paused" / "Meal reminders off" / ...). User ka
faisla: switch off karna sirf **pause** hai — har reminder ka apna on/off aur time
waisa hi rehta hai, switch wapis on karne pe sab pehle jaisa.

- **Backend:** `ReminderList.settings` `{notificationsEnabled, mealReminders,
  birthdayWish}` (sab default `true`; purani lists bina settings ke bhi "on" parhi
  jaati hain). Har `/api/reminders` jawab mein `settings` bhi aata hai. Naya
  `PUT /api/reminders/settings` — sirf bheje gaye switches badalte hain, booleans
  strict (warna 400). Backend sirf choice save karta hai; phone pe kya lage, app
  decide karti hai.
- **Flutter:** `models/notification_settings.dart` (`mealRemindersActive` =
  master && meals, `birthdayWishActive` = master && birthday);
  `ReminderService.getAll()` (reminders + settings) aur `updateSettings()`.
  `RemindersProvider`:
  - `settings` load pe aati hain; `_reschedule()` meal reminders sirf tab lagata
    hai jab `mealRemindersActive` ho (warna `scheduleAll([])`).
  - `syncBirthday()` ab aakhri birthday yaad rakhta hai, taake switch badalne pe
    wish khud lag/hat jaye; wish band ho to permission bhi nahi maangta.
  - `updateSettings()` — screen pe turant; fail ho to wapis + `failed`; kuch **on**
    kiya ho to permission maangta hai (blocked → `savedButNotificationsBlocked`).
  - `reset()` settings default pe aur yaad ki hui birthday bhool jata hai.
- **Screen** `notification_settings_screen.dart`: "Allow notifications" (master),
  "Meal reminders" (kitne reminders on hain), "Birthday wish", "Manage meal
  reminders" → Reminders. Master off pe baaki do switches grey/locked (value
  wahi), aur note "Paused. Your meal reminders and their times are kept...".
  Load fail/loading pe switches locked + Retry.
- **Reminders screen** pe banner jab meal reminders ring nahi kar sakte ("All
  notifications are paused..." / "Meal reminders are turned off...") + Settings button.
- NutriBot ka `APP_FEATURES_KNOWLEDGE` Units aur Notifications bhi batata hai.
- **Tests:** Node `reminders.routes.test.js` +5 → **333 pass**. Flutter: naya
  `notification_settings_screen_test.dart` (8), `reminders_provider_test` (+7),
  `reminder_service_test` (+3), `reminders_screen_test` (+3), `profile_screen_test`
  (+1); `history_screen_test` wrapper mein `RemindersProvider` (Profile ab isay
  parhta hai) → **747 pass**, analyze clean.
- Asli phone pe pause/resume abhi check nahi hua (D items).

## Help & Support (FAQ, Contact Us, Report a Problem, About)

**Ho gaya (2026-12-14), abhi commit nahi hua.** Profile -> **Help & Support** (naya row,
About se pehle). User ka faisla: messages **in-app form** se jaate hain (email app
nahi khulti) — koi naya package nahi.

- **Backend:** `POST /api/support` (`protect`) `{category: problem|question|feedback,
  message 10-2000 chars (trim), appVersion?, platform?}` → `sendEmail` se
  **nutrixapp.fyp@gmail.com** (`SUPPORT_EMAIL` env se badal sakta hai) ko email;
  **reply-to = user ki apni email**, saath mein naam, account id, version, platform,
  PKT time. User ka text escape hota hai (naya shared `utils/escapeHtml.js`, report
  bhi isi ko use karta hai). `sendEmail` ab `replyTo` leta hai. Limit: **5 messages
  per hour per account** (`supportLimiter`, user id se, IP se nahi). SMTP fail → 502
  + support email ka address. Jawab: "Thanks! We got your message and will reply to ...".
- **Flutter:**
  - `config/app_info.dart` — `appVersion` (`pubspec.yaml` se match, test check
    karta hai), `supportEmail`, `fypGroup` ("Group S26CS044, UCP"), `fypTeam`.
  - `services/support_service.dart` (`SupportCategory`, `send()` — version aur
    platform khud bhejta hai).
  - `help_support_screen.dart`: GET IN TOUCH (Report a problem, Contact us, email
    tap-to-copy), FAQ (8 sawal, `helpFaq` — app ke asal behaviour se: photo scan,
    dish na pehchani jaye, calories estimate, calorie goal, reminders na bajein,
    photos save nahi hotin, units, delete account), ABOUT (version + FYP group + team + supervisor).
  - `support_message_screen.dart`: Problem / Question / Feedback chips, message box
    (2000 max), "We also send the app version ... and your phone type", Send spinner;
    kam se kam 10 characters; error pe text screen pe rehta hai; success → SnackBar + wapis.
  - Profile ka About row ab asli version ("v1.0.0") dikhata hai — pehle nakli "v2.4.0" tha.
- ABOUT mein **Team**: Abdullah Saeed, Scheeza Ahmad, Alyan Rasheed (`fypTeam`, user
  ne diye 2026-12-14) aur **Supervisor**: Ihtasham ul Haq (`fypSupervisor`).
- **Tests:** Node `tests/support.routes.test.js` (6) → **339 pass**. Flutter:
  `app_info_test.dart` (1), `services/support_service_test.dart` (4),
  `help_support_screen_test.dart` (7), `profile_screen_test` (+1; viewport 2000 kiya
  kyunke Sign Out neeche chala gaya) → **760 pass**, analyze clean.
- **Live check (Atlas, 2026-12-14):** units + custom goal save, Insights 1850, null →
  AUTO, reminders settings default on + pause, support 400 chhote message pe, account
  delete → 401. **Asli support email abhi bheji nahi** — user app se ek dafa bhej kar
  nutrixapp.fyp@gmail.com inbox check kare.

## 18+ Only (Gemini Terms Ki Wajah Se) — 2026-12-15

- Setup mein age **18 se kam** ho to Next Step block hota hai (`signupAgeError` in
  `utils/birthday.dart`); pehle 13+ ka "A Quick Note" dialog tha, ab hata diya.
- Backend: `PUT /api/users/setup` mein `dateOfBirth` ab `adultDateOfBirthError`
  (`utils/age.js`, `MIN_SIGNUP_AGE = 18`) se check hota hai. `PUT /api/users/birthday`
  pe purana 1-120 check hi hai (existing accounts ka birthday edit chalta rahe).
- Terms aur Privacy Policy mein "18 and over" likha hai.
- Tests: backend 339 pass, Flutter 763 pass.

## Exercise Module — 4 Bug Fixes (2026-12-15)

- Challenge din ab sirf workout **poora** karne pe complete hota hai (`onComplete`), sirf
  "Go" khol kar wapis aane pe nahi.
- Exercise detail pe "Start Exercise" ab usi exercise se shuru hota hai jo kholi thi, baaki
  queue ghoom kar aati hai.
- Reps wali exercise pe timer "Target: 15 reps" dikhata hai aur "Done Set" button set jaldi
  khatam karta hai (`WorkoutSessionProvider.finishSet`).
- "Your Saved Plans" mein delete button (confirm ke saath).
- Tests: `exercise_flow_test.dart` (4).
- Baaki kami: body-part/goal/custom workouts ka record/streak nahi, challenges umar ke hisab
  se nahi, exercise images nahi.

## NutriBot Se Meal Log Karna (2026-12-16)

- Naya intent `log_meal`: "lunch mein 2 gulab jamun aur 1 plate biryani add karo". Gemini
  sirf khane aur miqdar nikalta hai; matching, grams, calories, sawal aur save plain code
  hai (`backend/services/mealLogChat.js`). User ke "haan" ke baghair kuch save nahi hota
  (`ChatConversation.pendingMeal`).
- 46 photo dishes: pieces / katori / plate / chamach ya grams; baaki foods: sirf grams.
  Miqdar ya khana samajh na aaye to poochta hai, andaza nahi lagata. Meal type na bataya
  ho to PKT waqt se. Logs `entryMethod: 'manual'`.
- Portion data `backend/data/portionUnits.json` — `ml_service/scripts/export_portions.py`
  se banta hai; dish data badle to dobara chalao (pytest match check karta hai).
- App: response mein `mealsLogged` → `mealsChanged` notifier → Home aur History refresh.
- Confirm ke waqt number, "lekin/but/instead" ya doosra meal type ho to purana offer chhor
  kar naya banta hai. Jama ("boiled eggs") aur "chicken biryani" bhi milte hain.
- Gemini kabhi 45-60s leta hai, is liye chat ka app timeout 90s hai.
- Terms, Privacy, FAQ, onboarding, greeting aur suggested prompts mein meal logging add.
- Tests: Node 347, Flutter 768. Live Gemini: English, Roman Urdu, Urdu script check kiye.

## Exercise — Ek Plan (Redesign 2026-12-16)

User ka faisla: module mein ek hi raasta. **30-din plan hi asal hai**; challenges, alag daily
plan, goal/body-part screens aur custom plans **hata diye** (dobara mat banao).

- **Exercise tab (ek screen):** "Today's Workout" (Day/focus/level/kcal) + Start + exercises
  (har ek pe swap button) → Your Progress (streak, workouts, minutes, ≈kcal, 30-din grid,
  "Full plan & level", "Workout history") → "Exercise Library" (body part + goal filters).
  Home ka preview bhi isi tab pe aata hai.
- **Swap:** same body part ki safe exercise; na bachi ho to doosre body part ki safe wali
  (`swapOptions`). Low-impact/age rules swap pe bhi lagte hain.
- **Feedback:** plan workout ke baad Too easy / Just right / Too hard → `effort` -2..+2,
  har din utni exercises zyada/kam (3-8). Level badalne ya restart pe reset.
- **History/streak:** har poora workout (library practice bhi) save; streak mein 2 din tak
  ka gap nahi torta (rest days). Minutes timer ke asli waqt se, kcal MET andaza.
- **Backend:** `/api/exercise` ab `GET /progress`, `PUT /monthly-plan` (effort, swaps),
  `POST /workouts`. Purana challenges/customPlans data DB mein hai hi nahi (check kiya: 0 docs).
- **Workout reminder:** reminder type `workout` (default 6 PM, OFF; purani lists mein ek dafa
  add) + Notifications mein "Workout reminders" switch.
- **NutriBot:** intent `workout_today`; app har message ke saath aaj ka workout bhejti hai,
  jawab plain template (Gemini sirf intent pehchanta hai).
- Tests: Node 348, Flutter 749.

### Exercise tasveerein — licence research (2026-12-16), implement abhi nahi

- **RepDB** (github.com/RepDB/exercise-dataset, LICENSE-DATA.md): free tier app ke andar use
  allowed (commercial bhi), shart "Exercise data by RepDB (repdb.co)" credit, dataset dobara
  publish nahi. Flat illustrations (photos nahi). Hamari exercises mein se 26 exact, ~18 milti
  julti, 19 bilkul nahi. Public GitHub repo mein images rakhna saaf nahi — support@repdb.co
  se poochna.
- **CrossFitOS** (crossfitos.com/developers, /terms, /exercises/LICENSE.md; dost ne dhoonda,
  2026-12-16 check): 624 3D clips/pictures **CC BY-SA 4.0** (commercial ok, credit +
  share-alike), free API key (account), 5,000 req/din. Names RepDB se, to hamari list ka
  coverage RepDB se zyada nahi. API links roz expire hote hain ("store the exercise id"),
  terms puri library copy/mirror karne se mana karti hain — bundle karne se behtar backend se
  stream (internet chahiye, key backend .env mein).
- free-exercise-db / wrkout: images "scraped off the internet" — **use mat karo**.
- wger / Everkinetic: CC-BY-SA (attribution + share-alike).

## Exercise Tasveerein / Animation — Lag Gayi (2026-12-16)

> **⚠️ SUPERSEDED (2026-12-21):** yeh line-art hata di gayi, ab hamari apni 3D animations hain — dekho "Exercise Animations — Apni 3D Animations".

- Source: **Workout Guide by Bryl Lim** (Everkinetic par mabni), **CC BY-SA 4.0** (LICENSE-ASSETS
  aur ATTRIBUTION.md khud parhe). RepDB / CrossFitOS use nahi hue. Wikimedia ki 6 GIFs nahi
  li: wohi exercises pehle se thin aur style alag hota.
- 64 mein se **43** pe tasveer (38 drawings, 108 PNG, `frontend/assets/exercises/`, saath
  LICENSE-ASSETS.txt + CREDITS.md). `lib/data/exercise_art.dart` (file script se bani thi).
  8 pe note ("picture shows dumbbells..."). Galat movement wali nahi lagayi (toe touch,
  inchworm, barre hamstring stretch). Prone Y-Raises sirf pehla frame.
- `ExerciseAnimation` (1-2-3-2 loop, phone "no animations" ho to still): how-to screen, timer
  (rest mein agli exercise), list thumbnails. Credit: how-to screen + Help & Support → Credits.
- **Kami:** 21 exercises bina tasveer. Light plan mein sirf ~51-58% tasveer (Marching in
  Place, Standing Toe Taps, Step Touch, Squat to Overhead Reach nahi mili) — pehle inki
  talash karo.
- Tests: Flutter 758+ pass.

## Exercise Animations — Apni 3D Animations (2026-12-21)

User ne `exercise_animations/` folder diya (Blender se hamari apni banayi, **CC BY 4.0**, figures MakeHuman
CC0): 60 movements, male + female, side + front, animated WebP. **Purani CC BY-SA line-art (Workout Guide)
hata di gayi** — backup: `Desktop/NutriX_old_exercise_drawings_backup_2026-12-21.zip`.

- Assets: `frontend/assets/exercise_motion/{male,female}/<slug>_side.webp | _front.webp | _poster.webp`
  (poster = 240px still, sirf lists/"no animations" ke liye). `exercise_animations/` ke mp4/png app mein nahi.
  Total ~69 MB (originals jaise hain, dobara compress nahi kiye — timing safe rahe).
- `lib/data/exercise_motion.dart` — name→slug (**64 exercises sab ki animation hai**; 4 movements do naamon
  ke liye shared), `figureForGender` (male→male, baaki female), credit text.
- `widgets/exercise_animation.dart` — `ExerciseAnimation` (animated; phone "no animations" ho to poster),
  `ExerciseThumbnail`, `motionFigureOf(context)` (profile gender; provider na ho to female).
- How-to screen: Side/Front aur Female/Male chips; timer (rest mein agli exercise) aur lists mein bhi.
- How-to screen pe licence ki line **nahi** (user ne hatwayi); credit sirf Help & Support → Credits mein.
- **Change (swap) ab sirf usi muscle group ki exercises** deta hai (`swapGroup`: Cardio aur Full Body ek
  group), jo bilkul wahi muscles chalati hon woh pehle; doosre group ki kabhi nahi. Kuch cases mein list
  khaali hoti hai (Light mein cardio ~12/59, Heavy mein ~33/144; Moderate mein 0/100) — sheet likhti hai
  "no other safe ... exercise for you today".
- Help & Support → Credits ab "Exercise animations (CC BY 4.0)". NutriBot `APP_FEATURES_KNOWLEDGE` update.
- Tests: `exercise_motion_test.dart` (har exercise ki 6 files maujood), `swapOptions` group. Flutter 770, backend 349 pass.
- Dhyan: `exercise_animations/` repo mein ~104 MB hai (git mein add karne se pehle socho, ya sirf
  `frontend/assets/exercise_motion/` rakho). **Real phone/Chrome pe dekha nahi.**

## Exercise — Adhoora Workout Jari, Per-Set History + Profile/Reminder Fixes (2026-12-16)

User ki testing ke baad:
- **Har set ke baad save** (`beginWorkout` / `WorkoutRun`, `widgets/workout_actions.dart`): ek plan
  din ki ek hi history entry per PKT tareekh (upsert), `setsDone`, `seconds`, `complete`. Adhoori
  workout bhi streak, minutes, kcal aur "Exercises done" mein ginti hai. Pehle sirf poora session
  khatam hone pe record hota tha.
- **Continue:** adhoora din `monthlyPlan.partial {day, sets}` mein account pe save; button
  "Continue Workout", saath "Start this day over". Din tabhi complete jab saare sets hon.
- **Done Set** ab har exercise pe (reps wali: "Target: N reps"; timed/hold wali: "Keep going until
  the timer ends"). Swap icon ki jagah likha hua **Change** button.
- **Done Set ab set ke aadhe waqt ke baad hi (2026-12-24):** pehle 2 second baad dabane pe bhi poora set gin
  liya jata tha. Ab `WorkoutSessionProvider.canFinishSet` / `secondsUntilDoneSet` (beginner 25s set -> 13s,
  intermediate 20s, advanced 30s); pehle button band aur "Done Set in 8s" likha hota hai, `finishSet()` kuch
  nahi karta. Timer khud poora chale to set waise hi ginta hai.
- Profile: BMI ke neeche **Exercise Level** card; "Health Profile / Add Condition" card hata diya
  (diseases wale faisle ke waqt reh gaya tha).
- Reminders: time pe tap karke apna waqt set karo (`setTime`, PATCH). "Smart Tracking / AI learns
  your habits" card hata diya (aisa koi feature nahi tha).

## Google Sign-In — Apna Button Har Platform Pe (2026-12-22)

User ne Pixel 9 aur iPhone pe bhi dekha: Login/Signup ka Google button pehle dikhta, phir kat/chhup jata.
Maine Chrome ko phone ki tarah emulate kar ke wahi bug dobara paida kiya (DPR 2 pe button ka sirf
chauthai hissa dikhta hai); Google ka button ek iframe hai, layout se theek nahi hota. Isliye:

- **Web pe bhi hamara apna Flutter button** ("Sign in with Google" / "Sign up with Google", G logo,
  `SocialAuthRow(label:)`). `google_web_button_*.dart`, `webButton`/`webIdTokens`, `google_sign_in_web`
  direct dependency, Login/Signup ke web listeners **delete**.
- `GoogleAuthService.signIn()` ab `GoogleCredential {idToken?, accessToken?}` deta hai. Android/iOS =
  idToken, **browser = accessToken**. Web pe `requestScopes(['openid','email','profile'])` popup, phir
  `GoogleSignInPlatform.instance.getTokens()` — plugin ka `signIn()` **nahi**, kyunke woh token ke baad
  People API call karta hai jo is Cloud project mein enable nahi, aur "Google sign-in failed" deta tha
  (user ne live pakra). Popup band karna = cancel. `google_sign_in_platform_interface` ab direct dependency.
- **Backend `POST /api/auth/google-signin`** ab `{idToken}` ya `{accessToken}` leta hai. accessToken pe:
  `OAuth2Client.getTokenInfo()`; `aud` hamari GOOGLE_WEB_CLIENT_ID honi chahiye (doosri app ka token
  nahi chalta), email verified (tokeninfo string `"true"` deta hai), naam `userinfo` se (na mile to email).
  Baaki (account linking by email, JWT) wahi.
- **Layout (usi din):** Signup phone-size (height < 900) pe hero box aur card nahi, flat form — ek screen
  mein; Login ka hero box height ke hisaab se chhota (`height - 650`, 72 se kam to hide). Bohat chhoti
  screen pe scroll rehta hai. Asli Chrome se 390x750, 412x780, 360x700 pe dekha.
- Tests: Flutter 768, backend 358 (access-token ke 9 naye). `auth_screens_fit_test.dart`.
- **Live Google login web pe abhi test nahi hua** (popup + account chahiye; Cloud Console mein origin
  `http://localhost:8080` pehle se hona chahiye).

## Manual Log — Browse By Category (Design A, 2026-12-23)

User ne 3 designs (canvas: https://claude.ai/artifact/AyoaPHUacNKNQcBS2rUJeM) mein se **A (category grid)**
chuna. `final_consolidated_dataset.xlsx` mein **category ka column nahi hai** — isliye category khane ke
naam (dish_name + Roman Urdu) se nikalti hai, **kuch store nahi hota** (xlsx aur Atlas ManualFood waise hi).

- **Backend:** `utils/foodCategories.js` — 11 categories + Other, word lists, **pehli match jeetti hai**
  (Chutney -> Drinks -> Sweets -> Rice -> Breads -> Meat -> Lentils -> Veg -> Dairy -> Fruits -> Snacks);
  "X with/in sauce" sauce nahi ginta. Grid order: Rice, Meat, Veg, Lentils, Breads, Sweets, Drinks, Fruits,
  Dairy, Snacks, Chutney, Other. `foodSearch.js`: `categorizedFoods()` (saari list 10 min cache),
  `foodsInCategory()`. Naya `GET /api/foods/categories` ({categories [{key,name,count}], photoDishCount,
  total}); `GET /api/foods/search?category=` (photo dishes pehle; `q` ho to usi category mein). Live counts
  (Atlas): Rice 175, Meat 506, Veg 541, Lentils 125, Breads 213, Sweets 309, Drinks 164, Fruits 84, Dairy 65,
  Snacks 108, Chutney 113, **Other 85**; koi photo dish Other mein nahi. Kuch ghalat bhi hain (jaise Paneer
  Tikka -> Meat): word lists badal kar theek hota hai.
- **Flutter:** `FoodSearchPanel` khaali box pe: RECENT chips (phone pe, `RecentFoods`, shared_preferences,
  6 tak; sign-out/delete pe saaf), BROWSE BY CATEGORY 3-column grid (icon + naam + "N foods"),
  "Photo dishes (46)" card. Tile/card tap -> list ("‹ naam · N foods", back = grid); typing = poori list mein
  search. Manual Log aur Confirm & Log ka "Add Food Manually" dono. `models/food_category.dart`,
  `FoodService.categories()` / `search(category:)`, `ManualFood.toJson()`. NutriBot APP_FEATURES_KNOWLEDGE.
- Tests: backend 366, Flutter 774. Chrome (390x844, light + dark) mein dekha, design jaisa.

## Export Report — Kam History Par Bhi Report + Seedha Phone Ki Files Mein (2026-12-23)

User ke faisle: (1) history period se kam ho to **report phir bhi bane**, warning ke saath (teeno
periods); (2) "Download PDF" **share menu nahi**, seedha phone ki files mein save, neeche message ke kis
folder mein (poora path nahi).

- **Backend:** `historyError` (422) hata, ab `historyNotice()` — "Your meal history starts 21 Aug 2026
  (125 days), so this report covers those 125 days, not the full 12 months." / koi meal nahi: "You haven't
  logged any meals yet, so this report has no meals in it." Report `notice` ke saath banti hai: PDF ke upar
  peela box, download pe `X-Report-Notice` header (URL-encoded), email JSON mein `notice`. `app.js` cors ab
  `exposedHeaders: ['Content-Disposition','X-Report-Notice']` (web app ke liye zaroori).
- **Flutter save:** `lib/services/report_saving/` (conditional import). **Android:** `MainActivity.kt`
  MethodChannel `nutrix/downloads` -> public **Downloads** (Android 10+ MediaStore, koi permission nahi;
  7-9 pe `WRITE_EXTERNAL_STORAGE` maxSdk 28, runtime pe maangta hai). **iOS:** app Documents +
  `UIFileSharingEnabled`/`LSSupportsOpeningDocumentsInPlace` -> Files > On My iPhone > NutriX (Mac nahi,
  test nahi). **Web:** browser download. SnackBar "Report saved in Downloads". `share_plus` hata,
  `path_provider` + `web` direct deps. Screen pe note peele banner mein; period badalne pe saaf.
- Tests: backend 366, Flutter 776; debug APK build hua (Kotlin compile). Live (throwaway account): teeno
  periods 200 PDF + notice. **Asli phone pe Downloads mein save abhi dekha nahi.**

## Terms/Privacy Approved, NutriBot Polish, Consent, Camera, Mic (2026-12-24)

- **Terms & Conditions + Privacy Policy:** user ne approve kiye (draft doc:
  https://claude.ai/artifact/YAscHXxQgT4ZQncAGwCtvQ), app mein daale; Effective/Last updated 23 Dec 2026.
  `LegalDocumentScreen` ab chhote marks parhta hai (`## ` section, `**...**` line = chhota heading, `> `
  summary dabba, `- ` bullet, `1. ` numbered, `**bold**`), `parseLegalBlocks()`. Privacy mein baad mein
  **Microphone** permission ki line add hui (NutriBot mic) — approve ke baad ka badlaav, user ko bataya.
- **Signup "I agree"** checkbox (`widgets/terms_agreement.dart`, `TermsAgreement`): tick ke baghair na email
  na Google se account; dono naam documents kholte hain. Login pe `TermsNotice` line ("By continuing...").
- **Camera "Don't allow":** `utils/camera_errors.dart` `cameraErrorMessage()` — `camera_access_denied` /
  `photo_access_denied` pe "...turned off for NutriX. Allow it in your phone's Settings". Log, Confirm & Log,
  profile photo. (Permission dialog phone khud dikhata hai.)
- **NutriBot:**
  - Chat **band** jab app doosri screen pe jaye: `navigation/chat_overlay_closer.dart` (NavigatorObserver,
    `main.dart` mein), `ChatProvider.attachOverlayCloser/closeOverlay`; sign-out (`reset`) bhi band karta hai.
  - **Plain, insaani jawab:** fixed templates se `**`, quotes, `—`, `- ` hataye; `REPLY_SYSTEM` mein "sirf
    plain text" rule; aakhri safai `backend/utils/plainReply.js` (har reply pe, controller mein).
  - Meal offer ab list jaisa: "Lunch mein yeh add kar doon?\n• 2 pieces Gulab Jamun (90 g), 288 kcal\nKul
    taqreeban 288 kcal." Saved: "Ho gaya! 2 pieces Gulab Jamun (288 kcal) aap ke snack mein add kar diya."
  - **Yes/No buttons:** backend response mein `confirm: {yes, no}` ("Haan, add karo"/"Nahi", "Yes, add it"/
    "No"; profile: "Haan, kar do") jab sawal yes/no ka intezar kare; app aakhri bot bubble ke neeche do button
    dikhati hai, tap = wahi lafz bhejna. Typing bhi chalti hai.
  - **Correction pe dobara nahi poochta:** offer ke baad "nahi, snack mein add kar do" / "haan lekin snack
    mein" (meal type/miqdar badla + add ka lafz, `tellsToAdd`) -> seedha save (`correctsOffer`).
    "add mat karo" save nahi karta; "nahi, 3 gulab jamun karo" (add lafz nahi) naya offer.
  - **Mic:** `speech_to_text` 7.4.0, `services/voice_input.dart` (`VoiceInput`/`SpeechVoiceInput`), input bar
    mein mic + EN/UR switch; bola hua text box mein aata hai, user khud send karta hai. Android RECORD_AUDIO +
    `<queries>` RecognitionService; iOS mic + speech plist strings. Mic na mile to saaf message.
- **Designs** (canvas https://claude.ai/artifact/X6gdVXG6RnHV5n71sH9XiU): splash dobara (halka background,
  plate pe logo pop, ghoomta scan ring, ingredient dots, "NutriX" rise, loading bar; reduced-motion pe ruki);
  onboarding 1 pe scan animation (ring ghoomta/breathe, kone zoom in/out, scan line); dots teenon pe beech
  mein. **2026-12-24 ko app mein lag gaye** (dekho neeche "Splash + Onboarding Animations").
- Tests: backend 374, Flutter 791; debug APK build (speech_to_text ke saath) theek. Mic/yes-no buttons asli
  phone/Gemini pe nahi dekhe.

## Splash + Onboarding Animations (Approved Designs, 2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ne Claude Design canvas
(https://claude.ai/artifact/X6gdVXG6RnHV5n71sH9XiU) wale designs approve kiye; ab app mein
animations ke saath hain.

- `widgets/brand_motion.dart` (naya): `LeafMark` (logo, CustomPainter), `DashedRing`,
  `kSaffron`/`kBrandGreen`, `motionAllowed(context)`.
- **Splash** (`splash_screen.dart`, navigation logic wahi) — **dobara banai (2026-12-24)**, user ko
  pehli wali "kone mein ghusi hui" aur tez lagi. Ab: beech mein halki sabz radial glow, logo (safed
  gol + `LeafMark`) aahista fade/scale, us ke gird 2 halke daire bohat dheere saans lete hain (7s),
  "NutriX" (X saffron) + tagline fade-up, neeche beech mein dheemi loading bar (3s) + "Made for
  Pakistani food". Corner bubbles, dashed ring, orbit dots sab hata diye. `nutrix_logo.dart` delete.
- **Onboarding** (`widgets/onboarding_animations.dart`, naya; `onboarding_illustrations.dart` delete),
  har page pe `OnboardingCard` (342x392, FittedBox):
  1. `ScanAnimation` — **loop**, 10 second ka ek scan (user ne bohat dheema maanga): scan line
     plate pe neeche (~4.5s), phir result card "Biryani · ½ plate · 196 g · 323 kcal" aata, rukta,
     jaata; kone ka halka zoom (1.0 -> 0.96 -> 1.0) ek dafa per scan; plate ab bilkul ruki hui. 18 scans (~3 min) ke baad result pe ruk jata hai. Peeche ek
     **ruka hua** gol daira; dashed ring aur ghoomna user ne hatwaya (2026-12-24).
  2. `ChatAnimation` — ek ek karke: user message, typing dots, NutriBot ka sawal + items,
     "Haan, add karo"/"Nahi" buttons, "Saved only after you confirm".
  3. `GoalsAnimation` — ring bharta + 0 se 1,850 kcal/day ginti; Carbs 231 g, Protein 93 g,
     Fats 62 g bars bharte hain (SAMPLE). Page 3 title "Goals That Fit You".
- Loops **mehdood** hain (`repeat(count:)`), taake phone hamesha busy na rahe aur tests settle hon;
  phone pe "reduce motion" ho to seedha aakhri tasveer.
- Tests: `onboarding_animations_test.dart` (4), Flutter **795 pass**, analyze clean.
- **Fixes (2026-12-24):** splash side pe tha (Stack ka unsized bachcha top-left mein jata hai) ->
  `Positioned.fill`. Chhoti height pe onboarding "Invalid argument: 200" (`clamp(200, 174)`) -> card
  ka size `max(160, min(...))`. Tests: splash center, scan ring still, 4 screen sizes. Flutter **805 pass**.

## NutriBot Mic + Miqdar Poochna (2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ki testing ke 3 masle:

- **Send ke baad purana text box mein wapis:** mic send ke baad bhi sun raha hota tha, phone ka
  aakhri result baad mein aa kar box bhar deta tha. Ab har recognizer start ka number (`_voiceRun`);
  send (`_endVoice`), language switch aur dispose purane results ignore karte hain.
- **Mic khud band:** `pauseFor` 3s tha, aur final result pe UI mic off kar deti thi. Ab mic tab tak
  on jab tak user khud band kare ya send kare: phone ruk jaye to 350 ms baad dobara `listen`
  (`VoiceInput.onStopped(canResume)`; asli masle — permission, mic nahi — pe ruk jata hai +
  message). Hadd: 3 minute, ya ~1 minute khamoshi (8 restarts bina naye alfaaz). `listenFor` 2 min,
  `pauseFor` 20s. Android har restart pe chhoti beep de sakta hai.
- **Miqdar nahi poochta tha:** Gemini kabhi khud "1 plate" bhar deta tha, aur pieces wali dish bina
  number ke 1 piece maan li jati thi. Ab `groundItems()` (`mealLogChat.js`): unit/miqdar sirf tab
  rehte hain jab user ke apne alfaaz mein hon (aakhri 4 turns ke user messages + naya message;
  Roman Urdu, English, Urdu script, number words jaise aadhi/dedh/ڈیڑھ; "kar do"/"کر دو" ka "do"
  2 nahi ginta). Na hon to sawal misaalon ke saath: "Biryani kitna tha? Jaise 1 plate, aadhi plate,
  1 katori, ya grams mein." / "kitne pieces the? Jaise 2 pieces" / grams-only foods "jaise 150
  grams". Amounts "½ plate" jaise dikhte hain.
- Tests: backend 379 (5 naye), Flutter 799 (mic ke 4 naye). Asli phone pe mic abhi check nahi hua.

## User Setup — Adhoora Setup Save, Back Fix, Maintain Weight, Reminder (2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ki 4 baatein:

- **Maintain Weight** chunne pe target weight khud current weight (usi unit mein) ban jata hai,
  field read-only + note "Same as your current weight...". Doosra goal chunein to field phir editable.
- **Back:** Login/Signup ab Setup pe `pushAndRemoveUntil` karte hain (Splash pehle se replace karta
  tha) — Setup akeli screen hai. Step 1 pe back arrow nahi (`SetupProgressHeader.onBack` nullable),
  Android back app band karta hai, Signup/Login pe nahi jata.
- **Adhoora setup save:** har "Next Step" pe us step ke jawab `PUT /api/users/setup` se account mein
  (step 1: gender + DOB; step 2: height, weight, activity, units). Backend pehle se partial leta tha,
  `isSetupComplete` sirf sab fields pe true — koi backend change nahi. Save fail -> banner, step
  wahin. Dobara khulne pe (Splash `savedProfile` deta hai, warna screen `getMe` karti hai) form bhara
  hua aur pehle adhoore step se shuru; upar peela note "Your profile isn't finished yet... What you
  filled in before is saved." complete hone tak. (App setup ke baghair Home pe jaati hi nahi, is liye
  note Setup screen pe hai.)
- **Notification:** `ReminderNotifications.scheduleSetupReminder` (id 1001, channel "Finish your
  setup"), `RemindersProvider.remindToFinishSetup()` — Setup khulte hi aur har step pe 24 ghante baad
  ke liye (dobara set hota rehta hai); permission step 1 ke Next pe ek dafa. Complete Setup pe
  `setupFinished()` hata deta hai; sign-out `cancelAll`.
- Live (Atlas, throwaway account): step1/step2 save, reopen pe wapis, complete true, delete.
- **Spacing:** header ke upar 20px (pehle screen ke bilkul upar chipka tha) aur header se sawal tak 28px
  (pehle 16), user ne kaha screens bohat upar hain.
- Tests: Flutter **811 pass** (setup: maintain, resume step 2/3, reminder, no back arrow; login/signup
  canPop false). Fake `PUT /setup` ab asli backend jaisa `isSetupComplete` nikalta hai.

## NutriBot Tez Kiya — Fast Path + Kam "Sochna" + Ek Call (2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ne approve kiya: mila-jula tareeqa (phone pe local model nahi).

- **Fast path** (`backend/services/quickReply.js`, `chatService.quickAnswer`): aam messages Gemini ke
  baghair, plain code se: salam / hi / shukriya (template), "aaj ka workout" (wahi `workoutReply`),
  "aaj kaisa raha / aaj kitni calories" (aaj ki meals + goal, `todaySummaryReply`; English ya Roman Urdu),
  aur "lunch mein 2 gulab jamun add karo" (`parseMealMessage`: amount, unit, meal type, "aur/and" se
  kai khane). Meal sirf tab jab **har khana food list mein mile**, warna Gemini; offer, grounding aur
  "haan" ke baad save wahi purana. Jo samajh na aaye (sawal, "mat karo", Urdu script, sirf "1 plate")
  -> null -> Gemini. "dal"/"daal" verb tabhi jab "do/dein" saath ho; "pao/paav" number nahi.
- **Gemini:** `thinkingConfig.thinkingLevel = MINIMAL` (`GEMINI_THINKING_LEVEL`, OFF = setting nahi
  bhejna; model mana kare to ek dafa bina setting retry aur phir band). 503 "high demand" pe 1s baad ek
  retry (`GEMINI_BUSY_RETRY_MS`). Model `GEMINI_MODEL` se badal sakta hai (default `gemini-3.6-flash`).
- **Ek call:** classifier ab `reply` bhi likhta hai jab intent `app_help` ya `general-chitchat`
  (bina meal data) ho — `CLASSIFIER_WITH_REPLY` = classifier + REPLY_SYSTEM. Data wale sawal pehle
  data laate hain (do calls, jaise pehle).
- **Live (throwaway account):** fast path 150-370 ms (salam, aaj ka hisaab, meal offer, haan). App-help
  (ek call) 6.2 s. Gemini wale sawal Google ke load pe: 26 s aur 75 s, ek dafa 503 (Google "high demand").
  Key pe lite models available hain (`gemini-3.5-flash-lite`, `gemini-3.1-flash-lite`) — try karne ka
  faisla user ka.
- **Streaming abhi nahi kiya** (jawab likhte likhte dikhana) — chat ka API aur app dono badalne honge.
- Tests: `tests/quickReply.test.js`, `tests/geminiClient.test.js`; meal tests ka `understands()` ab purana
  queued jawab saaf karta hai. Backend **416 pass**.

## Phone Ki Upar/Neeche Ki Jagah (Safe Area) Check (2026-12-24)

User ka sawal: asli phone pe notch/status bar aur gesture bar ki jagah har screen pe chhodi hai? Saari 32
screens + bottom sheets check kiye: sab screens `SafeArea` ya `appBar` mein hain, bottom nav
`BottomAppBar` hai (khud SafeArea lagata hai), saari bottom sheets mein SafeArea. 3 jagah fix:
- **NutriBot chat window** upar sirf 24px chhodti thi (notch ke neeche title/X chhup sakta tha) -> ab
  `24 + padding.top`; card ke andar `MediaQuery.removePadding` taake typing box ke neeche dobara khaali
  jagah na bane.
- **Confirm & Log** (photo jaan-boojh kar status bar ke neeche) ki list ke aakhir mein `padding.bottom`
  add — pehle "Confirm & Log" button gesture bar mein aa jata tha (812 > 810 px, 390x844 phone pe).
- **Analyzing** ka card `SafeArea` mein.
- Test: `test/phone_insets_test.dart` (iPhone jaisa 47px upar / 34px neeche; chat, Confirm & Log,
  Onboarding, workout timer). Dono fix ke baghair fail kar ke check kiye. Flutter **821 pass**.
- Asli phone pe abhi bhi dekhna baaki (D items).

## Login + Signup Redesign (Approved Canvas, 2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ne kai rounds ke baad canvas
(https://claude.ai/artifact/E8d4QwHd5Z8mc3JADNd8Ca) final kiya. Content (labels, hints, buttons,
links, Terms) bilkul wahi; sirf layout/look naya. Rejected rounds: sabz curved header, bilkul saada,
khane ki doodles (bachon jaisi), dot-grid + rings (khaali), patte + "Biryani" chip, plate + activity ring.

- `lib/widgets/auth_backdrop.dart` (naya): `AuthBackdrop` (gradient, upar daayein dheere hilti sabz
  roshni, neeche baayein saffron roshni, upar baayein NutriBot chat bubble + typing dots, neeche daayein
  bari outline leaf jo jhoomti hai; ek CustomPainter, ek controller, 12s cycle x 15 phir ruk jata hai,
  reduce motion pe bilkul nahi), `AuthLogo` (leaf + "Nutri" + saffron "X", beech mein), `AuthCard`
  (radius 26, narm shadow), `AuthRise` (ek dafa fade + upar).
- Login/Signup: `CustomScrollView` + `SliverFillRemaining` (neeche wala link screen ke neeche, chhoti
  screen pe scroll). Fields mein icon + patla border (`AppTextField.prefixIcon` / `bordered`, baaki
  screens pe band). Google button radius 14, height 50. Purana hero box / leaf badge hata.
- Tests: `auth_screens_fit_test.dart` rewrite (logo beech mein, card, Google button 390x844 pe pehli
  screen mein, motion rukti hai, reduce motion, chhoti screen scroll, dark). Flutter **827 pass**.
- Logo + card screen ke beech mein (upar aur neeche `Spacer`), "account" link neeche. SafeArea se notch/gesture
  bar ki jagah chhooti hai (test: 47/34 insets pe scroll area un ke beech).
- Asli phone pe abhi nahi dekha.

## Dark Mode Ink Transition (2026-12-24)

> **UPDATE (2026-12-25):** user ko lehrata daira artificial aur dheema laga. Ab sirf **300 ms ka
> cross-fade** (purani screen ki tasveer easeOut se fade), koi daira/blur nahi (`_FadePainter`).

**Ho gaya, abhi commit nahi hua.** Profile ka Theme switch (`Key('theme-switch')`) ab
`switchThemeWithInk()` (`lib/widgets/theme_ink_transition.dart`) se: `ThemeInkHost` (MaterialApp builder
mein sab se bahar, `themeInkHostKey`) screen ki tasveer leta hai (`RepaintBoundary.toImage`), theme badalta
hai, phir switch ki jagah se ek narm-kinare wala lehrata daira (`inkPath`, 72 points, blur) purani tasveer
mitata hai, **1700 ms, easeInOutSine** (user ne aur dheema/smooth maanga). Host na ho (tests), reduce motion, ya tasveer na mile to theme seedha
badalti hai. Tests: `theme_ink_transition_test.dart` (4; toImage `runAsync` mein). Flutter **835 pass**.
Asli phone pe abhi nahi dekha.

## Insights Toast Stack, Squash Switch, Search Expand, PDF Progress Button, Safe Area (2026-12-24)

**Ho gaya, abhi commit nahi hua.**

- **Home Insights = toast stack** (`widgets/insight_toast_stack.dart`, custom `RenderToastStack`): saare insights ek
  doosre ke peeche (2 jhaankte hain, chhote hote jaate), tap pe sab neeche phail jaate hain ("Show less" se wapis),
  520 ms. `InsightCard(opaque:)`. "See all" hamesha.
- **Squash switch** (`widgets/squash_switch.dart`, `SquashSwitch`): app ke saare 6 on/off (Notifications x4, Profile
  theme, Reminders). Dabane aur khiskne pe thumb lamba/chapta hota hai, spring se rukta hai; drag bhi; reduce motion
  pe seedha. Tests `find.byType(SquashSwitch)`.
- **Log Manually search expand** (`widgets/expanding_search_field.dart`): "What did you eat? / 2,488 foods" ke saath
  gol search button, tap pe smoothly poora search box (520 ms), X se band. Confirm & Log ki sheet mein khula hi shuru.
- **Export Report "Download PDF"** (`widgets/progress_download_button.dart`): button khud progress bar ban jata hai
  (server PDF bana raha ho to khud aage sarakta hai, phir asli bytes — `ReportService.downloadReport(onProgress:)`),
  save hone pe gol ho kar tick banta hai, phir wapis button. Test mein `Stream.timeout` fake time mein atakta tha,
  is liye `forEach(...).timeout`.
- **Safe area:** Manual Log aur Insights mein `SafeArea(bottom: false)` tha bina bottom nav ke — hata diya (gesture
  bar). Baaki screens check: sab SafeArea/appBar mein. `phone_insets_test.dart` mein Manual Log, Reminders, Insights.
- **Camera permission:** Android pe `image_picker` khud CAMERA permission maangta hai (manifest mein hai), to pehli
  scan pe phone ka "While using the app / Only this time / Don't allow" dialog aata hai; iOS pe Allow / Don't Allow;
  Chrome pe browser ka apna. Code change nahi.
- Categories redesign ke 3 options canvas pe: https://claude.ai/artifact/BugPsTH8hVEyH4XwuCB2g6 (A dish pictures,
  B centred icons, C dish types) — user ka faisla baaki.
- Baaki: Reminders swipe (Delete + Snooze) — snooze ka matlab user se poochna hai.
- Tests: Flutter **849 pass**, analyze clean.

> **⚠️ Music/coach part SUPERSEDED (2026-12-24, same day):** dekho "Workout Coach — Male/Female Recorded Track" neeche. Notch floor aur Signup hint wala hissa valid hai.

## Workout Music + Coach Voice, Notch Floor, Signup Name Hint (2026-12-24)

**Ho gaya, abhi commit nahi hua.**

- **Music:** user ki `music-only.mp3` (repo root) -> `frontend/assets/audio/workout_music.mp3`. Workout timer pe loop
  mein, volume **0.18** (halki), pause ke saath ruk/chal, workout khatam ya screen band pe stop. Timer pe upar daayein
  music button (on/off). `services/workout_audio.dart`: `WorkoutMusic` / `LoopingWorkoutMusic` (`audioplayers` 6.7,
  mixWithOthers taake coach ki awaz music ko na roke). Tests fake music dete hain. File ka asal source/licence
  pata nahi (Claude ke zariye aayi) — user se confirm karna hai.
- **Coach:** `data/coach_lines.dart` — start ("Get ready! Let's do this."), Go, har set ke beech mein alag motivation
  (5 lines, set ke hisaab se ghoomti), 5..1 ginti, rest pe "Great job! Take a short rest.", "Next up: <naam>", aakhir
  mein "Amazing work! Workout complete. Well done!". Har line ki Roman Urdu bhi (recording ke liye). `CoachVoiceService`:
  `assets/coach/<id>.mp3` ho to wohi recording bajti hai, warna phone ki awaz (English, dheemi, behtar voice
  dhoondti hai). **Insaani awaz ke liye recordings abhi nahi hain** — user se poochna hai kaun record karega.
- **Notch:** Chrome (aur us ka phone preview) mein insets 0 hote hain, is liye screens notch ke neeche chali jaati
  thin. `widgets/safe_insets_floor.dart` (`SafeInsetsFloor`, sirf web pe): app-wide kam se kam 44 upar / 20 neeche;
  phone ki apni bari insets waise hi. `main.dart` builder mein.
- Signup "Full Name" hint "John Doe" -> "Ayesha Khan".
- NutriBot `APP_FEATURES_KNOWLEDGE` mein coach + music. Tests: Flutter **858 pass**, chatService 65 pass.

> **⚠️ SUPERSEDED (2026-12-24, same day):** poora track loop karna timer ke saath nahi baithta tha. Dekho "Workout Coach — Timer Ke Saath Sync" neeche.

## Workout Coach — Male/Female Recorded Track (2026-12-24)

**Ho gaya, abhi commit nahi hua.** User ne do recordings di (`coach-english-male.mp3`, `coach-english-female.mp3`,
repo root, ~33s, music + coach ki awaz) aur kaha pehle wali music/awaz hata do.

- Assets: `frontend/assets/audio/coach_male.mp3`, `coach_female.mp3`. `workout_music.mp3`, `assets/coach/` aur phone
  ki TTS awaz **hata di**; `flutter_tts` package bhi hata, `RealTtsService` delete (`TtsService` interface sirf
  tests ke liye; `WorkoutSessionProvider(tts:)` optional).
- Track figure se: `coachTrackFor(MotionFigure)`; figure = how-to screen pe chuna hua (`pickedMotionFigure`,
  global `ValueNotifier`, `ExerciseProvider.reset()` saaf karta hai), warna profile gender (male -> male, baaki female).
- `LoopingWorkoutMusic` volume **0.6**, loop; timer ke pause/resume ke saath, khatam/band pe stop. Timer ka music
  button dono (awaz + music) on/off karta hai.
- Track fixed hai, workout ke timing (sets, countdown) ke saath sync nahi — har ~33s dobara chalta hai.
- Files ka source/licence pata nahi (C2PA "Claude provided this file") — report se pehle confirm.
- NutriBot `APP_FEATURES_KNOWLEDGE` updated. Tests: `workout_audio_test.dart`; Flutter **860 pass**.

## Timer Design C, Signup Bina Scroll, Nav Icon Shade (2026-12-24)

**Ho gaya, abhi commit nahi hua.**

- **Workout timer = design C "Big animation"** (canvas https://claude.ai/artifact/EKBvo5kD8bDuMirAbRKJCi; A/B reject).
  `workout_timer_screen.dart` `_ActiveTimer` rewrite: upar animation (square, jitni jagah, `ExerciseAnimation(radius: 0)`)
  pale grey `#EEF0F4` pe (animations ka apna background); upar safed gol X + pill "Exercise i of n · Set x of y" + music
  button. Neeche safed panel (`timer-panel`, radius 32, dark mode mein `cardOf`): naam / "Get Ready" / "Rest", neeche
  target ya "Keep going until the timer ends" ya "Up next: ..." / "Next: set 2 of 3"; set dots (`set-dot-i`: done sabz,
  chal raha saffron); bara waqt **m:ss** (`timer-clock`); progress line; motivation line; gol Pause/Resume
  (`workout-pause`, icon) + bara button: Done Set (locked "Done Set in Ns") / rest mein saffron "Skip Rest" / ready mein
  "Starting soon" (disabled). Complete screen pehle jaisi (kaali). Test: `workout_timer_design_test.dart`.
- **Signup scroll nahi karta:** keyboard band ho aur safe area height >= 560 ho to logo + card `FittedBox(scaleDown)`
  (`signup-fit`) mein, zaroorat ho to thoda chhota ho kar fit. Keyboard khula ya bohat chhoti screen -> purana scroll.
- **Bottom nav icons pe grey shade nahi:** `_NavItem` InkWell `NoSplash` + hover/press overlay transparent (Chrome mein
  tab dabane ke baad naya page mouse ke neeche khulta tha aur hover shade reh jata tha). Keyboard focus ring baaqi.

## Workout Coach — Timer Ke Saath Sync (2026-12-24)

**Ho gaya, abhi commit nahi hua.** User: music aur coach timer ke saath nahi baith rahe the.

- **Recordings samjhi** (faster-whisper word timestamps): dono voices ek hi script, ek **30 s set** ke liye — 0 s
  "All right, let's go. You've got this.", ~10 "That's it. Keep that rhythm going.", ~15 "Halfway there. Don't stop
  now.", ~22.6 "Last stretch.", 25-29.4 "Five, four, three, two, one.", 30 "And rest. Great job." App ke sets 25/40/60 s
  hain, is liye loop sync nahi ho sakta tha.
- **Awaz alag ki:** coach track = voice + music (music awaz ke neeche ~40% duck). Har 100 ms ka gain nikaal kar
  music-only ghataya; awaz ke neeche music -0.35 -> -0.04 gain, khamoshi -43 dB. 20 clips
  `assets/audio/coach/{female,male}/{go,rhythm,halfway,last_stretch,five,four,three,two,one,rest}.mp3`, har ek
  speech-to-text se check. Music: 120 BPM, 4-28 s ka 24.0 s (12 bars) loop, 5 dafa = `assets/audio/workout_bed.mp3`
  (~2 min, 2.4 MB). Purane `coach_male/female.mp3` assets se hata diye (root mein originals hain). Script + word
  timings: `frontend/tool/coach_audio/` (PyAV + numpy chahiye).
- **Timing:** `WorkoutSessionProvider.onCue(CoachCue)` timer ke apne second pe: har set ki shuruat `go`, khatam (ya
  Done Set) pe `rest`, last 5 s (ready/rest mein bhi) countdown, beech mein `coachCuesForSet(W)` — halfway theek aadhe
  pe, rhythm go aur halfway ke beech, last stretch 8 s baqi pe, 60 s set mein rhythm dobara (25 s: 8/13/17; 40:
  11/20/32; 60: 16/30/42/52). Koi do lines nahi takraatin (test 12-120 s). Skip Rest -> `go`. 12-15 s set mein beech ki
  lines nahi.
- **Player** `RecordedWorkoutCoach` (`workout_audio.dart`): music loop 0.5, coach bole to music 0.28 (original jaisa
  duck), awaz 1.0; saari clips shuru mein load; nayi line purani ko kaat deti hai; pause/resume dono; workout khatam ->
  music band, "great job" poora bajta hai. Music button sab band karta hai (cues bhi). Ready ka pehla "three" pehli dafa
  clips load hone se pehle aata hai to chhoot sakta hai.
- Tests: `workout_audio_test.dart` (schedules, poora beginner workout second-by-second, Done Set/Skip Rest, clips
  maujood, screen cue/finish).
- **Android fix (2026-12-25):** phone pe music sirf coach ke bolne pe chalta tha — har audioplayers player audio
  focus (GAIN) maangta hai, coach clip ne focus liya to music player ko LOSS mila aur woh pause ho gaya. Ab music
  `workoutMusicContext` (focus gain) aur coach clips `coachVoiceContext` (mixWithOthers = focus none). Offline mix se check: "let's go" 3 s, set end 28 s pe "and rest".

## NutriBot — Meal Ka Sawal (4 Buttons) + Lambi Voice Message (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ki testing ke 2 masle:

- **Meal khud chun leta tha:** "2 gulab jamun log kar do" pe NutriBot ne khud snack chun liya (Gemini
  andaza lagata tha). Ab meal sirf tab jab user ne khud bataya ho (`mealLogChat.mealTypesSaid`, English /
  Roman Urdu / Urdu script: breakfast/nashta, lunch/dopahar, dinner/raat, snack). Na bataya ho to sawal:
  "Yeh kis meal mein add karoon?" / "Which meal should I add this to?" + khane ki list, aur response mein
  `confirm: {options: ['Breakfast','Lunch','Dinner','Snack'], no}` -> app 4 buttons + "Nahi"
  (`chat-option-<Meal>`). Button ya likh kar meal batana seedha save karta hai (khana aur calories pehle hi
  dikh chuke). `ChatConversation.pendingMeal.mealType` ab null ho sakta hai.
  - Meal ka andaza sirf **isi request** se: is message mein naam ho to woh; warna isi request ke pichle
    messages (bot ke amount/offer sawal tak, `mealFlowText`) aur jis offer ko user badal raha hai. Pichli,
    khatam ho chuki request ka meal dobara use nahi hota. Waqt se meal (`mealTypeForNow`) **hata diya**.
- **Lambi voice message ka shuru gum:** Android lambi baat tukron mein bhejta hai — ek tukra "intermediate"
  result pe khatam, agle results mein sirf naye alfaaz — aur box har result pe badal jata tha. Ab
  `DictationJoiner` (`services/voice_input.dart`) tukre jodta hai: ek tukre ke results ek doosre ko badalte
  hain (correction), naya tukra pichlon ke baad lagta hai; recognizer bina bataye dobara shuru ho (bohat
  chhota, alag pehla lafz) to bhi shuru wala hissa rehta hai; dobara sunne pe pichla tukra repeat ho to do
  dafa nahi likhta. `onText(text, done)` ka `done` ab final **ya** intermediate. Asli phone pe abhi check
  nahi hua.
- Tests: backend **424 pass** (meal-type 9 naye, purana waqt wala test hata), Flutter **882 pass**
  (`dictation_joiner_test.dart` 7, chat sheet meal buttons + JSON), analyze clean.

## NutriX Logo — Option B Har Jagah (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ne poocha font same hai? Jawab: font har jagah **Roboto** (koi font
bundle nahi, `app_theme.dart`), lekin "NutriX" teen style mein tha (Splash 46/900 sabz+saffron X, Login 30/800
kaala+saffron X, headers 32/800 poora sabz bina leaf). Canvas: https://claude.ai/artifact/YT5y7M7GCFd1QjtyoiXqRV
(A Login wala, B Splash wala, C Plus Jakarta Sans). User ne **B** chuna.
- `brand_motion.dart`: `NutrixWordmark({size = 24, leaf = true})` (leaf 1.25x + "Nutri" `accentOf` + saffron
  "X") aur `wordmarkStyle(size)` (Roboto 900, letter-spacing -1 jab size >= 40, warna -0.5).
- Splash `wordmarkStyle(46)`, Login/Signup `AuthLogo` `wordmarkStyle(30)` + sabz "Nutri", Home / History /
  Profile / Onboarding / Forgot Password headers `NutrixWordmark()` (24). `AppTextStyles.logo` ab sirf
  "Exercise" / "Insights" titles ke liye.
- Test: `test/widgets/nutrix_wordmark_test.dart` (3).

## Roti / Naan / Paratha / Puri / Bread — Ginti + Size, "Kaun Si Roti?" (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: roti 1/2/3 aur small/medium/large se ginni chahiye,
NutriBot aur Manual Log dono mein; sirf "roti" bole to NutriBot poochay "kaun si roti".
- Food list (xlsx) aur photo CSV mein ek roti ka wazan nahi tha, isliye ek piece ke grams
  `backend/data/breadPieces.json` mein (USDA FoodData Central, sources file mein):
  roti 27/40/52 (FNDDS 2707713, 6/7/8 inch), naan 53/106/159 (SR 174077, 0.5x/1.5x),
  paratha 40/79/119 (SR 174076), puri 18/36/54 (FNDDS 2707714), bread slice 24/28/43
  (FNDDS 2707598, thin/regular/thick). Jahan USDA ek hi size deta hai wahan 0.5x/1.5x.
  `foods` = 25 xlsx breads (5 roti, 5 naan-type, 13 paratha, Halwa Puri, Artisanal Toasted
  Bread). INDB ke serving weights (chapati 9 g) ghalat the, use nahi kiye. Bhatura ka USDA
  piece weight nahi mila, chhoda. **Bajra / jowar / tandoori roti food list mein hi nahi**
  aur koi pakka per-100 g source nahi mila — user se poochna hai.
- Backend: `utils/breadPieces.js` (`piecesFor`, `isGenericRoti`, `pickRoti`, `sizeSaid`).
  `GET /api/foods/search` har bread ke saath `pieces` deta hai. `MealLog` ke portion mein
  optional `size` (small/medium/large).
- NutriBot: "2 roti" = 2 medium Chapati/Roti; "1 bari naan" = large; bina number "roti kitni
  thin? Jaise 2 roti, small, medium ya large, ya grams mein". Sirf "roti"/"chapati" ->
  "Kaun si roti thi?" + buttons (Gandum ki roti, Makki ki roti, Missi roti, Soya roti,
  Paushtik roti) + Nahi (`ChatConversation.pendingChoice`); likh kar ("makki wali") bhi.
  Save: `confirmedPortion {unit:'piece', amount, grams, size}`.
- Manual Log + Confirm & Log ke manual extras: bread pe "Kitni roti?" stepper (1-20) +
  Small/Medium/Large chips (grams ke saath), "2 medium roti ≈ 80 g"; grams = ginti x size.
  `ManualFood.pieces` (`PieceSizes`), `ManualLogLine.pieceCount/pieceSize`.
- Tests: backend 439, Flutter 889.

## Drinks — Cup / Glass / ml, "Kaun Sa Juice?" (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: "ek cup chai / ek glass lassi" pe NutriBot grams poochta
tha. Ab drinks cup ya glass se, NutriBot aur Manual Log dono mein.
- **Size:** Pakistan Dietary Guidelines for Better Nutrition (FAO + Ministry of Planning,
  Development & Reform, 2018; PDF khud parha): "Note: 1 Cup = 250 ml" (sample menus, p. 46) aur
  "2 liters (8 glasses)" pani, yani glass = 250 ml. Medium 250 ml, small 125, large 375
  (0.5x/1.5x scheme). Pakistani chai ka cup aam taur pe chhota (100-150 ml, sirf secondary
  sources) — small cup is ke qareeb hai.
- **Grams:** ml x USDA FNDDS grams per fl oz (29.5735 ml): plain (chai, coffee, kahwa, paani)
  30 g, milk (doodh, lassi, chaas) 30.5, sweet (juice, sharbat, soft drinks, cocoa) 31, shake
  28, smoothie 27; FDC ids `backend/data/drinkServings.json` mein. Misaal: 1 cup chai 254 g,
  1 glass lassi 258 g, 1 glass juice 262 g.
- **Foods:** 168 (Drinks category ke 164 mein se non-drinks hata kar — coffee biscuit/drops/ice
  cream, panna cotta, smoothie bowls, gola ganda, espresso shot — aur 14 doodh wale dairy drinks
  add). Hot chai/coffee/kahwa = cup, baaki glass. Cup aur glass dono 250 ml hain, is liye
  NutriBot dono lafz har drink pe maanta hai; ml aur liter bhi.
- **Aam lafz** (`backend/utils/whichFood.js`, roti bhi isi mein): "chai" = Pakistani Chai (doodh
  wali), "doodh/milk" = Plain Milk (full cream), "paani/water" = Mineral water, "coke" =
  Coca-Cola. "juice / lassi / coffee / cold drink / shake" pe "Kaun sa juice tha?" + buttons
  (`generic.which` JSON mein), roti wala hi `pendingChoice` (kind = group). Pehle "chai" se
  Adrak Chai, "doodh" se Doodh Soda, "milk" se Milk cake, "coffee" se Coffee drops, "water" se
  Watermelon Juice ban jata tha.
- MealLog: unit `cup`/`glass`, portionType `drink`, size. Food search har drink ke saath
  `servings`. Fast path: cup/glass/ml/liter + "bara glass".
- Manual Log: "Kitne glass?"/"Kitne cup?" stepper + Small/Medium/Large (ml ke saath),
  "1 medium glass ≈ 250 ml (258 g)". Search results drinks/breads ke liye "168 kcal / glass",
  "81 kcal / roti".
- Tests: backend 454, Flutter 892.

## Roti CSV — 12 Breads Ke Apne Sizes + 5 Nayi Roti (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ne `roti-nutrition-small-medium-large.csv` (repo root, "authentic
sources se collect", file mein source ke naam nahi, sirf `weight_basis` source/estimate) di: 12 breads,
har ek ka small/medium/large wazan + per 100 g values.
- **Sizes:** `breadPieces.json` ka naya `foodSizes` (13 food-list naam: Bhatura ke 2 rows) CSV ke grams,
  group sizes (USDA) pe jeetta hai. Misaal: makki 45/60/75, tandoori 60/80/100, sheermal/taftan
  110/160/225, roghni naan 85/110/145, bhatura 60/80/100.
- **5 nayi foods** (xlsx mein nahi thin): Bajra ki roti 252, Jowar ki roti 216, Tandoori roti 284,
  Rumali roti 277, Lachha paratha 305 kcal/100 g. `scripts/import_roti_foods.js` se ManualFood mein
  (sirf add, xlsx ka koi naam ho to ruk jata hai; matchedDataset = CSV ka naam). **Atlas mein add ho
  gayin.** xlsx nahi chheda.
- "Kaun si roti?" ab 9 buttons: Gandum, Makki, Bajra, Jowar, Tandoori, Rumali, Missi, Soya, Paushtik.
  Roti ki qism kisi bhi spelling mein ("bajre ki roti", "makai roti") pehchani jati hai.
- **CSV ki values jeetti hain (user ka faisla 2026-12-25):** 8 xlsx breads (makki 224, missi 247,
  bhatura x2 332, sheermal 329, taftan 348, kulcha 268, roghni naan 298 kcal/100 g; pehle makki
  263.97, missi 328, bhatura 366/371, baaki chaar 285) `csvValueFoods` mein. xlsx nahi badli:
  `import_roti_foods.js` ManualFood mein yeh values lagata hai (purani `notes` mein), aur
  `import_manual_foods.js` har xlsx import ke baad isay khud chalata hai. Atlas pe laga diya, backup
  `Desktop/NutriX_backups/roti_foods_backup_2026-12-24T20-52-46-033Z.json`.
- Tests: backend 461.

## NutriBot Chat — "Aura" Redesign (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ne Round 1 ke 3 options reject kiye, Round 2 mein **Aura** chuna
(canvas https://claude.ai/artifact/KEsKdfUzYELded7DLVC4Uv, page "Round 2"). Light + dark dono.
Chat ab bhi Home ke upar overlay hai (alag screen nahi), bottom nav khula. Sirf `lib/widgets/chat_sheet.dart` badla.

- **Card:** radius 30, upar halki sabz roshni (`_glowOf`: light #DDF4E9, dark 16% #34C685). Khulte waqt scrim
  fade + card 320 ms mein upar uthta hai (`TweenAnimationBuilder`).
- **Header:** "NutriBot" + chhota online dot; New chat (`Icons.add_rounded`), History, Close gol halke buttons
  (tooltips wahi). Chat view mein divider nahi.
- **Naya chat:** `_AuraOrb` (sabz + saffron blob jo shakal badalta aur ghoomta hai; aaram mein 3 chakkar ke
  baad ruk jata hai), "Hi! I'm NutriBot." + "Log a meal, or ask how your day is going.", 5 suggested sawal
  pills mein (beech mein). Greeting wali lambi bubble ab sirf baat shuru hone ke baad list mein dikhti hai.
- **Sochte waqt** (`_ThinkingRow`): orb tez ghoomta + chamakta hai, "Thinking…" pe sabz-saffron lehar
  (ShaderMask), neeche har 2 s line badalti hai: "Reading your message…" -> "Checking your meals…" ->
  "Writing a reply…".
- **Messages:** user = sabz bubble (neeche daayein kona 6); bot = chhota ruka hua orb + mint bubble
  (`_botBubbleOf`, dark #1F2A25). Naya message fade + upar uthta hai (`_AppearIn`).
- **Answer buttons:** meal options 2 per row (safed / dark #2A2F35), "Nahi" neeche text button; yes = sabz.
  Keys wahi (`chat-option-*`, `chat-confirm-yes/no`).
- **Input:** sabz-se-saffron border wali pill (sochte waqt grey), andar EN/UR chip, mic, aur send = sabz gol
  `Icons.arrow_upward_rounded` (`Key('chat-send')`); sochte waqt halka gol + chhota square.
- Reduce motion: koi loop nahi, sab ruka hua (`motionAllowed`).
- Tests: `chat_sheet_test.dart` send ab `Key('chat-send')`, "Thinking…"; naya group "Aura design" (status line
  badalti hai, dark mode, reduce motion). Flutter **895 pass**, analyze clean. Purani file:
  scratchpad `chat_sheet_before_aura.dart`. Asli phone pe abhi nahi dekha.

## NutriBot Chat History — Option 1 Redesign (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ne chat ke History icon wale page ke liye canvas
(https://claude.ai/artifact/KEsKdfUzYELded7DLVC4Uv, page "Chat history (NutriBot)") ka **Option 1** chuna.
Sirf `lib/widgets/chat_sheet.dart` (history view) badla, backend nahi.
- Header: gol Back (tooltip "Back to chat") + "Chat history" 18/w800 + gol Close; divider hata.
- **"Search your chats"** (Key `chat-history-search`): title ya aakhri message mein dhoondta hai (case
  ignore, sirf phone pe, backend call nahi); "Clear search" X; kuch na mile to "No chats match your search."
- Chats **Today / Yesterday / This week (2-6 din) / Earlier** groups mein (`chatHistoryGroup`, phone ka
  apna din). Sirf Earlier pe date: "12 Dec", doosra saal ho to "16 Sep 2025" (`chatHistoryDate`).
- Har row: sabz chat icon gol mein, title (1 line), aakhri message (1 line, purane `**` hata kar), lines nahi.
- Neeche sabz **"+ New chat"** (Key `chat-history-new-chat`) list ke upar fade ke saath; naya chat shuru
  kar ke chat view pe. Khaali history: orb + "No past chats yet." + "Your chats with NutriBot will show
  here." + New chat.
- Tests: `chat_sheet_test.dart` group "chat history (Option 1 design)" (6) + helpers (2). Flutter **903 pass**.

## Credits — Data Sources (2026-12-25)

**Ho gaya, abhi commit nahi hua.** Help & Support -> Credits ab "Data sources and exercise animations"
(`lib/data/credits.dart`, `creditsText`). Terms / Privacy nahi badle (user ne Credits chuna).
- Open Food Facts: "Data from Open Food Facts, openfoodfacts.org ... Open Database License (ODbL)"
  (ODbL attribution ki shart).
- USDA FoodData Central (CC0, USDA source likhne ko kehta hai); UK CoFID 2021, Public Health England, "Contains
  public sector information licensed under the Open Government Licence v3.0" (GOV.UK page ka footer, 2026-12-25
  check kiya); IFCT 2017; Khan et al. 2019, Bibi et al. 2024; Pakistan Dietary Guidelines 2018; pack labels.
- **Abhi bhi pata nahi:** food list ki 811 rows "Indian_Food_Nutrition_Processed" ka asal source/licence, 1,305
  rows bina source, FatSecret wali values, workout music/coach audio. Pata chale to Credits mein add karo.
- `exerciseMotionCreditsText` ab `## Exercise animations` heading se shuru hota hai.

## Exercise Library — Picture Grid Redesign (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User ne canvas (https://claude.ai/artifact/KEsKdfUzYELded7DLVC4Uv, page
"Exercise Library") ka **A (visual grid)** chuna. Sirf `lib/screens/exercise_library_screen.dart` rewrite.
- Upar halki sabz roshni; gol Back (tooltip "Back"), "Exercise Library" 26/w800, "64 exercises, all at home,
  no equipment". Poora page ek scroll (`CustomScrollView`).
- Body part pills (Keys `part-all`, `part-abs`, ...; chuna hua sabz) + goal ka segmented control (Keys
  `goal-all`, `goal-burn_fat`, ...). Count "N exercises". Filter logic wahi.
- Grid: har exercise ki animation ki still (poster, `motionPosterAsset`, profile figure) #EEF0F4 pe radius 18,
  naam (2 lines), asal `duration` ("30 sec", "12 reps each leg") + level badge (beginner sabz, intermediate
  saffron, advanced laal; dark mein halke). Tile Key `library-<id>`, tap = how-to screen.
- Phone pe 2 column; chaudi window pe ~200px tiles ke hisaab se 2-6 column.
- `ExerciseListTile` abhi bhi swap sheet mein use hota hai (nahi chheda).
- Tests: naya `test/exercise_library_screen_test.dart` (7, 320/390/1200px light+dark). Flutter **910 pass**.

## NutriBot Chat — Keyboard Ke Upar (2026-12-25)

**Ho gaya, abhi commit nahi hua.** Keyboard khulne pe chat ka typing box keyboard ke neeche chhup jata tha
(overlay sirf bottom nav ki jagah chhodta tha). Ab `_ChatOverlay` keyboard khula ho to `viewInsets.bottom`
chhodta hai (warna nav + safe area), card ke andar `removeViewInsets`. Test: `phone_insets_test.dart`
"message box stays above the keyboard".

## Scan Food — Live Camera + Gallery (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: camera sirf beech wala button dabane pe khulta tha aur flash ka button
kuch nahi karta tha (sirf icon badalta tha). Design canvas (https://claude.ai/artifact/DhFdpz32ZyEN5KSdMfM1ce)
approve hua.
- `camera` 0.12 package. `lib/services/scan_camera.dart`: `ScanCamera` interface + `PluginScanCamera` (back camera
  pehle, `ResolutionPreset.high`, audio nahi, flash `off` jab tak torch na lagaya jaye, preview `FittedBox.cover`)
  aur `ScanCameraProblem` (permissionDenied / noCamera / failed).
- `log_screen.dart` rewrite, title ab **"Scan Food"**: screen khulte hi live preview + hara scan frame (scan line 24
  chakkar, reduce motion pe ruki), upar X + Flash (asli torch, peela button, "Flash on" toast; flash na ho to
  "Flash isn't available on this camera."), neeche Gallery (`image_picker` gallery) / shutter / Flip. Analyzing ya
  gallery khulne pe camera band (torch bhi), wapis aane ("Retry") pe dobara chalu; app background mein jaye to band.
  Ijazat na ho / camera na ho: card + "Try again" + "Gallery". Gallery button pe aakhri photo ki tasveer nahi (us
  ke liye photos parhne ki alag ijazat chahiye), icon hai.
- Tests: `log_screen_test.dart` (11, `support/fake_scan_camera.dart`); jo tests doosri screens se yahan pohnchte
  hain woh `createScanCamera = FakeScanCamera.new` lagate hain (asli plugin test ki fake ghari mein jawab nahi deta).
- Asli phone pe abhi check karna hai.

## App Icon — Team Ka Logo (2026-12-25)

**Ho gaya, abhi commit nahi hua.** Launcher icon pehle Flutter ka default tha. User ne root ka `logo.jpeg` (332x268,
N-patta + plate + kanta + "NutriX") diya. Phone ke chhote icon mein text parha nahi jata, is liye icon sirf nishaan
hai, safed background pe: `assets/icon/app_icon.png` (1024), `app_icon_foreground.png` (Android adaptive, safe
zone), original `assets/icon/logo_original.jpeg`. `flutter_launcher_icons` (dev dependency, config pubspec mein)
se Android (adaptive + legacy), iOS, web icons bane: `dart run flutter_launcher_icons`. Generator ne
`project.pbxproj` mein `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = AppIcon` likh diya tha
(ghalat) — woh wapis kar diya. Source chhota hai, isliye bare icon thore narm hain; asli bari file mile to dobara
banao.

## Workout Reminder — Behtar Notification (Start Workout + Snooze, 2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: workout reminder sirf saada notification tha. Faisla: alarm nahi, behtar
notification.
- `lib/services/notification_actions.dart`: workout reminder ka apna channel `workout_reminders`, BigText ("Today's
  NutriX workout is ready..."), buttons **Start workout** (app khulti hai) aur **Snooze 10 min** (background mein,
  `@pragma('vm:entry-point') handleBackgroundNotificationResponse` ~10 min baad id 1002 pe dobara lagata hai,
  inexact). iOS: `DarwinNotificationCategory` 'workout' (sirf config, test nahi).
- Sab notifications (meal, birthday, setup): chhota safed NutriX icon `@drawable/ic_stat_nutrix` (logo.jpeg se,
  5 densities; `res/raw/keep.xml` release build mein bachata hai), brand green rang, saath bara rangeen logo.
- Tap: `pendingNotificationIntent` (ValueNotifier) → Home sunta hai (cold start pe `getNotificationAppLaunchDetails`
  se bhi). Reminder pe tap = Exercise tab; "Start workout" = Exercise tab + `ExerciseScreen(autoStart: true)` jo
  progress load hote hi aaj ka workout timer kholta hai. Login na ho to kuch nahi hota.
- Tests: `services/notification_actions_test.dart` (3), Home "workout reminder taps" (3), Exercise autoStart (1).
- Asli phone pe abhi check karna hai (reminder 1-2 minute aage set karo; inexact hai, kuch minute late aa sakta hai).

## Barcode Scanner Fixes, Exercise Header, Screen On, Add More Food (2026-12-25)

**Ho gaya, abhi commit nahi hua.**
- **Barcode jaldi/ghalat parhta tha:** ab sirf product barcodes (EAN-13, EAN-8, UPC-A, UPC-E), sirf beech
  ke frame (280x170, `scanWindow`) mein, GS1 check digit sahi ho (`utils/barcode_confirm.dart`
  `isValidProductBarcode`), aur **wahi code 3 dafa** (1.2 s ke andar) aaye tab hi qubool
  (`BarcodeConfirmer`). Frame ka rang + progress bar + "Hold steady..." / "Got it", halki vibration.
- **Calories 0 aati thin:** Open Food Facts mein kuch products ki calories hi nahi (misaal Lay's French
  Cheese 8964002345656, sirf added sugars). Ab `energy-kcal_100g` na ho to kJ (`energy-kj_100g` /
  `energy_100g`) / 4.184 (`BarcodeService.caloriesPer100g`). Dono na hon to abhi bhi 0 kcal add hota hai
  — **user ka faisla baaki** (packet ke label se khud values likhna, ya Log Manually). Cache key ab
  `barcode_cache_v3_` (v2 mein 0-kcal entries thin).
- **Exercise tab ka header** "Exercise" ki jagah `NutrixWordmark()`.
- **Screen band nahi hoti** (`wakelock_plus`, `services/keep_screen_on.dart`): workout timer, Scan Food aur
  barcode scanner khule hon to. Poori app mein nahi (battery).
- **Confirm & Log "Add More Food":** button pe extra "+" text hata (sirf icon). Sheet mein teesra option
  **Barcode Scan** ("Scan a packet to add it") — product grams wale item ki tarah add, na mile to "Product
  not found. Add it with Log Manually instead.". **Scan Food** ab naya live-camera screen kholta hai
  (`LogScreen(returnPhoto: true)` photo wapis deta hai, Analyzing nahi kholta). Tests: confirm_log +5.

## Profile Photo — Adjust (Move + Zoom) (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: photo ka kaunsa hissa gol mein dikhe, upar/neeche karne ka option.
- `lib/screens/photo_adjust_screen.dart` (naya): photo chunne ke baad kaala "Adjust photo" screen. Poori
  photo dikhti hai, gol frame ke bahar ka hissa dhundla; ungli se drag (upar/neeche/side), do ungliyon se
  pinch ya slider se zoom (1x-4x), double tap 2x/wapis. Photo kabhi itni nahi khisakti ke khaali kona aaye.
  "Use Photo" frame wala hissa **512x512 PNG** banata hai (pehle image_picker 512 JPEG deta tha; ab picker
  1280 px / 85% laata hai taake zoom pe photo dhundli na ho). Cancel = kuch save nahi.
- Profile ke camera badge ki sheet mein photo ho to **"Adjust Photo"** bhi (maujooda photo dobara frame;
  woh pehle hi 512 hai, is liye sirf zoom-in ho sakta hai). Phir wahi upload (`PUT /api/users/me/photo`).
- `ProfileScreen.photoAdjuster` tests ke liye. Tests: `photo_adjust_screen_test.dart` (8, asli PNG pixel
  check), profile +3. Asli phone pe abhi nahi dekha.

## Barcode Calories — Faisla Baaki (Side Pe, 2026-12-25)

User ne barcode ka kaam abhi **side pe** rakha. Jo pata chala:
- Pakistani packets (Lay's waghera) pe nutrition table **per 100 g** hota hai, lekin user ko packet pe **net weight
  nahi mila**. Foodpanda pe bhi Rs 30 Lay's ka wazan nahi. Exact calories ke liye wazan chahiye; tajweez: team
  aam packets ek dafa **tol** kar barcode ke saath save kare, phir user se "Kitne packet?".
- Tajweezi flow (abhi bana nahi): calories na hon to form (table se per 100 g, optional packet wazan), save us
  barcode ke saath (sab users ke liye — user ka faisla baaki), log pe "Kitne packet?" ya grams.
- **FatSecret:** key `backend/.env` mein (`FATSECRET_CLIENT_ID/SECRET`), IP `137.59.230.102` whitelist hua.
  Basic key pe barcode nahi chalta ("Missing scope: barcode"); **Premier Free apply kiya, approval ka intezar**.
  Basic naam-search chalta hai: Lay's French Cheese, Nestle Nesvita mile; Kurkure, Olpers, Shan, Peek Freans nahi.
  Endpoint: `GET https://platform.fatsecret.com/rest/food/barcode/find-by-id/v3?barcode=<GTIN-13>&format=json`,
  token `POST https://oauth.fatsecret.com/connect/token` (client_credentials, Basic auth). Ghar ka IP badle to
  FatSecret mein naya daalna hoga (asar mein 24 ghante tak).
- Open Food Facts mein team khud Pakistani products add kare — tajweez, abhi shuru nahi.

## History — Meal Type + Waqt (2026-12-25)

**Ho gaya, abhi commit nahi hua.** Recent Logs ke har card pe ab dish ke neeche meal ka tag (icon + Breakfast /
Lunch / Dinner / Snack, Key `log-meal-type-<type>`) aur "1:45 PM · Friday, Dec 25" (PKT waqt, `pktTimeLabel`
in `utils/pkt_date.dart`). `LogEntry` mein `mealType` + `timeLabel`. "Limit Exceeded" logic nahi badla (user ne
kaha sahi hai). Tests: history_aggregation +2, history_screen +1.

## Andar Ke Pages — Ek Jaisa Header (2026-12-25)

**Ho gaya, abhi commit nahi hua.** User: har andar wale page ka title beech mein aur hara, back arrow hara aur gol
circle mein (Exercise Library jaisa). Naya `lib/widgets/page_header.dart`: `CircleBackButton` (40px gol, light mein
safed + halka shadow, dark mein faint white; arrow `accentOf`), `PageHeader(title, onBack, trailing, sideSpace)`
(Stack: title hamesha screen ke beech, trailing right pe), `pageAppBar(context, title)` (AppBar wale screens).
Lage: Account & Security (avatar), Change Email, Change Password, Edit Stats ("Save", sideSpace 72), Export Report,
Help & Support, Support message, Notifications, Reminders (avatar), Terms / Privacy / Credits (`LegalDocumentScreen`),
Insights, Manual Log ("N items"), Exercise Library (subtitle beech mein), Workout History, Monthly Plan, Plan Day,
exercise How-to (sirf back). Nahi chheda: auth (Forgot Password, Setup), Confirm & Log ka photo wala back, chat.
Tests: `widgets/page_header_test.dart` (5); `phone_insets_test` `CircleBackButton` bhi ginta hai.

## Barcode Scan — App Se Hata Diya (User Ka Faisla, 2026-12-25)

User ne Barcode Scan **poori app se hatwa diya** (dobara mat jodo jab tak user na kahe). Hata: "+" sheet ka
teesra option, Confirm & Log "Add More Food" ka Barcode Scan, `barcode_scanner_screen.dart`,
`barcode_service.dart`, `utils/barcode_confirm.dart`, un ke tests, `mobile_scanner` package. Code git history mein
hai (commit `d2d310a`). Text bhi theek: Help FAQ, NutriBot `APP_FEATURES_KNOWLEDGE`, Terms (para 3 aur third-party
services) aur Privacy (Open Food Facts wali line, phone pe saved barcode results, camera) — dono ka "Last updated"
**25 December 2026**. Credits mein Open Food Facts rehta hai, kyunke seekh kebab ki values wahan ke pack label se
hain (ODbL). `ManualLogScreen.initialFood` rakha (tests use karte hain). CAMERA permission rehti hai (Scan Food,
profile photo). FatSecret ki key `backend/.env` mein pari hai, app use nahi karti. Upar wala "Barcode Calories —
Faisla Baaki" section ab sirf history hai.

## NutriBot — Paratha / Puri + Offer Mein Khana Badalna (2026-12-26)

**Ho gaya, abhi commit nahi hua.** User ki testing: "omelette ke saath ek paratha" Dal Paratha ban jata tha,
"simple paratha, dal paratha nahi" phir bhi Dal Paratha, "paratha ki jagah puri add kar do" pe "kuch add nahi kiya",
"puri" Bhel Puri. Wajah: search mein barabar rank pe chhota naam jeetta tha, aur offer ke baad har jawab sirf
haan/nahi ke lafzon se parha jata tha ("nahi" dekh kar sab cancel).
- `utils/whichFood.js`: sirf "paratha" (sada/simple/plain/normal ke saath bhi, Urdu script bhi) = **Plain
  parantha/paratha**, "puri/poori" = **Poori** (366 kcal, Halwa Puri ki puri jaisi). Qism batayi ho (dal/aloo
  paratha, bhel/halwa puri) to pehle jaisa search.
- `data/breadPieces.json`: **Poori** ab puri group mein (USDA 18/36/54 g), pieces se ginti; Manual Log mein bhi.
  Baaki bhari hui pooriyan (aloo, besan...) grams pe hi hain (un ka piece wazan nahi mila).
- `mealLogChat.swapInOffer` (Gemini ke baghair): offer ke baad "X ki jagah Y", "Y instead of X", "replace X
  with Y", "X ko Y se badal do", "Y, X nahi" / "X nahi, Y", ya sirf "sada paratha" (offer mein ek hi paratha ho)
  -> sirf woh khana badalta hai, baaki khane aur miqdar wahi (2 paratha -> 2 puri; naya number ho to woh).
  Message mein add/kar do/haan ho aur meal pata ho to seedha save, warna naya offer (meal na ho to meal ke
  buttons). Samajh na aaye -> naya request (Gemini). Controller naya offer `pendingMeal` mein rakhta hai.
- "haan aur 2 gulab jamun bhi" (ya koi jawab jo offer se bahar ka khana naam le): naya request, dono save;
  pehle sirf paratha save hota tha. CHANGE_WORDS mein jagah/bajae/replace/balke.
- Fast path ab "X ke saath Y" / "X with Y" ko do khane parhta hai. Classifier ko correction ki guidance.
- Tests: backend **472 pass** (naye 9 routes + 2 unit). Live (Atlas, throwaway account, bina Gemini, 0.3-0.6 s):
  upar ke chaaron misaal theek, account delete.

## Phone Ki Theme, Setup Fields, Target Weight, Forgot Password (2026-12-26)

**Ho gaya.** User ki testing ke 4 masle:
- **Theme default = phone ki:** `UserProfile.darkTheme` ab `bool?` (null = phone jaisa, `ThemeMode.system`). Profile
  switch tab tak phone ki halat dikhata hai; user ek dafa chun le to woh yaad (key `nutrix_dark_theme_v2`; purani key
  `nutrix_dark_theme` hata di jati hai, taake sab phone se shuru hon). Sign-out/delete pe theme nahi badalti.
- **Setup Stats:** ft/in boxes `crossAxisAlignment.start` (ek ke neeche error aaye to doosra nahi hilta); inches ka
  error "Under 12 inches". `AppTextField` (poori app): jis field pe error ho woh har keystroke pe dobara check hoti hai,
  is liye sahi value likhte hi laal hat jata hai (pehle sirf field chhodne pe).
- **Target weight:** Maintain pe field nahi dikhti, sirf note "Your target is your current weight (70 kg)." (target =
  current weight). Maintain se Lose/Gain pe target khaali ho jata hai. Lose pe target current se kam, Gain pe zyada hona
  chahiye ("To lose weight, aim below your current weight (70 kg)").
- **Forgot Password:** ghair-registered email pe backend **404** "This email isn't registered with NutriX. Enter the
  email you signed up with." (user ka faisla; is se pata chalta hai ke email ka account hai ya nahi, rate limit
  `forgotPasswordLimiter` laga hai). App yeh error email ke neeche laal dikhati hai, agli screen pe nahi jati; doosri
  email likhte hi hat jata hai. Baaki errors (connection) email step pe banner. Kamyabi pe "We sent a code to your email."
- Tests: Flutter 947, backend 474 (`tests/forgotPassword.routes.test.js`, `test/theme_choice_test.dart`).

## Deploy Se Pehle Security Fixes (2026-12-26)

**Ho gaya, abhi commit nahi hua.** Testing report (26 Dec) ke masle:
- **ml_service sirf backend ke liye** (`ml_service/main.py`): CORS hata diya. `ML_SERVICE_KEY` set ho to `/analyze`
  `X-ML-Service-Key` header maangta hai (`hmac.compare_digest`); set na ho to sirf localhost (is liye bina key deploy
  hua server sab ko mana karta hai). Upload 10 MB tak (413). Backend `mlServiceClient.js` key bhejta hai.
  **Azure pe dono jagah wahi `ML_SERVICE_KEY` set karni hai.** Tests: `tests/test_main_access.py` (5).
- **App ka server address build setting:** `ApiConfig.baseUrl = String.fromEnvironment('API_BASE_URL',
  defaultValue: 'http://192.168.1.104:5000')`. Release build bina `https://` ke start pe ruk jati hai
  (`ApiConfig.checkReleaseUrl`, main.dart); LAN pe release test ke liye `--dart-define=ALLOW_HTTP=true`.
  Release command: `flutter build apk --release --dart-define=API_BASE_URL=https://<azure-app>.azurewebsites.net`.
- **Release signing key:** `C:/Users/PC/nutrix-keys/nutrix-upload.jks` (+ `key.properties` copy wahin), repo ke bahar;
  `frontend/android/key.properties` gitignored. **Yeh key aur password kabhi gum na hon** (Play Store updates isi se).
  SHA-1 `DE:A0:33:98:18:37:9A:65:A3:6C:76:7B:FA:79:BF:34:02:67:4D:50` Google Cloud Console ke Android OAuth client mein
  daalna hai (warna release mein Google Sign-In nahi chalega). `build.gradle.kts` key ho to us se sign karta hai,
  warna debug key. Release APK 127 MB (zyada tar exercise animations); `--split-per-abi` se chhoti hogi.
- **Rate limits:** signup 10/ghanta/IP, Google sign-in 20/15 min/IP, NutriBot chat 30/15 min per account.
  Signup: naam 60 tak, password 8-72.
- **Reset code:** 5 ghalat codes pe code khatam ("Too many wrong codes. Please request a new code.")
  (`User.resetPasswordAttempts`), IP se alag.
- **Backend:** `helmet` (crossOriginResourcePolicy cross-origin), `X-Powered-By` band; ghalat JSON 400, bari request
  413, ghair route 404, baaki 500 — sab JSON, stack trace sirf server log mein. `TRUST_PROXY` env (Azure pe `1`) pe
  `trust proxy`, aur X-Forwarded-For se port hataya jata hai. Tests: `appSecurity.test.js`, `otpAttempts.routes.test.js`,
  `mlServiceClient.test.js`, chat limit.
- **Android:** `android:allowBackup="false"`.
- **Azure env (backend):** `NODE_ENV=production`, `TRUST_PROXY=1`, `ML_SERVICE_KEY`, `ML_SERVICE_URL`, `MONGO_URI`,
  `JWT_SECRET`, `JWT_EXPIRES_IN`, `GEMINI_API_KEY`, `SMTP_*`, `GOOGLE_WEB_CLIENT_ID`. ml_service: `ML_SERVICE_KEY`.
- **Baaki:** Pillow advisory GHSA-rr9w-vmjp-9cg9 (ImageMath, hum use nahi karte, fix version nahi aaya; Dependabot #149).
  (NutriBot daal theek ho gayi, neeche dekho.)
- **QR code (poster):** `https://nutrix-app.github.io/app/` = Nutrix-App/app repo ka GitHub Pages (public), abhi "Coming
  soon", `APP_URL` jagah maujood. Deploy ke baad release APK GitHub Release pe + page pe download button.
- **NutriBot daal (user ne haan kaha):** pehle sirf "daal" -> "Savory Seasoned Lentils", "dal" -> "Dalma". Ab sirf
  daal/dal/dhal/lentils/دال pe "Kaun si daal thi?" + buttons (Masoor, Moong, Chana, Daal mash, Mix), roti wala hi
  `pendingChoice` (`whichFood.js` group `daal`; likh kar "chane ki" bhi). Foods: Whole masoor, Washed moong dal,
  Channa dal, Daal Mash (photo dish), Mixed dal. Miqdar katori ya grams: **1 katori = 240 g** (USDA FNDDS "Dal",
  1 cup = 240 g, jaisa CSV ki daal_mash), `backend/data/daalServings.json`, `whichFood.katoriFor()`; miqdar na ho to
  "kitni thi? Jaise 1 katori, aadhi katori, ya grams mein". Saved: portionType katori, unit katori. Manual Log mein in
  daals pe katori nahi, sirf grams (wahan nahi badla). APP_FEATURES_KNOWLEDGE mein bhi.
- Tests: Flutter 950, backend 487, ml_service 126.

## Azure Deploy (2026-12-26)

**Live.** Azure for Students (UCP account, Dec 2026 se, $100 / 12 mahine; credit khatam = apps band, card charge nahi).
- Resource group `nutrix-rg` (metadata East US). Plan `nutrix-plan-indiasouthcentral-B1` (Linux B1, India South Central,
  ~$16/mahina). Policy sirf 5 regions deti hai; UAE North aur Poland Central mein App Service quota 0, India South
  Central / Malaysia West / Austria East mein B1 ban jata hai (portal ka quota request "Unsuccessful" tha, CLI se bana).
- Apps: `nutrix-api-s26cs044.azurewebsites.net` (NODE:24-lts, `npm start`) aur `nutrix-ml-s26cs044.azurewebsites.net`
  (PYTHON:3.11, `python -m uvicorn main:app --host 0.0.0.0 --port 8000`), dono Always On, https-only.
- Settings: backend `.env` ki values (FatSecret/PORT nahi) + `NODE_ENV=production`, `TRUST_PROXY=1`, naya `JWT_SECRET`,
  `ML_SERVICE_URL` (ml app), `ML_SERVICE_KEY` (dono apps mein same, naya). `SCM_DO_BUILD_DURING_DEPLOYMENT=true`.
- Deploy: `az webapp deploy --type zip` (basic auth band, Entra sign-in chalta hai). ML zip: sirf 2 models
  (47-class + unet_v2) + `requirements.txt` CPU torch (`--extra-index-url https://download.pytorch.org/whl/cpu`,
  `torch==2.13.0+cpu`, `torchvision==0.28.0+cpu`, pytest nahi). Backend zip: git-tracked files, tests/scripts nahi.
  Build ~10 min; CLI 504 de sakta hai lekin build chalta rehta hai. Pehli dafa ML build khatam hone se pehle start hui
  aur gir gayi -> restart theek. ML start ~55 s. Container logs filesystem pe on.
- **2027-01-01:** ML app pe `WEBSITES_CONTAINER_START_TIME_LIMIT=600` (models ab start pe load hote hain, pehla start 192 s laga;
  default limit 230 s hai). Is ke baghair start limit paar ho kar ruk sakta hai.
- Atlas Network Access mein 0.0.0.0/0 pehle se (baad mein Azure ranges 172.198.1/2/224/93.0/24 tak tang kar sakte hain).
- Live e2e (2026-12-26): 16/16 PASS (photo gulab jamun 99.2%, pehli call 13 s). ML `/analyze` bina key 401.
- **Google:** release key ka naya Android OAuth client "NutriX release" (SHA-1 DE:A0:...:50; purana debug client
  waisa hi), app **In production** (Branding: homepage/privacy/terms GitHub Pages links, logo nahi), Web client ke JS
  origins mein `https://nutrix-app.github.io`.
- **QR site** (`Nutrix-App/app` repo, GitHub Pages, `https://nutrix-app.github.io/app/`): `index.html` download page
  (design canvas https://claude.ai/artifact/KULit85JLTVYVmCeBsrAoy, user ne approve kiya), `NutriX.apk` (arm64 release,
  ~96 MB, phone pe test hui), `web/` (Flutter web, `--base-href /app/web/`, iPhone ke liye Safari mein; email login,
  photo scan, Google login user ne check kiye), `privacy.html` / `terms.html` (app ke text se). Release build:
  `flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://nutrix-api-s26cs044.azurewebsites.net`;
  web: `MSYS_NO_PATHCONV=1 flutter build web --release --base-href /app/web/ --dart-define=API_BASE_URL=...`.
- Privacy Policy mein Microsoft Azure ki line (26 Dec 2026).
- **iPhone Safari pe Signup "refresh" (fix, 26 Dec):** keyboard khulne/band hone pe Signup fitted <-> scrolling layout
  badalti thi aur logo + card dobara bante (fade-in dobara, focus gum); Safari mein har field pe keyboard toggle hota
  hai. Ab `_logoAndCardKey` (GlobalKey) se dono layouts mein wahi rehte hain. Test: `auth_screens_fit_test.dart`
  "does not restart the form". Web aur APK dono dobara site pe daale; Login mein aisa switch nahi hai.
- **Licenses (26 Dec):** Help & Support → Credits ke neeche "Open-source licenses" row (Flutter `showLicensePage`,
  packages ke MIT/BSD/Apache notices). Apne code pe koi open-source license nahi (user ka faisla: all rights reserved).
  Root ki `NutriX_QR.png` mita di (QR = `https://nutrix-app.github.io/app/`), `logo.jpeg` pehle se
  `frontend/assets/icon/logo_original.jpeg` hai (root copy hata di).

## NutriBot Stop Button (2026-12-26)

**Ho gaya, abhi commit nahi hua.** Jawab ke intezar mein send button ka chhota square pehle sirf nishaan tha
(`onTap` null). Ab woh **stop** hai: `ChatProvider.stopSending()` intezar khatam karta hai, user ka message rehta
hai, neeche "You stopped this reply.", aur turant naya message bheja ja sakta hai. `_sendRun` counter: baad mein
aane wala jawab nahi dikhta, aur naye message ka intezar khatam nahi karta. Server phir bhi woh message poora kar
sakta hai: agar pehla message tha to us ki conversation id rakh li jati hai (agla message usi thread mein), aur
agar us ne meal save kiya to Home/History refresh. New Chat / purani chat kholna / sign-out bhi purana jawab
nahi dikhate (pehle New Chat ke baad purana jawab naye chat mein aa jata tha). Tests: provider +6, sheet +1;
Flutter 959.

## UX Audit Fixes — 10 Masle (2026-12-28)

**Ho gaya.** ux-audit skill (jezweb/claude-skills) ke tareeqe se live web build ka audit kiya (headless
Chrome, Playwright, semantics tree), phir user ne 10 masle theek karwaye (#8 chhoda):

1. **Screen reader mode mein khaali jagah tap = chat khulti thi:** bubble ka label root node mein merge
   ho raha tha. `_BubbleButton` ab `Semantics(container: true, button: true, label: 'Open NutriBot chat')`.
2. **Web crash** "Cannot read properties of null (reading 'e')" (History -> Filter -> Esc -> Home -> chat ->
   send -> History): chat overlay hatate waqt message box ka focus reh jata tha. `chat_sheet.dart`
   `close()` pehle `FocusManager.instance.primaryFocus?.unfocus()`.
3. **Pehli photo scan 25 s pe timeout** (server so kar uthta hai, jawab baad mein aata tha):
   `MealService.analyzePhoto` timeout 60 s.
4. **Server slow/band ho to logged-in user Onboarding pe:** Splash ab sirf 401 pe token mita kar Onboarding;
   baaki har error pe "We couldn't reach NutriX. Check your internet connection and try again." + "Try
   again" (Keys `splash-connection-error`, `splash-retry`), token rehta hai.
5. **"Consumed" 320/360 px pe toot-ta tha:** Home calorie ring ka size `LayoutBuilder` se (`_goalStatMinWidth`
   72), labels/values `FittedBox(scaleDown)`; ring ke andar bhi FittedBox.
6. **Photo na ho to console 404:** `GET /api/users/me/photo` ab **204** (khaali) deta hai; app 204 aur 404
   dono ko "photo nahi" samajhti hai.
7. **Chat bubble neeche ke buttons chhupata tha (user ka faisla):** bubble sirf bottom nav wali screens pe.
   `bottomNavOnScreen` (`route_names.dart`) — `AppBottomNav` ka `_NavPresence` batata hai ke nav wali route
   abhi current hai (`ModalRoute.isCurrentOf`); bubble = `chatBubbleVisible && bottomNavOnScreen`.
9. Change Password ka jhoota "Last updated 3 months ago" -> "Set a new password for your account".
10. **History khaali:** naye user ko "No meals logged in the last 7 days." + "Log a meal" button (choice
    sheet); filter ke baad khaali ho to "No logs match this filter.".
11. **Units:** `AppTextField.suffixText`; Setup ke cm / ft / in / kg / lb dabbon mein unit likhi dikhti hai.

**Check:** Flutter 965 pass, backend 487 pass. Web build 320/360/375/390/412/768/1024/1440 px (do dark) pe
script se: crash wala raasta (koi pageerror nahi), bubble (Home haan, Manual Log nahi), History khaali,
Consumed ek line, Change Password, khaali-jagah tap, splash retry (`/api/users/me` band), 30 s der wala
analyze (42.8 s mein jawab). Pixel 7 emulator (release APK, Azure) pe bhi: crash raasta, Manual Log, Change
Password, internet band -> "Try again" -> Home. Asli phone pe nahi.

**Audit ke baaki (theek nahi kiye):** #8 aur Low list (jaise "+" FAB ka screen-reader label nahi). 320 px pe
Home ka bubble "Protein" line ke upar aata hai (faisle ke mutabiq).

## Scan Error Fix, Keyboard Band, Touch Effect Hataya (2027-01-01)

> **⚠️ APP WALA HISSA WAPIS (2027-01-02, user ka faisla):** keyboard band hona aur touch effect hatana dono app se
> nikal diye (`frontend/lib` + `frontend/test` = commit `81a6806`, 965 tests). Site pe 28 Dec wali APK aur web wapis.
> Server ka fix (models start pe load, 50 s intezar) abhi code aur Azure dono pe laga hai. Dobara app mein user ke
> kehne pe hi daalo; code commit `665539e` mein hai.

**Ho gaya; commit, push aur deploy 2027-01-01.** User ki testing ke 3 masle:

- **"Could not reach the analysis service":** ML service kharab nahi hui thi (Azure log mein teeno photos
  ka jawab 200, koi restart nahi). Wajah: dono models **pehli photo pe** load hote the (`model_loader.py`
  lazy), aur service kai din se chal rahi thi lekin aaj pehli photo thi; load + analysis 20 s se zyada, jab
  ke backend (`mlServiceClient.js`) sirf 20 s rukta tha. Garam service pe ek photo ~5 s (12 MP ~7 s).
  Fix: (1) `ml_service/main.py` mein `lifespan` -> `warm_up()` start pe dono models load kar ke ek grey
  tasveer pe chalata hai (server tab tak request nahi leta; `ML_WARMUP=0` se band; local ~8 s);
  (2) `/analyze` ab `run_in_threadpool` mein, taake analysis ke dauran health check ruke nahi;
  (3) backend `ANALYZE_TIMEOUT_MS` 20 s -> **50 s** (app khud 60 s rukti hai).
  Note: is computer pe purana starlette 0.37 install hai, is liye `test_main_access.py` ke 3 tests (TestClient
  `client=`) local pe fail hote hain; `requirements.txt` ke versions (starlette 1.6.0) ke saath sab 128 pass.
- **Keyboard band nahi hota tha:** Flutter phone pe text box ke bahar tap se keyboard band nahi karta.
  `widgets/keyboard_dismisser.dart` (`KeyboardDismisser`, main.dart builder mein): khaali jagah tap = band
  (buttons apna tap jeette hain, is liye chat ka Send keyboard khula rakhta hai), list/page drag = band
  (`ScrollViewKeyboardDismissBehavior.onDrag`, ScrollConfiguration se). Test: `widgets/keyboard_dismisser_test.dart`.
- **Touch effect hataya (user ka faisla):** button/row dabane pe phailta ripple aur dabate waqt ka rang poori
  app se band. `app_theme.dart` (light + dark): `splashFactory: NoSplash`, splash/highlight transparent,
  Text/Outlined/Filled/Icon button themes + Elevated style `overlayColor` transparent; jin 24 buttons ka apna
  `styleFrom` hai un mein `overlayColor: Colors.transparent`. Test: `theme_no_touch_effect_test.dart`
  (purane theme pe fail hota hai). Phone ki "Show taps" setting ka is se talluq nahi.
- Tests: Flutter 972, ml_service 128 (sahi versions), backend ML tests pass.

## Dark Mode Mein Calories Ka Dabba (2027-01-02)

Confirm & Log ("Total Nutrients Estimated") aur Log Manually ("Meal Total") ka dabba dark mode mein bhi halka sabz tha,
is liye safed protein / carbs / fats numbers nazar nahi aate the. Ab `AppColors.totalsCardOf(context)` (dark mein
`darkCardElevated`) aur kcal `accentOf`. Light mode waisa hi. Test: `test/totals_card_dark_test.dart`. Flutter 969 pass.
Site pe nayi APK + web daal di.

## Google Sign-In (Web) — Chup Chaap Rukna Theek (2027-01-02)

User ne bataya Google sign-in/up nahi ho raha (screenshot iPhone Safari ka). Live site pe Google ka popup sahi khulta hai;
kamzori yeh mili ke web pe `requestScopes` ka true/false scope ke naam text mein milata hai ("email" vs ".../userinfo.email"),
false pe app bina message ruk jati thi. Ab woh jawab ignore hota hai (token server check karta hai), aur popup block / ijazat
mana hone ke alag messages hain. Sirf web; Android ka raasta aur APK nahi badle. Test: `services/google_auth_service_web_test.dart`.
**Asli Google account se abhi confirm nahi hua** ke user ka masla isi se tha.

## FYP Report Mein Kya Likhna Hai (Limitations / Disclosures)

**Shuru (2026-12-14).** Report ki file repo mein nahi hai — isliye jo baatein report
mein likhni hain woh yahan jama hain. Nayi baat aaye to yahin add karo.

- **Khane ki photos save nahi hotin (user ka faisla, 2026-12-14).** Report ke liye
  text: *"Meal photos are used only to analyse the dish and estimate the portion.
  They are not stored: after analysis the photo is discarded, and only the logged
  meal (dish name, portion, calories and macros) is saved. This keeps storage small
  and avoids keeping personal food photos. Saving photos (for a photo history or to
  improve the model with user consent) is left as future work."*
  (`MealLog.imageUrl` field maujood hai lekin jaan-boojh kar khaali rehta hai.)
- **Nutrition values research-based hain, measured nahi** — `NutriX_Dish_Data_Final.csv`
  ke sources (Pakistani lab studies, USDA, UK CoFID, pack labels, secondary sites);
  kuch dishes proxy values hain (aloo keema, chicken white karahi, mutanjan, gajar
  halwa ki katori weight, champain, chicken tikka). Dekho "47-Class Classifier..." section.
- **Portion ek andaza hai** — photo mein scale/depth nahi; per-dish coverage cut-offs
  (~38 photos/dish) se suggestion, user confirm karta hai. `PLATE_IN_KATORI = 2` andaza.
- **Manual Log food list (2,488):** 79 rows ki calories macros se kaafi kam (25%+), 2 rows
  0 kcal (paani, soda water), 1,305 rows ka koi source nahi.
- **Model numbers:** classifier 92.1% test accuracy (app-rule ke saath 89.0% sahi naam,
  9.0% "other", 2.0% galat); U-Net food IoU 0.944. Pulao/biryani jaisi look-alike dishes
  ki kamzori.
- **Portion tiers (purana pipeline):** Swedish Food Agency 50/100/150% scheme + 2024 study.
