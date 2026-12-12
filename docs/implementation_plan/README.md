# Implementation Plan — Saci: Travessuras no Vilarejo

Source of truth: [GDD.md](../../GDD.md) (v0.2). When this plan and the GDD disagree, the GDD wins
for design; this plan wins for engineering decisions listed under "Decisions".

## How to run a stage (protocol for each new agent)

Each stage lives in its own file in this folder (`stage_NN_<slug>.md`) and is executed by a
**fresh agent with no prior context**. The agent must:
1. Read `CLAUDE.md`, this file, the stage's file, and the GDD sections listed in the stage.
   Earlier stages' Notes are read on demand, when the stage builds on them.
2. Confirm every previous stage is checked `[x]` in the "Stages" index below; if not, stop and
   report.
3. Implement only its stage. Do not start the next one.
4. Run `make test` (and `make assets` when relevant); all must pass with no parse errors.
5. Tick the checklist items in the stage's file, fill its "Notes" with anything the next
   agent must know (deviations, new file paths, known gaps), and tick the stage in the index.
6. Commit with Conventional Commits (one or more commits, e.g. `feat(npc): add sleep component`),
   including the plan update.

Prompt template to launch a stage:
> Execute Stage N of docs/implementation_plan/ in /home/mathias/Games/saci, following the
> "How to run a stage" protocol in docs/implementation_plan/README.md.

Planning a new stage: add `stage_NN_<short_slug>.md` (heading `# Stage N — Title`, a `GDD:` line,
the checklist and an empty `Notes:`) and append it, unchecked, to the index below.

## Global rules
- Code, identifiers, file names, comments, commit messages: **English**.
- All player-facing text (HUD, prompts, NPC names shown, item names): **Portuguese (pt-BR)**,
  via translation keys: `assets/i18n/strings.csv` (columns `keys,pt_BR`), loaded as a Godot
  translation; code uses `tr("HUD_CARRYING")`, never hard-coded Portuguese strings.
- Naming (GDD §8.1): `snake_case` files/folders, `PascalCase` classes/nodes, past-tense
  `snake_case` signals. Statically typed GDScript everywhere.
- Commits: Conventional Commits (`feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`),
  scope = area (`player`, `npc`, `world`, `systems`, `ui`, `assets`, `core`).
- Collision layers exactly as GDD §8.5.

## Decisions
- Engine Godot 4.7.2 (mono build, but **GDScript only**), Blender 5.3.1 headless.
- Renderer: **Forward+**. Physics: Jolt.
- Project lives at repo root (not `saci_sabotagem/`); otherwise follow the GDD §8.2 tree.
- Tests: own runner `tests/run_tests.gd` (`extends SceneTree`), test files `tests/test_*.gd`,
  invoked by `make test` → `godot --headless --path . --script res://tests/run_tests.gd`.
  Exit code ≠ 0 on any failure.

