# Stage 46 — Residents close their own open doors
GDD: §4.1, §8.4 D
- [x] An awake NPC that sees an open door of its own house (`profile.home_building`) walks to
      it and shuts it; asleep (perception off) it never notices.
- [x] Shutting is calm and not suspicious: nobody is alarmed by it.
- [x] GDD and tests.
Notes:
- **Doors group**: `InteractiveDoor.DOOR_GROUP` (`&"doors"`, joined in `_init`; `GROUP` is taken
  by `Interactable`). `close(sneaking, source_type = &"door_close")`.
- **Seeing it**: `NpcPerception.home_building` (set by the brain from the profile),
  `find_open_home_door()` (open, same `building_id`, doorway middle in the vision cone at the
  non-sneak view distance, layer-1 line of sight; the panel is layer 4) checked on the item scan
  cadence while `enabled` → signal `door_spotted(door)`.
- **Brain**: new `State.CLOSE_DOOR` (appended, = 9). `_on_door_spotted` ignores it while asleep,
  in SLEEP / CHASE / RETURN_ITEM / CLOSE_DOOR or searching for the Saci; otherwise
  `close_door(door)` walks to `door_stand_point(door)` (`door_reach` 0.8 m in front of the
  doorway, on the NPC's side). On arrival `_shut_door()`: faces it, `close(true, DOOR_SHUT_SOUND)`
  if still open, `resume_routine()`. `close_door_timeout_minutes` (30) gives up a stuck walk.
  Covers the resident woken by its door (Stage 36 check walk) and one alert in bed.
- **`&"door_shut"`** is in neither `suspicious_sounds` nor `DOOR_SOUNDS`: awake NPCs ignore it; a
  light-sleeping housemate it wakes stays alert in bed instead of going to check the door.
- Not checked in a window yet. Tests: `tests/test_resident_doors.gd`.
