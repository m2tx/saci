"""Generates the 10 whitebox buildings of the test map (GDD §6, §8.3): nine houses and the
fisherman's tent. The firewood stands under a shelter at the lumberjack's house (a prop),
not in a building of its own.

Usage: blender --background --factory-startup --python blender_scripts/generate_buildings.py

Every building is exported to assets/models/buildings/<name>.glb with:
    <name>_roof            roof / the cave's whole mountain (hidden in 3rd person when inside)
    <name>_walls_ns        north/south walls; cave: lower chamber rock (always visible)
    <name>_walls_ew        east/west walls; cave: upper chamber rock and stalactites
                           (hidden in 3rd person when inside)
    <name>_floor_interior  floor, fixed furniture, outdoor fixtures (always visible)
    <name>_col             StaticBody3D for walls + floor + furniture (from `-colonly`)
    <name>_roof_col        StaticBody3D for the roof (from `-colonly`)
    <name>_door_<i>        Node3D at the bottom centre of each door opening, facing outwards
    <name>_window_<i>      Node3D at the centre of each window opening, facing outwards
    <name>_entrance_<i>    Node3D for doorless openings (cave mouth, workshop front)
    <name>_spot_<label>    Node3D for routine / gameplay anchors (bed, oven, drop zone...)

Collision (Stage 47, 49): houses built with `shell` collide through simple proxy boxes
(`Building.col`: wall slabs, floor, furniture), and gable roofs through
the plain roof prism (`Building.roof_col`); decorative detail is visual only. The cave
and the tent (Stage 53) collide as the plain shapes they had before their detail pass:
the mountain heightfield, chamber ring, shelves and hearth; the tent's flat canvas, poles,
ropes and camp boxes.

Door and window openings are left empty: interactive door/window scenes are
added in Godot (door panels: props/door_panel.glb, tinted with the building's
`door_color`). Windows get a frame with a cornice, an inner sill and two open shutters
flat against the outer wall (Stage 48). Stage 50 adds exterior details: flower boxes under
windows, benches, rain barrels and a clothesline (each colliding as one proxy box), and wall
lanterns and hanging trade signs at 2 m and above (visual only). A metadata file
assets/models/buildings/buildings.json lists
footprints, interior bounds and openings in Godot coordinates (Y up, front -Z); the
cave also lists the `outline` of its mountain base as [x, z] points.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from mathutils import Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common  # noqa: E402
from common import (DOOR_BOTTOM, DOOR_TOP, WINDOW_BOTTOM, WINDOW_TOP,  # noqa: E402
                    MeshBuilder, fbm2, noise2, ridged2)

OUTPUT_DIR = common.MODELS_DIR / "buildings"
WALL_YAW = {"north": 0.0, "south": 180.0, "east": -90.0, "west": 90.0}
# Which way each wall's outer face points, along the wall's fixed axis.
WALL_OUTWARD = {"north": 1.0, "south": -1.0, "east": 1.0, "west": -1.0}

# Exterior details per building (Stage 11). `trim`: door/window frames (None: no frames);
# `barrado`: painted lower band of plaster walls; `corners`: trim posts at the corners;
# `base`: plinth along the bottom of the walls.
# Stage 47: `log_corners` crossed log ends, `quoins` corner stones (material), `canopy` a
# bracketed roof over the front door (centre and width of that north door).
BUILDING_STYLE: dict[str, dict] = {
    "lumberjack_house": {"trim": "fence", "barrado": None, "corners": False, "base": "wall_base",
                         "log_corners": True, "door_color": "#6b4626"},
    "bakery": {"trim": "trim_white", "barrado": "barrado_red", "corners": True, "base": "wall_base",
               "canopy": (-2.5, 1.0), "canopy_roof": "roof_tile", "door_color": "#2f5d43"},
    "fruit_stand": {"trim": "trim_white", "barrado": None, "corners": False, "base": "wall_base",
                    "door_color": "#8a3a26"},
    "guard_post": {"trim": "trim_red", "barrado": "barrado_red", "corners": True, "base": "wall_base",
                   "door_color": "#7a2219"},
    "smithy": {"trim": "fence", "barrado": None, "corners": False, "base": "wall_base",
               "quoins": "stone_dressed", "door_color": "#4b382a"},
    "healer_house": {"trim": "trim_green", "barrado": "barrado_green", "corners": True,
                     "base": "wall_base", "canopy": (0.8, 1.0), "canopy_roof": "roof_thatch",
                     "door_color": "#3a6f96"},
    "farm": {"trim": "trim_blue", "barrado": None, "corners": False, "base": "wall_base",
             "door_color": "#76522f"},
    "tavern": {"trim": "trim_blue", "barrado": "barrado_blue", "corners": True, "base": "wall_base",
               "canopy": (0.0, 1.4), "canopy_roof": "roof_tile_dark", "door_color": "#5a2a20"},
}
# Stage 48: `door_color` (sRGB hex) tints the door panels in Godot (buildings.json).
PLINTH_TOP, PLINTH_OUT = 0.4, 0.03
BARRADO_TOP, BARRADO_OUT = 1.0, 0.015
FRAME_WIDTH, FRAME_OUT = 0.1, 0.04
CORNER_SIZE = 0.24
# Stage 47 structure.
TOP_BEAM_HEIGHT, TOP_BEAM_OUT = 0.14, 0.05  # frechal under the eaves
ROOF_THICKNESS = {"roof_thatch": 0.26}  # roof slab thickness (others: ROOF_THICKNESS_DEFAULT)
ROOF_THICKNESS_DEFAULT = 0.09
RAFTER_SPACING = 0.6
TILE_SPACING, TILE_COURSE, TILE_RADIUS = 0.3, 0.5, 0.075  # capa-canal caps
TILE_CAPS = {"roof_tile": ("tile_cap", "tile_cap_aged"),
             "roof_tile_dark": ("tile_cap_dark", "tile_cap_moss")}
THRESHOLD_DEPTH = 0.35
LOG_END_RADIUS, LOG_END_OUT, LOG_COURSE = 0.1, 0.2, 0.22
# Stage 48 windows: board-and-batten shutters opened flat against the outer wall.
SHUTTER_BOARD, SHUTTER_GAP, SHUTTER_THICK, BATTEN_THICK = 0.12, 0.006, 0.022, 0.02
SHUTTER_MIN_WIDTH = 0.2
INNER_SILL_OUT = 0.06  # inner sill: how far it projects into the room


def to_godot(v) -> list[float]:
    """Blender (x, y, z) -> Godot (x, y, z) as the glTF exporter does."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def size_to_godot(s) -> list[float]:
    return [round(s[0], 3), round(s[2], 3), round(s[1], 3)]


def door(center: float, width: float = 1.0):
    return ("door", center, width, DOOR_BOTTOM, DOOR_TOP)


def window(center: float, width: float = 1.0):
    return ("window", center, width, WINDOW_BOTTOM, WINDOW_TOP)


def entrance(center: float, width: float, top: float, bottom: float = 0.0):
    return ("entrance", center, width, bottom, top)


def half_tube(builder: MeshBuilder, start, end, r0: float, r1: float, up, mat: str,
              segments: int = 3) -> None:
    """Closed half-round tube lying on its flat side (normal `up`), radius r0 at `start`
    and r1 at `end`: a curved roof tile, a ridge tile, a thatch roll."""
    a, b = Vector(start), Vector(end)
    direction = (b - a).normalized()
    side = direction.cross(Vector(up)).normalized()
    normal = side.cross(direction).normalized()

    def ring(c: Vector, r: float) -> list:
        return [c + side * (r * math.cos(math.pi * i / segments))
                + normal * (r * math.sin(math.pi * i / segments)) for i in range(segments + 1)]

    m = segments + 1
    faces = [(i, i + 1, m + i + 1, m + i) for i in range(segments)]
    faces += [(0, m, m + segments, segments), tuple(range(m)), tuple(range(2 * m - 1, m - 1, -1))]
    new = builder.polyhedron(ring(a, r0) + ring(b, r1), faces, mat)
    builder._smooth(new[:segments], True)


def quad_box(builder: MeshBuilder, bottom, top, mats) -> None:
    """Closed hexahedron from its bottom and top quads (same winding); `mats` is one
    material or six (bottom, top, then the sides from edge 0-1)."""
    verts = list(bottom) + list(top)
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    builder.polyhedron(verts, faces, mats)


def tile_rows(builder: MeshBuilder, x0: float, x1: float, low, high, mats, seed: float) -> None:
    """Capa-canal caps over a plane sloping along y: `low` and `high` are the (y, z) of
    its top surface at the eave and at the top edge. Each column is a run of overlapping
    tapered courses, so the eave shows the tiles' round ends and the slope steps."""
    ly, lz = low
    hy, hz = high
    dy, dz = hy - ly, hz - lz
    up = Vector((0.0, -dz, dy)).normalized()
    if up.z < 0.0:
        up = -up
    count = max(1, round((x1 - x0) / TILE_SPACING))
    step = (x1 - x0) / count
    courses = max(1, math.ceil(math.hypot(dy, dz) / TILE_COURSE))
    for i in range(count):
        for k in range(courses):
            x = x0 + step * (i + 0.5) + 0.012 * noise2(i, k, 0.77, seed)
            t0, t1 = k / courses, min(1.0, (k + 1.15) / courses)
            jitter = noise2(i * 1.3, k * 0.7, 0.9, seed + 3.0)
            mat = mats[1] if noise2(i * 0.41, k * 0.53, 1.0, seed + 7.0) > 0.25 else mats[0]
            half_tube(builder, (x, ly + dy * t0, lz + dz * t0), (x, ly + dy * t1, lz + dz * t1),
                      TILE_RADIUS * (1.0 + 0.08 * jitter), TILE_RADIUS * 0.8, up, mat)


class Tee:
    """Forwards every MeshBuilder call to several builders: a piece that is drawn and
    collides exactly as it is drawn (floor slab, plain boxes, outdoor fixtures)."""

    def __init__(self, *builders: MeshBuilder) -> None:
        self.builders = builders

    def __getattr__(self, name: str):
        def call(*args, **kwargs):
            for builder in self.builders:
                getattr(builder, name)(*args, **kwargs)
        return call


