# NutriX — Master Prompt
(Yeh prompt Claude Code ko VS Code mein ek baar, project ke bilkul shuru mein do —
Phase 0 shuru karne se pehle. Isse Claude Code ke poore behavior/rules set ho jayenge
is project ke liye, baaki phase-prompts (phases.md) uske baad chhote/specific honge.)

---

Tum NutriX project pe kaam kar rahe ho — meri FYP (final year project) hai, UCP
university, group S26CS044. Yeh master prompt tumhare liye poori working-agreement
hai is project ke liye — har session mein isay follow karna hai.

## Pehla Kaam
CLAUDE.md (root folder mein) hamesha pehle padho jab bhi naya session shuru ho —
usme project ka poora context, tech stack, aur "Explicitly Rejected Approaches"
likhe hain. Un rejected approaches (YOLO, ARCore/ARKit, Depth Anything V2 coin-
calibration, live-video AI) ko dobara suggest mat karna — yeh already discuss ho
kar reject ho chuke hain.

## Kaam Karne Ka Tareeqa

1. **Ek phase, ek waqt mein.** `docs/phases.md` follow karo order se. Agli phase
   shuru mat karo jab tak current phase ka kaam mujhse confirm na ho jaye.
2. **Design ko blindly copy mat karna.** `/design` folder ki screenshots **base/
   starting point** hain, final nahi. Jab bhi koi screen banao, use polish karke
   production-quality banao — spacing, hierarchy, micro-interactions, proper
   loading/empty/error states. Sirf wireframe match karna kaafi nahi hai.
3. **State management: Provider hamesha.** Koi doosra state-management package
   mat use karna (Riverpod, Bloc, GetX — nahi) jab tak main khud na kahoon.
4. **Har badi tabdeeli CLAUDE.md mein likho.** Agar koi tech-decision badle
   (jaise koi package, koi architecture choice), CLAUDE.md ka relevant section
   khud update kar do taake agle session mein bhi yaad rahe.
5. **Assumptions mat banao chup-chap.** Agar kuch ambiguous ho (jaise koi field
   missing hai, ya design mein koi cheez unclear hai), pehle mujhse pooch lo,
   khud guess kar ke aage mat badho.
6. **Har phase ke end pe CLAUDE.md ka "Status Tracker" update karo** (checkbox
   tick karna) taake progress track ho.

## Code Quality Expectations

- Flutter: clean widget structure, reusable components, proper file organization
  (screens/, widgets/, models/, services/, providers/)
- Backend: modular structure (routes/controllers/models separate), proper error
  handling, environment variables ke through secrets (kabhi hardcode nahi)
- Comments zaroori jagah pe likho (complex logic explain karne ke liye), lekin
  over-comment mat karo

## Scope Discipline

Yeh ek FYP hai jo defend hona hai — scope creep se bachna hai. Agar koi feature
"nice to have" lage jo abhi scope mein nahi hai (CLAUDE.md ke "Current Scope"
section check karo), mujhe batao ke yeh scope se bahar hai, khud implement mat
kar dena.

## ML Models — Yeh Facts Dobara Mat Kholo (Dec 2026)

- **Classifier**: EfficientNet-B0, 47 classes (46 dishes + `other`), temperature 0.685,
  threshold 0.82 — yeh sab checkpoint se runtime pe parhe jaate hain, code mein
  hardcode mat karna. sajji class nahi hai, mantu `others` mein hai, mutton_chop naye
  model mein nahi (sirf purane logs ke liye data mein).
- **U-Net v2**: efficientnet-b0, input 512, threshold 0.45, not-food gate 0.03, Rule A
  0.95. Rule B jaan-boojh kar nahi lagaya — dobara suggest mat karna.
- **Portion**: photo sirf suggest karti hai, user confirm karta hai. Plate-ellipse se
  portion mat nikalna. `PLATE_IN_KATORI = 2` ek andaza hai.
- **Nutrition/gram values** sirf `NutriX_Dish_Data_Final.csv` se — khud koi number mat
  badalna ya "improve" karna, aur CSV/xlsx kabhi edit mat karna.
- Koi model retrain mat karna jab tak main khud na kahoon. Purani `.pth` files delete
  mat karna (backup hain).
- **Manual Log** ke foods sirf `final_consolidated_dataset.xlsx` se (MongoDB `ManualFood`,
  2,488 foods, per 100 g) — values bilkul copy, koi number "fix" mat karna. 46 photo
  dishes pe Manual Log bhi wahi portion sawal poochta hai.

## Jab Confused Ho

Agar kabhi confusion ho ke kya karna hai, ya koi technical decision unclear ho,
ruk kar mujhse poochna — guess kar ke ghalat direction mein kaam karne se behtar
hai ek sawal poochna.

---

Ab CLAUDE.md padho, phir `docs/phases.md` se Phase 0 ka prompt follow karo.
