# NutriX — Development Phases & Claude Code Prompts

Har phase ka ek "starter prompt" diya hai — VS Code mein Claude Code chat mein
seedha paste kar sakti ho us phase pe kaam shuru karne ke liye. Pehle CLAUDE.md
root mein hona zaroori hai (Claude Code khud read kar lega).

---

## Phase 0 — Project Setup (1 din)

**Kaam:**
- Flutter project init (`flutter create nutrix`) + Provider package add karo
- Node.js/Express backend init (main API)
- Python FastAPI microservice init (ML inference, alag folder: `ml_service/`)
- MongoDB Atlas cluster banao (free tier), connection string lo
- Folder structure banao (frontend/, backend/, ml_service/, design/, CLAUDE.md root mein)
- Git repo init, `.gitignore` (node_modules, .env, build/, *.pth models agar bare hon)

**Claude Code Prompt:**
```
Mujhe NutriX project ka initial setup karna hai. CLAUDE.md padh lo project context ke liye.
Teen cheezein init karo:
1. Flutter frontend (Provider package bhi add karo state management ke liye)
2. Node.js/Express backend (main API — auth, MongoDB, business logic ke liye)
3. Python FastAPI microservice (ml_service/ folder) — ML models yahan load honge
Proper folder structure banao (frontend/, backend/, ml_service/, design/ already hai).
MongoDB Atlas connection ka boilerplate bhi laga do (.env se URI lena hai, hardcode nahi).
```

---

## Phase 1 — Backend Foundation (Auth + Database Schema)

**Kaam:**
- MongoDB schemas: `User`, `MealLog`, `FoodNutrition` (ChatLog abhi skip — chatbot future hai)
- Auth API: signup, login, forgot-password (JWT + bcrypt)
- User setup API: height/weight/goal save karna

**Claude Code Prompt:**
```
CLAUDE.md padho. Ab Phase 1 shuru karo: backend mein MongoDB schemas banao
(User, MealLog, FoodNutrition — ChatLog abhi nahi chahiye, chatbot future feature hai).
User schema mein height, weight, goal, gender fields honi chahiye — koi medical
condition/alert logic nahi abhi.
Phir JWT + bcrypt based auth API banao: signup, login, forgot-password (email OTP).
```

---

## Phase 2 — ML Model API (Python Inference Service)

**Kaam:**
- Trained models (`.pth` files — classification + UNet) ko ek Python service mein wrap karo (FastAPI ya Flask)
- Endpoint: image le kar → dish name + area-ratio + plate-detected(y/n) return kare
- Node backend se yeh Python service call ho (internal API)
- Standard reference-weight table ko code mein daalo (already research ho chuki hai)

**Claude Code Prompt:**
```
CLAUDE.md padho — Weight/Calorie Estimation section dekho, wahi logic implement karna hai.
Ek Python inference service banao jo:
1. Image le kar EfficientNet classification model se dish predict kare
2. UNet model se food mask nikale, area-ratio calculate kare
3. Plate detection try kare (Hough Circle) — agar mile to precise area, warna area-ratio fallback
4. Reference table (main tumhe values dunga) se weight aur calories nikale
5. JSON response de: {dish, weight_grams, calories, method_used}
Model files [path bata do] se load hongi.
```

---

## Phase 3 — Frontend Screens (Figma → Flutter)

**Kaam:** Har screen ko Figma screenshot dekh kar Flutter widget banana. Ek-ek karke, order mein.

**Claude Code Prompt (per screen, example Home ke liye):**
```
CLAUDE.md padho — Design Quality Bar section zaroor dekho. "design/Main Dashboard.png"
dekho, yeh Home Dashboard screen hai (base version, final polish nahi).
Isay Flutter mein banao — overall layout/flow same rakho jo image mein hai, lekin
significantly polish karo: consistent spacing, proper visual hierarchy, smooth
loading/empty/error states, thoda better micro-interactions/animations. Provider
use karo state management ke liye (data models alag rakho). Abhi dummy/static data
use karo, API integration Phase 4 mein hogi.
```
(Yehi pattern har screen ke liye repeat karo, actual filename `design/` folder se:

| Screen | Filename |
|---|---|
| Splash | `Splash Screen.png` |
| Onboarding (3 screens) | `Onboarding1.png`, `Onboarding2.png`, `Onboarding3.png` |
| Signup | `Sign Up Screen.png` |
| Login | `Login Screen.png` |
| Forgot Password | `Forgot Password Screen.png` |
| Setup — Identity | `Setup_ Identity.png` |
| Setup — Stats | `Setup_ Stats.png` |
| Setup — Goal | `Setup_ Goal.png` |
| Setup — Health Profile | `Setup_ Health Profile.png`, `Setup_ Health Profile (1).png` |
| Home Dashboard | `Main Dashboard.png` |
| History | `Calorie History.png` |
| Camera (Log) | `Live AI Camera Viewfinder.png` |
| NutriBot (placeholder) | `NutriBot Chat.png` |
| Profile & Settings | `Profile & Settings.png` |
| Reminders (settings) | `Reminders.png` |
| Account & Security (settings) | `Account and Secuirity.png` |
| Change Email (settings) | `Change Email.png` |
| Stats Edit (settings) | `Stats Edit.png` |

Filenames mein spaces hain, so quotes mein likhna: `"design/Setup_ Health Profile.png"`)