class Building:
    def __init__(self, name: str) -> None:
        self.name = name
        self.roof = MeshBuilder()
        self.walls_ns = MeshBuilder()
        self.walls_ew = MeshBuilder()
        self.floor = MeshBuilder()
        self.openings: list[dict] = []
        self.spots: dict[str, tuple] = {}
        self.counters: dict[str, int] = {}
        self.interior: dict | None = None
        self.footprint: tuple[float, float] = (0.0, 0.0)
        self.wall_height = 0.0
        self.outline: list[list[float]] = []
        self.style = BUILDING_STYLE.get(name, {})
        # Collision proxies (Stage 47), see the module docstring.
        self.col = MeshBuilder()
        self.roof_col = MeshBuilder()
        self.proxy_walls = False
        self.wall_mat = "wall_plaster"
        # Stage 49: drawn and colliding as drawn; redrawn furniture adds its old simple
        # shapes to `col` itself, so house collision (and the navmesh) stays as it was.
        self.solid = Tee(self.floor, self.col)
        # Stage 50: outer face of each wall (its coordinate on the wall's fixed axis).
        self.wall_faces: dict[str, float] = {}

    # --- structure -------------------------------------------------------

    def shell(self, w: float, d: float, h: float, *, cx: float = 0.0, cy: float = 0.0,
              t: float = 0.2, wall_mat: str = "wall_plaster", floor_mat: str = "floor_wood",
              north=(), south=(), east=(), west=(), skip: tuple[str, ...] = ()) -> None:
        """Four walls with openings, plus a floor slab. Opening centres are
        relative to the shell centre along the wall."""
        hw, hd = w / 2.0, d / 2.0
        self.proxy_walls = True
        self.wall_mat = wall_mat
        walls = {
            "north": (self.walls_ns, "x", cy + hd - t / 2, cx - hw, cx + hw, cx, north),
            "south": (self.walls_ns, "x", cy - hd + t / 2, cx - hw, cx + hw, cx, south),
            "east": (self.walls_ew, "y", cx + hw - t / 2, cy - hd + t, cy + hd - t, cy, east),
            "west": (self.walls_ew, "y", cx - hw + t / 2, cy - hd + t, cy + hd - t, cy, west),
        }
        for side, (builder, axis, fixed, a0, a1, origin, openings) in walls.items():
            if side in skip:
                continue
            absolute = [(k, origin + c, wd, b, tp) for (k, c, wd, b, tp) in openings]
            self._wall(builder, side, axis, fixed, a0, a1, h, t, absolute, wall_mat)
            self.wall_faces[side] = fixed + WALL_OUTWARD[side] * t / 2.0
            self._top_beam(builder, side, axis, fixed + WALL_OUTWARD[side] * t / 2.0, a0, a1, h, t,
                           wall_mat)
        if self.style.get("log_corners"):
            self._log_corners(cx, cy, hw, hd, h, skip)
        if self.style.get("quoins"):
            self._quoins(cx, cy, hw, hd, h, skip)
        if self.style.get("canopy"):
            centre, width = self.style["canopy"]
            self._door_canopy(cx + centre, cy + hd, width)
        if self.style.get("corners") and self.style.get("trim"):
            for sx in (-1, 1):
                for sy in (-1, 1):
                    if ("east" if sx > 0 else "west") in skip or ("north" if sy > 0 else "south") in skip:
                        continue
                    centre = (cx + sx * (hw - CORNER_SIZE / 2 + 0.02),
                              cy + sy * (hd - CORNER_SIZE / 2 + 0.02), h / 2.0)
                    self.walls_ns.box(centre, (CORNER_SIZE, CORNER_SIZE, h), self.style["trim"])
        self.solid.box_minmax((cx - hw, cy - hd, -0.2), (cx + hw, cy + hd, 0.05), floor_mat)
        self.floor_mat = floor_mat
        self.interior = {
            "center": to_godot((cx, cy, h / 2.0)),
            "size": size_to_godot((w - 2 * t, d - 2 * t, h)),
        }
        self.wall_height = h

    def _wall(self, builder: MeshBuilder, side: str, axis: str, fixed: float,
              a0: float, a1: float, h: float, t: float, openings, mat: str) -> None:
        cuts = {a0, a1}
        spans = []
        for kind, c, width, bottom, top in openings:
            lo, hi = c - width / 2.0, c + width / 2.0
            assert a0 < lo < hi < a1, f"{self.name}: opening at {c} outside {side} wall"
            cuts |= {lo, hi}
            spans.append((lo, hi, bottom, top))
            self._record_opening(kind, side, axis, fixed, c, width, bottom, top)
        points = sorted(cuts)
        face = fixed + WALL_OUTWARD[side] * t / 2.0
        for p, q in zip(points, points[1:]):
            mid = (p + q) / 2.0
            span = next((s for s in spans if s[0] < mid < s[1]), None)
            ranges = [(0.0, h)] if span is None else [(0.0, span[2]), (span[3], h)]
            for z0, z1 in ranges:
                if z1 - z0 < 1e-3:
                    continue
                self._slab(builder, axis, p, q, fixed - t / 2, fixed + t / 2, z0, z1, mat)
                self._slab(self.col, axis, p, q, fixed - t / 2, fixed + t / 2, z0, z1, mat)
                if z0 < 1e-3:
                    self._wall_bands(builder, side, axis, face, p, q, a0, a1, t, z1)
        out = WALL_OUTWARD[side]
        for kind, c, width, bottom, top in openings:
            if kind == "door":  # flush stone threshold outside the doorway
                self._slab(self.solid, axis, c - width / 2.0 - 0.1, c + width / 2.0 + 0.1,
                           face, face + out * THRESHOLD_DEPTH, -0.05, 0.05, "stone")
        trim = self.style.get("trim")
        if trim:
            for kind, c, width, bottom, top in openings:
                if kind != "entrance":
                    self._frame(builder, side, axis, face, c, width, bottom, top, a0, a1, h, trim)
            blocked = self._wall_obstacles(axis, a0, a1, t, openings)
            for kind, c, width, bottom, top in openings:
                if kind == "window":
                    self._window_dressing(builder, side, axis, face, t, c, width, bottom, top, blocked, trim)

    @staticmethod
    def _slab(builder: MeshBuilder, axis: str, p: float, q: float, f0: float, f1: float,
              z0: float, z1: float, mat: str) -> None:
        """Box spanning p..q along the wall and f0..f1 across it (any order)."""
        f0, f1 = min(f0, f1), max(f0, f1)
        if axis == "x":
            builder.box_minmax((p, f0, z0), (q, f1, z1), mat)
        else:
            builder.box_minmax((f0, p, z0), (f1, q, z1), mat)

    def _wall_bands(self, builder: MeshBuilder, side: str, axis: str, face: float,
                    p: float, q: float, a0: float, a1: float, t: float, z1: float) -> None:
        """Plinth and painted barrado on the outer face of a wall segment touching the ground.
        East/west walls stop short of the corners, so their bands extend round them."""
        out = WALL_OUTWARD[side]
        corner = t if axis == "y" else 0.0
        base, barrado = self.style.get("base"), self.style.get("barrado")
        for mat, top, depth in ((base, PLINTH_TOP, PLINTH_OUT), (barrado, BARRADO_TOP, BARRADO_OUT)):
            if not mat:
                continue
            bottom = 0.0 if mat == base else PLINTH_TOP
            if z1 <= bottom + 1e-3:
                continue
            lo = p - (corner + depth if abs(p - a0) < 1e-6 else 0.0)
            hi = q + (corner + depth if abs(q - a1) < 1e-6 else 0.0)
            self._slab(builder, axis, lo, hi, face - out * 0.01, face + out * depth,
                       bottom, min(top, z1), mat)

    def _frame(self, builder: MeshBuilder, side: str, axis: str, face: float, c: float,
               width: float, bottom: float, top: float, a0: float, a1: float, h: float,
               mat: str) -> None:
        """Jambs, lintel and (windows) a sill around an opening, never inside it."""
        out = WALL_OUTWARD[side]
        f0, f1 = face - out * 0.01, face + out * FRAME_OUT
        lo, hi = c - width / 2.0, c + width / 2.0
        outer_lo, outer_hi = max(lo - FRAME_WIDTH, a0), min(hi + FRAME_WIDTH, a1)
        lintel_top = min(top + FRAME_WIDTH, h)
        self._slab(builder, axis, outer_lo, lo, f0, f1, bottom, lintel_top, mat)
        self._slab(builder, axis, hi, outer_hi, f0, f1, bottom, lintel_top, mat)
        if lintel_top > top + 1e-3:
            self._slab(builder, axis, outer_lo, outer_hi, f0, f1, top, lintel_top, mat)
        if bottom > 0.05:
            sill_lo, sill_hi = max(outer_lo - 0.05, a0), min(outer_hi + 0.05, a1)
            self._slab(builder, axis, sill_lo, sill_hi, f0, face + out * FRAME_OUT * 2,
                       bottom - 0.06, bottom, mat)
            # Window cornice: a two-step moulded cap over the lintel.
            if lintel_top + 0.08 < h - TOP_BEAM_HEIGHT:
                self._slab(builder, axis, max(outer_lo - 0.03, a0), min(outer_hi + 0.03, a1), f0,
                           face + out * 0.065, lintel_top, lintel_top + 0.03, mat)
                self._slab(builder, axis, max(outer_lo - 0.06, a0), min(outer_hi + 0.06, a1), f0,
                           face + out * 0.095, lintel_top + 0.03, lintel_top + 0.07, mat)

    def _wall_obstacles(self, axis: str, a0: float, a1: float, t: float, openings) -> list:
        """Stretches of a wall's outer face (along it) taken by frames, sills and the corner
        dressing (trim posts, log ends, quoins), each tagged with the window it belongs to
        (None otherwise): window shutters open into the rest."""
        ends = (a0, a1) if axis == "x" else (a0 - t, a1 + t)  # outer corners
        if self.style.get("quoins"):
            corner = 0.62
        elif self.style.get("log_corners"):
            corner = LOG_END_OUT + 0.35
        elif self.style.get("corners"):
            corner = CORNER_SIZE + 0.06
        else:
            corner = 0.12
        blocked = [(ends[0] - 1.0, ends[0] + corner, None), (ends[1] - corner, ends[1] + 1.0, None)]
        for kind, c, width, bottom, top in openings:
            extra = 0.0 if kind == "entrance" else FRAME_WIDTH + (0.05 if kind == "window" else 0.0)
            blocked.append((c - width / 2.0 - extra, c + width / 2.0 + extra, c if kind == "window" else None))
        return blocked

    def _window_dressing(self, builder: MeshBuilder, side: str, axis: str, face: float, t: float,
                         c: float, width: float, bottom: float, top: float, blocked: list,
                         trim: str) -> None:
        """Inner sill with an apron, and two board-and-batten shutters opened flat against
        the outer wall either side of the frame (narrower where the wall runs out; none
        where there is no room). Nothing goes inside the opening."""
        out = WALL_OUTWARD[side]
        inner = face - out * t
        lo, hi = c - width / 2.0, c + width / 2.0
        # Inner sill: across the wall at the opening's bottom, projecting into the room with
        # ears either side; an apron board under it.
        self._slab(builder, axis, lo, hi, inner - out * INNER_SILL_OUT, face, bottom, bottom + 0.025, "furniture")
        for e0, e1 in ((lo - 0.06, lo), (hi, hi + 0.06)):
            self._slab(builder, axis, e0, e1, inner - out * INNER_SILL_OUT, inner, bottom, bottom + 0.025,
                       "furniture")
        self._slab(builder, axis, lo, hi, inner + out * 0.01, inner - out * 0.015, bottom - 0.11, bottom,
                   "furniture")
        # Shutters.
        own = next(b for b in blocked if b[2] == c)
        for direction, edge in ((-1, own[0]), (1, own[1])):
            gap = math.inf
            for b0, b1, window_c in blocked:
                if window_c == c:
                    continue
                distance = edge - b1 if direction < 0 else b0 - edge
                if distance < -1e-6:
                    continue
                # Two windows share the wall between them: each shutter takes half.
                gap = min(gap, distance / 2.0 if window_c is not None else distance)
            shutter = min(width / 2.0, gap - 0.03)
            if shutter < SHUTTER_MIN_WIDTH:
                continue
            hinge = edge - direction * 0.05  # the frame's outer edge (the sill sticks out further)
            self._shutter(builder, axis, face, out, hinge, hinge + direction * shutter, bottom, top, trim)

    def _shutter(self, builder: MeshBuilder, axis: str, face: float, out: float, p: float, q: float,
                 bottom: float, top: float, trim: str) -> None:
        """Board-and-batten leaf lying open against the wall from its hinge at `p` to `q`:
        upright boards with thin gaps, two battens, iron straps and pintles at the hinge."""
        a, b = min(p, q), max(p, q)
        count = max(2, round((b - a) / SHUTTER_BOARD))
        step = (b - a) / count
        z0, z1 = bottom + 0.01, top - 0.01
        f0, f1 = face + out * 0.004, face + out * (0.004 + SHUTTER_THICK)
        for i in range(count):
            self._slab(builder, axis, a + step * i + SHUTTER_GAP / 2, a + step * (i + 1) - SHUTTER_GAP / 2, f0, f1,
                       z0, z1 - 0.008 * (i % 2), trim)
        f2 = f1 + out * BATTEN_THICK
        for z in (z0 + 0.12, z1 - 0.12):
            self._slab(builder, axis, a + 0.03, b - 0.03, f1, f2, z - 0.045, z + 0.045, trim)
            # Strap from the hinge along the batten, and the pintle on the wall.
            s0, s1 = sorted((p, p + (q - p) * 0.55))
            self._slab(builder, axis, s0, s1, f2, f2 + out * 0.005, z - 0.02, z + 0.02, "iron_strap")
            self._slab(builder, axis, p - 0.015, p + 0.015, face, f2 + out * 0.005, z - 0.03, z + 0.03, "iron_strap")

    def _wood_trim(self, wall_mat: str) -> str:
        """Painted trim on plaster walls, plain wood on the others."""
        trim = self.style.get("trim")
        return trim if trim and wall_mat.startswith("plaster") else "fence"

    def _top_beam(self, builder: MeshBuilder, side: str, axis: str, face: float, a0: float,
                  a1: float, h: float, t: float, wall_mat: str) -> None:
        """Frechal: the wall-plate beam along the top of the wall's outer face."""
        out = WALL_OUTWARD[side]
        extra = t + TOP_BEAM_OUT if axis == "y" else 0.0
        self._slab(builder, axis, a0 - extra, a1 + extra, face - out * 0.01,
                   face + out * TOP_BEAM_OUT, h - TOP_BEAM_HEIGHT, h, self._wood_trim(wall_mat))

    def _log_corners(self, cx: float, cy: float, hw: float, hd: float, h: float, skip) -> None:
        """Log-cabin corners: the logs of each wall cross and stick out, course by course."""
        r, out = LOG_END_RADIUS, LOG_END_OUT
        for sx in (-1, 1):
            for sy in (-1, 1):
                if ("east" if sx > 0 else "west") in skip or ("north" if sy > 0 else "south") in skip:
                    continue
                x, y = cx + sx * hw, cy + sy * hd
                for i in range(int((h - TOP_BEAM_HEIGHT) / LOG_COURSE)):
                    z = r + i * LOG_COURSE
                    if i % 2 == 0:  # a north/south log running along x
                        self.walls_ns.cylinder((x - 0.3 if sx > 0 else x - out, y - sy * r, z), r, 0.3 + out,
                                               "wall_log", segments=8, axis="x")
                        self.walls_ns.box((x + sx * out, y - sy * r, z), (0.012, r * 1.6, r * 1.6),
                                          "firewood")  # end grain
                    else:
                        self.walls_ew.cylinder((x - sx * r, y - 0.3 if sy > 0 else y - out, z), r, 0.3 + out,
                                               "wall_log", segments=8, axis="y")
                        self.walls_ew.box((x - sx * r, y + sy * out, z), (r * 1.6, 0.012, r * 1.6),
                                          "firewood")
                self.col.box_minmax((x - 0.2 if sx > 0 else x - out, y - 0.2 if sy > 0 else y - out,
                                     0.0),
                                    (x + out if sx > 0 else x + 0.2, y + out if sy > 0 else y + 0.2,
                                     h - TOP_BEAM_HEIGHT), "wall_log")

    def _quoins(self, cx: float, cy: float, hw: float, hd: float, h: float, skip) -> None:
        """Dressed corner stones, long and short in turn on each face."""
        mat = self.style["quoins"]
        course, gap, proud = 0.34, 0.05, 0.03
        for sx in (-1, 1):
            for sy in (-1, 1):
                if ("east" if sx > 0 else "west") in skip or ("north" if sy > 0 else "south") in skip:
                    continue
                x, y = cx + sx * hw, cy + sy * hd
                i = 0
                z = PLINTH_TOP + 0.02
                while z + course < h - TOP_BEAM_HEIGHT - 0.05:
                    long_x = 0.55 if i % 2 == 0 else 0.32
                    long_y = 0.87 - long_x
                    self.walls_ns.box_minmax(
                        (min(x, x - sx * long_x), min(y, y + sy * proud), z),
                        (max(x, x - sx * long_x), max(y, y + sy * proud), z + course - gap), mat)
                    self.walls_ew.box_minmax(
                        (min(x, x + sx * proud), min(y, y - sy * long_y), z),
                        (max(x, x + sx * proud), max(y, y - sy * long_y), z + course - gap), mat)
                    z += course
                    i += 1

    def _door_canopy(self, x: float, face: float, width: float) -> None:
        """Small shed roof over a north door, held by two diagonal brackets (no posts).
        Its covering is the style's `canopy_roof` (the main roof's material)."""
        depth, span = 0.75, width + 0.6
        top = DOOR_TOP + FRAME_WIDTH + 0.28
        drop = 0.22
        thick = 0.07
        x0, x1 = x - span / 2.0, x + span / 2.0
        y0, y1 = face, face + depth
        mat = self.style["canopy_roof"]
        under = [(x0, y0, top), (x1, y0, top), (x1, y1, top - drop), (x0, y1, top - drop)]
        over = [(px, py, pz + thick) for px, py, pz in under]
        quad_box(self.walls_ns, under, over, ["furniture", mat, mat, mat, mat, mat])
        if mat in TILE_CAPS:
            tile_rows(self.walls_ns, x0 + 0.05, x1 - 0.05, (y1, top - drop + thick),
                      (y0 + 0.02, top + thick), TILE_CAPS[mat], seed=x)
        else:  # thatch: a rounded front edge
            self.walls_ns.cylinder((x0 - 0.03, y1, top - drop + thick * 0.5), 0.07, span + 0.06,
                                   mat, segments=8, axis="x", smooth=True)
        trim = self._wood_trim(self.wall_mat)
        self.walls_ns.box_minmax((x0 - 0.02, y1, top - drop - 0.05), (x1 + 0.02, y1 + 0.03, top - drop + thick),
                                 trim)  # fascia
        for bx in (x0 + 0.1, x1 - 0.1):
            self.walls_ns.beam((bx, y0, top - 0.04), (bx, y1 - 0.04, top - drop - 0.04), 0.07, 0.08,
                               "furniture")  # joist
            self.walls_ns.beam((bx, y0 + 0.02, top - 0.6), (bx, y0 + depth * 0.7, top - drop * 0.7 - 0.06),
                               0.06, 0.07, "furniture")  # mão-francesa
            self.walls_ns.box((bx, y0 + 0.04, top - 0.62), (0.1, 0.08, 0.14), "furniture")  # wall block

    def awning(self, x0: float, x1: float, y0: float, y1: float, back: float, front: float) -> None:
        """Striped fabric awning sloping from `back` (at y0) to `front` (at y1), with a
        scalloped valance and a front rod. Collides as the plain box it replaced."""
        self.roof_col.box_minmax((x0, y0, front), (x1, y1, back), "fabric")
        stripes = max(2, round((x1 - x0) / 0.4))
        width = (x1 - x0) / stripes
        thick = 0.03
        for i in range(stripes):
            mat = "fabric" if i % 2 == 0 else "fabric_cream"
            a, b = x0 + width * i, x0 + width * (i + 1)
            sag = 0.025 * (1.0 - abs(2.0 * (i + 0.5) / stripes - 1.0))
            under = [(a, y0, back - thick), (b, y0, back - thick), (b, y1, front - thick - sag),
                     (a, y1, front - thick - sag)]
            quad_box(self.roof, under, [(px, py, pz + thick) for px, py, pz in under], mat)
            # Valance flap: a rounded scallop hanging from the front edge.
            top_z = front - sag
            flap = [(a, y1, top_z), (b, y1, top_z), (b, y1, top_z - 0.12)]
            for k in range(1, 6):
                ang = math.pi * k / 6
                flap.append(((a + b) / 2 + math.cos(ang) * width / 2, y1,
                             top_z - 0.12 - math.sin(ang) * 0.1))
            flap.append((a, y1, top_z - 0.12))
            self.roof.extrude(flap, (0.0, 0.015, 0.0), mat)
        self.roof.cylinder((x0 - 0.05, y1 - 0.03, front - 0.04), 0.025, x1 - x0 + 0.1, "furniture",
                           segments=6, axis="x")
        self.roof.box_minmax((x0, y0, back - 0.1), (x1, y0 + 0.06, back + 0.02), "furniture")  # batten

    def chimney(self, x: float, y: float, size: float, top: float) -> None:
        """Brick stack from the wall top up through the roof: corbel band, slab cap and a
        little tiled hat on two brick piers."""
        base = self.wall_height
        s = size / 2.0
        self.roof.box_minmax((x - s, y - s, base), (x + s, y + s, top), "brick")
        self.roof_col.box_minmax((x - s, y - s, base), (x + s, y + s, top), "brick")
        self.roof.box_minmax((x - s - 0.05, y - s - 0.05, top - 0.42), (x + s + 0.05, y + s + 0.05, top - 0.3),
                             "brick")
        self.roof.box_minmax((x - s - 0.07, y - s - 0.07, top), (x + s + 0.07, y + s + 0.07, top + 0.06),
                             "wall_base")
        for dx in (-1, 1):
            self.roof.box((x + dx * (s - 0.07), y, top + 0.16), (0.12, size * 0.8, 0.2), "brick")
        self.roof.box((x, y, top + 0.285), (size + 0.08, size + 0.08, 0.05), "wall_base")
        self.roof.box((x, y, top + 0.1), (size * 0.6, size * 0.6, 0.02), "rock_dark")  # soot mouth

    # --- exterior details (Stage 50) -------------------------------------------------
    # Placed on a wall's outer face by (a, o, z): `a` along the wall's own axis (x on
    # north/south walls, y on east/west ones) and `o` metres outward from its face. Pieces
    # on east/west walls go to `walls_ew` (hidden with it); on north/south walls the
    # relief-textured parts go to `walls_ns` and the plain-coloured ones (flowers, lantern
    # glass) to `floor_interior`, which is just as visible (every `walls_ns` material has a
    # normal map). Standing pieces go to `floor`. Anything >= 0.15 m proud below 2 m adds
    # a proxy box to `col`.

    def _at(self, side: str, a: float, o: float, z: float) -> tuple:
        p = self.wall_faces[side] + WALL_OUTWARD[side] * o
        return (a, p, z) if side in ("north", "south") else (p, a, z)

    def _detail_builders(self, side: str) -> tuple[MeshBuilder, MeshBuilder]:
        """(relief, plain) builders for details on a wall."""
        return (self.walls_ns, self.floor) if side in ("north", "south") else (self.walls_ew, self.walls_ew)

    @staticmethod
    def _along(side: str) -> tuple:
        return (1.0, 0.0, 0.0) if side in ("north", "south") else (0.0, 1.0, 0.0)

    @staticmethod
    def _scale(side: str, sa: float, so: float, sz: float) -> tuple:
        return (sa, so, sz) if side in ("north", "south") else (so, sa, sz)

    def _wall_box(self, builder, side: str, a0: float, a1: float, o0: float, o1: float,
                  z0: float, z1: float, mat: str) -> None:
        p, q = self._at(side, a0, o0, z0), self._at(side, a1, o1, z1)
        builder.box_minmax(tuple(map(min, p, q)), tuple(map(max, p, q)), mat)

    def flower_box(self, side: str, c: float, width: float,
                   flowers=("fruit_red", "flower_white", "leaves_ipe", "leaves_ipe_pink")) -> None:
        """Planter on two iron brackets under a window sill, planted with leafy clumps and
        flowers that stay below the sill (peeking is unchanged). Collides as a box."""
        relief, plain = self._detail_builders(side)
        a0, a1 = c - width / 2.0, c + width / 2.0
        self._wall_box(self.col, side, a0, a1, 0.0, 0.27, 0.45, 0.8, "furniture")
        self._wall_box(relief, side, a0, a1, 0.03, 0.25, 0.62, 0.8, "furniture")
        self._wall_box(relief, side, a0 - 0.012, a1 + 0.012, 0.25, 0.265, 0.6, 0.78,
                       self._wood_trim(self.wall_mat))  # front board
        self._wall_box(relief, side, a0 + 0.02, a1 - 0.02, 0.05, 0.23, 0.79, 0.803, "mud")  # soil
        for a in (a0 + 0.12, a1 - 0.12):
            relief.beam(self._at(side, a, 0.0, 0.45), self._at(side, a, 0.2, 0.63), 0.025, 0.025, "iron_strap")
        n = max(3, int(width / 0.14))
        for i in range(n):
            a = a0 + (i + 0.5) * width / n
            plain.sphere(self._at(side, a, 0.14 + 0.025 * (i % 2 * 2 - 1), 0.8), 0.085,
                         "leaves" if i % 2 else "leaves_light", scale=self._scale(side, 1.0, 0.95, 0.7))
            for k, (da, do) in enumerate(((0.03, 0.17), (-0.035, 0.12))):
                plain.sphere(self._at(side, a + da * (1 - 2 * (i % 2)), do, 0.86 - 0.015 * k), 0.036,
                             flowers[(i + k) % len(flowers)], scale=(1.0, 1.0, 0.75))

    def wall_bench(self, side: str, a0: float, a1: float, top: float = 0.45, depth: float = 0.36) -> None:
        """Plank bench against a wall's outer face: two seat boards on slab legs and a
        stretcher. Collides as its box."""
        f = self.floor
        o0 = PLINTH_OUT + 0.01
        o1 = o0 + depth
        mid = (o0 + o1) / 2.0
        self._wall_box(self.col, side, a0, a1, o0, o1, 0.0, top, "furniture")
        self._wall_box(f, side, a0, a1, o0, mid - 0.006, top - 0.045, top, "furniture")
        self._wall_box(f, side, a0, a1, mid + 0.006, o1, top - 0.045, top - 0.004, "furniture")
        for a in (a0 + 0.14, a1 - 0.19):
            self._wall_box(f, side, a, a + 0.05, o0 + 0.03, o1 - 0.03, 0.0, top - 0.045, "furniture")  # leg
            self._wall_box(f, side, a - 0.02, a + 0.07, o0, o1, top - 0.085, top - 0.045, "furniture")  # cleat
        self._wall_box(f, side, a0 + 0.19, a1 - 0.19, mid - 0.02, mid + 0.02, 0.13, 0.19, "furniture")

    def rain_barrel(self, x: float, y: float) -> None:
        """Bellied stave barrel on a flat stone under the eaves, three iron hoops, rainwater
        just below the rim. Collides as a box."""
        f = self.floor
        r, h, z0 = 0.3, 0.85, 0.08
        self.col.box((x, y, (z0 + h) / 2.0), (2 * r + 0.06, 2 * r + 0.06, z0 + h), "wall_wood")
        f.box((x, y, z0 / 2.0), (2 * r + 0.08, 2 * r + 0.02, z0), "stone")
        f.cylinder((x, y, z0), r * 0.88, h / 2.0, "wall_wood", segments=12, radius_top=r)
        f.cylinder((x, y, z0 + h / 2.0), r, h / 2.0, "wall_wood", segments=12, radius_top=r * 0.88)
        for zz, rr in ((z0 + 0.07, r * 0.91), (z0 + h / 2.0 - 0.02, r), (z0 + h - 0.11, r * 0.91)):
            f.cylinder((x, y, zz), rr + 0.008, 0.04, "metal", segments=12)
        f.cylinder((x, y, z0 + h), r * 0.8, 0.004, "water", segments=12)

    def wall_lantern(self, side: str, a: float, z: float = 2.02) -> None:
        """Iron lantern hanging from a bracket on a wall, its bottom at `z` (>= 2 m, so no
        collision): a wall plate, an arm with a brace, a glass cage and a pyramid cap."""
        relief, plain = self._detail_builders(side)
        o = 0.24
        self._wall_box(relief, side, a - 0.04, a + 0.04, 0.0, 0.02, z + 0.28, z + 0.5, "iron_strap")
        relief.beam(self._at(side, a, 0.02, z + 0.45), self._at(side, a, o + 0.03, z + 0.45), 0.025, 0.025,
                    "iron_strap")
        relief.beam(self._at(side, a, 0.02, z + 0.31), self._at(side, a, o * 0.6, z + 0.44), 0.02, 0.02,
                    "iron_strap")
        relief.cylinder(self._at(side, a, o, z + 0.3), 0.006, 0.14, "iron_strap", segments=4)  # hook
        self._wall_box(relief, side, a - 0.075, a + 0.075, o - 0.075, o + 0.075, z, z + 0.02, "iron_strap")
        self._wall_box(relief, side, a - 0.075, a + 0.075, o - 0.075, o + 0.075, z + 0.2, z + 0.22, "iron_strap")
        for da in (-0.062, 0.062):
            for do in (-0.062, 0.062):
                self._wall_box(relief, side, a + da - 0.008, a + da + 0.008, o + do - 0.008, o + do + 0.008,
                               z + 0.02, z + 0.2, "iron_strap")
        self._wall_box(plain, side, a - 0.055, a + 0.055, o - 0.055, o + 0.055, z + 0.02, z + 0.2, "lamp_glow")
        relief.cylinder(self._at(side, a, o, z + 0.22), 0.1, 0.09, "iron_strap", segments=4, radius_top=0.012)

    def trade_sign(self, side: str, a: float, icon: str, board: str = "wall_wood") -> None:
        """Hanging trade sign without text: an iron bracket arm with a brace and two short
        chains, a framed board across the wall (bottom at 2 m: no collision) and the trade's
        icon in relief on both faces (`board`: the board's paint, contrasting with it)."""
        relief, _plain = self._detail_builders(side)
        top, z0, z1, o0, o1 = 2.46, 2.0, 2.36, 0.14, 0.66
        self._wall_box(relief, side, a - 0.045, a + 0.045, 0.0, 0.02, top - 0.28, top + 0.06, "iron_strap")
        relief.beam(self._at(side, a, 0.02, top), self._at(side, a, 0.78, top), 0.03, 0.035, "iron_strap")
        relief.sphere(self._at(side, a, 0.8, top), 0.028, "iron_strap")
        relief.beam(self._at(side, a, 0.02, top - 0.25), self._at(side, a, 0.5, top - 0.01), 0.022, 0.022,
                    "iron_strap")
        for o in (o0 + 0.07, o1 - 0.07):
            relief.cylinder(self._at(side, a, o, z1), 0.006, top - z1, "iron_strap", segments=4)
        self._wall_box(relief, side, a - 0.018, a + 0.018, o0, o1, z0, z1, board)
        trim = self._wood_trim(self.wall_mat)
        for p0, p1, q0, q1 in ((o0, o1, z0, z0 + 0.03), (o0, o1, z1 - 0.03, z1),
                               (o0, o0 + 0.03, z0, z1), (o1 - 0.03, o1, z0, z1)):
            self._wall_box(relief, side, a - 0.024, a + 0.024, p0, p1, q0, q1, trim)
        getattr(self, f"_icon_{icon}")(relief, side, a, (o0 + o1) / 2.0, (z0 + z1) / 2.0)

    def _icon_bread(self, b: MeshBuilder, side: str, a: float, oc: float, zc: float) -> None:
        """A loaf with three slashes (the bakery)."""
        b.sphere(self._at(side, a, oc, zc), 0.16, "clay_oven", scale=self._scale(side, 0.22, 1.0, 0.5),
                 subdivisions=2, smooth=True)
        for k in (-1, 0, 1):
            for face in (-1, 1):
                p = a + face * 0.033
                b.beam(self._at(side, p, oc + k * 0.08 - 0.025, zc - 0.045),
                       self._at(side, p, oc + k * 0.08 + 0.025, zc + 0.045), 0.012, 0.012, "furniture",
                       up=self._along(side))

    def _icon_horseshoe(self, b: MeshBuilder, side: str, a: float, oc: float, zc: float) -> None:
        """An iron horseshoe, open side up (the smithy)."""
        radius, n = 0.1, 9
        points = []
        for k in range(n + 1):
            theta = math.radians(150.0 + 240.0 * k / n)
            points.append(self._at(side, a, oc + radius * math.cos(theta), zc + 0.02 + radius * math.sin(theta)))
        for p, q in zip(points, points[1:]):
            b.beam(p, q, 0.045, 0.06, "iron_strap", up=self._along(side))
        for p in (points[0], points[-1]):  # calkins
            b.sphere(p, 0.03, "iron_strap", scale=self._scale(side, 1.0, 0.9, 0.7))

    def _icon_mug(self, b: MeshBuilder, side: str, a: float, oc: float, zc: float) -> None:
        """A wooden tankard with iron bands, a foamy head and a handle (the tavern)."""
        lo, hi = oc - 0.09, oc + 0.05
        self._wall_box(b, side, a - 0.034, a + 0.034, lo, hi, zc - 0.12, zc + 0.07, "furniture")
        for zz in (zc - 0.09, zc + 0.03):
            self._wall_box(b, side, a - 0.038, a + 0.038, lo - 0.004, hi + 0.004, zz, zz + 0.02, "iron_strap")
        self._wall_box(b, side, a - 0.036, a + 0.036, lo - 0.01, hi + 0.01, zc + 0.07, zc + 0.11, "trim_white")
        handle = [(hi, zc + 0.04), (hi + 0.07, zc + 0.03), (hi + 0.07, zc - 0.07), (hi, zc - 0.08)]
        for (p0, q0), (p1, q1) in zip(handle, handle[1:]):
            b.beam(self._at(side, a, p0, q0), self._at(side, a, p1, q1), 0.025, 0.05, "furniture",
                   up=self._along(side))

    def _icon_leaf(self, b: MeshBuilder, side: str, a: float, oc: float, zc: float) -> None:
        """A tilted herb leaf with its vein and stem (the healer)."""
        length, half = 0.3, 0.075
        tilt = math.radians(35.0)
        ux, uz = math.sin(tilt), math.cos(tilt)  # along the leaf, in (o, z)
        base = (oc - ux * length * 0.45, zc - uz * length * 0.45)
        n = 7
        right, left = [], []
        for k in range(n + 1):
            t = k / n
            w = half * math.sin(math.pi * t) ** 0.8
            cx, cz = base[0] + ux * length * t, base[1] + uz * length * t
            right.append((cx + uz * w, cz - ux * w))
            left.append((cx - uz * w, cz + ux * w))
        outline = right + left[-2:0:-1]
        polygon = [self._at(side, a - 0.03, o, z) for o, z in outline]
        shift = tuple(0.06 * v for v in self._along(side))
        b.extrude(polygon, shift, "trim_green")
        tip = (base[0] + ux * length * 0.9, base[1] + uz * length * 0.9)
        stem = (base[0] - ux * 0.06, base[1] - uz * 0.06)
        b.beam(self._at(side, a, stem[0], stem[1]), self._at(side, a, tip[0], tip[1]), 0.012, 0.068, "furniture",
               up=self._along(side))

    def clothesline(self, x0: float, x1: float, y: float, laundry) -> None:
        """Two T-posts with braces, two sagging lines between their crossbars and laundry
        pegged on them: `laundry` is (material, x, width, length, line) with line 0 or 1.
        Collides as one box round posts and laundry."""
        f = self.floor
        h, arm = 1.95, 0.3
        self.col.box_minmax((x0 - 0.1, y - arm - 0.05, 0.0), (x1 + 0.1, y + arm + 0.05, h + 0.05), "fence")
        for x in (x0, x1):
            f.box((x, y, h / 2.0), (0.09, 0.09, h), "fence")
            f.box((x, y, h - 0.04), (0.07, 2 * arm + 0.1, 0.07), "fence")
            for dy in (-1, 1):
                f.beam((x, y, h - 0.4), (x, y + dy * arm * 0.7, h - 0.08), 0.04, 0.04, "fence")
            f.box((x, y, 0.03), (0.3, 0.3, 0.06), "stone")  # footing
        sag = 0.12
        mid = (x0 + x1) / 2.0

        def line_z(x: float) -> float:
            t = (x - x0) / (x1 - x0)
            return h - 0.02 - sag * 4.0 * t * (1.0 - t)

        for k, dy in enumerate((-arm, arm)):
            f.limb((x0, y + dy, line_z(x0)), (mid, y + dy, line_z(mid)), 0.006, "fishing_line", segments=4)
            f.limb((mid, y + dy, line_z(mid)), (x1, y + dy, line_z(x1)), 0.006, "fishing_line", segments=4)
        for mat, x, width, length, line in laundry:
            ly = y + (-arm if line == 0 else arm)
            za, zb = line_z(x - width / 2.0), line_z(x + width / 2.0)
            top = min(za, zb) - 0.005
            f.box_minmax((x - width / 2.0, ly - 0.006, top - length), (x + width / 2.0, ly + 0.006, top), mat)
            for px in (x - width / 2.0 + 0.04, x + width / 2.0 - 0.04):
                f.box((px, ly, line_z(px) - 0.02), (0.015, 0.025, 0.07), "furniture")  # pegs

    def _record_opening(self, kind, side, axis, fixed, c, width, bottom, top) -> None:
        index = self.counters.get(kind, 0)
        self.counters[kind] = index + 1
        node = f"{self.name}_{kind}_{index}"
        z = bottom if kind != "window" else (bottom + top) / 2.0
        location = (c, fixed, z) if axis == "x" else (fixed, c, z)
        common.add_empty(node, location, WALL_YAW[side])
        self.openings.append({
            "kind": kind, "node": node, "wall": side, "position": to_godot(location),
            "width": width, "bottom": bottom, "top": top,
        })

    def gable_roof(self, w: float, d: float, h: float, rise: float, mat: str, *,
                   cx: float = 0.0, cy: float = 0.0, overhang: float = 0.3,
                   gable_mat: str | None = None) -> None:
        """Gable roof with the ridge along X. Collision is the plain closed prism; the visible
        roof has a plank ceiling with beams, gable walls with a vent, two slabs with eaves
        that drop below the wall top, rafter and purlin ends, fascia and verge boards, and a
        covering: capa-canal tiles or a thick thatch with rolled edges."""
        x0, x1 = cx - w / 2 - overhang, cx + w / 2 + overhang
        y0, y1 = cy - d / 2 - overhang, cy + d / 2 + overhang
        verts = [(x0, y0, h), (x1, y0, h), (x1, y1, h), (x0, y1, h),
                 (x0, cy, h + rise), (x1, cy, h + rise)]
        faces = [(0, 3, 2, 1), (0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5)]
        self.roof_col.polyhedron(verts, faces, mat)

        r = self.roof
        hw, hd = w / 2.0, d / 2.0
        slope = rise / hd
        thick = ROOF_THICKNESS.get(mat, ROOF_THICKNESS_DEFAULT)
        tv = thick * math.sqrt(1.0 + slope * slope)  # vertical thickness of the slab
        gable = gable_mat or (self.wall_mat if self.wall_mat != "wall_log" else "wall_wood")
        trim = self._wood_trim(self.wall_mat)
        eave_z = h - slope * overhang  # underside at the eave edge
        seed = len(self.name) * 1.7

        # Ceiling: planks and three cross beams (seen from inside in first person).
        r.box_minmax((cx - hw, cy - hd, h), (cx + hw, cy + hd, h + 0.04), "floor_wood")
        beams = max(1, int(w / 1.8))
        for i in range(beams):
            bx = cx - hw + w * (i + 1) / (beams + 1)
            r.box_minmax((bx - 0.06, cy - hd + 0.2, h - 0.14), (bx + 0.06, cy + hd - 0.2, h), "furniture")
        # Gable walls under the slabs, with a slatted vent.
        for sx in (-1, 1):
            xo = cx + sx * hw
            tri = [(xo, cy - hd, h), (xo, cy + hd, h), (xo, cy, h + rise)]
            r.extrude(tri, (-sx * 0.2, 0.0, 0.0), gable)
            vz = h + rise * 0.42
            r.box((xo + sx * 0.01, cy, vz), (0.03, 0.42, 0.3), "wall_base")
            for k in range(3):
                r.box((xo + sx * 0.04, cy, vz - 0.09 + k * 0.09), (0.03, 0.4, 0.035), trim)
        # Slabs (underside: lining boards under the eaves).
        for sgn in (-1, 1):
            ye = cy + sgn * (hd + overhang)
            under = [(x0, cy, h + rise), (x1, cy, h + rise), (x1, ye, eave_z), (x0, ye, eave_z)]
            over = [(px, py, pz + tv) for px, py, pz in under]
            quad_box(r, under, over, ["furniture", mat, mat, mat, mat, mat])

            def under_z(y_abs: float) -> float:
                return h + rise - slope * abs(y_abs - cy)

            # Rafter ends under the overhang.
            count = max(2, round((x1 - x0) / RAFTER_SPACING))
            for i in range(count + 1):
                rx = x0 + 0.08 + (x1 - x0 - 0.16) * i / count
                ya, yb = cy + sgn * (hd - 0.02), cy + sgn * (hd + overhang - 0.03)
                r.beam((rx, ya, under_z(ya) - 0.045), (rx, yb, under_z(yb) - 0.045), 0.06, 0.08, "furniture")
            # Fascia along the eave.
            fy = ye + sgn * 0.015
            r.box_minmax((x0 - 0.03, min(fy - 0.015, fy + 0.015), eave_z - 0.07),
                         (x1 + 0.03, max(fy - 0.015, fy + 0.015), eave_z + tv * 0.7), trim)
            # Purlin ends under the verges.
            for frac in (0.0, 0.5):
                py = cy + sgn * hd * frac
                pz = under_z(py) - 0.06
                for sx in (-1, 1):
                    r.box_minmax((min(cx + sx * hw, cx + sx * (hw + overhang - 0.04)), py - 0.05, pz - 0.06),
                                 (max(cx + sx * hw, cx + sx * (hw + overhang - 0.04)), py + 0.05, pz + 0.06),
                                 "furniture")
            # Verge boards along the gable edges.
            for xv in (x0 - 0.015, x1 + 0.015):
                r.beam((xv, ye, eave_z + tv * 0.5 - 0.03), (xv, cy, h + rise + tv * 0.5 - 0.03),
                       0.03, tv + 0.12, trim)
            # Covering.
            if mat in TILE_CAPS:
                tile_rows(r, x0 + 0.02, x1 - 0.02, (ye, eave_z + tv), (cy + sgn * 0.08, h + rise + tv - 0.04),
                          TILE_CAPS[mat], seed + sgn)
            else:
                self._thatch_edges(x0, x1, cy, ye, eave_z, tv, sgn, h + rise, mat, seed + sgn)
        # Ridge.
        ridge_z = h + rise + tv - 0.05
        if mat in TILE_CAPS:
            n = max(2, math.ceil((x1 - x0) / 0.42))
            for i in range(n):
                a = x0 - 0.02 + (x1 - x0 + 0.04) * i / n
                b = x0 - 0.02 + (x1 - x0 + 0.04) * (i + 1.12) / n
                half_tube(r, (min(a, x1 + 0.02), cy, ridge_z), (min(b, x1 + 0.02), cy, ridge_z), 0.12,
                          0.105, (0.0, 0.0, 1.0), TILE_CAPS[mat][0], segments=4)
        else:
            r.cylinder((x0 - 0.05, cy, ridge_z), 0.2, x1 - x0 + 0.1, mat, segments=10, axis="x", smooth=True)
            for i in range(6):
                bx = x0 + 0.25 + (x1 - x0 - 0.5) * i / 5
                r.cylinder((bx - 0.03, cy, ridge_z), 0.215, 0.06, "bark", segments=10, axis="x")

    def _thatch_edges(self, x0: float, x1: float, cy: float, ye: float, eave_z: float, tv: float,
                      sgn: int, ridge_z: float, mat: str, seed: float) -> None:
        """Thatch: a rolled eave with a ragged fringe hanging from it, rolled verges and
        two course lips across the slope."""
        r = self.roof
        roll_z = eave_z + tv * 0.5
        r.cylinder((x0 - 0.06, ye, roll_z), tv * 0.62, x1 - x0 + 0.12, mat, segments=10, axis="x",
                   smooth=True)
        points = [(x1 + 0.06, ye, roll_z), (x0 - 0.06, ye, roll_z)]
        n = int((x1 - x0) / 0.11)
        for i in range(n + 1):
            fx = x0 - 0.04 + (x1 - x0 + 0.08) * i / n
            hang = 0.1 + 0.09 * (0.5 + 0.5 * noise2(fx, sgn, 3.7, seed)) if i % 2 else 0.05
            points.append((fx, ye, roll_z - tv * 0.5 - hang))
        r.extrude(points, (0.0, sgn * 0.05, 0.0), mat)
        for xv in (x0, x1):
            r.limb((xv, ye, roll_z), (xv, cy, ridge_z + tv * 0.5), tv * 0.5, mat, segments=8)
        for frac in (0.35, 0.68):
            y = ye + (cy - ye) * frac
            z = eave_z + (ridge_z - eave_z) * frac + tv
            r.cylinder((x0 + 0.05, y, z - 0.02), 0.06, x1 - x0 - 0.1, mat, segments=6, axis="x", smooth=True)

    def mark_open_side(self, side: str, center, width: float, top: float) -> None:
        """Records an `entrance` marker for a wall side left fully open (no wall mesh)."""
        axis = "x" if side in ("north", "south") else "y"
        along, fixed = (center[0], center[1]) if axis == "x" else (center[1], center[0])
        self._record_opening("entrance", side, axis, fixed, along, width, 0.0, top)

    def flat_roof(self, lo, hi, mat: str) -> None:
        self.roof.box_minmax(lo, hi, mat)

    def spot(self, label: str, location, yaw: float = 0.0) -> None:
        self.spots[label] = (location, yaw)

    # --- furniture helpers (Stage 49) -------------------------------------------
    # Each piece collides as the plain shape it replaced (`col`), drawn in detail inside
    # that same footprint and under the same top height (`floor`).

    def bed(self, x: float, y: float, along_y: bool = True, head: int = 1,
            blanket: str = "blanket_blue") -> None:
        """Bed frame on legs with a headboard (at the `head` end: +1 = +y / +x), footboard,
        mattress, sheet fold, blanket draped over the sides and a pillow; top 0.56 as before."""
        sx, sy = (1.0, 2.0) if along_y else (2.0, 1.0)
        self.col.box((x, y, 0.25), (sx, sy, 0.4), "furniture")
        self.col.box((x, y, 0.5), (sx * 0.9, sy * 0.95, 0.12), "bed_sheet")
        length, width = max(sx, sy), min(sx, sy)
        hl, hw = length / 2.0, width / 2.0
        f = self.floor

        def at(a: float, c: float, z: float):  # along the bed, across it
            return (x + c, y + a, z) if along_y else (x + a, y + c, z)

        def size(a: float, c: float, z: float):
            return (c, a, z) if along_y else (a, c, z)

        post = 0.08
        for end, top in ((head, 0.95), (-head, 0.6)):
            a = end * (hl - post / 2)
            for side in (-1, 1):
                f.box(at(a, side * (hw - post / 2), top / 2), size(post, post, top), "furniture")
                f.box(at(a, side * (hw - post / 2), top + 0.015), size(post + 0.02, post + 0.02, 0.03), "furniture")
            panel_top = 0.88 if end == head else 0.52
            f.box(at(a, 0.0, (0.36 + panel_top) / 2), size(0.035, width - 2 * post, panel_top - 0.36), "furniture")
            f.box(at(a, 0.0, panel_top + 0.02), size(0.06, width - 2 * post + 0.02, 0.04), "furniture")
        for side in (-1, 1):  # side rails
            f.box(at(0.0, side * (hw - 0.03), 0.3), size(length - 2 * post, 0.05, 0.13), "furniture")
        f.box(at(0.0, 0.0, 0.33), size(length - 0.16, width - 0.1, 0.03), "floor_wood")  # slats
        f.box(at(-head * 0.02, 0.0, 0.42), size(length - 0.2, width - 0.1, 0.15), "canvas")  # mattress
        cover = (length - 0.2) * 0.68
        mid = -head * ((length - 0.2) / 2 - cover / 2) - head * 0.02
        f.box(at(mid, 0.0, 0.525), size(cover, width - 0.08, 0.035), blanket)
        for side in (-1, 1):  # drape over the sides
            f.box(at(mid, side * (hw - 0.035), 0.44), size(cover, 0.015, 0.2), blanket)
        f.box(at(mid + head * cover / 2, 0.0, 0.53), size(0.1, width - 0.07, 0.04), "bed_sheet")  # fold
        f.sphere(at(head * (hl - 0.32), 0.0, 0.54), 0.1, "bed_sheet",
                 scale=size(1.5, (width - 0.25) * 5.0, 0.7))

    def table(self, x: float, y: float, sx: float = 1.2, sy: float = 0.8) -> None:
        """Thick top (0.71-0.79), aprons under it, turned legs and two stretchers."""
        self.col.box((x, y, 0.75), (sx, sy, 0.08), "furniture")
        for dx in (-1, 1):
            for dy in (-1, 1):
                self.col.box((x + dx * (sx / 2 - 0.06), y + dy * (sy / 2 - 0.06), 0.36), (0.08, 0.08, 0.72),
                             "furniture")
        f = self.floor
        f.box((x, y, 0.75), (sx, sy, 0.08), "furniture")
        ix, iy = sx / 2 - 0.06, sy / 2 - 0.06
        for dx in (-1, 1):
            f.box((x + dx * ix, y, 0.655), (0.03, sy - 0.16, 0.11), "furniture")
        for dy in (-1, 1):
            f.box((x, y + dy * iy, 0.655), (sx - 0.16, 0.03, 0.11), "furniture")
        for dx in (-1, 1):
            for dy in (-1, 1):
                lx, ly = x + dx * ix, y + dy * iy
                f.box((lx, ly, 0.655), (0.075, 0.075, 0.11), "furniture")  # square block under the top
                f.cylinder((lx, ly, 0.0), 0.028, 0.12, "furniture", segments=6, radius_top=0.034)  # foot
                f.cylinder((lx, ly, 0.12), 0.024, 0.48, "furniture", segments=6, radius_top=0.03)
                f.cylinder((lx, ly, 0.36), 0.04, 0.07, "furniture", segments=6, radius_top=0.03)  # bead
        for dy in (-1, 1):
            f.beam((x - ix, y + dy * iy, 0.14), (x + ix, y + dy * iy, 0.14), 0.03, 0.04, "furniture")

    def stool(self, x: float, y: float) -> None:
        """Three-legged stool: round seat (top 0.45), splayed legs and rungs."""
        self.col.cylinder((x, y, 0.0), 0.18, 0.45, "furniture", segments=8)
        f = self.floor
        f.cylinder((x, y, 0.4), 0.18, 0.05, "furniture", segments=8)
        feet = []
        for k in range(3):
            a = math.tau * k / 3 + 0.4
            top = (x + math.cos(a) * 0.09, y + math.sin(a) * 0.09, 0.41)
            foot = (x + math.cos(a) * 0.16, y + math.sin(a) * 0.16, 0.0)
            f.limb(top, foot, 0.022, "furniture", radius_end=0.018, segments=5)
            feet.append((x + math.cos(a) * 0.135, y + math.sin(a) * 0.135, 0.15))
        for k in range(3):
            f.limb(feet[k], feet[(k + 1) % 3], 0.012, "furniture", segments=4)

    def shelf(self, lo, hi, open_dir: str, levels, goods=None, mat: str = "furniture") -> None:
        """Open shelf unit filling the box lo..hi, open towards `open_dir` (+x, -x, +y, -y):
        side panels, back, boards at `levels` and the top; `goods(builder, z, a0, a1)` fills
        each board (a0..a1 along it). Collides as the plain box."""
        self.col.box_minmax(lo, hi, mat)
        f = self.floor
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        along_y = open_dir in ("+x", "-x")
        t = 0.025
        if along_y:
            back_x = (x0, x0 + t) if open_dir == "+x" else (x1 - t, x1)
            f.box_minmax((back_x[0], y0, z0), (back_x[1], y1, z1), mat)
            for ya, yb in ((y0, y0 + t), (y1 - t, y1)):
                f.box_minmax((x0, ya, z0), (x1, yb, z1), mat)
        else:
            back_y = (y0, y0 + t) if open_dir == "+y" else (y1 - t, y1)
            f.box_minmax((x0, back_y[0], z0), (x1, back_y[1], z1), mat)
            for xa, xb in ((x0, x0 + t), (x1 - t, x1)):
                f.box_minmax((xa, y0, z0), (xb, y1, z1), mat)
        for z in [z0 + 0.06] + list(levels) + [z1]:
            f.box_minmax((x0, y0, z - 0.025), (x1, y1, z), mat)
            if goods is not None and z < z1 - 1e-3:
                goods(f, z, (y0 + 0.05, y1 - 0.05) if along_y else (x0 + 0.05, x1 - 0.05),
                      ((x0 + x1) / 2 if along_y else (y0 + y1) / 2, along_y))

    @staticmethod
    def bottle(f: MeshBuilder, x: float, y: float, z: float, mat: str, scale: float = 1.0) -> None:
        f.cylinder((x, y, z), 0.035 * scale, 0.2 * scale, mat, segments=6)
        f.cylinder((x, y, z + 0.2 * scale), 0.03 * scale, 0.1 * scale, mat, segments=5, radius_top=0.012 * scale)

    @staticmethod
    def jar(f: MeshBuilder, x: float, y: float, z: float, r: float = 0.07) -> None:
        f.cylinder((x, y, z), r * 0.7, r * 1.6, "tile_cap", segments=8, radius_top=r)
        f.cylinder((x, y, z + r * 1.6), r, r * 0.6, "tile_cap", segments=8, radius_top=r * 0.6)
        f.cylinder((x, y, z + r * 2.2), r * 0.55, r * 0.35, "fabric_cream", segments=8)  # cloth cover

    def rug(self, x0: float, y0: float, x1: float, y1: float, stripes=("fabric", "fabric_cream",
                                                                         "blanket_blue", "fabric_cream")) -> None:
        """Woven rug lying on the floor in stripes across its long side, with fringes."""
        along_x = (x1 - x0) >= (y1 - y0)
        length = (x1 - x0) if along_x else (y1 - y0)
        n = max(5, round(length / 0.16))
        z0, z1 = 0.05, 0.062
        for i in range(n):
            a, b = i / n, (i + 1) / n
            mat = stripes[i % len(stripes)] if 0 < i < n - 1 else stripes[0]
            if along_x:
                self.floor.box_minmax((x0 + (x1 - x0) * a, y0, z0), (x0 + (x1 - x0) * b, y1, z1), mat)
            else:
                self.floor.box_minmax((x0, y0 + (y1 - y0) * a, z0), (x1, y0 + (y1 - y0) * b, z1), mat)
        for end in (0, 1):  # fringes
            if along_x:
                xe = x0 - 0.04 if end == 0 else x1
                self.floor.box_minmax((xe, y0 + 0.02, z0), (xe + 0.04, y1 - 0.02, z0 + 0.006), "fabric_cream")
            else:
                ye = y0 - 0.04 if end == 0 else y1
                self.floor.box_minmax((x0 + 0.02, ye, z0), (x1 - 0.02, ye + 0.04, z0 + 0.006), "fabric_cream")

    def pans(self, x_wall: float, inward: int, y: float, z: float = 1.85) -> None:
        """Rail on an east/west inner wall face with three pans and a ladle hanging from it."""
        b = self.walls_ew
        face = x_wall + inward * 0.005
        b.box((x_wall + inward * 0.02, y, z), (0.04, 0.9, 0.05), "furniture")
        for i, r in enumerate((0.13, 0.1, 0.08)):
            py = y - 0.3 + i * 0.27
            hook_z = z - 0.05
            b.cylinder((face, py, hook_z - 0.06), 0.006, 0.07, "metal", segments=4)  # hook
            b.box((face + inward * 0.02, py, hook_z - 0.13), (0.012, 0.03, 0.14), "metal")  # handle
            centre_z = hook_z - 0.2 - r
            x0 = face + (0.0 if inward > 0 else -0.04)
            b.cylinder((x0, py, centre_z), r, 0.04, "metal", segments=10, axis="x")  # pan
            b.cylinder((x0 + (0.04 if inward > 0 else -0.003), py, centre_z), r * 0.85, 0.003, "rock_dark",
                       segments=10, axis="x")  # sooty inside
        b.box((face + inward * 0.02, y + 0.45 - 0.05, z - 0.25), (0.012, 0.025, 0.4), "furniture")  # ladle

    def oratorio(self, x_wall: float, inward: int, y: float, z: float = 1.3) -> None:
        """Oratório: a little gabled wooden shrine on a bracket shelf on an east/west inner
        wall, a saint inside, a candle and flowers in front (0.13 m deep: no collision)."""
        b = self.walls_ew
        d, w, h = 0.13, 0.34, 0.4
        x0, x1 = sorted((x_wall, x_wall + inward * d))
        b.box_minmax((x0, y - w / 2 - 0.04, z - 0.04), (x1, y + w / 2 + 0.04, z), "furniture")  # shelf
        b.beam((x_wall + inward * 0.01, y, z - 0.25), (x_wall + inward * (d - 0.02), y, z - 0.05), 0.03, 0.03,
               "furniture")  # bracket
        t = 0.025

        def across(o0: float, o1: float):  # offsets from the wall into the room, sorted
            return sorted((x_wall + inward * o0, x_wall + inward * o1))

        bx0, bx1 = across(0.0, t)
        b.box_minmax((bx0, y - w / 2, z), (bx1, y + w / 2, z + h), "trim_blue")  # back
        for ya, yb in ((y - w / 2, y - w / 2 + t), (y + w / 2 - t, y + w / 2)):
            b.box_minmax((x0, ya, z), (x1, yb, z + h), "trim_blue")  # sides
        for za, zb in ((z, z + t), (z + h - t, z + h)):
            b.box_minmax((x0, y - w / 2, za), (x1, y + w / 2, zb), "trim_blue")  # floor, top
        lx0, lx1 = across(t, t + 0.004)
        b.box_minmax((lx0, y - w / 2 + t, z + t), (lx1, y + w / 2 - t, z + h - t), "fabric_cream")  # lining
        gable = [(x0 - 0.0, y - w / 2 - 0.03, z + h), (x0, y + w / 2 + 0.03, z + h), (x0, y, z + h + 0.14)]
        b.extrude(gable, (x1 - x0, 0.0, 0.0), "trim_blue")
        b.box_minmax((x0, y - 0.012, z + h + 0.14), (x1, y + 0.012, z + h + 0.24), "brass")  # cross
        b.box_minmax((x0, y - 0.04, z + h + 0.18), (x1, y + 0.04, z + h + 0.2), "brass")
        fx = x_wall + inward * 0.07
        b.cylinder((fx, y, z + 0.04), 0.035, 0.22, "fabric_cream", segments=6, radius_top=0.02)  # saint
        b.sphere((fx, y, z + 0.29), 0.032, "bread")
        b.cylinder((fx - inward * 0.005, y, z + 0.33), 0.035, 0.004, "brass", segments=8, axis="x")  # halo
        cx = x_wall + inward * (d - 0.02)
        b.cylinder((cx, y - w / 2 - 0.0, z), 0.015, 0.1, "bed_sheet", segments=6)  # candle
        b.sphere((cx, y - w / 2, z + 0.115), 0.012, "lamp_glow", scale=(1.0, 1.0, 1.6))
        b.cylinder((cx, y + w / 2, z), 0.025, 0.08, "tile_cap", segments=6)  # flower pot
        for k in range(3):
            b.sphere((cx, y + w / 2 + (k - 1) * 0.02, z + 0.11 + 0.02 * (k % 2)), 0.022, "fruit_red")

    def half_wall(self, lo, hi, mat: str = "wall_wood") -> None:
        self.solid.box_minmax(lo, hi, mat)

    def counter(self, lo, hi, front: int, mat: str = "furniture", panel_mat: str = "wall_wood") -> None:
        """Shop counter / bar filling lo..hi (top unchanged) with its customer side at
        `front` (+1 = +y, -1 = -y): a carcass on a dark plinth, a top overhanging the front
        by 5 cm, and a framed, panelled front."""
        self.col.box_minmax(lo, hi, mat)
        f = self.floor
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        face = y1 if front > 0 else y0
        f.box_minmax((x0 + 0.02, y0 + 0.03, z0), (x1 - 0.02, y1 - 0.03, z1 - 0.06), mat)
        f.box_minmax((x0 + 0.03, min(face - front * 0.05, face - front * 0.01), z0),
                     (x1 - 0.03, max(face - front * 0.05, face - front * 0.01), z0 + 0.12), "wall_base")
        f.box_minmax((x0 - 0.02, min(y0, face + front * 0.05), z1 - 0.06),
                     (x1 + 0.02, max(y1, face + front * 0.05), z1), "furniture")
        f0, f1 = sorted((face - front * 0.03, face))
        for zr in (z0 + 0.12, z1 - 0.14):  # rails
            f.box_minmax((x0 + 0.02, f0, zr), (x1 - 0.02, f1, zr + 0.08), mat)
        bays = max(1, round((x1 - x0) / 0.75))
        step = (x1 - x0) / bays
        for i in range(bays + 1):  # stiles
            sx = x0 + step * i
            f.box_minmax((max(x0 + 0.02, sx - 0.04), f0, z0 + 0.12), (min(x1 - 0.02, sx + 0.04), f1, z1 - 0.06), mat)
        p0, p1 = sorted((face - front * 0.03, face - front * 0.015))
        for i in range(bays):  # raised fields
            f.box_minmax((x0 + step * i + 0.1, p0, z0 + 0.28), (x0 + step * (i + 1) - 0.1, p1, z1 - 0.22), panel_mat)

    def clay_oven(self, x: float, y: float, sx: float, sy: float, top: float, glow) -> None:
        """Wood-fired clay dome oven on a brick plinth with an ash slot, its arched mouth to
        +y and a flue up to the ceiling. Collides as the old brick box and glow plate."""
        self.col.box((x, y, top / 2), (sx, sy, top), "brick")
        gx, gy, gz, gsize = glow
        self.col.box((gx, gy, gz), gsize, "iron_hot")
        f = self.floor
        hx, hy = sx / 2 - 0.05, sy / 2 - 0.05
        plinth = 0.75
        f.box_minmax((x - hx, y - hy, 0.0), (x + hx, y + hy, plinth), "brick")
        f.box_minmax((x - hx - 0.03, y - hy - 0.03, plinth), (x + hx + 0.03, y + hy + 0.03, plinth + 0.07), "stone")
        f.box_minmax((x - 0.35, y + hy - 0.02, 0.2), (x + 0.35, y + hy + 0.005, 0.45), "rock_dark")  # ash slot
        base = plinth + 0.07
        f.sphere((x, y, base), 1.0, "clay_oven", scale=(hx - 0.02, hy - 0.02, top - base), subdivisions=3)
        front = y + hy - 0.06
        arch = [(x - 0.3, front, base)]
        for k in range(7):
            a = math.pi * k / 6
            arch.append((x - 0.3 * math.cos(a), front, base + 0.18 + 0.12 * math.sin(a)))
        arch.append((x + 0.3, front, base))
        f.extrude(arch, (0.0, 0.14, 0.0), "brick")  # mouth surround
        inner = [(px * 0.78 + x * 0.22, front + 0.141, base + (pz - base) * 0.8) for px, _, pz in arch]
        f.extrude(inner, (0.0, 0.005, 0.0), "iron_hot")
        f.box_minmax((x + 0.38, front + 0.1, base), (x + 0.42, front + 0.13, base + 0.4), "metal")  # oven door
        f.cylinder((x, y - 0.1, top - 0.08), 0.15, self.wall_height - top + 0.08, "clay_oven", segments=8)  # flue

    def forge(self, x: float, y: float, sx: float, sy: float, top: float, front: int) -> None:
        """Smith's forge: brick hearth with a stone rim round the glowing coal bed, a brick
        hood on two back piers narrowing into a flue to the ceiling, and leather bellows on
        the hearth beside the fire. `front` is the side the smith works from (-1 = -y)."""
        self.col.box((x, y, top / 2), (sx, sy, top), "brick")
        self.col.box((x, y, top + 0.05), (1.0, 0.7, 0.1), "iron_hot")
        f = self.floor
        hx, hy = sx / 2, sy / 2
        f.box_minmax((x - hx, y - hy, 0.0), (x + hx, y + hy, top - 0.06), "brick")
        for lo, hi in (((x - hx, y - hy), (x + hx, y - 0.35)), ((x - hx, y + 0.35), (x + hx, y + hy)),
                       ((x - hx, y - 0.35), (x - 0.5, y + 0.35)), ((x + 0.5, y - 0.35), (x + hx, y + 0.35))):
            f.box_minmax((lo[0], lo[1], top - 0.06), (hi[0], hi[1], top + 0.04), "stone_dressed")
        f.box_minmax((x - 0.5, y - 0.35, top - 0.06), (x + 0.5, y + 0.35, top - 0.01), "iron_hot")
        for i in range(9):
            f.blob((x - 0.4 + 0.1 * i, y + 0.25 * math.sin(i * 2.1), top - 0.02), 0.06, "rock_dark",
                   scale=(1.0, 1.0, 0.6), seed=i)
        back = y - front * (hy - 0.12)
        for px in (x - hx + 0.12, x + hx - 0.12):
            f.box((px, back, (top + 1.95) / 2), (0.22, 0.22, 1.95 - top), "brick")
        z0, z1 = 1.95, 2.65
        bottom = [(x - hx, y - hy, z0), (x + hx, y - hy, z0), (x + hx, y + hy, z0), (x - hx, y + hy, z0)]
        top_quad = [(x - 0.3, y - 0.3, z1), (x + 0.3, y - 0.3, z1), (x + 0.3, y + 0.3, z1), (x - 0.3, y + 0.3, z1)]
        quad_box(f, bottom, top_quad, "brick")
        f.box_minmax((x - hx - 0.03, y - hy - 0.03, z0 - 0.08), (x + hx + 0.03, y + hy + 0.03, z0), "stone_dressed")
        f.box_minmax((x - 0.3, y - 0.3, z1), (x + 0.3, y + 0.3, self.wall_height), "brick")
        # Bellows on the hearth's west strip, nozzle towards the fire.
        bx = x - hx + 0.16
        y0, y1 = y + front * 0.45, y - front * 0.35
        wedge = [(bx, y0, top + 0.04), (bx, y1, top + 0.04), (bx, y1, top + 0.3), (bx, y0, top + 0.08)]
        verts = [(px - 0.13, py, pz) for px, py, pz in wedge] + [(px + 0.13, py, pz) for px, py, pz in wedge]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        f.polyhedron(verts, faces, "leather")
        for zb in (top + 0.04, top + 0.06):
            f.box_minmax((bx - 0.15, min(y0, y1), zb), (bx + 0.15, max(y0, y1), zb + 0.02), "furniture")
        f.limb((bx, y1, top + 0.3), (bx, y1 + front * 0.25, top + 0.6), 0.02, "furniture", segments=5)  # handle
        f.limb((bx + 0.05, y0, top + 0.06), (x - 0.5, y + front * 0.05, top + 0.02), 0.02, "metal", segments=5)

    def anvil(self, x: float, y: float, stump_r: float, stump_h: float, top: float) -> None:
        """Anvil on a tree-stump block: foot, waist, face with a heel and a conical horn."""
        self.col.cylinder((x, y, 0.0), stump_r, stump_h, "bark")
        self.col.box((x, y, top - 0.15), (0.7, 0.25, 0.3), "metal")
        f = self.floor
        f.cylinder((x, y, 0.0), stump_r, stump_h, "bark", segments=10)
        f.cylinder((x, y, stump_h - 0.005), stump_r - 0.03, 0.01, "firewood", segments=10)
        f.box_minmax((x - 0.2, y - 0.12, stump_h), (x + 0.2, y + 0.12, stump_h + 0.07), "metal")
        f.cylinder((x, y, stump_h + 0.07), 0.09, top - 0.1 - stump_h - 0.07, "metal", segments=6, radius_top=0.07)
        f.box_minmax((x - 0.25, y - 0.11, top - 0.1), (x + 0.15, y + 0.11, top), "metal")
        f.box_minmax((x - 0.33, y - 0.08, top - 0.08), (x - 0.25, y + 0.08, top), "metal")  # heel
        f.cylinder((x + 0.15, y, top - 0.05), 0.07, 0.2, "metal", segments=8, radius_top=0.008, axis="x")

    def cauldron(self, x: float, y: float, r: float, h: float) -> None:
        """Cauldron hung from a tripod over a ring of stones and embers."""
        self.col.cylinder((x, y, 0.0), r, h, "metal", segments=12)
        f = self.floor
        for k in range(8):
            a = math.tau * k / 8
            f.blob((x + math.cos(a) * (r - 0.08), y + math.sin(a) * (r - 0.08), 0.05), 0.08, "stone",
                   scale=(1.0, 1.0, 0.7), seed=60 + k)
        for k in range(4):
            a = math.tau * k / 4 + 0.3
            f.limb((x + math.cos(a) * 0.22, y + math.sin(a) * 0.22, 0.07),
                   (x - math.cos(a) * 0.12, y - math.sin(a) * 0.12, 0.1), 0.03, "firewood", segments=5)
        f.cylinder((x, y, 0.05), 0.18, 0.03, "iron_hot", segments=8)
        apex = (x, y, 1.35)
        for k in range(3):
            a = math.tau * k / 3 + 0.5
            f.limb((x + math.cos(a) * (r - 0.02), y + math.sin(a) * (r - 0.02), 0.0), apex, 0.022, "bark",
                   segments=5)
        f.limb((x, y, 1.33), (x, y, h + 0.08), 0.007, "metal", segments=4)  # chain
        f.sphere((x, y, 0.42), 1.0, "metal", scale=(r - 0.08, r - 0.08, 0.27), subdivisions=2)
        f.cylinder((x, y, 0.56), r - 0.12, 0.12, "metal", segments=12)
        f.cylinder((x, y, h - 0.04), r - 0.1, 0.04, "metal", segments=12)  # rim
        f.cylinder((x, y, h - 0.03), r - 0.14, 0.02, "herbs", segments=12)  # brew
        for k in range(6):  # bail
            a0, a1 = math.pi * k / 6, math.pi * (k + 1) / 6
            f.limb((x + math.cos(a0) * (r - 0.1), y, h + math.sin(a0) * 0.12),
                   (x + math.cos(a1) * (r - 0.1), y, h + math.sin(a1) * 0.12), 0.006, "metal", segments=4)

    def workbench(self, lo, hi, tools: bool = False) -> None:
        """Workbench filling lo..hi: thick top, four legs, a low shelf; tools on top."""
        self.col.box_minmax(lo, hi, "furniture")
        f = self.floor
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        f.box_minmax((x0, y0, z1 - 0.07), (x1, y1, z1), "furniture")
        for px in (x0 + 0.04, x1 - 0.04):
            for py in (y0 + 0.04, y1 - 0.04):
                f.box((px, py, (z0 + z1 - 0.07) / 2), (0.08, 0.08, z1 - 0.07 - z0), "furniture")
        f.box_minmax((x0 + 0.04, y0 + 0.04, z0 + 0.15), (x1 - 0.04, y1 - 0.04, z0 + 0.18), "floor_wood")
        for py in (y0 + 0.04, y1 - 0.04):
            f.box_minmax((x0 + 0.08, py - 0.015, z1 - 0.17), (x1 - 0.08, py + 0.015, z1 - 0.07), "furniture")
        if tools:
            cx = (x0 + x1) / 2
            f.cylinder((cx - 0.05, y0 + 0.4, z1), 0.016, 0.3, "furniture", segments=5, axis="y")  # hammer
            f.box((cx - 0.05, y0 + 0.72, z1 + 0.03), (0.12, 0.05, 0.05), "metal")
            f.limb((cx + 0.08, y0 + 1.0, z1 + 0.01), (cx + 0.02, y0 + 1.45, z1 + 0.01), 0.01, "metal", segments=4)
            f.limb((cx + 0.12, y0 + 1.0, z1 + 0.01), (cx + 0.04, y0 + 1.45, z1 + 0.01), 0.01, "metal", segments=4)
            f.box_minmax((x0 + 0.02, y1 - 0.5, z1), (x0 + 0.2, y1 - 0.3, z1 + 0.14), "metal")  # vise
            f.box_minmax((x0 - 0.02, y1 - 0.47, z1 + 0.06), (x0 + 0.02, y1 - 0.33, z1 + 0.13), "metal")

    def bench(self, x: float, y: float, sx: float, sy: float, top: float) -> None:
        """Plank bench (seat top unchanged) on two slab trestles."""
        self.col.box((x, y, top / 2), (sx, sy, top), "furniture")
        f = self.floor
        f.box((x, y, top - 0.03), (sx, sy, 0.06), "furniture")
        along_x = sx >= sy
        for side in (-1, 1):
            if along_x:
                f.box((x + side * (sx / 2 - 0.12), y, (top - 0.06) / 2), (0.05, sy - 0.04, top - 0.06), "furniture")
            else:
                f.box((x, y + side * (sy / 2 - 0.12), (top - 0.06) / 2), (sx - 0.04, 0.05, top - 0.06), "furniture")
        if along_x:
            f.box((x, y, 0.16), (sx - 0.24, 0.04, 0.06), "furniture")
        else:
            f.box((x, y, 0.16), (0.04, sy - 0.24, 0.06), "furniture")

    # --- export -------------------------------------------------------------

    def finish(self) -> dict:
        n = self.name
        objects = {}
        for suffix, builder in (("roof", self.roof), ("walls_ns", self.walls_ns),
                                ("walls_ew", self.walls_ew), ("floor_interior", self.floor)):
            assert not builder.is_empty(), f"{n}: {suffix} is empty"
            objects[suffix] = builder.to_object(f"{n}_{suffix}")
        if self.proxy_walls:  # walls, floor and furniture as simple shapes (Stages 47, 49)
            sources = [self.col.to_mesh(f"{n}_col_proxy")]
        else:
            sources = [objects["walls_ns"], objects["walls_ew"], objects["floor_interior"]]
        common.merged_collision(f"{n}_col", sources)
        roof = self.roof_col.to_mesh(f"{n}_roof_proxy") if not self.roof_col.is_empty() else objects["roof"]
        common.merged_collision(f"{n}_roof_col", [roof])
        for label, (location, yaw) in self.spots.items():
            common.add_empty(f"{n}_spot_{label}", location, yaw)
        common.export_glb(OUTPUT_DIR / f"{n}.glb")
        entry = {
            "scene": f"res://assets/models/buildings/{n}.glb",
            "footprint": [self.footprint[0], self.footprint[1]],
            "wall_height": self.wall_height,
            "interior": self.interior,
            "openings": self.openings,
            "spots": sorted(f"{n}_spot_{label}" for label in self.spots),
        }
        if "door_color" in self.style:
            entry["door_color"] = self.style["door_color"]
        if self.outline:
            entry["outline"] = self.outline
        return entry


