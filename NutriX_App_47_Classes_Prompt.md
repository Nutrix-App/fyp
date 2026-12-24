# Task: Move the NutriX app from the 11-class classifier to the 47-class classifier, put in the U-Net v2, replace the portion logic, and connect the manual-logging food list

Work in `C:\Users\PC\OneDrive\Desktop\fyp\` (the `ml_service` Python service, the Flutter `frontend`, the Node `backend`, and the docs `CLAUDE.md`, `master_prompt.md`, `phases.md`). Read this whole prompt before you change anything. Work part by part. Before each edit, show me what you found. Do not skip a verification step.

## 0. Rules for this task

- Do not retrain anything.
- Do not delete the old model files. Back them up under a clear name.
- Do not commit or push unless I ask.
- If something in the repo contradicts this prompt (file names, mask size, loader format, response keys), stop and tell me. Do not guess.
- The only response changes allowed are listed in Part C and Part C2. Everything else in the `/analyze` response keeps its current keys and meaning.
- Do not invent or change any nutrition or gram value. There are two data files, each with its own job (section 1): the dish data CSV for the 46 photo dishes, and the manual-logging food list for foods the user types in. Never mix them up, and never edit either file.

## 1. Files

| What | Path |
|---|---|
| New classifier | `C:\Users\PC\OneDrive\Desktop\New folder\model11_47last\NutriX_EfficientNetB0_47_last_20261209_1542_CHECK.pth` (SHA-256 `8de308c2f80b4789feda3b6b56c85a7f4ee605bcc587f4bb1fd75211287f2409`) |
| New U-Net package | `C:\Users\PC\OneDrive\Desktop\New folder\Unet-Final-Model-and-notebook-main.zip` → inside it, `nutrix_unet_b0_512_nonfood_ft2_outputs.zip` → `best_model.pth` (SHA-256 `896dcc40ad366d8a64fb30b82b0bb5af110691edc65583a32d0b357f69224092`), `inference_config.json`, `metrics.json`, `history.json`, `before.json` |
| U-Net background and reasons | `README.md` in the same zip. It was written for the old 11-class classifier. Where it and this prompt disagree, **this prompt wins**. |
| **Dish data (verified, the only source for nutrition and grams)** | `C:\Users\PC\OneDrive\Desktop\New folder\NutriX_Dish_Data_Final.csv`, one row per class (46 dishes + `others`). Columns: `raw_class`, `key`, `display`, `portion_type` (`pieces` / `katori` / `chamach` / `none`), `default_container`, `grams_per_piece`, `grams_per_katori`, `grams_per_plate`, `grams_per_chamach`, `kcal_100g`, `carbs_100g`, `protein_100g`, `fat_100g`, `coverage_small_below`, `coverage_typical`, `coverage_large_above`, `source`, `source_link`, `verify_status`, `verify_note`. The full sheet with all sources and notes is `NutriX_Portion_Data_Verified.xlsx` in the same folder. |
| **Manual-logging food list (verified final, the only source for foods the user logs by hand)** | `C:\Users\PC\OneDrive\Desktop\New folder\final_consolidated_dataset.xlsx`, one sheet, 2,488 rows, one row per food, values per 100 g. Columns: `dish_name`, `calories`, `carbs`, `protein`, `fats`, `standard_urdu_name`, `matched_dataset` (source; empty in 1,322 rows), `matched_excel_row`, `nutrix_key`, `match_type` (`Exact` / `Close` / `Proxy`, only in the 40 newest rows), `reference_item`, `notes`. `dish_name` and `standard_urdu_name` are unique. 46 rows have a `nutrix_key`: these are the same 46 photo dishes, and their values equal the CSV exactly (checked 2026-12-12). Used only in Part H. |
| Evaluation photos | `C:\Users\PC\OneDrive\Desktop\New folder\NutriX_Final_Dataset_v2.zip` (use only `test/` and `eval_only/`; read the zip in place or extract it outside the repo), `C:\Users\PC\OneDrive\Desktop\New folder\cut.rar` (568 photos, RAR5, needs 7-Zip or unrar), `ml_service\test-image\` (74 photos). Do not copy any of them into the repo. |

The folders that the U-Net README names under `New folder (2)` (`test_images`, `verdicts.csv`, `NonFood_Dataset_ready`, `Model_Test_Results`) are **not on this PC**. Use the evaluation photos above instead.

## 2. Facts about the new classifier (already measured, do not re-open)

- timm `efficientnet_b0`, 47 classes, checkpoint keys: `model_state_dict`, `class_names`, `num_classes`, `model_kwargs` (`drop_rate 0.3`, `drop_path_rate 0.2`), `temperature` = 0.685459554195404, `confidence_threshold` = 0.82, `others_class` = `"others"`, `show_two_names_pairs`, `preprocess`.
- **The current loader cannot open it.** With torch 2.13 (the venv), `torch.load` defaults to `weights_only=True`, which fails on this file because it holds numpy values. Load it with `weights_only=False`. This is safe only because the file is our own, and its SHA-256 is checked above. Put that reason in a comment.
- Preprocessing used in training:
  1. `ImageOps.exif_transpose`;
  2. a transparent background (RGBA / LA / P with transparency) is pasted on **white**;
  3. `.convert("RGB")`;
  4. `Resize(256)` on the short side (bilinear), then `CenterCrop(224)`;
  5. `ToTensor`, then ImageNet mean `[0.485, 0.456, 0.406]` and std `[0.229, 0.224, 0.225]`.
  
  The app today does `Resize((224, 224))` (a stretch) with no EXIF step. That is **wrong** for this model.
- Confidence = `softmax(logits / temperature)` top-1, from 0 to 1. A photo is **unknown** when the top-1 class is `"others"` **or** the confidence is below 0.82. Read the temperature, the threshold and the class list from the checkpoint at runtime, not from hard-coded copies.
- Removed on purpose: `sajji` is not a class. Mantu photos are taught as `others`. `mutton_chop` from the old 10 dishes is **not** in the new model.

## 3. The 47 classes: exact raw names, the key to use, and the display name

Raw names must match the checkpoint's `class_names` exactly. Some have a space or a typo, for example `"gajar_ka_ halwa"` and `"kaju_katliii"`. Assert at startup that the checkpoint's list equals this list.

| # | Raw class name (checkpoint) | App key (`reference_data.py`) | Display name |
|---|---|---|---|
| 1 | `Bhakr wadi` | `bhakarwadi` | Bhakarwadi |
| 2 | `alo mutter` | `aloo_mutter` | Aloo Mutter |
| 3 | `alo_anda` | `aloo_anda` | Aloo Anda |
| 4 | `alo_ghost` | `aloo_gosht` | Aloo Gosht |
| 5 | `alo_shimla` | `aloo_shimla_mirch` | Aloo Shimla Mirch |
| 6 | `aloo gobi` | `aloo_gobi` | Aloo Gobi |
| 7 | `aloo_keema` | `aloo_keema` | Aloo Keema |
| 8 | `bhindi` | `bhindi` | Bhindi |
| 9 | `bhutta` | `bhutta` | Bhutta |
| 10 | `biryani` | `biryani` | Biryani |
| 11 | `boiled_Egg` | `boiled_egg` | Boiled Egg |
| 12 | `champain` | `champain` | Champain (Mutton Chanp) |
| 13 | `channa_masala` | `chana_masala` | Chana Masala |
| 14 | `chapli_kabab` | `chapli_kabab` | Chapli Kabab |
| 15 | `chicken_manchorian` | `chicken_manchurian` | Chicken Manchurian |
| 16 | `chicken_roast` | `chicken_roast` | Chicken Roast |
| 17 | `chicken_tikka` | `chicken_tikka` | Chicken Tikka |
| 18 | `chicken_white_karahi` | `chicken_white_karahi` | Chicken White Karahi |
| 19 | `chicken_wings` | `chicken_wings` | Chicken Wings |
| 20 | `daal_mash` | `daal_mash` | Daal Mash |
| 21 | `finger_fish` | `finger_fish` | Finger Fish |
| 22 | `fried_egg` | `fried_egg` | Fried Egg |
| 23 | `fried_rice` | `fried_rice` | Fried Rice |
| 24 | `gajar_ka_ halwa` | `gajar_ka_halwa` | Gajar ka Halwa |
| 25 | `gulab_jamun` | `gulab_jamun` | Gulab Jamun |
| 26 | `haleem` | `haleem` | Haleem |
| 27 | `hari chatni` | `hari_chutney` | Hari Chutney |
| 28 | `imarti` | `imarti` | Imarti |
| 29 | `kachomar_salad` | `kachumar_salad` | Kachumar Salad |
| 30 | `kaju_katliii` | `kaju_katli` | Kaju Katli |
| 31 | `kulfi` | `kulfi` | Kulfi |
| 32 | `motichur_ka_ladu` | `motichoor_laddu` | Motichoor Laddu |
| 33 | `mutanjan` | `mutanjan` | Mutanjan |
| 34 | `naan_khatai` | `naan_khatai` | Naan Khatai |
| 35 | `namak_para` | `namak_paray` | Namak Paray |
| 36 | `nihari` | `nihari` | Nihari |
| 37 | `omelette` | `omelette` | Omelette |
| 38 | `onion_rings` | `onion_rings` | Onion Rings |
| 39 | `others` | `other` (the existing `OTHER_DISH_KEY`) | (no dish, catch-all) |
| 40 | `palak_ghost` | `palak_gosht` | Palak Gosht |
| 41 | `paye` | `paye` | Paye |
| 42 | `phirni` | `phirni` | Phirni |
| 43 | `pulao` | `pulao` | Pulao |
| 44 | `rasgulla` | `rasgulla` | Rasgulla |
| 45 | `seekh_kebab` | `seekh_kebab` | Seekh Kebab |
| 46 | `sohan_halwa` | `sohan_halwa` | Sohan Halwa |
| 47 | `soji_halwa` | `suji_halwa` | Suji Halwa |

That is 46 supported dishes plus `other`. The 9 old keys that stay are: `aloo_mutter`, `aloo_gobi`, `bhindi`, `bhutta`, `biryani`, `chicken_roast`, `chicken_wings`, `gajar_ka_halwa` and `gulab_jamun`. Their nutrition in the data file equals the existing values. `champain` is its own key with its own data. Keep `mutton_chops` in the data only so that meals already logged with it still display; it is not a prediction class any more.

## Part A: Classifier swap (`ml_service`)

1. Back up `ml_service\models\Nutrix_EfficientNetB0_final.pth` as `Nutrix_EfficientNetB0_final_old_11class.pth`. Copy the new checkpoint into `ml_service\models\` and point `_CLASSIFIER_FILENAME` at it. Verify the SHA-256.
2. `model_loader.py`:
   - load with `weights_only=False` (with the comment from section 2);
   - create the model with `num_classes` and `**checkpoint["model_kwargs"]`;
   - load with `strict=True`;
   - keep `temperature`, `confidence_threshold`, `others_class` and `show_two_names_pairs` from the checkpoint and expose them;
   - assert that the class list equals section 3.
3. `inference.py`: make the classifier preprocessing exactly section 2. Apply the temperature before the softmax. `predict_dish` keeps returning `(dish_key, confidence)`, but it returns `"other"` when the top-1 class is `others` or the confidence is below `confidence_threshold`. Add a second function, or an extra return value, that also gives the top-3 `(key, prob)` list. Part C uses it.
4. `config/class_mapping.py`: replace `CLASS_NAMES` and `CLASS_NAME_MAPPING` with the section 3 table, so every raw name maps to its key and `others` maps to `"other"`.
5. `config/reference_data.py`: rebuild `REFERENCE_DATA` from `NutriX_Dish_Data_Final.csv`, one entry per dish key (46), plus the legacy `mutton_chops` entry, unchanged.
   - Each entry holds `portion_type`, `default_container`, the gram units (`piece` / `katori` / `plate` / `chamach`; only the ones the row has), `per_100g` (calories, carbs, protein, fats), `source`, `source_link`, and the three coverage cut-offs.
   - Copy the values exactly. Do not round them or "improve" them.
   - Keep a `portions_g` small/medium/large for every dish, so the old response keys still work. Medium = 1 piece, 1 katori, or 1 chamach for the dish's own type, or ½ plate for plate-default dishes. Small = 0.5× medium and large = 1.5× medium (the existing Swedish Food Agency 50/100/150 tiers).
   - Rewrite the docstring: 46 dishes; where the values come from (Pakistani lab studies Khan 2019 and Bibi 2024, USDA, UK CoFID, brand labels, and secondary sites, as listed per dish in the CSV); and the fact that 5 dishes use a proxy (aloo keema, chicken white karahi, mutanjan, aloo shimla mirch, and the gajar halwa katori weight). The `verify_note` column says which proxy each one uses.
   - Add a test that every key in the CSV has an entry and that every number matches the CSV.

## Part B: U-Net v2 swap (`ml_service`)

Do steps 1 and 2 of the U-Net `README.md`, with these corrections. Today's loader builds `smp.Unet(encoder_name="resnet34")` and resizes to 256 with threshold 0.5. All three are wrong for v2.

1. Back up `models\best_unet_model.pth` as `best_unet_model_old_resnet34_pre_v2.pth`. Put the v2 `best_model.pth` in its place, or update the path in one place. Verify the SHA-256. Copy `inference_config.json`, `metrics.json`, `history.json` and `before.json` next to it.
2. Load it as `smp.Unet("efficientnet-b0", encoder_weights=None, in_channels=3, classes=1)` with `torch.load(..., weights_only=True)` and `strict=True`. It must report no missing or unexpected keys.
3. Preprocessing:
   1. `ImageOps.exif_transpose`;
   2. `.convert("RGB")`;
   3. stretch to **512×512** (PIL `BILINEAR`, no letterbox);
   4. divide by 255, then ImageNet mean/std.
4. Threshold the sigmoid at `SEG_THRESHOLD = 0.45`, with a comment pointing to `inference_config.json`.
5. Downsize the 512 mask to the **256×256** mask that `analyze.py` and `plate_detection.py` expect, using `NEAREST` after the threshold. Do not change the mask size.

## Part C: `analyze.py` rules (values already measured with BOTH new models together)

I ran the v2 U-Net and the 47-class classifier together on 2,594 photos with the exact preprocessing above:

| Photo set | Photos | Result |
|---|---|---|
| v2 test split | 1,434 food, 15 not-food | Gate rejected 10 food. All 15 not-food rejected. |
| `eval_only` | 551 food look-alikes | Gate rejected 1. |
| `cut.rar` | 528 food, 20 not-food | Gate rejected 3 food. 1 not-food passed the gate (cutlery, 5.1% mask), but the classifier said `other`. |
| Synthetic (white, black, grey, noise, 2 empty plates, menu text, flat colours) | 10 | All rejected. |

The headline numbers:

- Real photos of the 46 dishes: 1,746, and the gate rejected only **3** (fried_egg, kulfi, boiled_Egg, all white foods).
- Not-food photos that got a dish name and calories: **0 of 45**.

So:

1. Keep `NOT_FOOD_MASK_COVERAGE_THRESHOLD = 0.03`. Rewrite its comment with the numbers above, replacing the old 4+5 photo spot-check.
2. **Rule A (mask override), value 0.95:** if `coverage < 0.03` and the dish is a supported one and `confidence >= MASK_OVERRIDE_CONFIDENCE = 0.95`, do not raise 422.
   - Return the normal result with `portion_size = "medium"`, `method_used = "classifier_only"`, `"mask_uncertain": True`, `food_ratio` = the rounded coverage, and `plate_detected = False`.
   - Skip the plate and area maths in this branch.
   - Why 0.95: it rescued 2 real dishes and let 0 not-food through. At 0.80–0.90 an empty plate passed as `gulab_jamun` (0.949).
3. **Rule B (weak mask + low confidence): do NOT add it.** At every tested value (0.05 / 0.07 / 0.10) it rejected real dish photos (1 / 3 / 4) and caught at most 1 not-food photo. The README's own acceptance rule says to drop it in that case. Write this in the comment and in the docs.
4. Replace `LOW_CONFIDENCE_THRESHOLD = 0.65`. With the new model, anything below 0.82 is already `"other"`.
   - Set `low_confidence: True` when the dish is named but the top-2 classes form a pair in `show_two_names_pairs` (for example biryani/pulao or nihari/paye) and the second probability is at least 0.10.
   - In that case add the optional key `"alternative_dish": <key of #2>`, so the Edit screen can offer it first.
