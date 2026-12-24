# NutriX exercise animations

These animations were made by us for NutriX with Blender and our own Python
scripts (see `tools/animations/`). The movements, poses, clothing, studio scene
and renders are our own work. No motion capture or third-party animation is used.

## Layout

    <male|female>/<exercise-slug>/side.webp  side.mp4  front.webp  front.mp4  poster.png

480x480, 20 fps (24 fps for the fast ones: Jumping Jacks, High Knees, Butt Kicks, Jump Squats),
seamless loop. `poster.png` is the start position (side view). `exercises.json` lists
every exercise name, its category and its folders.

## Shared movements (one animation, two list entries)

- Decline Push-Ups (Arms) and Decline Push-Ups (Chest) -> `decline-push-ups`
- Plank Shoulder Taps (Abs) and Plank Shoulder Taps (Shoulders) -> `plank-shoulder-taps`
- Bodyweight Burpees (Full Body) and Burpees (Cardio) -> `bodyweight-burpees`
- Jump Squats (Legs) and Squat Jumps (Cardio) -> `jump-squats`

## Exercises

### Abs & Core

- Plank Hold -> `plank-hold`
- Crunches -> `crunches`
- Dead Bug -> `dead-bug`
- Bicycle Crunches -> `bicycle-crunches`
- Russian Twists -> `russian-twists`
- Plank Shoulder Taps -> `plank-shoulder-taps`
- Leg Raises -> `leg-raises`
- V-Ups -> `v-ups`

### Arms

- Arm Circles -> `arm-circles`
- Tricep Dips -> `tricep-dips`
- Isometric Bicep Hold -> `isometric-bicep-hold`
- Diamond Push-Ups -> `diamond-push-ups`
- Plank Up-Downs -> `plank-up-downs`
- Tricep Push-Ups -> `tricep-push-ups`
- Superman Arm Pulses -> `superman-arm-pulses`
- Decline Push-Ups -> `decline-push-ups`

### Chest

- Knee Push-Ups -> `knee-push-ups`
- Incline Push-Ups -> `incline-push-ups`
- Chest Squeeze Isometric Press -> `chest-squeeze-isometric-press`
- Standard Push-Ups -> `standard-push-ups`
- Wide Push-Ups -> `wide-push-ups`
- Push-Up to Side Plank -> `push-up-to-side-plank`
- Decline Push-Ups (Chest) -> `decline-push-ups`
- Push-Up Plus -> `push-up-plus`

### Back

- Superman -> `superman`
- Reverse Snow Angels -> `reverse-snow-angels`
- Bird Dog -> `bird-dog`
- Prone Y-Raises -> `prone-y-raises`
- Superman Pulses -> `superman-pulses`
- Reverse Plank -> `reverse-plank`
- Good Mornings (Bodyweight) -> `good-mornings`
- Swimmers -> `swimmers`

### Legs & Glutes

- Bodyweight Squats -> `bodyweight-squats`
- Glute Bridges -> `glute-bridges`
- Alternating Lunges -> `alternating-lunges`
- Wall Sit -> `wall-sit`
- Sumo Squats -> `sumo-squats`
- Single-Leg Glute Bridge -> `single-leg-glute-bridge`
- Bulgarian Split Squats -> `bulgarian-split-squats`
- Jump Squats -> `jump-squats`

### Shoulders

- Front Arm Raises -> `front-arm-raises`
- Lateral Arm Raises -> `lateral-arm-raises`
- Shoulder Circles -> `shoulder-circles`
- Plank Shoulder Taps (Shoulders) -> `plank-shoulder-taps`
- Pike Push-Ups -> `pike-push-ups`
- Y-T-W Raises -> `y-t-w-raises`
- Wall Handstand Hold -> `wall-handstand-hold`
- Pike Walk-Ups -> `pike-walk-ups`

### Full Body

- Standing Hamstring Stretch -> `standing-hamstring-stretch`
- Cat-Cow Stretch -> `cat-cow-stretch`
- Child's Pose Stretch -> `childs-pose-stretch`
- Hip Flexor Stretch -> `hip-flexor-stretch`
- Squat to Overhead Reach -> `squat-to-overhead-reach`
- Bodyweight Burpees (Full Body) -> `bodyweight-burpees`
- Bear Crawl -> `bear-crawl`
- Full-Body Stretch Flow -> `full-body-stretch-flow`

### Cardio

- Jumping Jacks -> `jumping-jacks`
- Marching in Place -> `marching-in-place`
- High Knees -> `high-knees`
- Standing Toe Taps -> `standing-toe-taps`
- Butt Kicks -> `butt-kicks`
- Step Touch -> `step-touch`
- Burpees -> `bodyweight-burpees`
- Squat Jumps -> `jump-squats`

## Licence

The animations, posters and `exercises.json` in this folder are licensed under
**CC BY 4.0** (see [LICENSE](LICENSE)). Credit them as "NutriX exercise animations,
CC BY 4.0". The code that renders them is under the MIT licence.

## Notes

- One-sided exercises show one side only (Push-Up to Side Plank, Bulgarian Split Squats,
  Standing Hamstring Stretch, Hip Flexor Stretch).
- Incline Push-Ups use a backless stool; Tricep Dips, Decline Push-Ups and Bulgarian
  Split Squats use a chair; Wall Sit and Wall Handstand Hold use a wall.

## Figure assets and their licence

The human figures are built from **MakeHuman / MPFB** assets, all released under
**CC0 1.0** (public domain dedication):

- base mesh, body-shape targets, `game_engine` skeleton and skin weights
  (bundled with MPFB);
- from the "MakeHuman system assets" pack: skin textures
  `young_caucasian_male` / `young_caucasian_female`, `low-poly` eyes with the
  brown iris, `eyebrow001`, hair `short02` / `ponytail01`, shoes `shoes05`.

The MPFB add-on's program code is GPLv3. It is only a tool used to build the
figures; its code is not included here. The MakeHuman team makes no claim over
renders or exported characters:
<https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md>

Blender is used as a tool (GPL); its licence does not apply to rendered output.