**Important:** Result screen (jab photo analyze ho) Figma mein nahi hai — pehle
iska structure discuss karo, phir banao.

---

## Phase 4 — Frontend-Backend Integration

**Kaam:**
- Signup/login screens ko auth API se connect karo
- Camera/upload screen se image backend (Python ML service via Node) tak bhejo
- Result screen mein real data dikhao
- Home/History screens mein MongoDB se real logs dikhao

**Claude Code Prompt:**
```
CLAUDE.md padho. Ab frontend ko backend se connect karna hai.
[Specific screen bata do] ko [specific API endpoint] se connect karo.
Loading states aur error handling zaroor add karo (jaise agar image analyze
fail ho jaye, ya network error aaye).
```

---

## Phase 5 — Testing & Polish

**Kaam:**
- End-to-end testing (signup → photo upload → result → history)
- Edge cases: plate detect na ho, koi food na mile image mein, network fail
- UI polish, animations, loading states

---

## Model Upgrade — 47 Classes + U-Net v2 + Portion Confirm (Dec 2026)

**Status:**
- [x] U-Net non-food fine-tune (v2, efficientnet-b0) — **2026-12-04**
- [x] 47-class classifier + U-Net v2 app mein integrate — **2026-12-12**: Parts A-G
      done (classifier, U-Net, analyze rules, portion logic, Flutter + Node, tests, docs).
- [x] Part H — Manual Log `final_consolidated_dataset.xlsx` ke 2,488 foods se, meal
      asli mein save hoti hai — **2026-12-13**. Commit abhi nahi hua.

**Kaam (jo hua):**
- Classifier: 47 classes (46 dishes + other), T 0.685, threshold 0.82 — checkpoint se
  runtime pe. sajji class nahi, mantu `others` mein, mutton_chop sirf purane logs ke liye.
- U-Net v2: efficientnet-b0, 512 input, threshold 0.45, not-food gate 0.03, Rule A 0.95,
  Rule B drop. 2,594 photos pe measure: 46 dishes ki 1,746 photos mein se 3 reject,
  not-food jinhe dish ka naam mila: 0 / 45.
- Portion: "photo suggests, user confirms" — per-dish coverage cut-offs, 3 portion types
  (pieces / katori-ya-plate / chamach), `PLATE_IN_KATORI = 2` (andaza). Data
  `NutriX_Dish_Data_Final.csv` se (Pakistani lab studies, USDA, UK CoFID, labels).
- Tests: ml_service 120, Flutter 590, Node 213 — sab pass.
- Manual Log (Part H): 2,488 foods MongoDB Atlas mein (`ManualFood`, per 100 g, 1,322
  ka source khaali), `GET /api/foods/search` (English + Roman Urdu), har item
  `POST /api/meals` (`entryMethod: 'manual'`). 46 photo dishes pe wahi portion sawal,
  katori/plate ki pichli choice dono raston mein yaad. Tests: Node 237, Flutter 602
  (sab pass; 3 History tests date pe depend karte hain). Detail: CLAUDE.md ka "Manual Log — Real Food
  List" section.
- Detail: CLAUDE.md ka "47-Class Classifier + U-Net v2 + Photo-Suggests-User-Confirms
  Portions" section.

**Future work:**
- U-Net ke liye noise augmentation
- `PLATE_IN_KATORI` asli plates pe paani ke test se measure karna
- Tole hue Pakistani khane ki photos se cut-offs check karna
- Asli scale ke liye reference object (card) ya depth
- Ek asli "not food" class
- xlsx ki 37 rows (calories macros se kaafi kam) aur 2 zero-kcal rows check karna
- NutriBot ki `foodDatabase.js` ko `ManualFood` pe point karna

---

## Notes

- Har phase complete hone pe CLAUDE.md ka "Status Tracker" update karo
- Agar koi bara decision badle (jaise backend framework), CLAUDE.md turant update karo
- NutriBot ka UI (placeholder) Phase 3 mein ban sakta hai, lekin backend logic kabhi
  nahi banega jab tak explicitly decide na ho