# --- building definitions (front = north = Blender +Y) -------------------------


# --- rock and camp details (Stage 53) -------------------------------------------------
# Visual finish for the cave and the fisherman's tent. Both collide through `Building.col`
# and `Building.roof_col` with the plain shapes they had before Stage 53, so their
# colliders and the navmesh stay as they were; everything drawn here is visual only.


def _outline_point(cx: float, cy: float, hx: float, hy: float, a: float, wobble: float) -> tuple:
    """Point at angle `a` on a rounded rectangle (superellipse) of half sizes hx, hy, with
    its edge moved out or in by `wobble` metres."""
    c, s = math.cos(a), math.sin(a)
    ex, ey = math.copysign(abs(c) ** 0.55, c), math.copysign(abs(s) ** 0.55, s)
    return cx + ex * (hx + wobble), cy + ey * (hy + wobble)


def _rock_slab(m: MeshBuilder, centre, half, z0: float, z1: float, mat: str, seed: float,
               jitter: float = 0.07, bevel: float = 0.07, points: int = 16) -> None:
    """Natural flat-topped rock: an irregular rounded outline round `centre` (x, y), sides
    from z0 up to a bevelled top that dips at most 3 cm below z1."""
    cx, cy = centre
    hx, hy = half
    rings: list[list[tuple]] = []
    for k, (inset, z) in enumerate(((-0.03, z0), (0.0, z1 - bevel), (bevel, z1))):
        ring = []
        for i in range(points):
            a = i * math.tau / points
            wobble = jitter * noise.noise(Vector((math.cos(a) * 1.8, math.sin(a) * 1.8, seed + 0.3 * k)))
            x, y = _outline_point(cx, cy, hx, hy, a, wobble - inset)
            dz = -0.015 * (1.0 + noise2(x, y, 2.5, seed)) if k == 2 else 0.04 * noise2(x, y, 1.5, seed + k)
            ring.append((x, y, z + dz))
        rings.append(ring)
    verts = [v for ring in rings for v in ring] + [(cx, cy, z1 - 0.01)]
    faces = []
    for k in range(2):
        for i in range(points):
            j = (i + 1) % points
            faces.append((k * points + i, k * points + j, (k + 1) * points + j, (k + 1) * points + i))
    top = 2 * points
    faces += [(top + i, top + (i + 1) % points, len(verts) - 1) for i in range(points)]
    faces.append(tuple(reversed(range(points))))
    m.polyhedron(verts, faces, mat)


