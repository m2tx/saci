# Stage 41 — Saci definition pass
GDD: §1, §2 pillar 1, §8.4 B. Keep every `SACI_*` height and bone, the `cap`/`cap_tip` bones, the
pipe bowl position (`PipeSmoke`) and the `CarryBone` offset.
- [x] Face: eyes like the villagers' with a cheekier eyelid tilt; a curved smile with teeth and a
      tongue hint; ears with an inner hollow; smoother nose.
- [x] Carapuça: lofted cone with soft fold rings and a slight wobble, a turned-up brim band and a
      seam line, `knit`/felt texture.
- [x] Pipe: bowl with a rim and charred inside, stem with a mouthpiece ring.
- [x] Body: arms and the leg as blended `tube`s; shorts with a waistband, drawstring knot and frayed
      hem; toe bumps on the foot; skin and shorts textured.
- [x] `test_saci_foot_stays_on_the_ground` and `test_player` (carry height, first-person hiding,
      smoke) pass unchanged; tour `01f`, `01g`, `10_carrying_bread` regenerated and checked.
Notes:
- **Builder** split into `build_saci_body` (shorts, torso, neck, arms, leg, foot), `build_saci_head`
  (face, pipe) and `build_saci_cap`. Every `SACI_*` height, bone and the bowl position are unchanged.
- **Skinning**: the potbelly + chest are one loft on the torso chain hips→spine→chest→neck (radii
  0.03/0.04/0.015); neck = 3-point tube chest→neck→head; arms and the one leg are `tube`s on
  `bind_chain` (shoulder balls stay rigid on `chest`, like the villagers'). The shorts and hands stay
  rigid (`hips`, `hand.*`). `test_character_skin_weights` now also requires blended Saci vertices.
- **Face**: `build_eye(..., r * 1.14, "saci_skin", lid_drop=0.05, lid_tilt=-x)` gives the same eyes as
  the villagers, bigger, with lids slanting down towards the nose (sly). Grin = a tapered open
  `eye_dark` tube along the old smile arc, an upper row of teeth (`eye_white` tube) and a tongue
  (`saci_tongue`). Ears with `saci_skin_shade` hollows; nostrils in the same material.
- **Carapuça**: a brim band (cylinder + flat ellipsoid top) on `cap`, then one 13-point `tube` from the
  base through `SACI_CAP_MID` to the tip (the tip arcs up a little before drooping), radius × fold
  ripple (7 half-waves fading towards the tip) and a slight x wobble; blended `cap`/`cap_tip` at the
  mid joint. The seam is a `strap` at +X (the path stays in the x = 0 plane, so +X is always across
  it; a cross product with Y flipped where the tip turns back and made a fin). Knit normal strength
  was cut to 0.5 (1.6 looked like a waffle).
- **Pipe**: black mouthpiece, stem flaring towards the bowl, bowl with a rim, charred top and a round
  heel. **Shorts**: drawstring knot and tails (`cloth_white`), `ruffle` frayed hem (17 waves).
  **Foot**: four toe bumps (big toe first) at the front.
- New fixed materials `saci_skin_shade`, `saci_tongue` (`CharacterLook` roughness for both).
- Imported Saci: 3534 vertices (budget 5500).
- `10_carrying_bread` shows a wall in front of the camera; the same on the commit before Stage 39
  (camera framing since Stage 38, not the model). The carry position is covered by `test_player`.
