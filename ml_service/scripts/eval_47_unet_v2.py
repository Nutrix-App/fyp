"""Re-measure the 47-class classifier + U-Net v2 on the evaluation photos.

Offline tool, not part of the service (nothing imports it). It runs the
real runtime predict_dish() and predict_mask() — the exact preprocessing the
app uses — so its numbers check that the runtime matches what was measured
before integration (CLAUDE / Part C of the 47-class task).

Photo sets:
  - test/ and eval_only/ of NutriX_Final_Dataset_v2.zip, read in place;
  - every photo of cut.rar, from a folder it was extracted to (outside the
    repo), e.g.  7z x cut.rar -o<somewhere>;
  - ml_service/test-image/.

Truth = "not_food" for test/others files named nonfood_*, for cut.rar
others/non_food/, and for the 3 interior photos in test-image; everything
else is "food".

Usage (from ml_service/):
  venv/Scripts/python.exe scripts/eval_47_unet_v2.py \
      --dataset-zip "C:/Users/PC/OneDrive/Desktop/New folder/NutriX_Final_Dataset_v2.zip" \
      --cut-dir <extracted cut.rar folder> \
      --out <results.csv>
"""

import argparse
import csv
import io
import sys
import zipfile
from collections import defaultdict
from pathlib import Path

ML_SERVICE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ML_SERVICE_DIR))

from PIL import Image  # noqa: E402

from config.reference_data import REFERENCE_DATA  # noqa: E402
from services.analyze import (  # noqa: E402
    MASK_OVERRIDE_CONFIDENCE,
    NOT_FOOD_MASK_COVERAGE_THRESHOLD,
    OTHER_DISH_KEY,
)
from services.inference import predict_dish, predict_mask  # noqa: E402

IMAGE_EXTS = {".jpg", ".jpeg", ".jfif", ".png", ".webp", ".gif", ".bmp"}
INTERIOR_PREFIXES = ("interior-design", "modern-dining-set", "modern-minimalist-interior")
# Classes outside the 47-class model: sajji was dropped, mantu was taught as
# "others". Reported separately; the pre-integration numbers left them out.
EXCLUDED_FOLDERS = {"sajji", "mantu"}
DATASET_ROOT = "NutriX_Final_Dataset_v2/"
FIELDS = ["set", "file", "folder", "truth", "dish", "confidence", "coverage"]


def _is_image(name: str) -> bool:
    return Path(name).suffix.lower() in IMAGE_EXTS


def iter_dataset_zip(zip_path: Path):
    with zipfile.ZipFile(zip_path) as z:
        for name in sorted(z.namelist()):
            if name.endswith("/") or not _is_image(name):
                continue
            for split in ("test", "eval_only"):
                prefix = f"{DATASET_ROOT}{split}/"
                if name.startswith(prefix):
                    folder = name[len(prefix):].split("/")[0]
                    file_name = name.rsplit("/", 1)[-1]
                    not_food = split == "test" and folder == "others" and file_name.startswith("nonfood_")
                    yield split, name, folder, "not_food" if not_food else "food", lambda n=name: z.read(n)


def iter_cut_dir(cut_dir: Path):
    for path in sorted(p for p in cut_dir.rglob("*") if p.is_file() and _is_image(p.name)):
        parts = path.relative_to(cut_dir).parts
        # Layout: photos/<class>/... and photos/others/<group>/...
        inner = parts[1:] if parts[0].lower() == "photos" else parts
        folder = inner[0] if inner[0] != "others" else f"others/{inner[1]}"
        not_food = inner[0] == "others" and inner[1] == "non_food"
        yield "cut", str(path.relative_to(cut_dir)), folder, "not_food" if not_food else "food", path.read_bytes


def iter_test_image(folder: Path):
    for path in sorted(p for p in folder.iterdir() if p.is_file() and _is_image(p.name)):
        not_food = path.name.lower().startswith(INTERIOR_PREFIXES)
        yield "test-image", path.name, "test-image", "not_food" if not_food else "food", path.read_bytes


def evaluate(rows_iter, writer, out_file):
    count = 0
    for set_name, file_name, folder, truth, read in rows_iter:
        row = {"set": set_name, "file": file_name, "folder": folder, "truth": truth}
        try:
            image = Image.open(io.BytesIO(read()))
            image.load()
            dish, confidence = predict_dish(image)
            mask = predict_mask(image)
            row.update(dish=dish, confidence=round(confidence, 4), coverage=round(float(mask.mean()), 4))
        except Exception as exc:  # unreadable file: record it, keep going
            row.update(dish=f"ERROR: {exc}", confidence="", coverage="")
        writer.writerow(row)
        count += 1
        if count % 100 == 0:
            out_file.flush()
            print(f"  {count} photos...", flush=True)
    return count