def _patch(m: MeshBuilder, cx: float, cy: float, rx: float, ry: float, z: float, mat: str,
           seed: float, points: int = 12, thick: float = 0.008) -> None:
    """Thin irregular patch lying on the ground (dirt, damp rock, ash), top at z + thick."""
    poly = []
    for i in range(points):
        a = i * math.tau / points
        f = 1.0 + 0.3 * noise.noise(Vector((math.cos(a) * 1.5, math.sin(a) * 1.5, seed)))
        poly.append((cx + math.cos(a) * rx * f, cy + math.sin(a) * ry * f, z))
    m.extrude(poly, (0.0, 0.0, thick), mat)


def _lathe(m: MeshBuilder, centre, profile, mat: str, segments: int = 12) -> None:
    """Closed solid of revolution about the vertical through `centre`: `profile` lists
    (radius, height) from the bottom up."""
    cx, cy, cz = centre
    verts = [(cx + r * math.cos(s * math.tau / segments), cy + r * math.sin(s * math.tau / segments), cz + z)
             for r, z in profile for s in range(segments)]
    faces = [(k * segments + s, k * segments + (s + 1) % segments,
              (k + 1) * segments + (s + 1) % segments, (k + 1) * segments + s)
             for k in range(len(profile) - 1) for s in range(segments)]
    last = (len(profile) - 1) * segments
    faces += [tuple(reversed(range(segments))), tuple(range(last, last + segments))]
    m._smooth(m.polyhedron(verts, faces, mat), True)


