# Stage 40 — Villager faces, hands, clothes and hair
GDD: §5 (cast), §8.3. Every `Body` joint height and `KIND_SHAPE` proportion stays the same.
- [x] Face (`build_head`): an eye-white ellipsoid with a round iris/pupil disc and a catchlight, a skin
      upper eyelid, curved tapered brows, a curved mouth with a lower-lip bulge, a rounder nose with
      nostril wings, ears with an inner hollow.
- [x] Hair: clumped locks along the hairline and a fringe (sideburns on men, longer locks to the nape
      on women), `hair_strands` texture.
- [x] Hands (`build_hand`): mitten with a knuckle bulge, two-part thumb, wrist cuff line; no new bones;
      `NpcAppearance.grip_for` still holds the axe and the lantern (tour `01e_joaquim_working`).
- [x] Clothes: shirt collar, sleeve cuffs, button placket; trouser hems, side pockets, brass belt
      buckle; flared skirt hem with a ruffle and a waistband; boots with a dark sole and laces. New
      fixed materials `button`, `sole`.
- [x] All 26 accessories keep their names and anchors, move to the segment constants and get trims
      (stitched hat bands, apron pocket and ties, vest buttons, goggle-lens glints).
- [x] Tests pass; tour shots `01b`–`01e`, `02b` regenerated and checked.
Notes:
- **Face** (`build_head`, all in `generate_characters.py`): `build_eye(m, ex, ez, face_y, hz, r, lid,
  lid_drop, lid_tilt)` = eye-white icosphere, `eye_dark` iris disc, `eye_white` catchlight (same
  offset on both eyes: light from the upper left) and an open skin **dome** as the upper lid
  (`lid_drop` lowers it, `lid_tilt` adds an outer-corner wedge; both meant for the Saci).
  `build_ear(..., hollow)` adds a darker inset; `build_nose` adds nostril wings and two `skin_shade`
  nostrils. Brows and mouth are tapered round `tube`s; a skin lower-lip bulge sits under the mouth.
- **Hair** (`build_hair`): cap + 9 locks round the back rim + 4 fringe locks at the hairline
  (+0.68–0.72 r) + sideburns (men) or 7 nape locks (women). Locks use `LOCK` (6×3 segments) to stay
  in budget.
- **Hands**: knuckle bulge across the back, two-part thumb; `hand_center` and the bones are
  unchanged, so grips are too.
- **Clothes**: `build_shirt_details` (collar band + two collar points, 3 `button`s down the front),
  sleeve cuff (men above the elbow, women at the wrist; arm-chain blended), men's trouser hems,
  slanted pocket seams (`strap` in `pants`) and a brass buckle; `ruffle(...)` = wavy closed band at
  the skirt hem; `build_boot` adds a protruding `sole` and three lace bars.
- **Accessories**: straw-hat band knot with tails, goggle-lens glints, round beads, round vest
  buttons, apron patch pocket + back bow and tails. Names and anchors unchanged.
- **Materials**: fixed `button`, `sole`; tinted **`skin_shade`** (`NpcAppearance._tint`: skin colour
  `darkened(SKIN_SHADE_DARKEN)` = 0.3). `CharacterLook` roughness for `skin_shade` and `button`.
- **Deviation**: skin no longer has a texture pattern (one texel, as before Stage 39): its faint
  mottling was not worth the UV-seam vertex splits over the head, hands and limbs.
  `BODY_VERTEX_BUDGET` raised 4500 → **5500**: imported bodies are 4460 (male) to 4926
  (female_stout); largest accessory 684 (budget 900). The Saci is 1421 before Stage 41.
- Blender preview: `skin_shade` shows white there unless the preview script tints it.