## Stages
- [x] [Stage 0 — Project bootstrap](stage_00_project_bootstrap.md)
- [x] [Stage 1 — Modular assets (Blender)](stage_01_modular_assets_blender.md)
- [x] [Stage 2 — Singletons & data](stage_02_singletons_data.md)
- [x] [Stage 3 — Main world & navigation](stage_03_main_world_navigation.md)
- [x] [Stage 4 — Player: Saci controller, hybrid camera, 1-slot carry](stage_04_player_controller_camera_carry.md)
- [x] [Stage 5 — Sound, doors & sleep](stage_05_sound_doors_sleep.md)
- [x] [Stage 6 — NPC brain & routines](stage_06_npc_brain_routines.md)
- [x] [Stage 7 — Firewood economy & security escalation](stage_07_firewood_economy_security_escalation.md)
- [x] [Stage 8 — UI & Portuguese text](stage_08_ui_portuguese_text.md)
- [x] [Stage 9 — Integration & validation](stage_09_integration_validation.md)
- [x] [Stage 10 — Forest & texture pass](stage_10_forest_texture_pass.md)
- [x] [Stage 11 — Sky & building identity](stage_11_sky_building_identity.md)
- [x] [Stage 12 — Lake, forest ring, distant mountains & map border](stage_12_lake_forest_ring_mountains_border.md)
- [x] [Stage 13 — Gamepad support](stage_13_gamepad_support.md)
- [x] [Stage 14 — NPC character models](stage_14_npc_character_models.md)
- [x] [Stage 15 — Saci model](stage_15_saci_model.md)
- [x] [Stage 16 — Cartoony character pass](stage_16_cartoony_character_pass.md)
- [x] [Stage 17 — Opened doors let characters through](stage_17_opened_doors_let_characters_through.md)
- [x] [Stage 18 — Village props and fire torches](stage_18_village_props_and_fire_torches.md)
- [x] [Stage 19 — Rare rain; doused torches relit by the guard](stage_19_rare_rain_doused_torches.md)
- [x] [Stage 20 — Noise ring shows pursuit](stage_20_noise_ring_shows_pursuit.md)
- [x] [Stage 21 — Forest slows pursuers; at night they stay out](stage_21_forest_slows_pursuers.md)
- [x] [Stage 22 — Stealable item set + subtle glint](stage_22_stealable_item_set_subtle_glint.md)
- [x] [Stage 23 — Firewood seen at the lumberjack's house; visible woodcutting](stage_23_firewood_at_lumberjack_woodcutting.md)
- [x] [Stage 24 — Ambient, chatter and snoring audio](stage_24_ambient_chatter_and_snoring_audio.md)
- [x] [Stage 25 — Thinner deep forest](stage_25_thinner_deep_forest.md)
- [x] [Stage 26 — NPC stamina; guards search at random](stage_26_npc_stamina_guards_search_at_random.md)
- [x] [Stage 27 — Narrower thicket](stage_27_narrower_thicket.md)
- [x] [Stage 28 — Out-of-breath pause](stage_28_out_of_breath_pause.md)
- [x] [Stage 29 — The Saci's whistle](stage_29_saci_whistle.md)
- [x] [Stage 30 — Stone throw distraction](stage_30_stone_throw_distraction.md)
- [x] [Stage 31 — Hide items anywhere; guards return them](stage_31_hide_items_anywhere_guards_return_them.md)
- [x] [Stage 32 — Joselino the fisherman](stage_32_joselino_the_fisherman.md)
- [x] [Stage 33 — Main menu](stage_33_main_menu.md)
- [x] [Stage 34 — Pause menu](stage_34_pause_menu.md)
- [x] [Stage 35 — Everyone returns hidden items](stage_35_everyone_returns_hidden_items.md)
- [x] [Stage 36 — Doors wake the household; max-alert guard duties](stage_36_doors_wake_household_max_alert.md)
- [x] [Stage 37 — Door sounds](stage_37_door_sounds.md)
- [x] [Stage 38 — Closer camera; the cave campfire](stage_38_closer_camera_the_cave_campfire.md)
- [x] [Stage 39 — Character definition foundation](stage_39_character_definition_foundation.md)
- [x] [Stage 40 — Villager faces, hands, clothes and hair](stage_40_villager_faces_hands_clothes_and_hair.md)
- [x] [Stage 41 — Saci definition pass](stage_41_saci_definition_pass.md)
- [x] [Stage 42 — Overarm throw animation](stage_42_overarm_throw_animation.md)
- [x] [Stage 43 — How each item is held](stage_43_how_each_item_is_held.md)
- [x] [Stage 44 — Stones lie in the world; the Saci must hold one to throw](stage_44_stones_to_pick_up.md)
- [x] [Stage 45 — Forest plants, canopies and trunks redrawn](stage_45_forest_plants_redrawn.md)
- [x] [Stage 46 — Residents close their own open doors](stage_46_residents_close_their_doors.md)
- [x] [Stage 47 — House structure and roofs](stage_47_house_structure_and_roofs.md)
- [x] [Stage 48 — Doors and windows](stage_48_house_doors_and_windows.md)
- [x] [Stage 49 — Interior furniture](stage_49_house_interior_furniture.md)
- [x] [Stage 50 — Exterior details](stage_50_house_exterior_details.md)
- [x] [Stage 51 — Dirt roads with irregular edges](stage_51_dirt_roads.md)
- [x] [Stage 52 — Village props redrawn](stage_52_village_props_redrawn.md)
- [x] [Stage 53 — Cave and fisherman's tent redrawn](stage_53_cave_and_fisher_tent_redrawn.md)