def _cord_ring(m: MeshBuilder, centre, axis, radius: float, mat: str = "sack", thick: float = 0.008) -> None:
    """Loop of cord round `centre` in the plane normal to `axis`: lashings and ties."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    points = [Vector(centre) + (u * math.cos(a) + v * math.sin(a)) * radius
              for a in (i * math.tau / 10 for i in range(11))]
    m.branch(points, [thick] * len(points), mat, segments=5)


def _fire_pit(m: MeshBuilder, cx: float, cy: float, z: float, radius: float, seed: int,
              stones: int = 10) -> None:
    """Hearth: scorched ground, an ash bed, a ring of rough stones and split logs crossed
    over the middle with charred inner ends. Nothing stands higher than 0.22 m above z, so
    a flame drawn in the middle (the cave campfire) sits on the logs."""
    _patch(m, cx, cy, radius * 1.15, radius * 1.15, z, "charcoal", seed, thick=0.006)
    _patch(m, cx, cy, radius * 0.62, radius * 0.62, z + 0.004, "ash", seed + 1, thick=0.012)
    for i in range(stones):
        a = (i + 0.25 * noise2(i, seed, 1.0, 3.3)) * math.tau / stones
        r = radius * (1.0 + 0.06 * noise2(i, seed, 1.0, 4.4))
        size = 0.12 + 0.03 * noise2(i, seed, 1.0, 5.5)
        m.blob((cx + r * math.cos(a), cy + r * math.sin(a), z + 0.035), size,
               "stone" if i % 3 else "rock_dark", scale=(1.25, 1.0, 0.7), roughness=0.3, seed=seed + i)
    for k in range(3):
        a = seed * 0.7 + k * math.tau / 3
        c, s = math.cos(a), math.sin(a)
        outer = Vector((cx + c * radius * 0.95, cy + s * radius * 0.95, z + 0.05))
        inner = Vector((cx + c * radius * 0.12, cy + s * radius * 0.12, z + 0.13 + 0.03 * k))
        mid = outer.lerp(inner, 0.65)
        m.branch([outer, mid], [0.045, 0.043], "bark", segments=7, wobble=0.15, seed=seed + k)
        m.branch([mid, inner], [0.043, 0.035], "charcoal", segments=7, wobble=0.2, seed=seed + k + 9)
    for i in range(8):
        a = i * 2.39996 + seed
        r = radius * 0.4 * math.sqrt((i + 0.5) / 8)
        m.blob((cx + r * math.cos(a), cy + r * math.sin(a), z + 0.025), 0.035 + 0.01 * (i % 3), "charcoal",
               scale=(1.0, 0.8, 0.6), subdivisions=1, seed=seed + 30 + i)


def _pebbles(m: MeshBuilder, cx: float, cy: float, z: float, spread: float, count: int, seed: int,
             mats=("stone", "rock_dark")) -> None:
    """Small loose stones scattered round (cx, cy), none taller than about 0.1 m."""
    for i in range(count):
        a = i * 2.39996 + seed * 1.3
        r = spread * math.sqrt((i + 0.5) / count) * (0.8 + 0.4 * (0.5 + 0.5 * math.sin(seed + i * 1.7)))
        size = 0.035 + 0.035 * (0.5 + 0.5 * math.sin(i * 2.1 + seed))
        m.blob((cx + r * math.cos(a), cy + r * math.sin(a), z + size * 0.25), size, mats[i % len(mats)],
               scale=(1.2, 1.0, 0.65), subdivisions=1, seed=seed * 3 + i)


def _dry_leaves(m: MeshBuilder, cx: float, cy: float, z: float, spread: float, count: int, seed: int) -> None:
    """Dead leaves blown in, lying flat."""
    for i in range(count):
        a = i * 2.39996 + seed
        r = spread * math.sqrt((i + 0.5) / count)
        m.leaf((cx + r * math.cos(a), cy + r * math.sin(a), z + 0.004 * (i % 3)), a * 1.7, 0.0,
               0.07 + 0.03 * (i % 3), 0.04, ("leaves_ipe_dark", "bark_light", "reed_head")[i % 3],
               droop=0.0, fold=0.15, steps=2)


def _vine(m: MeshBuilder, top, length: float, seed: float, out=(0.0, 1.0, 0.0)) -> None:
    """Thin vine hanging from `top`, swaying a little, with small leaves along it."""
    out = Vector(out)
    points, radii = [], []
    steps = max(3, int(length / 0.25))
    for i in range(steps + 1):
        t = i / steps
        sway = 0.08 * t * noise.noise(Vector((seed, t * 2.0, 0.5)))
        p = Vector(top) + Vector((sway, 0.0, -length * t)) + out * (0.03 + 0.04 * t * t)
        points.append(p)
        radii.append(0.018 - 0.01 * t)
    m.branch(points, radii, "bark", segments=5)
    for i, p in enumerate(points[1:], 1):
        for side in (-1, 1):
            if (i + (side > 0)) % 2:
                continue
            yaw = math.atan2(out.y, out.x) + side * 1.1
            m.leaf(p, yaw, 0.2, 0.17, 0.09, ("leaves_dark", "leaves", "moss")[(i + int(seed)) % 3],
                   droop=0.4, fold=0.3, steps=2)


def _plank_crate(m: MeshBuilder, x: float, y: float, z0: float, sx: float, sy: float, sz: float) -> None:
    """Crate of gapped planks over a dark core, with corner posts and a planked lid."""
    hx, hy, post, rows = sx / 2.0, sy / 2.0, 0.04, 3
    m.box_minmax((x - hx + 0.025, y - hy + 0.025, z0), (x + hx - 0.025, y + hy - 0.025, z0 + sz - 0.02), "bark")
    for px in (-1, 1):
        for py in (-1, 1):
            m.box((x + px * (hx - post / 2), y + py * (hy - post / 2), z0 + sz / 2), (post, post, sz), "furniture")
    plank = (sz - 0.02) / rows
    for k in range(rows):
        za, zb = z0 + k * plank + 0.008, z0 + (k + 1) * plank - 0.008
        for px in (-1, 1):
            m.box_minmax((x + px * hx - 0.012, y - hy + post, za), (x + px * hx + 0.012, y + hy - post, zb),
                         "furniture")
        for py in (-1, 1):
            m.box_minmax((x - hx + post, y + py * hy - 0.012, za), (x + hx - post, y + py * hy + 0.012, zb),
                         "furniture")
    for k in range(3):
        ya = y - hy - 0.01 + k * (sy + 0.02) / 3 + 0.006
        m.box_minmax((x - hx - 0.01, ya, z0 + sz - 0.02), (x + hx + 0.01, ya + (sy + 0.02) / 3 - 0.012, z0 + sz),
                     "furniture")


def _coil(m: MeshBuilder, centre, radius: float, turns: float, thick: float = 0.012, mat: str = "sack") -> None:
    """Flat coil of rope lying on a surface, wound inwards."""
    cx, cy, cz = centre
    steps = int(turns * 14)
    points = []
    for i in range(steps + 1):
        t = i / steps
        a = t * turns * math.tau
        r = radius * (1.0 - 0.45 * t)
        points.append((cx + r * math.cos(a), cy + r * math.sin(a), cz + thick))
    m.branch(points, [thick] * len(points), mat, segments=5)


# --- cave: a mountain with the Saci's hideout inside ------------------------------
# The chamber sits at the origin with its mouth towards the front (+Y). The mountain
# around it is much larger and peaks behind it. Inside in 3rd person, the mountain and
# the chamber's upper rock are hidden (shadows kept), like a house roof.

CHAMBER_AXES = (4.8, 3.8)  # inner rock ring, semi-axes along x / y
CHAMBER_WALL = 1.0
CHAMBER_RIM = 2.2  # lower rock ring top: always visible
CHAMBER_TOP = 3.7  # upper rock ring top (+- noise): hidden with the mountain
CEILING_AXES, CEILING_EDGE, CEILING_RISE = (6.6, 5.6), 2.9, 1.1
MOUTH_HALF, MOUTH_TOP, MOUTH_SPRING = 1.1, 2.7, 2.0  # rough arch
MOUNTAIN_CENTER = (0.0, -9.0)
# Semi-axes of the base along x and towards the back; towards the front the base
# outline meets the rock face's outer corners.
MOUNTAIN_AXES = (23.0, 13.0)
MOUNTAIN_PEAK = 20.0
# Rock face holding the mouth: at y = CLIFF_FRONT_Y in the middle, curving forwards into
# buttresses either side (an alcove that hides the mouth), CLIFF_HALF wide each way.
CLIFF_FRONT_Y, CLIFF_HALF, CLIFF_CURVE = 6.0, 7.5, 0.05
# Steep foot all round (not climbable: > 45 degrees), then a rough cone.
SKIRT_HEIGHT, SKIRT_DEPTH = 3.0, 1.0
FRONT_FACE_TOP = (3.9, 6.3)  # min / max height of the rock face's top edge
# Extra summits: x, y, height, radius.
MOUNTAIN_SHOULDERS = ((-14.0, -6.0, 5.0, 6.0), (13.0, -13.0, 7.0, 6.5), (-5.0, -18.0, 4.0, 5.0))
# The mountain never comes below this height over the chamber and the passage.
MOUNTAIN_CLEARANCE = 4.8


def _ellipse_radius(theta: float, ax: float, ay: float) -> float:
    return 1.0 / math.sqrt((math.cos(theta) / ax) ** 2 + (math.sin(theta) / ay) ** 2)


def _angle_gap(a: float, b: float) -> float:
    return abs((a - b + math.pi) % math.tau - math.pi)


def _cliff_y(x: float) -> float:
    return CLIFF_FRONT_Y + CLIFF_CURVE * x * x


def _above_chamber(x: float, y: float) -> bool:
    ax, ay = CHAMBER_AXES
    if (x / (ax + CHAMBER_WALL + 1.5)) ** 2 + (y / (ay + CHAMBER_WALL + 1.5)) ** 2 < 1.0:
        return True
    return abs(x) < 2.5 and 0.0 < y < CLIFF_FRONT_Y + 0.5


def _mountain_height(x: float, y: float, s: float, d: float, front: bool) -> float:
    """`s`: fraction of the way from the centre to the base outline; `d`: metres in from it."""
    foot = min(1.0, d / 3.0)
    # Behind the front face the slope starts above the face's top edge (FRONT_FACE_TOP).
    h = FRONT_FACE_TOP[1] + 0.5 if front else SKIRT_HEIGHT * min(1.0, d / SKIRT_DEPTH)
    h += (MOUNTAIN_PEAK - SKIRT_HEIGHT) * (1.0 - s) ** 1.15
    for sx, sy, sh, sr in MOUNTAIN_SHOULDERS:
        h += sh * math.exp(-((x - sx) ** 2 + (y - sy) ** 2) / (sr * sr)) * foot
    h += (5.0 * (ridged2(x, y, 0.07, 1.7) - 0.6) + 1.5 * fbm2(x, y, 0.25, 3.1)) * foot
    if _above_chamber(x, y):
        h = max(h, MOUNTAIN_CLEARANCE)
    return h


def _mountain_face_material(points) -> str:
    """Bare rock, darker low down; a little green cover on the gentlest high slopes."""
    a, b, c = (Vector(p) for p in points[:3])
    normal = (b - a).cross(c - a)
    if normal.length < 1e-9:
        return "stone"
    slope = abs(normal.normalized().z)
    centre = sum((Vector(p) for p in points), Vector()) / len(points)
    variation = noise2(centre.x, centre.y, 0.15, 4.2)
    if slope > 0.86 + 0.06 * variation and centre.z > 6.0:
        return "leaves_dark"
    return "rock_dark" if centre.z + 4.0 * variation < 7.0 else "stone"


def _build_mountain(b: Building) -> None:
    """Heightfield on a polar grid round MOUNTAIN_CENTER (steep foot, dome, summits),
    a vertical rock face at the front with the cave mouth, boulders round the foot.
    The heightfield and the big boulders also collide (`roof_col`); the Stage 53 finish
    (outcrops, scree, shrubs, trees, moss, vines, the rock frame of the mouth) is visual."""
    cx, cy = MOUNTAIN_CENTER
    ax, ay_back = MOUNTAIN_AXES
    ay_front = (_cliff_y(CLIFF_HALF) - cy) / math.sqrt(1.0 - (CLIFF_HALF / ax) ** 2)
    front_xs = [CLIFF_HALF, 6.0, 4.6, 3.3, 2.1, MOUTH_HALF,
                -MOUTH_HALF, -2.1, -3.3, -4.6, -6.0, -CLIFF_HALF]
    front_points = [(x, _cliff_y(x)) for x in front_xs]
    front_angles = [math.atan2(y - cy, x - cx) for x, y in front_points]
    first, last = front_angles[0], front_angles[-1]
    others = 60
    angles = [(a, point) for a, point in zip(front_angles, front_points)]
    angles += [(last + (first + math.tau - last) * i / others, None) for i in range(1, others)]
    edge_depths = [0.0, 0.5, SKIRT_DEPTH, 2.0, 3.2]
    inner_fractions = [0.75, 0.66, 0.57, 0.48, 0.39, 0.3, 0.21, 0.12]
    rings = len(edge_depths) + len(inner_fractions)

    verts: list[tuple[float, float, float]] = []
    for theta, front_point in angles:
        front = front_point is not None
        c, s = math.cos(theta), math.sin(theta)
        if front:
            radius = math.hypot(front_point[0] - cx, front_point[1] - cy)
        else:
            radius = _ellipse_radius(theta, ax, ay_front if s > 0 else ay_back)
            # The outline wobbles, but meets the rock face corners exactly.
            fade = min(1.0, min(_angle_gap(theta, first), _angle_gap(theta, last)) / math.radians(25))
            radius *= 1.0 + fade * (0.13 * noise.noise(Vector((c * 1.5, s * 1.5, 0.37)))
                                    + 0.05 * noise.noise(Vector((c * 5.0, s * 5.0, 1.37))))
        fractions = [1.0 - d / radius for d in edge_depths] + inner_fractions
        for k, f in enumerate(fractions):
            x, y = cx + c * radius * f, cy + s * radius * f
            if k > len(edge_depths):  # break up the rings away from the foot
                x += 0.8 * noise2(x, y, 0.3, 6.1)
                y += 0.8 * noise2(x, y, 0.3, 7.3)
            if k == 0:
                lo, hi = FRONT_FACE_TOP
                z = lo + (hi - lo) * (0.5 + 0.5 * noise2(x, y, 0.35, 2.3)) if front else -0.5
            else:
                z = _mountain_height(x, y, f, (1.0 - f) * radius, front)
            verts.append((x, y, z))
        outer = verts[-rings]
        b.outline.append([round(outer[0], 3), round(-outer[1], 3)])  # Godot x, z
    apex = len(verts)
    verts.append((cx, cy, _mountain_height(cx, cy, 0.0, 99.0, False)))

    n = len(angles)
    faces: list[tuple[int, ...]] = []

    def at(i: int, k: int) -> int:
        return (i % n) * rings + k

    for i in range(n):
        for k in range(rings - 1):
            faces.append((at(i, k), at(i + 1, k), at(i + 1, k + 1), at(i, k + 1)))
        faces.append((at(i, rings - 1), at(i + 1, rings - 1), apex))

    # Rock face from the front outline down into the ground, open at the mouth. It leans
    # back and its middle row bulges in and out, except right round the mouth.
    face_count = len(front_angles)
    bottoms, middles = [], []
    for i in range(face_count):
        x, y, z = verts[at(i, 0)]
        near_mouth = abs(x) < 2.5
        lean = 0.0 if near_mouth else 0.6 + 0.5 * noise2(x, 2.0, 0.5, 8.1)
        bottoms.append(len(verts))
        verts.append((x, y + lean, -0.5))
        bulge = 0.0 if near_mouth else 0.4 + 0.9 * noise2(x, 0.0, 0.6, 8.8)
        mid_z = MOUTH_TOP + 0.5 if near_mouth else MOUTH_TOP + 0.3 + 0.6 * noise2(x, 1.0, 0.8, 9.4)
        middles.append(len(verts))
        verts.append((x, y + bulge, mid_z))
    for i in range(face_count - 1):
        top_a, top_b = at(i, 0), at(i + 1, 0)
        xa, xb = verts[top_a][0], verts[top_b][0]
        faces.append((middles[i], middles[i + 1], top_b, top_a))
        if abs(xa + xb) < 1e-6 and abs(xa) <= MOUTH_HALF + 1e-6:
            arch = [(xa, MOUTH_SPRING), (0.7 * xa, MOUTH_TOP - 0.25), (0.15 * xa, MOUTH_TOP),
                    (0.2 * xb, MOUTH_TOP - 0.05), (0.75 * xb, MOUTH_TOP - 0.3), (xb, MOUTH_SPRING)]
            first_arch = len(verts)
            verts += [(x, _cliff_y(x), z) for x, z in arch]
            faces.append(tuple(range(first_arch, first_arch + len(arch))) + (middles[i + 1], middles[i]))
        else:
            faces.append((bottoms[i], bottoms[i + 1], middles[i + 1], middles[i]))
    # Close the sides where the face meets the sloping foot.
    faces += [(bottoms[0], middles[0], at(n - 1, 0)), (middles[0], at(0, 0), at(n - 1, 0))]
    faces += [(bottoms[-1], at(face_count, 0), middles[-1]),
              (middles[-1], at(face_count, 0), at(face_count - 1, 0))]

    materials = [_mountain_face_material([verts[i] for i in f]) for f in faces]
    for j in range(len(faces) - 2 * (face_count - 1) - 4, len(faces)):
        materials[j] = "rock_cliff"  # the rock face round the mouth
    mountain = Tee(b.roof, b.roof_col)
    mountain.polyhedron(verts, faces, materials)

    # Boulders round the foot (not in front of the face) and framing the mouth.
    for i in range(14):
        r = 1.2 + 1.1 * (0.5 + 0.5 * math.sin(i * 2.7))
        x, y, _ = verts[at(face_count + 2 + i * (others - 6) // 14, 0)]
        inward = Vector((cx - x, cy - y, 0.0)).normalized() * r * 0.6
        mountain.blob((x + inward.x, y + inward.y, 0.2), r, "stone", scale=(1.0, 1.0, 0.7), seed=i)
    for side in (-1, 1):
        mountain.blob((side * 2.6, _cliff_y(2.6) + 0.4, 0.5), 0.9, "stone", scale=(1.0, 0.8, 1.1),
                      seed=20 + side)
        mountain.blob((side * 4.0, _cliff_y(4.0) + 0.6, 0.3), 0.8, "rock_dark", scale=(1.2, 0.9, 0.8),
                      seed=24 + side)

    foot = [verts[at(i, 0)] for i in range(face_count + 1, n - 1)]
    _mountain_foot(b, foot, (cx, cy))
    _mountain_cover(b, verts, faces[:n * rings], materials)
    _mouth_frame(b, [verts[at(i, 0)] for i in range(face_count)])


def _mountain_foot(b: Building, foot: list, centre) -> None:
    """Smaller boulders half sunk along the foot between the big ones, and scree spilling
    from the buttresses either side of the rock face (visual only)."""
    cx, cy = centre
    for i, (x, y, _) in enumerate(foot[::2]):
        r = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(i * 1.93 + 0.4))
        toward = Vector((cx - x, cy - y, 0.0)).normalized()
        along = Vector((-toward.y, toward.x, 0.0))
        p = Vector((x, y, -0.1 + 0.25 * r)) + toward * r * 0.7 + along * 0.6 * math.sin(i * 3.1)
        b.roof.blob(p, r, ("rock_dark", "stone", "rock_cliff")[i % 3], scale=(1.2, 1.0, 0.75),
                    roughness=0.3, seed=60 + i, subdivisions=2 if r > 0.6 else 1)
    for side in (-1, 1):
        for i in range(9):
            x = side * (3.0 + 0.5 * i + 0.2 * math.sin(i * 2.3))
            y = _cliff_y(x) + 0.7 + 0.45 * math.sin(i * 1.7 + side)
            r = 0.12 + 0.12 * (0.5 + 0.5 * math.sin(i * 2.9 + side))
            b.roof.blob((x, y, r * 0.2), r, "stone" if i % 2 else "rock_dark", scale=(1.3, 1.0, 0.7),
                        roughness=0.3, seed=90 + i + 10 * side, subdivisions=1)


def _mountain_cover(b: Building, verts: list, faces: list, materials: list) -> None:
    """Rock outcrops jutting from the steeper slopes; shrubs, moss and a few small trees
    clinging to the gentler high ground (visual only, hidden with the mountain)."""
    outcrops, shrubs, trees = 0, 0, []
    for j, face in enumerate(faces):
        pts = [Vector(verts[i]) for i in face]
        centre = sum(pts, Vector()) / len(pts)
        normal = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        if normal.length < 1e-9 or centre.z < 1.2:
            continue
        normal.normalize()
        if normal.z < 0:
            normal = -normal
        pick = noise2(centre.x, centre.y, 0.9, 11.7)
        if materials[j] == "leaves_dark":
            if pick > 0.25 and len(trees) < 3 and centre.z > 8.0 \
                    and all((centre - t).length > 9.0 for t in trees):
                trees.append(centre)
                _cliff_tree(b.roof, centre, j)
            elif pick > -0.35 and shrubs < 40:
                shrubs += 1
                r = 0.6 + 0.5 * (0.5 + 0.5 * math.sin(j * 1.3))
                b.roof.leaf_clump(centre + Vector((0.0, 0.0, r * 0.25)), r,
                                  tones=("leaves_shade", "leaves_dark", "moss"), scale=(1.2, 1.2, 0.6),
                                  seed=j, subdivisions=2)
        elif normal.z < 0.97 and pick > 0.0 and outcrops < 30 and j % 2 == 0:
            outcrops += 1
            r = 0.9 + 0.6 * (0.5 + 0.5 * math.sin(j * 0.7))
            p = centre + normal * r * 0.15
            mat = "rock_cliff" if centre.z < 7.0 else "rock_dark"
            b.roof.blob(p, r, mat, scale=(1.4, 1.4, 0.5), roughness=0.35, seed=200 + j,
                        subdivisions=2 if outcrops % 2 else 1)
            b.roof.leaf_clump(p + Vector((0.0, 0.0, r * 0.35)), r * 0.5, tones=("moss", "moss", "leaves"),
                              scale=(1.6, 1.6, 0.35), seed=j + 0.5, subdivisions=1, roughness=0.2)


def _cliff_tree(m: MeshBuilder, base: Vector, seed: int) -> None:
    """Small crooked tree rooted in a crevice, leaning out from the slope."""
    lean = Vector((math.cos(seed), math.sin(seed), 0.0))
    height = 2.6 + 0.8 * (0.5 + 0.5 * math.sin(seed * 1.7))
    points = [base + Vector((0.0, 0.0, -0.3))]
    for t in (0.3, 0.6, 1.0):
        points.append(base + lean * (0.5 * t + 0.3 * t * t) * height * 0.4 + Vector((0.0, 0.0, height * t)))
    m.branch(points, [0.16, 0.12, 0.08, 0.05], "tree_bark", segments=7, wobble=0.15, seed=seed)
    for k in range(2):
        a = seed + k * 2.6
        root_end = base + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, -0.25))
        m.branch([base + Vector((0.0, 0.0, 0.1)), root_end], [0.07, 0.03], "tree_bark", segments=5)
    crown = points[-1]
    m.leaf_clump(crown + Vector((0.0, 0.0, 0.3)), 1.0, scale=(1.3, 1.3, 0.8), seed=seed, subdivisions=2)
    m.leaf_clump(crown + lean * 0.7 + Vector((0.0, 0.0, -0.15)), 0.7, scale=(1.2, 1.2, 0.75),
                 seed=seed + 1, subdivisions=2)


def _mouth_frame(b: Building, top_edge: list) -> None:
    """Rough stones bedded in the rock face round the mouth and its arch, moss along the
    face's top edge and vines hanging down beside the opening
    (visual; nothing reaches into the opening, nothing stands more than ~0.15 m proud)."""
    m = b.roof
    for side in (-1, 1):
        for k, z in enumerate((0.3, 0.8, 1.3, 1.8)):
            r = 0.5 + 0.06 * math.sin(k * 2.1 + side)
            x = side * (MOUTH_HALF + 0.62 + 0.1 * math.sin(k * 1.7 + side))
            m.blob((x, _cliff_y(x) - 0.17, z), r, "stone" if (k + side) % 2 else "rock_dark",
                   scale=(0.95, 0.6, 0.8), roughness=0.3, seed=120 + 7 * k + side)
    for k in range(7):  # stones bedded round the arch
        a = math.pi * k / 6
        x, z = 1.72 * math.cos(a), MOUTH_SPRING + 0.15 + 1.1 * math.sin(a)
        m.blob((x, _cliff_y(x) - 0.17, z), 0.46, "rock_dark" if k % 2 else "stone", scale=(0.95, 0.6, 0.75),
               roughness=0.3, seed=140 + k)
    # Moss on the slope just behind the face's top edge, vines hanging from it.
    for i, (x, y, z) in enumerate(top_edge):
        b.roof.leaf_clump((x, y - 0.65, z + 0.05), 0.6, tones=("leaves_shade", "moss", "leaves"),
                          scale=(1.3, 1.1, 0.7), seed=150 + i, subdivisions=2, roughness=0.3)
    for k, x in enumerate((-2.35, -2.0, -1.65, -1.35, -0.8, -0.3, 0.25, 0.7, 1.3, 1.6, 1.95, 2.3)):
        # Over the arch the vines stop short of its top (2.7 m); beside it they hang lower.
        top = 3.4 + 0.4 * math.sin(k * 1.3)
        bottom = 2.95 + 0.1 * math.sin(k) if abs(x) < MOUTH_HALF + 0.3 else 1.2 + 0.6 * (0.5 + 0.5 * math.sin(k * 2.3))
        proud = 0.1 if abs(x) < MOUTH_HALF + 0.3 else 0.2  # in front of the frame stones
        _vine(m, (x, _cliff_y(x) + proud, top), top - bottom, k + 0.5)
    # Packed dirt in front of the mouth and along the passage.
    _patch(b.floor, 0.0, CLIFF_FRONT_Y + 1.3, 1.8, 1.6, 0.0, "mud", 7.0, points=16, thick=0.02)
    _patch(b.floor, 0.0, CLIFF_FRONT_Y + 2.6, 1.4, 1.0, 0.0, "mud", 8.0, points=14, thick=0.015)
    _patch(b.floor, 0.0, CHAMBER_AXES[1] + 1.0, 0.85, 1.0, 0.05, "mud", 9.0, thick=0.008)
    _pebbles(b.floor, 0.0, CLIFF_FRONT_Y + 1.6, 0.0, 2.0, 14, 5)
    _dry_leaves(b.floor, 0.3, CLIFF_FRONT_Y + 0.6, 0.06, 1.0, 12, 3)


def _ceiling_height(x: float, y: float) -> float:
    s2 = (x / CEILING_AXES[0]) ** 2 + (y / CEILING_AXES[1]) ** 2
    return CEILING_EDGE + CEILING_RISE * (1.0 - s2)


def _build_chamber_ceiling(b: Building) -> None:
    """Low irregular rock dome over the chamber (part of the hidden mountain), so the
    view up from inside shows rock; plus a slab over the mouth passage."""
    segments, fractions = 32, [1.0, 0.8, 0.6, 0.4, 0.2]
    verts = []
    for i in range(segments):
        theta = i * math.tau / segments
        for f in fractions:
            x = math.cos(theta) * CEILING_AXES[0] * f
            y = math.sin(theta) * CEILING_AXES[1] * f
            verts.append((x, y, _ceiling_height(x, y) + 0.15 * noise2(x, y, 0.6, 5.1)))
    apex = len(verts)
    verts.append((0.0, 0.0, CEILING_EDGE + CEILING_RISE))
    rings = len(fractions)
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        for k in range(rings - 1):
            faces.append((i * rings + k, i * rings + k + 1, j * rings + k + 1, j * rings + k))
        faces.append((i * rings + rings - 1, apex, j * rings + rings - 1))
    ceiling = Tee(b.roof, b.roof_col)
    ceiling.polyhedron(verts, faces, "rock_dark")
    ceiling.box_minmax((-1.8, CHAMBER_AXES[1] - 0.4, MOUTH_TOP), (1.8, CLIFF_FRONT_Y - 0.05, MOUTH_TOP + 0.5),
                       "rock_dark")


def _rock_ring(builder: MeshBuilder, angles: list[float], radii: list[float],
               bottoms: list[float], tops: list[float], mat: str) -> None:
    """Open arc of rock wall CHAMBER_WALL thick, with end caps."""
    verts = []
    for theta, r, z0, z1 in zip(angles, radii, bottoms, tops, strict=True):
        c, s = math.cos(theta), math.sin(theta)
        r_out = r + CHAMBER_WALL
        verts += [(c * r, s * r, z0), (c * r, s * r, z1), (c * r_out, s * r_out, z1),
                  (c * r_out, s * r_out, z0)]
    faces = []
    for i in range(len(angles) - 1):
        a, n = 4 * i, 4 * (i + 1)
        faces += [(a, n, n + 1, a + 1), (a + 1, n + 1, n + 2, a + 2), (a + 2, n + 2, n + 3, a + 3)]
    last = 4 * (len(angles) - 1)
    faces += [(0, 1, 2, 3), (last + 3, last + 2, last + 1, last)]
    builder.polyhedron(verts, faces, mat)


def _wall_recess(i: int, count: int, theta: float, z: float) -> float:
    """How far the drawn chamber wall sits back (outwards) from the colliding ring at
    angle `theta` and height `z`: never forwards, so nothing drawn stands in the room
    beyond the collider; none at the ends, where the wall meets the mouth's jambs."""
    fade = min(1.0, i / 3.0, (count - 1 - i) / 3.0)
    c, s = math.cos(theta), math.sin(theta)
    big = noise.noise(Vector((c * 3.2, s * 3.2, z * 0.9 + 0.4)))
    small = noise.noise(Vector((c * 9.0, s * 9.0, z * 2.6 + 3.1)))
    return fade * max(0.0, 0.18 + 0.2 * big + 0.08 * small)


