# Stage 16 — Cartoony character pass
GDD: §1, §5 (cast), §8.3
- [x] Caricature proportions (about 3.5 heads: big head, short chunky body, mitten hands,
      boots), fewer vertices, smooth shading with plain-colour textures; NPCs and the Saci.
- [x] Four villager bodies: `male`, `male_stout`, `female`, `female_stout`.
- [x] Signature accessories for every NPC (worn only: tools such as the axe or the lantern are
      stealable items, so no one holds them); Saci with a floppy carapuça, big pipe and pipe smoke.
- [x] Tests: vertex budget, head proportion, all four bodies; tour screenshots regenerated.
Notes:
- **Generator** (`blender_scripts/generate_characters.py`): `KIND_SHAPE` holds each body kind's
  data (scale, widths, torso/lower rings, arm splay, limb/hand radii, nose); `Body` adds surface
  queries (`ring_at`, `front_y`, `back_y`, `head_front`) that the accessories use to sit on the
  clothes and face. New shape helpers: `ellipsoid` (with poles, `dome` = top half), `ribbon`
  (flat strip along a y-z polyline: aprons, towel, bandana), `strap` (one continuous square
  cord). Heads are 12×6 ellipsoids; hats sit above `head_center + 0.45 r` (brows at 0.38 r).
- **Every body carries all 26 accessories** (flat `ACCESSORIES` list), so any profile can wear any
  of them; profiles pick theirs. Looks: Bento wool_cap+beard+suspenders; Joaquim (stout)
  straw_hat+mustache+apron; Tiago guard_cap+whistle+baton_belt; Clara (female_stout)
  baker_hat+apron+hair_bun; Otto (stout) beard+leather_apron+goggles+gloves; Zulmira
  (female_stout) headscarf+shawl+beads+herb_pouch; Tadeu straw_hat+kerchief+suspenders; Bia
  hair_bow+braids+satchel+apron; Zé (stout) vest+mustache+bar_towel; capital guard
  capital_helmet+crossbelt+mustache. `acc_flannel_hat` became `acc_wool_cap`.
- New fixed materials `cloth_white`, `brass`, `beads_red`; character materials no longer use the
  plaster pattern. `rigging.SkinnedBuilder.to_object` now smooth-shades (edges above
  `SHARP_ANGLE` = 62° stay hard) and puts every UV on one texel (no UV-seam splits). Imported
  bodies are about 1050 vertices (Stage 14: 2540–2924).
- **Godot**: `NpcAppearance.BODY_SCENES` has the stout bodies; walk/run clips are quicker (18/14
  frames) with `walk_clip_speed` 1.55 and `run_clip_speed` 2.8 (stride of the 0.52 m legs).
  `Npc.LYING_BACK_HEIGHT` 0.2 (the big head is the deepest part), `LYING_CENTER_OFFSET` 0.8.
  `villager_*_stout.glb.import` copy the villagers' settings (RESET, no LODs, no shadow meshes).
- **Saci**: friendly face (round ears, no brows, pupils straight ahead, wide upturned smile),
  shorter body (hip 0.4, knee 0.23, ankle still 0.06), 0.19 m head radius, cap bones
  re-placed so the tip droops back. Shoulder to chest base is still 0.12 m, but the hands meet
  lower (the carried item sits about 0.53 m up, the test bound is now 0.45). `PipeSmoke`
  (GPUParticles3D on a `HeadBone` attachment at the pipe bowl) is hidden in first person
  (`SaciController.pipe_smoke`).
- Previewing without Godot: build the bodies in Blender and render with Cycles CPU (the module
  only runs `main()` as `__main__`, so another script can import it).
- Tests: `test_models::test_character_poly_budget` (body ≤ 1400, accessory ≤ 300 imported
  vertices), `test_character_head_proportion` (head ≥ 25% of the height), the four bodies in
  `test_character_models`; `test_player` checks the smoke hiding. Tour lineup spacing 0.95 m.
