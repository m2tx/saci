# Stage 39 — Character definition foundation
GDD: §5, §8.3. Shared tech for Stages 40–41; the shapes stay as they are (polished-cartoon pass,
~3.5 heads, mitten hands, every bone, clip, slot, accessory name and joint height kept).
- [x] `rigging.SkinnedBuilder.bind_blend(bone, parent, joint, radius)`: newly added vertices
      within `radius` of `joint` get smoothstep weights split between `parent` and `bone` (the
      rest 100% `bone`); `bind()` stays. A `tube(m, points, radii, mat, segments)` helper lofts one
      continuous limb through its joints (shoulder→elbow→wrist, hip→knee→ankle, neck), replacing
      the sphere + two cylinders per joint.
- [x] Resolution constants `SEG_HEAD` (~24×12), `SEG_TORSO` (16), `SEG_LIMB` (10), `SEG_SMALL` (8)
      at the top of `generate_characters.py`, replacing the literal `segments=`/`rings=` values.
- [x] Real UVs on patterned character slots (box projection at `CHARACTER_TILE_METRES` ≈ 0.25;
      eyes and other flat slots keep one texel) and new subtle patterns in `common.py`: `cloth`
      (shirt, pants, cloth_white), `knit` (wool cap, shawl), `leather_grain` (shoes, leather),
      `hair_strands`, `skin` (faint, no normal map). Albedo stays near-white so `_tint` still works.
- [x] Optional: `src/world/character_look.gd` adds a soft rim light and per-slot roughness to
      character materials (villagers via `NpcAppearance._tint`, and the Saci); keep it only if
      it reads well in the tour shots, otherwise note why it was dropped.
- [x] Budgets in `tests/test_models.gd`: body 1400 → 4500, accessory 300 → 900 vertices; new test:
      no character vertex has more than 2 bone weights and every vertex's weights sum to 1.
- [x] `make assets`, `make test`, `make tour`: no joint seams or spiking vertices in walk/run/work,
      tint still correct per NPC.
Notes:
- **Skinning** (`blender_scripts/rigging.py`): `chain_weights(bones, joints, radius)` /
  `SkinnedBuilder.bind_chain(...)` weight every still-unweighted vertex along a bone chain:
  `bones[0]` before `joints[0]`, `bones[k]` between joints, smoothstep-blended within `radius` of the
  nearest joint's plane (joint = (point, axis)); at most 2 bones per vertex, weights sum to 1.
  `joint_axes(points)` gives each polyline point's bisector. `bind()` (rigid) is unchanged.
- **Chains** (`Body.torso_chain/arm_chain/leg_chain`): torso hips→spine→chest→neck (radii 0.05,
  0.07, 0.02), arm chest→upper_arm→forearm→hand, leg hips→thigh→shin→foot. `bind_torso(b, sk)` binds
  anything worn on the trunk: **every accessory that was bound to hips/spine/chest now uses it**, so
  clothes bend with the body. The shoulder ball stays rigid on `chest` (splitting it made lumps when
  the arm swung forward); the arm `tube` starts inside it and blends.
- **Shapes**: `tube(m, points, radii, mat)` = one continuous limb along a polyline, `TUBE_STEPS` (3)
  bands per segment, per-segment materials (male sleeve: shirt above the elbow, skin below). `loft`
  takes one material per band: the male trousers + shirt are one surface from the hips to the neck
  (women keep a separate skirt). Neck = 3-point tube chest→neck→head. Resolution constants
  `SEG_HEAD/RINGS_HEAD` 24/12, `SEG_TORSO/RINGS_TORSO` 16/6, `SEG_LIMB/RINGS_LIMB` 10/5,
  `SEG_SMALL/RINGS_SMALL` 8/4 (`ellipsoid` default), `SEG_TINY` 6. The Saci's builder is untouched
  (Stage 41) apart from `loft`'s new default (16 segments) and the textures.
- **Textures**: `common.CHARACTER_PATTERN` (merged into `MATERIAL_PATTERN` only by
  `generate_characters.py`, so props/buildings sharing `leather` are byte-identical): `skin` (skin,
  saci_skin; no normal map), `hair_strands` (hair), `cloth` (shirt, pants, accent, cloth_white,
  apron_white, saci_shorts), `knit` (accent_knit, saci_cap), `leather_grain` (shoes, leather). Each
  averages brightness 1, so the Godot tint keeps its colour. `SkinnedBuilder.to_object` keeps
  box-projected UVs at `rigging.CHARACTER_TILE_METRES` (0.25 m) for patterned materials, one texel for
  plain ones (eyes, brass, beads, metal). New material **`accent_knit`** (wool cap), tinted with
  `accent_color` (`NpcAppearance._tint`).
- **Godot**: `CharacterLook.polish(model)` (`src/world/character_look.gd`) turns on a soft rim
  (0.25, tint 0.5) and sets roughness/metallic per material (glossy eyes, shiny brass and metal);
  called by `NpcAppearance.apply` after `_tint` and by `SaciController._ready`. Kept: it reads well
  by day and does not glow at night.
- Imported vertices: bodies 2572–2772, Saci 1885, largest accessory 528 (budgets 4500 / 900): room
  for Stage 40. `test_models::test_character_skin_weights` checks ≤2 bones and normalised weights;
  its "some vertices blend" check skips the Saci until Stage 41.
- Previews without Godot: import the glb in Blender, multiply the slot textures by a colour and
  render Cycles CPU at 24 samples (about 5 s a frame); the tour shots are too far for joints.
- Known, unrelated to this stage (same on the previous commit): the tour lineup puts Zulmira on the
  bakery roof in `01c_villager_clips`, and the tour's "Bento asleep at 21:30" and "whistle next to
  Bento's bed wakes him" checks FAIL.