def _rock_wall(builder: MeshBuilder, angles: list[float], radii: list[float], levels: list[float],
               tops: list[float], base: str, streak: str) -> None:
    """Drawn chamber wall over a `_rock_ring` collider: its inner face (smooth shaded,
    `base`) is cut into bands at `levels` (the last replaced by `tops`, one per angle) set
    back by `_wall_recess`; its top, back and ends are `streak`."""
    count, rows = len(angles), len(levels)
    per = rows + 2
    verts = []
    for i, (theta, r) in enumerate(zip(angles, radii, strict=True)):
        c, s = math.cos(theta), math.sin(theta)
        zs = levels[:-1] + [tops[i]]
        for z in zs:
            ri = r + _wall_recess(i, count, theta, z)
            verts.append((c * ri, s * ri, z))
        r_out = r + CHAMBER_WALL
        verts += [(c * r_out, s * r_out, tops[i]), (c * r_out, s * r_out, levels[0])]
    inner, rest = [], []
    for i in range(count - 1):
        a, n = i * per, (i + 1) * per
        inner += [(a + k, n + k, n + k + 1, a + k + 1) for k in range(rows - 1)]
        rest += [(a + rows - 1, n + rows - 1, n + rows, a + rows), (a + rows, n + rows, n + rows + 1, a + rows + 1),
                 (a + rows + 1, n + rows + 1, n, a)]
    last = (count - 1) * per
    rest += [tuple(range(per)), tuple(range(last + per - 1, last - 1, -1))]
    faces = builder.polyhedron(verts, inner + rest, [base] * len(inner) + [streak] * len(rest))
    builder._smooth(faces[:len(inner)], True)


def _stalactite(m: MeshBuilder, x: float, y: float, top: float, length: float, seed: int) -> None:
    """Tapering, slightly crooked stone icicle with a drip bulb, plus a smaller one beside."""
    for k, (dx, dy, scale) in enumerate(((0.0, 0.0, 1.0), (0.17 * math.cos(seed), 0.17 * math.sin(seed), 0.55))):
        steps = 5
        length_k = length * scale
        points = [(x + dx + 0.03 * math.sin(seed + t * 3.0) * t, y + dy + 0.03 * math.cos(seed * 2 + t * 3.0) * t,
                   top - length_k * t) for t in (i / steps for i in range(steps + 1))]
        radii = [(0.14 + 0.04 * (seed % 3)) * scale * (1.0 - t) ** 1.4 + 0.012 for t in (i / steps for i in range(steps + 1))]
        m.branch(points, radii, "rock_dark" if k == 0 else "stone", segments=7, wobble=0.2, seed=seed + k)


def _build_chamber_walls(b: Building) -> None:
    """Irregular rock ring round the chamber, open at the mouth passage. Its lower part
    stays visible; its upper part (and a lintel over the passage) hides with the mountain.
    The plain ring collides; the wall drawn over it is set back into the rock."""
    ax, ay = CHAMBER_AXES
    gap = math.atan2(ay, MOUTH_HALF)  # angle of the mouth's right edge (x = +MOUTH_HALF)
    start, end = math.pi - gap, gap + math.tau
    segments = 44
    angles = [start + (end - start) * i / segments for i in range(segments + 1)]

    def radius(theta: float) -> float:
        wobble = 1.0 - max(0.0, math.sin(theta))  # none at the front: the face is close
        r = _ellipse_radius(theta, ax, ay)
        return r * (1.0 + 0.06 * wobble * noise.noise(Vector((math.cos(theta) * 2, math.sin(theta) * 2, 0.8))))

    radii = [radius(t) for t in angles]
    tops = [CHAMBER_TOP + 0.3 * noise.noise(Vector((math.cos(t) * 3, math.sin(t) * 3, 1.9))) for t in angles]
    count = len(angles)
    _rock_ring(b.col, angles, radii, [-0.2] * count, [CHAMBER_RIM] * count, "stone")
    _rock_ring(b.col, angles, radii, [CHAMBER_RIM] * count, tops, "rock_dark")
    _rock_wall(b.walls_ns, angles, radii, [-0.2, 0.3, 0.8, 1.3, 1.8, CHAMBER_RIM], [CHAMBER_RIM] * count,
               "stone", "stone")
    _rock_wall(b.walls_ew, angles, radii, [CHAMBER_RIM, 2.6, 3.0, CHAMBER_TOP], tops, "rock_dark", "rock_dark")
    lintel = [gap, math.pi / 2, math.pi - gap]
    _rock_ring(Tee(b.walls_ew, b.col), lintel, [radius(t) for t in lintel], [MOUTH_TOP] * 3,
               [tops[-1], CHAMBER_TOP, tops[0]], "rock_dark")
    # Jambs of the mouth passage, from the chamber to the rock face; above the rim they
    # hide with the mountain, like the ring.
    for side in (-1, 1):
        x0, x1 = sorted((side * MOUTH_HALF, side * (MOUTH_HALF + 0.9)))
        face_y = _cliff_y(MOUTH_HALF)
        Tee(b.walls_ns, b.col).box_minmax((x0, ay - 0.4, -0.2), (x1, face_y, CHAMBER_RIM), "rock_cliff")
        Tee(b.walls_ew, b.col).box_minmax((x0, ay - 0.4, CHAMBER_RIM), (x1, face_y, MOUTH_TOP), "rock_dark")
    b._record_opening("entrance", "north", "x", ay + 0.6, 0.0, 2 * MOUTH_HALF, 0.0, MOUTH_TOP)
    # Stalactites hanging from the ceiling (hidden with it); the plain cones collide.
    for i, (x, y) in enumerate(((-3.0, 0.6), (-1.6, -1.2), (2.0, 1.6), (3.6, 0.2), (-2.4, 2.2),
                                (1.2, -0.6), (-3.8, -1.6), (2.6, -2.0))):
        length = 0.5 + 0.4 * (0.5 + 0.5 * math.sin(i * 1.9))
        top = _ceiling_height(x, y) + 0.3
        b.col.cylinder((x, y, top - length - 0.3), 0.02, length + 0.3, "rock_dark",
                       segments=6, radius_top=0.12 + 0.05 * (i % 3))
        _stalactite(b.walls_ew, x, y, top, length + 0.3, i)
    # Roots of the trees above, hanging through cracks near the wall (hidden with it).
    for i in range(9):
        theta = start + (end - start) * (i + 0.5) / 9
        r = radius(theta) - 0.25
        x, y = math.cos(theta) * r, math.sin(theta) * r
        top = _ceiling_height(x, y) + 0.1
        drop = 0.5 + 0.5 * (0.5 + 0.5 * math.sin(i * 2.3))
        points = [(x, y, top), (x + 0.06 * math.sin(i), y + 0.05, top - drop * 0.4),
                  (x - 0.04, y + 0.08 * math.cos(i), top - drop * 0.75), (x + 0.03, y, top - drop)]
        b.walls_ew.branch(points, [0.035, 0.025, 0.015, 0.006], "bark", segments=5, wobble=0.2, seed=i)
        b.walls_ew.branch([points[1], (points[1][0] + 0.15, points[1][1] - 0.1, points[1][2] - 0.3)],
                          [0.015, 0.004], "bark", segments=4)


def _cave_floor(b: Building) -> None:
    """Floor, stash shelf, ledge, the Saci's bed, the hearth and loose rocks. Each collides
    as the plain shape it had before Stage 53 (`b.col`) and is drawn as natural rock,
    straw and wood over it."""
    ax, ay = CHAMBER_AXES
    f = b.floor
    lo = (-ax - CHAMBER_WALL - 0.4, -ay - CHAMBER_WALL - 0.4, -0.2)
    hi = (ax + CHAMBER_WALL + 0.4, CLIFF_FRONT_Y + 0.3, 0.05)
    Tee(f, b.col).box_minmax(lo, hi, "rock_dark")
    # Pebbles along the walls.
    for i, (x, y) in enumerate(((-3.6, 2.4), (3.8, 2.1), (4.2, -1.0), (-1.0, 3.3), (1.0, 3.4), (-4.3, -0.2))):
        _pebbles(f, x, y, 0.05, 0.5, 6, 30 + i)

    # Stash platform where the stolen items are dropped: a flat-topped rock shelf.
    b.col.box_minmax((-2.5, -3.5, 0.05), (2.5, -2.2, 0.35), "stone")
    _rock_slab(f, (0.0, -2.85), (2.45, 0.62), 0.0, 0.35, "stone", 1.0)
    for i, x in enumerate((-2.0, -0.7, 0.9, 2.1)):
        f.blob((x, -2.2, 0.12), 0.2, "rock_dark", scale=(1.6, 0.5, 0.6), roughness=0.3, seed=50 + i)
    _dry_leaves(f, 0.0, -1.85, 0.05, 1.2, 10, 11)
    _lathe(f, (2.15, -3.15, 0.34), [(0.07, 0.0), (0.11, 0.05), (0.13, 0.12), (0.11, 0.2), (0.07, 0.24),
                                    (0.08, 0.27), (0.06, 0.27)], "clay_oven")  # clay pot

    # Ledge along the west wall, with the Saci's things on it.
    b.col.box_minmax((-4.5, -3.0, 0.05), (-3.6, 1.5, 1.0), "stone")
    _rock_slab(f, (-4.08, -0.75), (0.47, 2.25), 0.0, 1.0, "stone", 2.0, jitter=0.06)
    f.blob((-3.65, -2.4, 0.4), 0.3, "rock_dark", scale=(0.6, 1.2, 1.1), roughness=0.3, seed=55)
    f.blob((-3.62, 0.9, 0.55), 0.3, "rock_dark", scale=(0.55, 1.0, 1.3), roughness=0.3, seed=56)
    _lathe(f, (-4.0, 0.9, 0.99), [(0.022, 0.0), (0.035, 0.02), (0.04, 0.06), (0.034, 0.068)],
           "saci_pipe", segments=10)  # pipe bowl
    f.limb((-4.0, 0.93, 1.02), (-4.06, 1.17, 1.005), 0.009, "saci_pipe", segments=6)
    cap = [(-4.05, -0.6, 1.08), (-4.04, -0.45, 1.075), (-4.0, -0.3, 1.05), (-3.95, -0.2, 1.03),
           (-3.88, -0.14, 1.015)]
    f.branch(cap, [0.085, 0.075, 0.05, 0.028, 0.01], "saci_cap", segments=9)  # spare red cap
    _lathe(f, (-4.08, -1.7, 0.99), [(0.03, 0.0), (0.08, 0.03), (0.1, 0.08), (0.085, 0.14), (0.045, 0.18),
                                    (0.035, 0.23), (0.045, 0.27), (0.02, 0.3)], "bamboo")  # gourd
    f.limb((-4.08, -1.7, 1.28), (-4.08, -1.7, 1.33), 0.012, "bark", segments=5)  # stopper
    for i in range(3):
        f.blob((-4.15 + 0.05 * i, 0.2 + 0.09 * i, 1.01), 0.03, ("beads_red", "brass", "stone")[i],
               scale=(1.0, 1.0, 0.7), subdivisions=1, seed=70 + i)  # trinkets

    # The Saci's rest: a straw bed on a layer of big leaves, a rolled red cloth for a pillow.
    b.col.box((3.0, -1.5, 0.15), (1.4, 2.2, 0.2), "straw")
    for i in range(9):
        a = i * math.tau / 9 + 0.3
        base = (3.0 + 0.35 * math.cos(a), -1.5 + 0.7 * math.sin(a), 0.06)
        f.leaf(base, a, -0.04, 0.7, 0.32, ("leaves_broad", "leaves_dark")[i % 2], droop=0.04, fold=0.15,
               steps=3)
    f.blob((3.0, -1.5, 0.1), 1.0, "straw", scale=(0.62, 1.02, 0.15), roughness=0.12, seed=80)
    for i in range(36):
        a = i * math.tau / 36 + 0.1 * math.sin(i * 3.7)
        p = Vector((3.0 + 0.56 * math.cos(a), -1.5 + 0.93 * math.sin(a), 0.1 + 0.03 * math.sin(i * 1.3)))
        out = Vector((math.cos(a + 0.4 * math.sin(i * 2.1)), math.sin(a + 0.4 * math.sin(i * 2.1)), -0.15))
        f.limb(p - out * 0.1, p + out * (0.15 + 0.1 * (0.5 + 0.5 * math.sin(i * 2.7))), 0.006, "straw", segments=4)
    f.branch([(2.55, -2.25, 0.24), (2.8, -2.28, 0.26), (3.2, -2.27, 0.26), (3.45, -2.24, 0.24)],
             [0.07, 0.095, 0.095, 0.07], "saci_cap", segments=9, wobble=0.12)

    # Hearth in the middle; firewood stacked by the east wall.
    for i in range(6):
        a = i * math.tau / 6
        b.col.sphere((0.6 * math.cos(a), 0.2 + 0.6 * math.sin(a), 0.1), 0.15, "stone")
    b.col.box((0.0, 0.2, 0.12), (0.5, 0.15, 0.12), "firewood")
    _fire_pit(f, 0.0, 0.2, 0.05, 0.6, 3)
    for k, (dy, z) in enumerate(((0.0, 0.1), (0.2, 0.1), (0.4, 0.1), (0.1, 0.27), (0.3, 0.27))):
        f.branch([(3.75, 0.55 + dy, z), (4.35, 0.6 + dy, z)], [0.08, 0.075], "bark", segments=7, wobble=0.1,
                 seed=100 + k)
        for x in (3.74, 4.36):
            f.cylinder((x, 0.55 + dy + (x - 3.74) * 0.08, z), 0.07, 0.006, "firewood", segments=7, axis="x")

    # Loose rocks along the chamber wall, each with a few smaller stones round it, and
    # stalagmite stubs beside two of them.
    for i, (x, y, r) in enumerate(((-4.2, 2.0, 0.5), (4.3, 1.6, 0.6), (3.9, -2.4, 0.45),
                                   (-1.6, 3.2, 0.35), (1.7, 3.3, 0.4))):
        Tee(f, b.col).blob((x, y, 0.1), r, "stone", scale=(1.0, 1.0, 0.7), seed=40 + i)
        _pebbles(f, x, y, 0.05, r + 0.35, 5, 45 + i)
    for i, (x, y, h) in enumerate(((3.95, 2.1, 0.45), (-3.85, 2.45, 0.35))):
        f.branch([(x, y, 0.0), (x + 0.02, y, h * 0.6), (x, y + 0.01, h)], [0.13, 0.07, 0.025], "rock_dark",
                 segments=7, wobble=0.2, seed=110 + i)


