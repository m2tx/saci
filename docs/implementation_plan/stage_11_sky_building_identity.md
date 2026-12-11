# Stage 11 — Sky & building identity
GDD: §2 (pillar 2, day/night), §3 (map), §8.3 (buildings)
- [x] Sky shows the sun's path by day (east → west), a moon with phases and stars by night, and
      drifting clouds at all hours.
- [x] Every house and shop has its own exterior: wall material/colour, plinth, painted barrado,
      door/window frames and corner posts; relief textures have normal maps.
Notes:
- **Sky** (`assets/shaders/village_sky.gdshader`, `shader_type sky`): every uniform is pushed by
  `DayNightCycle` (`sun_direction`, `moon_direction`, `daylight`, `twilight`, `moon_phase`,
  `star_rotation`); it does not read LIGHTn. Clouds are FBM on a plane drifting with `TIME`
  (real time, not game time); fewer octaves and no stars in `AT_CUBEMAP_PASS`. `Sky` uses
  `PROCESS_MODE_REALTIME` with 256 radiance. `fog_sky_affect = 0` (fog used to wash out the sky).
- **DayNightCycle**: static `sun_direction_for_hour`, `moon_direction_for_hour`, `moon_phase_at(day,
  hour)` (continuous, 0 new / 0.5 full, `MOON_CYCLE_DAYS` = 8, full on night 2) and
  `illumination_for_phase`. The sun leans north (southern hemisphere); a separate `Moon`
  `DirectionalLight3D` crosses the sky 18h → 6h with energy by illumination and takes the shadow
  when the sun is down; lights below the horizon are hidden. `apply_hour(hour, day = -1)` uses
  `TimeManager.get_day()` when no day is given. Public `moon_phase` / `moon_illumination`.
- **Textures** (`blender_scripts/common.py`): `TEXTURE_SIZE` = 512; patterns in `NORMAL_STRENGTH`
  also write `<name>_normal` (Sobel of the brightness field, OpenGL convention) through a Normal Map
  node, so the glTF has `normalTexture`. New patterns `plaster_wall`, `painted`, `logs`, `taipa`,
  `masonry`, `tiles_moss`; `ACCENT_COLOR` gives the colour shown by a pattern's accent mask.
- **Buildings** (`blender_scripts/generate_buildings.py`): `BUILDING_STYLE` sets `trim`, `barrado`,
  `corners` and `base` per building (cave has none). `_wall` adds plinth/barrado on outer faces of
  ground segments (cut at doors) and frames around doors/windows (never inside the opening; not on
  entrances), all in the same `walls_ns`/`walls_ew` meshes, ≤ 4 cm proud (8 cm window sills).
- When a building's material changes, Godot leaves the old extracted `*_albedo.jpg`: delete the
  textures no `.glb` references anymore.
- **Cave as a mountain** (`build_cave`): it was a stone box with a flat roof and read as a house.
  Now `cave_roof` is a ~46 × 27 m mountain, ~20 m high (polar heightfield: 3 m steep foot so it
  can't be climbed, cone, ridged noise, summits). Its curved rock face (`rock_cliff`) holds an
  arched mouth in an alcove, with a 2.4 m passage, and there is a low rock dome over the chamber.
  `cave_walls_ns` is the lower rock ring (≤ 2.2 m) and `cave_walls_ew` the upper ring, the passage
  lintel and the stalactites, so in 3rd person inside the whole mountain hides (shadows kept).
  Spot positions and the InteriorZone size are unchanged. `buildings.json` gives the cave an
  `outline` (mountain base, local x/z): `build_main_world.gd` keeps trees and undergrowth outside it
  (`_in_cave_area`) and leaves `cave_roof_col` in the navmesh bake, so the foot is an obstacle.
  The clearing moved to z = -75.5. The wrapper gets a `CaveDarkness` ReflectionProbe (ambient
  colour, interior), so the mouth reads dark from outside. Its box reaches 2.5 m below the floor,
  because a probe's light fades within `blend_distance` of every box face (with a box bottom just
  under the floor, the floor stayed sky-lit). Tour shot `05a_cave_mountain`; tests
  `test_models::test_cave_is_a_mountain` and an updated `test_cave_is_hidden_in_the_forest`.
- Tests: `test_main_world::test_day_night_lighting` covers the sun arc, the moon and its phases and
  the sky shader parameters; `test_models::test_building_walls_have_identity` checks wall normal
  maps and ≥ 5 distinct wall materials.