5. The `"other"` branch: its message must say "supported 46 dishes", not "10 dishes". For an `"other"` result caused by low confidence (not by the `others` class), add the optional key `"suggestions"`: up to 3 dish keys with probability ≥ 0.10, so the manual picker can show them first.
6. Allowed new optional response keys: `mask_uncertain`, `alternative_dish`, `suggestions`. Allowed new value: `method_used = "classifier_only"`. Part C2 adds the portion keys. Nothing else changes.

## Part C2: New portion logic (replaces the 0.15 / 0.30 rule)

**Why it changes:** with the old fixed cut-offs, 59% of dish photos came out "large". The plate detector says "plate found" on 97% of photos, including close-ups with no visible plate, so its ellipse cannot be trusted for area ratios. A single photo has no scale and no depth. So the app now **suggests** a portion from the photo, and the **user confirms it in one tap**.

1. **The coverage used for the suggestion:** `coverage = mask.sum() / mask.size` on the whole 256×256 v2 mask. Do **not** use the plate-ellipse ratio for this. Keep calling `detect_plate` and keep returning `plate_detected` and `food_ratio` as today, for the report, but they no longer decide the portion.
2. **The per-dish tier from coverage:** `small` if coverage < `coverage_small_below`, `large` if coverage > `coverage_large_above`, otherwise `medium`. These are the dish's own 25th and 75th percentiles, measured with the v2 U-Net on about 38 photos per dish. Replace `get_portion_grams(dish, area_ratio)` with this per-dish rule.
3. **The suggestion, by `portion_type`:**

   | portion_type | Dishes | Question in the app | Options | Default from the tier | Grams |
   |---|---|---|---|---|---|
   | `pieces` | 19 (eggs, omelette, gulab jamun, rasgulla, imarti, laddu, kaju katli, naan khatai, sohan halwa, kulfi, seekh kebab, chapli kabab, wings, tikka, champain, finger fish, bhutta, chicken roast) | "Kitne pieces?" | a stepper 1–10, with ½ allowed | small 1, medium 1, large 2 | pieces × `grams_per_piece` |
   | `katori` | 26 (curries, daal, haleem, nihari, paye, halwas, rice dishes, salads, namak paray, onion rings, bhakarwadi) | First "Katori ya Plate?", then the amount | katori: ½, 1, 1½, 2. Plate: ¼, ½, ¾, poori | katori: small ½, medium 1, large 1½. Plate: small ¼, medium ½, large ¾ | katori × `grams_per_katori`, or plate fraction × `grams_per_plate` |
   | `chamach` | hari chutney | "Kitne chamach?" | 1–6 | 1, 1, 2 | count × `grams_per_chamach` |

   - `grams_per_plate` = 2 × `grams_per_katori` everywhere. This is an **estimate**: a 26 cm plate with a 1.5–2 cm food layer holds about 470–630 ml, and 1 katori = 1 cup = 240 ml. Keep it as one named constant, `PLATE_IN_KATORI = 2`, with that comment, so it can change later in one place.
   - The container choice is asked on **every** meal, not once per user. The default is the user's **last choice for that same dish**, stored on the device. With no history, use the row's `default_container`: `plate` for biryani, pulao, fried rice and mutanjan, `katori` for the rest.