def build_cave(b: Building) -> None:
    b.proxy_walls = True  # Stage 53: collides as the plain pre-Stage 53 shapes (`b.col`)
    _build_mountain(b)
    _build_chamber_ceiling(b)
    _build_chamber_walls(b)
    xs = [p[0] for p in b.outline]
    zs = [p[1] for p in b.outline]
    b.footprint = (round(max(xs) - min(xs), 2), round(max(zs) - min(zs), 2))
    b.wall_height = CHAMBER_TOP
    b.interior = {"center": to_godot((0.0, 0.0, 1.6)), "size": size_to_godot((8.4, 6.4, 3.2))}
    _cave_floor(b)
    b.spot("drop_zone", (0.0, -2.85, 0.35))
    b.spot("rest", (3.0, -1.5, 0.25))
    b.spot("fire", (0.0, 0.2, 0.05))
    b.spot("lookout", (0.0, 2.8, 0.05))


def build_lumberjack_house(b: Building) -> None:
    w, d, h = 6.0, 5.0, 2.8
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="wall_log", floor_mat="floor_wood",
            north=[door(-1.2), window(1.3)], east=[window(0.0)], south=[window(0.5)])
    b.gable_roof(w, d, h, 1.4, "roof_thatch")
    b.bed(-2.2, -1.3, blanket="fabric")
    b.table(1.0, -1.2)
    b.bench(1.0, -0.5, 1.2, 0.3, 0.5)
    b.workbench((2.3, 0.5, 0.0), (2.8, 1.9, 0.9))  # axe workbench
    b.col.box((2.75, 1.2, 1.5), (0.1, 1.2, 0.1), "metal")  # wall rack (collides as before)
    b.walls_ew.box_minmax((2.74, 0.6, 1.44), (2.8, 1.8, 1.56), "furniture")
    for k in range(4):
        b.walls_ew.cylinder((2.55, 0.75 + k * 0.3, 1.5), 0.018, 0.2, "furniture", segments=5, axis="x")
    b.pans(2.8, -1, -1.4)
    b.rug(-1.6, -2.0, -0.9, -0.5)
    b.solid.cylinder((3.9, 2.9, 0.0), 0.35, 0.5, "bark")  # chopping block outside
    b.wall_bench("north", 0.7, 1.9)  # under the front window
    b.wall_lantern("north", -0.25)
    b.rain_barrel(2.3, -2.9)
    b.spot("bed", (-2.2, -1.3, 0.45))
    b.spot("axe_rack", (2.55, 1.2, 0.9), -90.0)
    b.spot("table", (1.0, -0.5, 0.05))
    b.spot("chopping_block", (3.9, 3.4, 0.05), 180.0)


def _loaves(f: MeshBuilder, z: float, span, centre) -> None:
    (a0, a1), (cx, along_y) = span, centre
    n = int((a1 - a0) / 0.28)
    for i in range(n):
        a = a0 + 0.14 + i * 0.28
        f.sphere((cx, a, z + 0.05) if along_y else (a, cx, z + 0.05), 0.11, "bread",
                 scale=(1.0, 1.25, 0.55) if along_y else (1.25, 1.0, 0.55))


def build_bakery(b: Building) -> None:
    w, d, h = 9.0, 7.0, 3.0
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_ochre", floor_mat="floor_stone",
            north=[door(-2.5), window(0.5, 1.4), window(2.8, 1.4)],
            east=[door(-1.5), window(1.5)], west=[window(0.0)], south=[window(0.0)])
    b.gable_roof(w, d, h, 1.6, "roof_tile")
    b.chimney(2.8, -2.3, 0.6, h + 2.5)  # oven chimney
    b.half_wall((-4.3, -0.1, 0.05), (2.0, 0.1, 1.2))
    b.counter((-1.0, 1.4, 0.05), (3.0, 1.9, 1.0), front=1)
    for x in (-0.5, 0.5, 1.5, 2.5):
        b.solid.sphere((x, 1.65, 1.08), 0.15, "bread", scale=(1.4, 0.8, 0.6))
    b.shelf((-4.3, 0.6, 0.05), (-3.8, 3.0, 1.8), "+x", (0.5, 0.9, 1.35), _loaves)  # bread shelf
    b.clay_oven(2.8, -2.3, 2.0, 1.8, 1.6, (2.8, -1.35, 0.6, (0.7, 0.1, 0.5)))  # wood-fired oven
    b.table(-1.0, -1.8, 1.8, 0.9)
    b.bed(-3.6, -2.3)
    b.bed(-3.3, -0.65, along_y=False, head=-1, blanket="fabric")  # helper's (Bia) bed
    b.pans(4.3, -1, 0.0)
    for c in (0.5, 2.8):
        b.flower_box("north", c, 1.5)
    b.trade_sign("north", -3.85, "bread", "barrado_red")
    b.wall_lantern("north", -1.4)
    b.spot("counter", (1.0, 1.1, 0.05), 180.0)
    b.spot("oven", (2.8, -1.0, 0.05), 180.0)
    b.spot("work_table", (-1.0, -1.1, 0.05), 180.0)
    b.spot("bed", (-3.6, -2.3, 0.45))
    b.spot("bed_helper", (-3.3, -0.65, 0.45), 90.0)  # crosswise bed: head to the west wall
    b.spot("firewood_drop", (3.9, -0.5, 0.05))


def build_fruit_stand(b: Building) -> None:
    w, d_room, h = 6.0, 4.0, 2.6
    b.footprint = (w, 8.0)
    b.shell(w, d_room, h, cy=-2.0, wall_mat="wall_wood_green", floor_mat="floor_wood",
            north=[door(-1.5)], west=[window(0.0)])
    b.gable_roof(w, d_room, h, 1.2, "roof_tile", cy=-2.0)
    # Open stall in front of the room: awning, posts, tables with fruit.
    b.awning(-3.2, 3.2, 0.0, 4.3, 2.5, 2.4)
    b.solid.box_minmax((-3.0, 0.0, -0.2), (3.0, 4.0, 0.03), "floor_wood")
    for x in (-2.9, 2.9):
        b.solid.box((x, 3.9, 1.2), (0.15, 0.15, 2.4), "wall_wood")
    for x in (-1.5, 1.5):
        b.table(x, 3.0, 2.2, 0.9)
        for i, mat in enumerate(("fruit_orange", "fruit_green", "fruit_red")):
            cx = x - 0.7 + i * 0.7
            b.solid.box((cx, 3.0, 0.92), (0.6, 0.6, 0.25), "furniture")
            b.solid.sphere((cx, 3.0, 1.1), 0.25, mat, scale=(1.0, 1.0, 0.5))
    b.solid.box((0.0, 1.0, 0.3), (0.6, 0.4, 0.5), "furniture")  # stool / scale stand
    b.bed(2.2, -2.8)
    for x in (-2.4, -1.7):
        b.solid.box((x, -3.4, 0.25), (0.6, 0.6, 0.5), "furniture")  # stock crates
    b.oratorio(-2.8, 1, -3.0)
    b.spot("stall", (0.0, 2.0, 0.05))
    b.spot("scale", (0.0, 1.0, 0.55))
    b.spot("bed", (2.2, -2.8, 0.45))
    b.spot("stock", (-2.0, -3.0, 0.05))


def build_guard_post(b: Building) -> None:
    w, d, h = 3.0, 3.0, 2.6
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_white", floor_mat="floor_wood",
            north=[entrance(0.0, 2.0, 2.0, bottom=1.0)], east=[door(0.0, 0.9)],
            west=[window(0.0, 0.8)])
    b.gable_roof(w, d, h, 0.9, "roof_tile")
    b.stool(0.0, 0.3)
    b.table(0.0, -0.8, 1.0, 0.6)
    b.solid.box((0.3, -0.8, 0.95), (0.18, 0.18, 0.3), "lamp_glow")  # lantern
    b.spot("seat", (0.0, 0.3, 0.45))
    b.spot("lantern", (0.3, -0.8, 0.8))
    b.spot("hearing_center", (0.0, 0.0, 1.2))


def build_smithy(b: Building) -> None:
    w, d, h = 10.0, 7.0, 3.2
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="wall_masonry", floor_mat="floor_stone",
            north=[entrance(-1.5, 3.5, 2.6), window(3.2)],
            west=[door(-1.8)], east=[window(-1.8)], south=[window(-2.5)])
    b.gable_roof(w, d, h, 1.6, "roof_tile_dark")
    b.chimney(-3.4, 1.6, 0.7, h + 2.6)  # forge chimney
    b.half_wall((-4.6, -0.6, 0.05), (1.0, -0.4, 1.4), "stone")
    b.forge(-3.4, 1.6, 1.6, 1.2, 0.9, front=-1)
    b.anvil(-1.2, 0.9, 0.3, 0.5, 0.8)
    b.workbench((4.2, 0.0, 0.05), (4.75, 3.2, 0.95), tools=True)
    for i in range(3):
        b.solid.box((2.0, 2.6, 0.1 + i * 0.1), (1.2, 0.5, 0.08), "metal")  # bar stock
    b.bed(3.6, -2.2, blanket="fabric")
    b.table(1.5, -2.3, 1.0, 0.8)
    b.wall_bench("north", 0.35, 1.55)
    b.trade_sign("north", 0.95, "horseshoe")
    b.wall_lantern("north", -3.75)
    b.rain_barrel(4.3, -3.95)
    b.spot("anvil", (-1.2, 1.6, 0.05), 180.0)
    b.spot("forge", (-3.4, 0.6, 0.05))
    b.spot("workbench", (3.8, 1.6, 0.05), -90.0)
    b.spot("materials", (2.0, 2.0, 0.05))
    b.spot("bed", (3.6, -2.2, 0.45))


def _herb_jars(f: MeshBuilder, z: float, span, centre) -> None:
    (a0, a1), (cx, _along_y) = span, centre
    for a in (a0 + 0.25, (a0 + a1) / 2 - 0.5, (a0 + a1) / 2 + 0.5, a1 - 0.25):
        Building.jar(f, cx + 0.03, a, z, 0.055)


def build_healer_house(b: Building) -> None:
    w, d, h = 6.0, 6.0, 2.7
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_pink", floor_mat="floor_wood",
            north=[door(0.8), window(-1.4)], east=[window(0.5)], west=[window(-0.5)],
            south=[door(0.0, 0.9)])
    b.gable_roof(w, d, h, 1.4, "roof_thatch")
    b.shelf((-2.8, -1.5, 0.05), (-2.4, 2.0, 1.8), "+x", (0.55, 1.15), _herb_jars)  # herb shelves
    for y in (-1.0, 0.0, 1.0):
        for z in (0.7, 1.3):
            b.solid.sphere((-2.55, y, z), 0.15, "herbs")
    b.cauldron(0.0, -1.0, 0.45, 0.7)
    b.table(-0.8, 1.2, 1.2, 0.7)
    b.solid.cylinder((-0.6, 1.2, 0.79), 0.1, 0.2, "metal", segments=8)  # teapot
    b.bed(2.2, -1.8)
    b.oratorio(2.8, -1, -1.0)
    b.rug(0.9, -0.6, 2.5, 0.6)
    for x in (-1.8, 0.0, 1.8):
        b.solid.box((x, -4.2, 0.15), (1.2, 0.8, 0.3), "floor_wood")
        b.solid.sphere((x, -4.2, 0.35), 0.35, "herbs", scale=(1.4, 0.8, 0.5))
    b.flower_box("north", -1.4, 1.1, ("leaves_ipe_pink", "flower_white", "fruit_red"))
    b.flower_box("east", 0.5, 1.1, ("flower_white", "leaves_ipe"))
    b.flower_box("west", -0.5, 1.1, ("leaves_ipe", "leaves_ipe_pink"))
    b.trade_sign("north", 2.2, "leaf", "trim_white")
    b.wall_lantern("south", 0.7)
    b.rain_barrel(3.4, -2.4)
    b.spot("herb_shelf", (-2.0, 0.0, 0.05), 90.0)
    b.spot("cauldron", (0.0, -0.3, 0.05), 180.0)
    b.spot("bed", (2.2, -1.8, 0.45))
    b.spot("herb_garden", (0.0, -4.9, 0.05))


def build_farm(b: Building) -> None:
    w, d, h = 7.0, 6.0, 2.8
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="wall_taipa", floor_mat="floor_wood",
            north=[door(-1.5), window(1.5)], west=[window(0.0)], east=[door(0.0)])
    b.gable_roof(w, d, h, 1.5, "roof_thatch")
    b.bed(-2.4, -1.8, blanket="fabric")
    b.table(0.5, -1.5)
    for i in range(3):
        b.solid.sphere((2.6, 1.8 - i * 0.6, 0.3), 0.3, "straw", scale=(1.0, 0.8, 1.0))  # sacks
    b.oratorio(-3.3, 1, -1.0)
    b.rug(-1.8, -2.4, -1.1, -0.9)
    # Fenced yard to the east, with a gap facing the east door.
    x0, x1, y0, y1 = 3.6, 13.0, -4.0, 4.0
    for x in [x0 + i * 2.0 for i in range(int((x1 - x0) / 2.0) + 1)]:
        for y in (y0, y1):
            b.solid.box((x, y, 0.6), (0.12, 0.12, 1.2), "fence")
    for y in [y0 + i * 2.0 for i in range(int((y1 - y0) / 2.0) + 1)]:
        b.solid.box((x1, y, 0.6), (0.12, 0.12, 1.2), "fence")
    for z in (0.5, 1.0):
        for y in (y0, y1):
            b.solid.box_minmax((x0, y - 0.03, z - 0.04), (x1, y + 0.03, z + 0.04), "fence")
        b.solid.box_minmax((x1 - 0.03, y0, z - 0.04), (x1 + 0.03, y1, z + 0.04), "fence")
    b.solid.box((10.0, -3.0, 0.3), (2.0, 0.6, 0.5), "furniture")  # feed trough
    b.clothesline(9.0, 12.4, 3.2, [("bed_sheet", 9.75, 0.8, 0.75, 0), ("blanket_blue", 10.7, 0.5, 0.55, 0),
                                   ("fabric", 11.6, 0.45, 0.4, 0), ("fabric_cream", 9.6, 0.4, 0.6, 1),
                                   ("canvas", 10.5, 0.55, 0.65, 1), ("bed_sheet", 11.7, 0.6, 0.5, 1)])
    b.rain_barrel(-3.88, -2.4)
    b.solid.box((7.0, 2.5, 0.5), (1.6, 1.0, 0.6), "furniture")  # cart bed
    for x in (6.4, 7.6):
        b.solid.cylinder((x, 3.05, 0.35), 0.35, 0.1, "furniture", axis="y")
    b.spot("bed", (-2.4, -1.8, 0.45))
    b.spot("sacks", (2.0, 1.2, 0.05), -90.0)
    b.spot("yard", (8.5, 0.0, 0.05))
    b.spot("cart", (7.0, 1.6, 0.05))


def _tavern_bottles(f: MeshBuilder, z: float, span, centre) -> None:
    (a0, a1), (cy, _along_y) = span, centre
    if z < 0.3:  # bottom board: a few big jars
        for a in (a0 + 0.3, (a0 + a1) / 2, a1 - 0.3):
            Building.jar(f, a, cy, z, 0.1)
        return
    n = int((a1 - a0) / 0.22)
    for i in range(n):
        a = a0 + 0.11 + i * 0.22
        if i % 5 == 4:
            Building.jar(f, a, cy + 0.05, z, 0.06)
        else:
            Building.bottle(f, a, cy + 0.05 * ((i % 2) * 2 - 1), z, "glass_green" if i % 3 else "glass_amber")


def build_tavern(b: Building) -> None:
    w, d, h = 10.0, 8.0, 3.2
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_white", floor_mat="floor_wood",
            north=[door(0.0, 1.4), window(-3.0, 1.4), window(3.0, 1.4)],
            east=[window(1.0)], west=[window(-1.0)], south=[door(3.0)])
    b.gable_roof(w, d, h, 1.7, "roof_tile_dark")
    b.counter((-4.0, -1.2, 0.05), (0.5, -0.7, 1.1), front=1, panel_mat="trim_blue")  # bar
    for i, x in enumerate((-3.4, -3.2, -0.4)):
        Building.bottle(b.floor, x, -0.95, 1.1, "glass_amber" if i else "glass_green")
    for x in (-2.0, -1.7):
        b.floor.cylinder((x, -0.9, 1.1), 0.045, 0.12, "furniture", segments=8)  # mugs
    b.shelf((-4.6, -3.7, 0.05), (-1.0, -3.3, 2.0), "+y", (0.55, 1.05, 1.5), _tavern_bottles)  # back shelf
    for i, (x, y) in enumerate(((-2.5, 1.8), (0.8, 2.2), (3.0, 0.5))):
        b.table(x, y, 1.2, 1.2)
        for dx, dy in ((-0.9, 0.0), (0.9, 0.0), (0.0, 0.9)):
            b.stool(x + dx, y + dy)
        b.floor.cylinder((x + 0.2, y - 0.1, 0.79), 0.045, 0.12, "furniture", segments=8)  # mug
        b.floor.cylinder((x - 0.25, y + 0.2, 0.79), 0.03, 0.08, "bed_sheet", segments=6)  # candle
        b.floor.sphere((x - 0.25, y + 0.2, 0.885), 0.012, "lamp_glow", scale=(1.0, 1.0, 1.6))
        b.spot(f"table_{i}", (x, y - 0.9, 0.05))
    b.half_wall((1.5, -1.6, 0.05), (4.6, -1.4, 1.6))
    b.bed(3.6, -2.8, along_y=False, head=1, blanket="fabric")
    b.rug(-3.6, 0.6, -1.4, 3.0)
    for c in (-3.0, 3.0):
        b.flower_box("north", c, 1.5, ("fruit_red", "leaves_ipe", "fruit_red", "flower_white"))
    b.trade_sign("north", -1.25, "mug", "barrado_blue")
    b.wall_lantern("south", 4.0)
    # The two torch posts by the door are torch_post props placed by build_main_world.gd.
    b.spot("bar", (-1.8, -1.8, 0.05))
    b.spot("bed", (3.6, -2.8, 0.45), -90.0)  # crosswise bed: head to the east wall
    b.spot("lamp", (0.0, 4.6, 0.05), 180.0)


# --- fisherman's tent (Joselino, GDD §6.12) ---------------------------------------------
# An A-frame canvas tent, its open front (north) towards the lake. The canvas is the
# "roof" (hidden in 3rd person when the Saci is inside); poles are north/south walls,
# flaps, ropes and pegs east/west walls. Stage 53: collides as the plain Stage 32 shapes
# (`_tent_collision`); what is drawn is the detailed tent and camp.
TENT_W, TENT_D, TENT_H = 2.6, 3.2, 2.0
# Rod rack beside the entrance: two forked posts and the rod resting across them (z).
TENT_RACK = (1.9, 1.0, 1.0)
# Fish-drying line west of the tent: x of its two forked sticks, their |y| and top height.
TENT_DRYING = (-TENT_W / 2.0 - 0.95, 0.9, 1.22)
CANVAS_BOTTOM = 0.06
CANVAS_THICK = 0.012