def summarize(csv_path: Path):
    with csv_path.open(newline="", encoding="utf-8") as f:
        rows = [r for r in csv.DictReader(f) if not r["dish"].startswith("ERROR")]

    def stats(subset):
        s = defaultdict(int)
        for r in subset:
            cov, conf, dish = float(r["coverage"]), float(r["confidence"]), r["dish"]
            gated = cov < NOT_FOOD_MASK_COVERAGE_THRESHOLD
            supported = dish != OTHER_DISH_KEY and dish in REFERENCE_DATA
            rule_a = gated and supported and conf >= MASK_OVERRIDE_CONFIDENCE
            named = (not gated and supported) or rule_a
            t = r["truth"]
            s[f"{t}_photos"] += 1
            if t == "food":
                s["food_gate_rejected"] += gated
                s["food_rule_a_rescued"] += rule_a
                s["food_final_422"] += gated and not rule_a
            else:
                s["notfood_passed_gate"] += not gated
                s["notfood_rule_a"] += rule_a
                s["notfood_got_dish_name"] += named
        return s

    def show(title, subset):
        s = stats(subset)
        print(f"\n{title}")
        print(f"  food photos {s['food_photos']}: gate rejected {s['food_gate_rejected']}, "
              f"Rule A rescued {s['food_rule_a_rescued']}, final 422 {s['food_final_422']}")
        print(f"  not-food photos {s['not_food_photos']}: passed gate {s['notfood_passed_gate']}, "
              f"Rule A {s['notfood_rule_a']}, got a dish name {s['notfood_got_dish_name']}")

    print(f"\nRows: {len(rows)} (errors skipped)")
    print(f"Gate {NOT_FOOD_MASK_COVERAGE_THRESHOLD}, Rule A at {MASK_OVERRIDE_CONFIDENCE}")
    print("\n=== Without sajji/mantu (comparable to the pre-integration numbers) ===")
    kept = [r for r in rows if r["folder"] not in EXCLUDED_FOLDERS]
    for set_name in ("test", "eval_only", "cut", "test-image"):
        show(set_name, [r for r in kept if r["set"] == set_name])

    dishes46 = [
        r for r in kept
        if r["set"] in ("test", "cut") and not r["folder"].startswith("others")
    ]
    gated = [r for r in dishes46 if float(r["coverage"]) < NOT_FOOD_MASK_COVERAGE_THRESHOLD]
    print(f"\nHeadline: real photos of the 46 dishes (test + cut): {len(dishes46)}, "
          f"gate rejected {len(gated)}: " + ", ".join(f"{r['folder']} ({r['file'].rsplit('/', 1)[-1]})" for r in gated))
    nf = [r for r in kept if r["truth"] == "not_food" and r["set"] in ("test", "cut")]
    show("All not-food in test + cut", nf)

    print("\n=== sajji / mantu (not classes of this model), for reference ===")
    for folder in sorted(EXCLUDED_FOLDERS):
        sub = [r for r in rows if r["folder"] == folder]
        by_dish = defaultdict(int)
        for r in sub:
            by_dish[r["dish"]] += 1
        print(f"  {folder}: {len(sub)} photos -> " + ", ".join(f"{k} {v}" for k, v in sorted(by_dish.items(), key=lambda kv: -kv[1])))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dataset-zip", type=Path, required=True)
    parser.add_argument("--cut-dir", type=Path, required=True)
    parser.add_argument("--test-image", type=Path, default=ML_SERVICE_DIR / "test-image")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--summary-only", action="store_true", help="Only summarize an existing --out CSV")
    args = parser.parse_args()

    if not args.summary_only:
        with args.out.open("w", newline="", encoding="utf-8") as out_file:
            writer = csv.DictWriter(out_file, fieldnames=FIELDS)
            writer.writeheader()
            total = 0
            for label, rows_iter in (
                ("dataset zip (test + eval_only)", iter_dataset_zip(args.dataset_zip)),
                ("cut.rar", iter_cut_dir(args.cut_dir)),
                ("test-image", iter_test_image(args.test_image)),
            ):
                print(f"Evaluating {label}...", flush=True)
                total += evaluate(rows_iter, writer, out_file)
        print(f"Wrote {total} rows to {args.out}")

    summarize(args.out)


if __name__ == "__main__":
    main()