4. **New response keys** (added; the old ones stay):
   - `portion_type`;
   - `portion_suggestion`, for example `{"container": "katori", "amount": 1}` or `{"pieces": 2}`;
   - `portion_units`, the dish's gram units from the CSV, so the app can recompute grams when the user changes the answer.
   
   `weight_grams`, `calories` and the macros are computed from the suggestion. `portion_size` stays `small` / `medium` / `large` (the tier). `method_used` becomes `"photo_suggested"` for this path; Rule A keeps `"classifier_only"` with the medium default.
5. **Confirm screen (Flutter):** show the dish, the question for its `portion_type` with the suggestion pre-selected, and the grams and calories updating live as the user changes the answer. Save the user's final answer (container, amount or pieces, grams) with the meal log, next to the suggestion, so the report can compare suggested and confirmed portions later.

## Part D: Measure again (mandatory)

Write `ml_service\scripts\eval_47_unet_v2.py`, outside the runtime import path. It runs the real `predict_dish` and `predict_mask` on:

- every photo in `test/` and `eval_only/` of `NutriX_Final_Dataset_v2.zip`;
- every photo in `cut.rar`;
- every photo in `ml_service\test-image\`.

It writes one CSV row per photo: set, file, truth (food / not food), dish, confidence, coverage. Truth = not food for `test/others` files whose name starts with `nonfood_`, for `cut.rar` `others/non_food/`, and for the 3 interior photos in `test-image`. Everything else is food.

Then print, per set: gate rejects of food, not-food that passed the gate, not-food that got a dish name, and the Rule A counts at 0.95. Your numbers must match Part C within 1–2 photos. If they don't, the preprocessing does not match. Stop and tell me before going further.

## Part E: The Flutter app and the Node backend

1. `frontend\lib\models\analysis_result.dart`: update `dishDisplayNames` and `dishReferenceData` to the 46 dishes, using the same keys, display names and the values from `NutriX_Dish_Data_Final.csv`, including the portion type and gram units. Update the comments that say 10 dishes.
   - Parse the new optional keys `portion_type`, `portion_suggestion` and `portion_units`.
   - Build the Part C2 confirm screen, with live grams and calories, the "Katori ya Plate?" toggle, and the per-dish last-choice memory (local storage).
   - The Node meal-log model stores the confirmed portion fields, and old logs without them still load.
   - Make the manual dish picker list all 46.
   - Use `alternative_dish` / `suggestions` when present.
   - Show a "Mask theek nahi bana, portion confirm karein" note when `mask_uncertain` is true.
   - Check `frontend\lib\data\dummy_food_data.dart`, `confirm_log_screen.dart`, `chat_provider.dart`, `chat_sheet.dart` and every test under `frontend\test\` that hard-codes the 10 dishes.
2. `backend\models\FoodNutrition.js` and the system text in `backend\services\chatService.js`: line 394 says "11 classes: 10 supported Pakistani dishes". Change it to "47 classes: 46 dishes + other". Also check anything that stores or validates dish keys, and old meals logged with `mutton_chops`; they must still display.
3. Show me every Flutter and Node change as a diff before you save it.

## Part F: Tests

- `ml_service`:
  - unit tests for `analyze_image` with `predict_dish`, `predict_mask` and `detect_plate` mocked, covering: gate → 422; Rule A → `mask_uncertain`; a confidence of 0.94 with an empty mask → 422; the `others` class → message branch; low confidence → `other` with `suggestions`; a pair → `alternative_dish`; a normal dish → unchanged keys;
  - a startup test that the checkpoint class list equals section 3, and that every non-`other` key has a `REFERENCE_DATA` entry;
  - portion tests:
    - the tier from coverage, using the per-dish cut-offs;
    - the grams for each `portion_type`, for example nihari 1 katori = 240 g, ½ plate = 240 g, poori plate = 480 g; boiled egg 2 pieces = 100 g; hari chutney 2 chamach = 30 g;
    - `PLATE_IN_KATORI` used everywhere;
    - the response keeping all old keys;
  - Flutter widget tests for the confirm screen: changing the container or the amount updates the grams and calories.
  - a smoke test that loads both real models and runs one photo from `test-image` (skip it if a file is missing).
- Run the full `ml_service`, Flutter and Node test suites. Show me the output. Everything must pass.

## Part G: Docs

Update `CLAUDE.md`, `master_prompt.md` and `phases.md` in each file's own style:

- the classifier is now 47 classes (46 dishes + other), with T 0.685, threshold 0.82, and sajji/mantu/mutton_chop handled as described;
- the U-Net is v2 (efficientnet-b0, 512, threshold 0.45, gate 0.03), with Rule A at 0.95 and Rule B dropped, and the Part C numbers;
- in `phases.md`, mark the U-Net non-food fine-tune done (2026-12-04) and this integration done or in progress;
- the portion logic is now "photo suggests, user confirms": per-dish coverage cut-offs, 3 portion types, `PLATE_IN_KATORI = 2` as an estimate, and the data sources from the CSV;
- future work: noise augmentation for the U-Net; measuring `PLATE_IN_KATORI` with a water test on real plates; weighed Pakistani photos to check the cut-offs; a reference object (a card) or depth for real scale; a real "not food" class.

Show a diff of each doc before saving.

**Note for the docs and the report:** on dataset dish photos, the whole-image food coverage has a median of 34%, and it differs a lot by dish (kulfi 12%, mutanjan 56%). The old fixed cut-offs (0.15 / 0.30) put 59% of photos in "large". That is why the cut-offs are now per dish, and why the user confirms the portion.

## Part H: Manual logging with `final_consolidated_dataset.xlsx`

Do this part only after Parts A–G pass. The app has two separate food data sets, and both must work:

| | Photo path | Manual path |
|---|---|---|
| When | The user takes a photo, and the classifier names one of the 46 dishes | The user searches for a food and types it in by hand |
| Data | `NutriX_Dish_Data_Final.csv` → `REFERENCE_DATA` (Part A step 5) | `final_consolidated_dataset.xlsx` (section 1) |
| Foods | 46 dishes, with portion types and grams | 2,488 foods, per 100 g only |

1. **Find first, change nothing.** Find how manual logging works today: the screen, the API route, the model (for example `FoodNutrition.js`), and where its food list comes from (a seed file, a database collection, a hard-coded list). Show me what you found and your plan before any edit.
2. **Import.** Write a script, outside the runtime path (for example `backend\scripts\import_manual_foods.js` or a Python script in `ml_service\scripts\`), that reads the xlsx and loads all 2,488 rows into the manual-logging store. Copy the per-100 g values exactly; do not round them. Keep `standard_urdu_name`, the source (`matched_dataset`), `match_type`, `reference_item` and `nutrix_key`. The script must be safe to run twice (no duplicate foods). Back up the old food list first, and keep foods that old meal logs point to, so old meals still display.
3. **Search.** The user can search by `dish_name` and by `standard_urdu_name` (Roman Urdu), ignoring case.
4. **Grams.** The user enters grams (or a serving that converts to grams). Calories and macros = value per 100 g × grams / 100.
5. **The 46 photo dishes.** A row with a `nutrix_key` is the same dish as the photo path. Show it once in search, not twice. When the user picks one of these, use the Part C2 portion question (katori / plate / pieces / chamach) from `REFERENCE_DATA`, so the two paths give the same grams and calories for the same answer.
6. **Do not drop or "fix" rows.** Rows with no source stay in the list. If you think a value is wrong, list it for me; do not change it. `match_type = Proxy` rows stay as they are (their values come from a similar food).
7. **Meal log.** A manual meal log saves the food id, the name, the grams and the computed values, and marks it as `manual` (photo meals are `photo`).
8. **Chatbot.** If `chatService.js` describes what the app knows, add that manual logging covers about 2,500 foods from the consolidated list, and photos cover 46 dishes.
9. **Tests.** The import count equals 2,488. Five rows chosen at random match the xlsx exactly. Searching "Meethi Lassi" and "biryani" works. For a `nutrix_key` dish, manual and photo give the same calories for the same portion answer. Old meal logs still load. Run the full test suites and show me the output.
10. **Docs.** Add the manual-logging data set to `CLAUDE.md`, `master_prompt.md` and `phases.md` (2,488 foods; per 100 g; 1,322 rows have no recorded source; the 46 photo dishes are shared with the CSV). Show a diff before saving.

## Final message

Give me:

- a short list of what changed, file by file;
- the Part D table;
- the Part H import count and search test results;
- the test results;
- anything you could not do, or that you need me to decide.