def _tent_collision(b: Building) -> None:
    """The Stage 32 tent as plain shapes, only in the colliders: canvas planes (roof_col),
    poles, flaps, ropes, pegs, ground sheet, bedroll, crate, fire ring and rack posts."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    c = b.col
    verts = [(-hw, -hd, CANVAS_BOTTOM), (-hw, hd, CANVAS_BOTTOM), (0.0, -hd, TENT_H), (0.0, hd, TENT_H),
             (hw, -hd, CANVAS_BOTTOM), (hw, hd, CANVAS_BOTTOM)]
    b.roof_col.polyhedron(verts, [(0, 1, 3, 2), (4, 2, 3, 5), (0, 2, 4)], "canvas")
    b.roof_col.polyhedron(verts, [(0, 2, 3, 1), (4, 5, 3, 2), (0, 4, 2)], "canvas")
    for y in (-hd, hd):
        c.limb((0.0, y, 0.0), (0.0, y, TENT_H + 0.1), 0.035, "furniture")
    c.limb((0.0, -hd - 0.05, TENT_H), (0.0, hd + 0.05, TENT_H), 0.03, "furniture")
    for sx in (-1, 1):
        flap = [(sx * 0.15, hd, TENT_H - 0.1), (sx * hw * 0.85, hd + 0.05, 0.1),
                (sx * hw * 0.55, hd + 0.35, 0.1)]
        c.polyhedron(flap, [(0, 1, 2)], "canvas")
        c.polyhedron(flap, [(0, 2, 1)], "canvas")
        for y in (-hd + 0.3, hd - 0.3):
            peg = (sx * (hw + 0.7), y, 0.0)
            c.limb((sx * hw * 0.5, y, TENT_H * 0.55), peg, 0.008, "fishing_line", segments=4)
            c.cylinder(peg, 0.025, 0.12, "furniture", segments=6)
    for y in (-hd, hd):
        c.limb((0.0, y, TENT_H + 0.05), (0.0, y + (0.9 if y > 0 else -0.9), 0.0), 0.008,
               "fishing_line", segments=4)
    c.box_minmax((-hw + 0.1, -hd, -0.05), (hw - 0.1, hd, 0.04), "fabric")
    c.box((-0.45, -0.5, 0.1), (0.8, 1.9, 0.14), "bed_sheet")
    c.cylinder((-0.45, -1.35, 0.06), 0.12, 0.8, "fabric", segments=8, axis="x")
    c.cylinder((-0.85, -1.35, 0.18), 0.12, 0.8, "fabric", segments=8, axis="x")
    c.box((0.75, -1.0, 0.2), (0.5, 0.45, 0.4), "furniture")
    for i in range(9):
        a = 2.0 * math.pi * i / 9
        c.sphere((-0.3 + 0.45 * math.cos(a), hd + 1.6 + 0.45 * math.sin(a), 0.06), 0.1, "stone",
                 scale=(1.2, 1.0, 0.7))
    for a in (0.4, 2.2):
        c.limb((-0.3 - 0.3 * math.cos(a), hd + 1.6 - 0.3 * math.sin(a), 0.08),
               (-0.3 + 0.3 * math.cos(a), hd + 1.6 + 0.3 * math.sin(a), 0.08), 0.04, "bark")
    rx, ry, rz = TENT_RACK
    for dy in (-0.7, 0.7):
        c.cylinder((rx, ry + dy, 0.0), 0.035, rz, "furniture", segments=6)
        for sx in (-1, 1):
            c.limb((rx, ry + dy, rz - 0.05), (rx + sx * 0.08, ry + dy, rz + 0.1), 0.015, "furniture")
    # Fish-drying line: its forked sticks, and one thin box for the line and the hanging
    # fish so the Saci can't slip between the sticks.
    dx, dy_end, dz = TENT_DRYING
    for y in (-dy_end, dy_end):
        c.cylinder((dx, y, 0.0), 0.035, dz, "furniture", segments=6)
        for sy in (-1, 1):
            c.limb((dx, y, dz - 0.06), (dx, y + sy * 0.05, dz + 0.08), 0.015, "furniture")
    c.box_minmax((dx - 0.06, -dy_end, 0.75), (dx + 0.06, dy_end, dz + 0.03), "fishing_line")


def _canvas_point(sx: int, u: float, v: float) -> Vector:
    """Point on side `sx` of the canvas: `u` 0..1 from back to front, `v` 0..1 from the
    bottom hem to the ridge. The cloth sags inwards between the ridge and the hem, more
    away from the end poles, with small wrinkles."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    flat = Vector((sx * hw * (1.0 - v), -hd + TENT_D * u, CANVAS_BOTTOM + (TENT_H - CANVAS_BOTTOM) * v))
    outward = Vector((sx * (TENT_H - CANVAS_BOTTOM), 0.0, hw)).normalized()
    sag = 0.055 * math.sin(math.pi * v) * (0.55 + 0.45 * math.sin(math.pi * u))
    wrinkle = 0.008 * noise.noise(Vector((u * 6.0, v * 5.0, 2.0 + sx)))
    return flat - outward * (sag - wrinkle)


def _closed_sheet(m: MeshBuilder, verts: list, faces: list, offset: list, mat: str | list[str]) -> None:
    """Gives a surface CANVAS_THICK of thickness (offset along `offset` per vertex) and
    closes its border, so it shows the same from both sides."""
    n = len(verts)
    inner = [Vector(p) - Vector(o) * CANVAS_THICK for p, o in zip(verts, offset)]
    edges: dict[tuple[int, int], int] = {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            key = (min(a, b), max(a, b))
            edges[key] = edges.get(key, 0) + 1
    all_faces = list(faces) + [tuple(reversed([i + n for i in f])) for f in faces]
    rim = [(a, b, b + n, a + n) for (a, b), count in edges.items() if count == 1]
    mats = mat if isinstance(mat, str) else list(mat) + list(mat) + [mat[0]] * len(rim)
    m.polyhedron(list(verts) + inner, all_faces + rim, mats)


def _tent_canvas(b: Building) -> None:
    """Sagging side panels with a darker hem, a seam halfway up and patches; a back panel
    sagging a little between the pole and its edges."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    nu, nv = 8, 5
    for sx in (-1, 1):
        verts = [_canvas_point(sx, i / nu, j / nv) for j in range(nv + 1) for i in range(nu + 1)]
        faces = [(j * (nu + 1) + i, j * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i)
                 for j in range(nv) for i in range(nu)]
        out = [Vector((sx * (TENT_H - CANVAS_BOTTOM), 0.0, hw)).normalized()] * len(verts)
        _closed_sheet(b.roof, verts, faces, out, "canvas")
        outward = out[0]
        for v, width in ((0.0, 0.07), (0.5, 0.035)):  # hem and seam strips
            row = [_canvas_point(sx, i / nu, v + width / 2.0 / TENT_H) + outward * 0.006 for i in range(nu + 1)]
            for p, q in zip(row, row[1:]):
                b.roof.beam(p, q, width, 0.008, "canvas_dark", up=tuple(outward))
        for (u0, u1, v0, v1) in ((0.2, 0.34, 0.62, 0.8), (0.7, 0.8, 0.18, 0.3)):
            if (sx > 0) == (u0 > 0.5):
                corners = [_canvas_point(sx, u, v) + outward * 0.005 for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
                _closed_sheet(b.roof, corners, [(0, 1, 2, 3)], [outward] * 4, "canvas_dark")
        # Leather tab where each guy rope pulls on the canvas.
        for y in (-hd + 0.3, hd - 0.3):
            p = _canvas_point(sx, (y + hd) / TENT_D, 0.5) + outward * 0.01
            b.roof.beam(p - Vector((0.0, 0.05, 0.0)), p + Vector((0.0, 0.05, 0.0)), 0.08, 0.01, "leather",
                        up=tuple(outward))
    # Back panel: a triangle in rows, sagging inwards (+y), laced up the middle.
    rows = 4
    verts, index = [], {}
    for r in range(rows + 1):
        count = rows - r
        z = CANVAS_BOTTOM + (TENT_H - CANVAS_BOTTOM) * r / rows
        half = hw * (1.0 - r / rows)
        for k in range(count + 1):
            x = -half + 2.0 * half * k / count if count else 0.0
            edge = r == 0 or k == 0 or k == count
            sag = 0.0 if edge else 0.02
            index[(r, k)] = len(verts)
            verts.append(Vector((x, -hd + sag, z)))
    faces = []
    for r in range(rows):
        count = rows - r
        for k in range(count):
            faces.append((index[(r, k)], index[(r, k + 1)], index[(r + 1, k)]))
            if k < count - 1:
                faces.append((index[(r, k + 1)], index[(r + 1, k + 1)], index[(r + 1, k)]))
    _closed_sheet(b.roof, verts, faces, [Vector((0.0, -1.0, 0.0))] * len(verts), "canvas")
    patch = [Vector((x, -hd - 0.005, z)) for x, z in ((-0.75, 0.35), (-0.45, 0.35), (-0.45, 0.6), (-0.75, 0.6))]
    _closed_sheet(b.roof, patch, [(0, 1, 2, 3)], [Vector((0.0, -1.0, 0.0))] * 4, "canvas_dark")


def _tent_frame(b: Building) -> None:
    """Hewn poles lashed at the top (the ridge pole and lashings with the canvas, the
    uprights with the north/south walls), door flaps rolled up and tied back, guy ropes
    to pegs."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    for y in (-hd, hd):
        b.walls_ns.branch([(0.0, y, 0.0), (0.01, y, TENT_H * 0.5), (0.0, y, TENT_H + 0.12)], [0.04, 0.035, 0.03],
                          "furniture", segments=8, wobble=0.08)
        b.walls_ns.cylinder((0.0, y, -0.02), 0.06, 0.06, "stone", segments=7)  # footing stone
        _cord_ring(b.roof, (0.0, y, TENT_H - 0.03), (0.0, 0.0, 1.0), 0.045)
        _cord_ring(b.roof, (0.0, y, TENT_H + 0.01), (0.0, 0.0, 1.0), 0.045)
    # The ridge pole hides with the canvas: inside in 3rd person it would cross the view.
    b.roof.branch([(0.0, -hd - 0.12, TENT_H + 0.02), (0.0, 0.0, TENT_H + 0.03), (0.0, hd + 0.12, TENT_H + 0.02)],
                  [0.03, 0.033, 0.03], "furniture", segments=8, wobble=0.06)
    for sx in (-1, 1):
        # Door flap rolled up and tied back along the front edge of the side panel.
        top = Vector((sx * 0.08, hd + 0.04, TENT_H - 0.06))
        bottom = Vector((sx * hw * 0.92, hd + 0.08, 0.08))
        outward = Vector((sx * (TENT_H - CANVAS_BOTTOM), 0.0, hw)).normalized()
        points, radii = [], []
        for i in range(7):
            t = i / 6
            points.append(top.lerp(bottom, t) + outward * (0.03 + 0.05 * t))
            radii.append(0.02 + 0.05 * t ** 0.8)
        b.walls_ew.branch(points, radii, "canvas", segments=9, wobble=0.3, seed=sx)
        tie = top.lerp(bottom, 0.5) + outward * 0.055
        _cord_ring(b.walls_ew, tie, bottom - top, 0.05)
        # Guy ropes from leather tabs to pegs, sagging a little.
        for y in (-hd + 0.3, hd - 0.3):
            start = _canvas_point(sx, (y + hd) / TENT_D, 0.5) + outward * 0.01
            peg = Vector((sx * (hw + 0.7), y, 0.12))
            rope = [start.lerp(peg, t) - Vector((0.0, 0.0, 0.04 * math.sin(math.pi * t))) for t in (0, 0.25, 0.5, 0.75, 1)]
            b.walls_ew.branch(rope, [0.007] * len(rope), "sack", segments=4)
            _tent_peg(b.walls_ew, peg.x, y, sx)
    for y, ty in ((-hd, -hd - 0.9), (hd, hd + 0.9)):
        start = Vector((0.0, y + (0.04 if y > 0 else -0.04), TENT_H + 0.06))
        peg = Vector((0.0, ty, 0.12))
        rope = [start.lerp(peg, t) - Vector((0.0, 0.0, 0.04 * math.sin(math.pi * t))) for t in (0, 0.25, 0.5, 0.75, 1)]
        b.walls_ew.branch(rope, [0.007] * len(rope), "sack", segments=4)
        _tent_peg(b.walls_ew, 0.0, ty, 1)


def _tent_peg(m: MeshBuilder, x: float, y: float, lean: int) -> None:
    """Whittled peg driven in at a slant, with a notched head for the rope."""
    m.limb((x - lean * 0.01, y, -0.08), (x + lean * 0.03, y, 0.15), 0.022, "furniture", radius_end=0.026, segments=6)
    m.beam((x + lean * 0.02, y, 0.12), (x + lean * 0.08, y, 0.135), 0.035, 0.03, "furniture")


def _tent_inside(b: Building) -> None:
    """Woven mat, bedroll with a blanket and a straw pillow, a plank crate with a coiled
    rope on it, a net with floats and a lantern hanging from the ridge pole."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    f = b.floor
    f.box_minmax((-hw + 0.1, -hd, -0.05), (hw - 0.1, hd, 0.03), "straw")
    for k in range(25):  # binding cords of the woven straw mat
        y = -hd + 0.1 + k * (TENT_D - 0.2) / 24
        f.box_minmax((-hw + 0.1, y - 0.012, 0.03), (hw - 0.1, y + 0.012, 0.036), "sack")
    for sx in (-1, 1):
        f.box_minmax((sx * (hw - 0.1) - 0.025, -hd, 0.0), (sx * (hw - 0.1) + 0.025, hd, 0.04), "leather")
    # Bedroll (head at the back).
    _rock_slab(f, (-0.45, -0.5), (0.37, 0.92), 0.03, 0.15, "fabric_cream", 3.0, jitter=0.01, bevel=0.04)
    _rock_slab(f, (-0.45, -0.07), (0.4, 0.5), 0.03, 0.175, "blanket_blue", 4.0, jitter=0.02, bevel=0.05)
    f.branch([(-0.84, -0.6, 0.15), (-0.45, -0.62, 0.165), (-0.06, -0.6, 0.15)], [0.035, 0.04, 0.035],
             "blanket_blue", segments=8, wobble=0.1)  # folded-back edge
    f.branch([(-0.8, -1.3, 0.16), (-0.62, -1.31, 0.18), (-0.45, -1.3, 0.185), (-0.28, -1.31, 0.18),
              (-0.1, -1.3, 0.16)], [0.06, 0.085, 0.09, 0.085, 0.06], "sack", segments=9, wobble=0.12)
    # Gear crate, rope and net.
    _plank_crate(f, 0.75, -1.0, 0.03, 0.5, 0.45, 0.4)
    _coil(f, (0.75, -1.0, 0.43), 0.15, 3.0)
    f.blob((0.85, -0.42, 0.08), 1.0, "sack", scale=(0.22, 0.17, 0.09), roughness=0.35, seed=5)
    for i in range(4):
        a = i * 1.7
        f.sphere((0.85 + 0.18 * math.cos(a), -0.42 + 0.14 * math.sin(a), 0.12), 0.03, "bark",
                 scale=(1.0, 1.0, 0.7))  # cork floats
    # Lantern hanging from the ridge.
    lx, ly, lz = 0.0, -0.6, 1.45
    b.roof.limb((lx, ly, TENT_H - 0.02), (lx, ly, lz + 0.22), 0.004, "iron_strap", segments=4)
    f.box((lx, ly, lz + 0.2), (0.12, 0.12, 0.02), "iron_strap")
    f.box((lx, ly, lz), (0.13, 0.13, 0.02), "iron_strap")
    f.box((lx, ly, lz + 0.1), (0.08, 0.08, 0.16), "lamp_glow")
    for px in (-1, 1):
        for py in (-1, 1):
            f.box((lx + px * 0.055, ly + py * 0.055, lz + 0.1), (0.012, 0.012, 0.2), "iron_strap")


def _tent_camp(b: Building) -> None:
    """Outside: the hearth with a pot beside it, a log seat, the forked rod rack and a
    line of fish drying on two forked sticks, all clear of the idle, bucket and fire spots."""
    hw, hd = TENT_W / 2.0, TENT_D / 2.0
    f = b.floor
    fx, fy = -0.3, hd + 1.6
    _fire_pit(f, fx, fy, 0.0, 0.45, 7, stones=9)
    _lathe(f, (fx - 0.62, fy + 0.35, 0.0), [(0.1, 0.0), (0.14, 0.04), (0.15, 0.12), (0.14, 0.18), (0.15, 0.19),
                                           (0.13, 0.19)], "iron_strap")  # pot
    f.branch([(fx - 0.76, fy + 0.35, 0.19), (fx - 0.62, fy + 0.35, 0.29), (fx - 0.48, fy + 0.35, 0.19)],
             [0.006] * 3, "iron_strap", segments=4)  # handle
    f.branch([(fx - 1.0, fy - 0.5, 0.14), (fx - 1.03, fy, 0.15), (fx - 1.0, fy + 0.5, 0.14)], [0.15, 0.16, 0.15],
             "bark", segments=9, wobble=0.1, seed=2)  # log seat
    for y in (fy - 0.5, fy + 0.5):
        f.cylinder((fx - 1.0, y - (0.003 if y < fy else -0.003), 0.14), 0.13, 0.008, "firewood", segments=9,
                   axis="y")
    # Rod rack: forked posts, lashed at the fork.
    rx, ry, rz = TENT_RACK
    for k, dy in enumerate((-0.7, 0.7)):
        base = Vector((rx, ry + dy, -0.05))
        fork = Vector((rx + 0.01, ry + dy, rz - 0.06))
        f.branch([base, base.lerp(fork, 0.5) + Vector((0.015, 0.0, 0.0)), fork], [0.04, 0.035, 0.03], "bark",
                 segments=7, wobble=0.12, seed=10 + k)
        for sx in (-1, 1):
            f.branch([fork, fork + Vector((sx * 0.05, 0.0, 0.1)), fork + Vector((sx * 0.08, 0.0, 0.17))],
                     [0.02, 0.016, 0.012], "bark", segments=5)
        _cord_ring(f, fork + Vector((0.0, 0.0, -0.03)), (0.0, 0.0, 1.0), 0.035)
    # Fish drying on a line between two forked sticks, beside the tent.
    dx, dy_end, dz = TENT_DRYING
    ends = [Vector((dx, -dy_end, dz)), Vector((dx, dy_end, dz))]
    for k, end in enumerate(ends):
        f.branch([Vector((end.x, end.y, -0.05)), end], [0.03, 0.022], "bark", segments=6, wobble=0.1, seed=20 + k)
        for sy in (-1, 1):
            f.limb(end - Vector((0.0, 0.0, 0.06)), end + Vector((0.0, sy * 0.05, 0.08)), 0.012, "bark", segments=5)
    line = [ends[0].lerp(ends[1], t) - Vector((0.0, 0.0, 0.06 * math.sin(math.pi * t) - 0.02)) for t in
            (i / 6 for i in range(7))]
    f.branch(line, [0.005] * len(line), "sack", segments=4)
    for k, t in enumerate((0.3, 0.5, 0.7)):
        p = ends[0].lerp(ends[1], t) - Vector((0.0, 0.0, 0.06 * math.sin(math.pi * t) - 0.02))
        f.limb(p, p - Vector((0.0, 0.0, 0.08)), 0.003, "fishing_line", segments=4)
        body = p - Vector((0.0, 0.0, 0.2))
        f.blob(body, 1.0, "fish", scale=(0.022, 0.05, 0.13), roughness=0.05, seed=30 + k)
        tail = body - Vector((0.0, 0.0, 0.13))
        f.polyhedron([tail + Vector((0.0, 0.0, 0.03)), tail + Vector((0.0, -0.05, -0.05)),
                      tail + Vector((0.0, 0.05, -0.05))], [(0, 1, 2)], "fish")
    _pebbles(f, -1.4, -hd - 0.4, 0.0, 0.6, 6, 12)


def build_fisher_tent(b: Building) -> None:
    hd = TENT_D / 2.0
    b.proxy_walls = True
    b.footprint = (TENT_W + 1.0, TENT_D + 2.4)
    b.wall_height = TENT_H
    _tent_collision(b)
    _tent_canvas(b)
    _tent_frame(b)
    _tent_inside(b)
    _tent_camp(b)
    rx, ry, rz = TENT_RACK
    b.interior = {"center": to_godot((0.0, 0.0, TENT_H / 2.0)),
                  "size": size_to_godot((TENT_W - 0.4, TENT_D, TENT_H))}
    b.mark_open_side("north", (0.0, hd), 1.4, 1.6)
    b.spot("bed", (-0.45, -0.5, 0.2), 180.0)  # head at the back (pillow roll)
    b.spot("rack", (rx, ry, rz + 0.02), 90.0)
    b.spot("idle", (0.4, hd + 1.0, 0.05))
    b.spot("bucket", (1.15, hd + 0.4, 0.05))
    b.spot("fire", (-0.3, hd + 1.6, 0.05))


BUILDINGS = {
    "cave": build_cave,
    "lumberjack_house": build_lumberjack_house,
    "bakery": build_bakery,
    "fruit_stand": build_fruit_stand,
    "guard_post": build_guard_post,
    "smithy": build_smithy,
    "healer_house": build_healer_house,
    "farm": build_farm,
    "tavern": build_tavern,
    "fisher_tent": build_fisher_tent,
}


def main() -> None:
    metadata = {}
    for name, build in BUILDINGS.items():
        common.reset_scene()
        building = Building(name)
        build(building)
        metadata[name] = building.finish()
    common.write_json(OUTPUT_DIR / "buildings.json", metadata)


main()
