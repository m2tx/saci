# Stage 9 — Integration & validation
GDD: §7, §8.6 step 5
- [x] `make test` validates: no parse errors, all glb imported, routine/sleep transitions.
- [x] Scripted headless scenario: simulate 3 game days, assert firewood/forest/alert evolve as expected.
- [x] Manual checklist from GDD §7 executed, results written in Notes.
- [x] README.md (English) with how to build/run/test.
Notes:
- `make test` now also **fails if the engine prints `SCRIPT ERROR` / `ERROR:` / `USER ERROR`**
  while the tests run (log in `.godot/test.log`; the Makefile uses bash + `pipefail`). Tests must
  not trigger `push_error` on purpose. `tests/test_models.gd::test_every_glb_is_imported` checks the
  `.glb` files on disk are exactly the expected ones (22 then; 31 since Stage 10; 35 since Stage 12), each with a `.import` and loading as a scene.
- `tests/test_scenario.gd` plays 3 game days on `game.tscn` in 10-minute clock steps; after each
  step every walking NPC is dropped at `agent.target_position` (walks are covered by other tests).
  Expected outcomes, from a new game:
  - **Quiet village:** firewood 65 / 50 / 35 at 07:00 on days 1–3; Bento cuts 07–12 on day 3
    (`wood_cut` 5 h → +40, forest 0.25); 65 at day 4 06:00, depot MEDIUM; alert NORMAL; all 9
    villagers rest NORMAL at every dawn; each went to SLEEP every night, walked between blocks
    and worked/idled every day; nobody woke, chased or was alerted.
  - **Sabotage** (axe stolen + stashed day 1 23:00; knock next to Bento every 30 min from day 2
    22:00 to 04:30): attention 7 → HEIGHTENED; Zulmira's sign (vanished object) day 2 01:40 and
    Bia's rumor at the plaza day 2 10:10 → Capital Guards (24 h, leave day 3 10:00); Bento's day 3
    FAILED (15 wakes), so he neither cuts nor asks Otto for an axe; firewood 25 at day 4 06:00,
    forest 0, axe still stashed; alert back to NORMAL; the Saci is never caught.
  On failure the test appends the event timeline (`d<day> hh:mm event`) to the message.
- **Fixed (Stage 7 bug found by the scenario):** `FirewoodEconomy` lost the last clock step of
  Clara's oven shift whenever her brain handled `time_advanced` before the economy (she leaves
  the oven in the same step). At 60 fps that was ~1 game second, but an F4 hour skip or 10-min
  steps lost a whole step (66/52/38 instead of 65/50/35). Her time at the oven is now timestamped
  from `EventBus.npc_state_changed` (`_oven_start`, `_closed_oven_minutes`, `_counted_until`), so
  burning no longer depends on step size or handler order. `test_ui`'s overlay check had
  "firewood 70" baked in from that bug; it now compares with the live stock.
- **GDD §7 walkthrough** = `make tour` (`tools/visual_tour.gd` + `visual_tour_driver.gd`, windowed,
  1280×720): drives the real game (places the Saci, skips the clock, drops walkers at their
  targets), prints PASS/FAIL and saves screenshots to `.godot/tour/`. Run on 2026-12-09 on
  Wayland/NVIDIA: **all 29 checks passed**, screenshots reviewed:
  1. Firewood/routines: HUD shows "Lenha: 65 (médio)"; at 10:00 shops are open (Joaquim at the stall,
     Otto at the anvil with anvil masking on, Clara at the counter, Bia at the plaza, Zé asleep);
     at 23:00 six villagers sleep, Zé runs the tavern, Tiago on guard duty, anvil quiet, street
     lamps lit.
  2. Camera: inside the bakery in 3rd person the roof and E/W walls are hidden (N/S walls stay);
     1st person shows the normal view with ceiling; back to 3rd hides them again, and leaving restores
     them; the cave's top is removed while inside. Peeking through a tavern window puts a level eye
     at window height looking into the room. Doors: opening the tavern door at night (near the guard
     post, Tiago awake) alerts the guard ("O vigia ouviu algo suspeito!"), the alert times out; the
     lumberjack door (far) raises no alert, but woke Bento next to it (light sleep after 21:00).
  3. Sabotage: a knock beside sleeping Bento wakes him; the bread is picked up ("Carregando: Pão"),
     the crate is refused while carrying, walking into the stash deposits it ("Escondido na caverna:
     Pão"). Routine/firewood/guard impact is the sabotage scenario above.
- Observations (not changed, for later tuning):
  - After the Capital Guards leave, attention is set to exactly `heightened_threshold` and keeps
    decaying, so HEIGHTENED lasts one clock step (10 min in the scenario) before NORMAL. If the
    village should stay wary for a while, drop attention to a value above the threshold instead.
  - One night of knocks can yield two "night whistle" folk signs (the sign is re-queued by later
    knocks after Zulmira recognises it), i.e. +2 attention for the same night.
  - `TimeManager.skip_to_hour` / F4 over several hours does not simulate walks, so a CUT_WOOD block
    skipped over yields no cut (the tour's day 3 has no cut for that reason; firewood keeps falling).
  - In 3rd person outdoors, roofs between camera and Saci can hide it (spring arm has no collision
    by design); near the cave's south wall the stash is hidden by the N/S wall that stays visible.
  - A Saci standing in the open plaza by day is spotted by Bia (CHASE → INVESTIGATE), as designed.
  - The window peek sets the eye height once; peeking while still falling/jumping leaves the eye
    low (the player normally peeks standing).
