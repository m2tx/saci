"""Generates the 10 whitebox buildings of the test map (GDD §6, §8.3).

Usage: blender --background --factory-startup --python blender_scripts/generate_buildings.py

Every building is exported to assets/models/buildings/<name>.glb with:
    <name>_roof            roof / cave top (hidden in 3rd person when inside)
    <name>_walls_ns        north/south walls (always visible)
    <name>_walls_ew        east/west walls (hidden in 3rd person when inside)
    <name>_floor_interior  floor, fixed furniture, outdoor fixtures (always visible)
    <name>_col             StaticBody3D for walls + floor + furniture (from `-colonly`)
    <name>_roof_col        StaticBody3D for the roof (from `-colonly`)
    <name>_door_<i>        Node3D at the bottom centre of each door opening, facing outwards
    <name>_window_<i>      Node3D at the centre of each window opening, facing outwards
    <name>_entrance_<i>    Node3D for doorless openings (cave mouth, workshop front)
    <name>_spot_<label>    Node3D for routine / gameplay anchors (bed, oven, drop zone...)

Door and window openings are left empty: interactive door/window scenes are
added in Godot. A metadata file assets/models/buildings/buildings.json lists
footprints, interior bounds and openings in Godot coordinates (Y up, front -Z).
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common  # noqa: E402
from common import (DOOR_BOTTOM, DOOR_TOP, WINDOW_BOTTOM, WINDOW_TOP,  # noqa: E402
                    MeshBuilder)

OUTPUT_DIR = common.MODELS_DIR / "buildings"
WALL_YAW = {"north": 0.0, "south": 180.0, "east": -90.0, "west": 90.0}
# Which way each wall's outer face points, along the wall's fixed axis.
WALL_OUTWARD = {"north": 1.0, "south": -1.0, "east": 1.0, "west": -1.0}

# Exterior details per building (Stage 11). `trim`: door/window frames (None: no frames);
# `barrado`: painted lower band of plaster walls; `corners`: trim posts at the corners;
# `base`: plinth along the bottom of the walls.
BUILDING_STYLE: dict[str, dict] = {
    "firewood_depot": {"trim": None, "barrado": None, "corners": False, "base": "wall_base"},
    "lumberjack_house": {"trim": "fence", "barrado": None, "corners": False, "base": "wall_base"},
    "bakery": {"trim": "trim_white", "barrado": "barrado_red", "corners": True, "base": "wall_base"},
    "fruit_stand": {"trim": "trim_white", "barrado": None, "corners": False, "base": "wall_base"},
    "guard_post": {"trim": "trim_red", "barrado": "barrado_red", "corners": True, "base": "wall_base"},
    "smithy": {"trim": "fence", "barrado": None, "corners": False, "base": "wall_base"},
    "healer_house": {"trim": "trim_green", "barrado": "barrado_green", "corners": True,
                     "base": "wall_base"},
    "farm": {"trim": "trim_blue", "barrado": None, "corners": False, "base": "wall_base"},
    "tavern": {"trim": "trim_blue", "barrado": "barrado_blue", "corners": True, "base": "wall_base"},
}
PLINTH_TOP, PLINTH_OUT = 0.4, 0.03
BARRADO_TOP, BARRADO_OUT = 1.0, 0.015
FRAME_WIDTH, FRAME_OUT = 0.1, 0.04
CORNER_SIZE = 0.24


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
        self.style = BUILDING_STYLE.get(name, {})

    # --- structure -------------------------------------------------------

    def shell(self, w: float, d: float, h: float, *, cx: float = 0.0, cy: float = 0.0,
              t: float = 0.2, wall_mat: str = "wall_plaster", floor_mat: str = "floor_wood",
              north=(), south=(), east=(), west=(), skip: tuple[str, ...] = ()) -> None:
        """Four walls with openings, plus a floor slab. Opening centres are
        relative to the shell centre along the wall."""
        hw, hd = w / 2.0, d / 2.0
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
        if self.style.get("corners") and self.style.get("trim"):
            for sx in (-1, 1):
                for sy in (-1, 1):
                    if ("east" if sx > 0 else "west") in skip or ("north" if sy > 0 else "south") in skip:
                        continue
                    centre = (cx + sx * (hw - CORNER_SIZE / 2 + 0.02),
                              cy + sy * (hd - CORNER_SIZE / 2 + 0.02), h / 2.0)
                    self.walls_ns.box(centre, (CORNER_SIZE, CORNER_SIZE, h), self.style["trim"])
        self.floor.box_minmax((cx - hw, cy - hd, -0.2), (cx + hw, cy + hd, 0.05), floor_mat)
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
                if z0 < 1e-3:
                    self._wall_bands(builder, side, axis, face, p, q, a0, a1, t, z1)
        trim = self.style.get("trim")
        if trim:
            for kind, c, width, bottom, top in openings:
                if kind != "entrance":
                    self._frame(builder, side, axis, face, c, width, bottom, top, a0, a1, h, trim)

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
                   cx: float = 0.0, cy: float = 0.0, overhang: float = 0.3) -> None:
        """Closed prism roof with the ridge along X; its base doubles as ceiling."""
        x0, x1 = cx - w / 2 - overhang, cx + w / 2 + overhang
        y0, y1 = cy - d / 2 - overhang, cy + d / 2 + overhang
        verts = [(x0, y0, h), (x1, y0, h), (x1, y1, h), (x0, y1, h),
                 (x0, cy, h + rise), (x1, cy, h + rise)]
        faces = [(0, 3, 2, 1), (0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5)]
        self.roof.polyhedron(verts, faces, mat)

    def mark_open_side(self, side: str, center, width: float, top: float) -> None:
        """Records an `entrance` marker for a wall side left fully open (no wall mesh)."""
        axis = "x" if side in ("north", "south") else "y"
        along, fixed = (center[0], center[1]) if axis == "x" else (center[1], center[0])
        self._record_opening("entrance", side, axis, fixed, along, width, 0.0, top)

    def flat_roof(self, lo, hi, mat: str) -> None:
        self.roof.box_minmax(lo, hi, mat)

    def spot(self, label: str, location, yaw: float = 0.0) -> None:
        self.spots[label] = (location, yaw)

    # --- furniture helpers --------------------------------------------------

    def bed(self, x: float, y: float, along_y: bool = True) -> None:
        sx, sy = (1.0, 2.0) if along_y else (2.0, 1.0)
        self.floor.box((x, y, 0.25), (sx, sy, 0.4), "furniture")
        self.floor.box((x, y, 0.5), (sx * 0.9, sy * 0.95, 0.12), "bed_sheet")

    def table(self, x: float, y: float, sx: float = 1.2, sy: float = 0.8) -> None:
        self.floor.box((x, y, 0.75), (sx, sy, 0.08), "furniture")
        for dx in (-1, 1):
            for dy in (-1, 1):
                self.floor.box((x + dx * (sx / 2 - 0.06), y + dy * (sy / 2 - 0.06), 0.36),
                               (0.08, 0.08, 0.72), "furniture")

    def stool(self, x: float, y: float) -> None:
        self.floor.cylinder((x, y, 0.0), 0.18, 0.45, "furniture", segments=8)

    def half_wall(self, lo, hi, mat: str = "wall_wood") -> None:
        self.floor.box_minmax(lo, hi, mat)

    def lamp_post(self, x: float, y: float) -> None:
        self.floor.cylinder((x, y, 0.0), 0.06, 2.2, "metal", segments=6)
        self.floor.box((x, y, 2.35), (0.25, 0.25, 0.3), "lamp_glow")

    # --- export -------------------------------------------------------------

    def finish(self) -> dict:
        n = self.name
        objects = {}
        for suffix, builder in (("roof", self.roof), ("walls_ns", self.walls_ns),
                                ("walls_ew", self.walls_ew), ("floor_interior", self.floor)):
            assert not builder.is_empty(), f"{n}: {suffix} is empty"
            objects[suffix] = builder.to_object(f"{n}_{suffix}")
        common.merged_collision(f"{n}_col", [objects["walls_ns"], objects["walls_ew"],
                                             objects["floor_interior"]])
        common.merged_collision(f"{n}_roof_col", [objects["roof"]])
        for label, (location, yaw) in self.spots.items():
            common.add_empty(f"{n}_spot_{label}", location, yaw)
        common.export_glb(OUTPUT_DIR / f"{n}.glb")
        return {
            "scene": f"res://assets/models/buildings/{n}.glb",
            "footprint": [self.footprint[0], self.footprint[1]],
            "wall_height": self.wall_height,
            "interior": self.interior,
            "openings": self.openings,
            "spots": sorted(f"{n}_spot_{label}" for label in self.spots),
        }


# --- building definitions (front = north = Blender +Y) -------------------------


def build_cave(b: Building) -> None:
    w, d, h = 10.0, 8.0, 3.2
    b.footprint = (w, d)
    b.shell(w, d, h, t=0.8, wall_mat="stone", floor_mat="floor_stone",
            north=[entrance(0.0, 1.4, 2.2)])
    b.flat_roof((-w / 2 - 0.3, -d / 2 - 0.3, h), (w / 2 + 0.3, d / 2 + 0.3, h + 0.8), "rock_dark")
    for x, y, r in ((-3.0, -2.0, 1.8), (2.5, -1.5, 2.0), (0.0, 1.5, 1.5), (3.5, 2.5, 1.2)):
        b.roof.sphere((x, y, h + 0.8), r, "rock_dark", scale=(1.0, 1.0, 0.5))
    for x, y, r in ((-5.6, 3.6, 1.0), (5.4, 3.8, 1.1), (-5.5, -3.0, 1.3), (5.6, -2.5, 1.2)):
        b.roof.sphere((x, y, 0.6), r, "stone", scale=(1.0, 1.0, 1.2))
    # Stash platform where the stolen items are dropped.
    b.floor.box_minmax((-2.5, -3.5, 0.05), (2.5, -2.2, 0.35), "stone")
    b.floor.box_minmax((-4.5, -3.0, 0.05), (-3.6, 1.5, 1.0), "rock_dark")  # ledge
    b.floor.box((3.0, -1.5, 0.15), (1.4, 2.2, 0.2), "straw")  # Saci's rest
    for i in range(6):
        a = i * math.tau / 6
        b.floor.sphere((0.6 * math.cos(a), 0.2 + 0.6 * math.sin(a), 0.1), 0.15, "stone")
    b.floor.box((0.0, 0.2, 0.12), (0.5, 0.15, 0.12), "firewood")
    b.spot("drop_zone", (0.0, -2.85, 0.35))
    b.spot("rest", (3.0, -1.5, 0.25))
    b.spot("fire", (0.0, 0.2, 0.05))
    b.spot("lookout", (0.0, 2.8, 0.05))


def build_firewood_depot(b: Building) -> None:
    w, d, h = 6.0, 4.0, 2.6
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="wall_wood", floor_mat="floor_wood", skip=("north",))
    b.mark_open_side("north", (0.0, d / 2), w, h)
    b.flat_roof((-w / 2 - 0.3, -d / 2 - 0.3, h), (w / 2 + 0.3, d / 2 + 0.5, h + 0.15), "roof_thatch")
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        b.floor.box((x, d / 2 - 0.1, h / 2), (0.2, 0.2, h), "wall_wood")
    for i, x in enumerate((-1.8, 0.0, 1.8)):
        b.spot(f"pile_{i}", (x, -0.6, 0.05))
    b.spot("check", (0.0, 2.8, 0.05), 180.0)


def build_lumberjack_house(b: Building) -> None:
    w, d, h = 6.0, 5.0, 2.8
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="wall_log", floor_mat="floor_wood",
            north=[door(-1.2), window(1.3)], east=[window(0.0)], south=[window(0.5)])
    b.gable_roof(w, d, h, 1.4, "roof_thatch")
    b.bed(-2.2, -1.3)
    b.table(1.0, -1.2)
    b.floor.box((1.0, -0.5, 0.25), (1.2, 0.3, 0.5), "furniture")  # bench
    b.floor.box((2.55, 1.2, 0.45), (0.5, 1.4, 0.9), "furniture")  # axe workbench
    b.floor.box((2.75, 1.2, 1.5), (0.1, 1.2, 0.1), "metal")  # wall rack
    b.floor.cylinder((3.9, 2.9, 0.0), 0.35, 0.5, "bark")  # chopping block outside
    b.spot("bed", (-2.2, -1.3, 0.45))
    b.spot("axe_rack", (2.55, 1.2, 0.9), -90.0)
    b.spot("table", (1.0, -0.5, 0.05))
    b.spot("chopping_block", (3.9, 3.4, 0.05), 180.0)


def build_bakery(b: Building) -> None:
    w, d, h = 9.0, 7.0, 3.0
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_ochre", floor_mat="floor_stone",
            north=[door(-2.5), window(0.5, 1.4), window(2.8, 1.4)],
            east=[door(-1.5), window(1.5)], west=[window(0.0)], south=[window(0.0)])
    b.gable_roof(w, d, h, 1.6, "roof_tile")
    b.roof.box((2.8, -2.3, h + 1.2), (0.6, 0.6, 2.6), "brick")  # oven chimney
    b.half_wall((-4.3, -0.1, 0.05), (2.0, 0.1, 1.2))
    b.floor.box_minmax((-1.0, 1.4, 0.05), (3.0, 1.9, 1.0), "furniture")  # counter
    for x in (-0.5, 0.5, 1.5, 2.5):
        b.floor.sphere((x, 1.65, 1.08), 0.15, "bread", scale=(1.4, 0.8, 0.6))
    b.floor.box_minmax((-4.3, 0.6, 0.05), (-3.8, 3.0, 1.8), "furniture")  # bread shelf
    b.floor.box((2.8, -2.3, 0.8), (2.0, 1.8, 1.6), "brick")  # wood-fired oven
    b.floor.box((2.8, -1.35, 0.6), (0.7, 0.1, 0.5), "iron_hot")
    b.table(-1.0, -1.8, 1.8, 0.9)
    b.bed(-3.6, -2.3)
    b.bed(-3.3, -0.65, along_y=False)  # helper's (Bia) bed
    b.spot("counter", (1.0, 1.1, 0.05), 180.0)
    b.spot("oven", (2.8, -1.0, 0.05), 180.0)
    b.spot("work_table", (-1.0, -1.1, 0.05), 180.0)
    b.spot("bed", (-3.6, -2.3, 0.45))
    b.spot("bed_helper", (-3.3, -0.65, 0.45))
    b.spot("firewood_drop", (3.9, -0.5, 0.05))


def build_fruit_stand(b: Building) -> None:
    w, d_room, h = 6.0, 4.0, 2.6
    b.footprint = (w, 8.0)
    b.shell(w, d_room, h, cy=-2.0, wall_mat="wall_wood_green", floor_mat="floor_wood",
            north=[door(-1.5)], west=[window(0.0)])
    b.gable_roof(w, d_room, h, 1.2, "roof_tile", cy=-2.0)
    # Open stall in front of the room: awning, posts, tables with fruit.
    b.roof.box_minmax((-3.2, 0.0, 2.4), (3.2, 4.3, 2.5), "fabric")
    b.floor.box_minmax((-3.0, 0.0, -0.2), (3.0, 4.0, 0.03), "floor_wood")
    for x in (-2.9, 2.9):
        b.floor.box((x, 3.9, 1.2), (0.15, 0.15, 2.4), "wall_wood")
    for x in (-1.5, 1.5):
        b.table(x, 3.0, 2.2, 0.9)
        for i, mat in enumerate(("fruit_orange", "fruit_green", "fruit_red")):
            cx = x - 0.7 + i * 0.7
            b.floor.box((cx, 3.0, 0.92), (0.6, 0.6, 0.25), "furniture")
            b.floor.sphere((cx, 3.0, 1.1), 0.25, mat, scale=(1.0, 1.0, 0.5))
    b.floor.box((0.0, 1.0, 0.3), (0.6, 0.4, 0.5), "furniture")  # stool / scale stand
    b.bed(2.2, -2.8)
    for x in (-2.4, -1.7):
        b.floor.box((x, -3.4, 0.25), (0.6, 0.6, 0.5), "furniture")  # stock crates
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
    b.floor.box((0.3, -0.8, 0.95), (0.18, 0.18, 0.3), "lamp_glow")  # lantern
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
    b.roof.box((-3.4, 1.6, h + 1.2), (0.7, 0.7, 2.8), "brick")  # forge chimney
    b.half_wall((-4.6, -0.6, 0.05), (1.0, -0.4, 1.4), "stone")
    b.floor.box((-3.4, 1.6, 0.45), (1.6, 1.2, 0.9), "brick")  # forge
    b.floor.box((-3.4, 1.6, 0.95), (1.0, 0.7, 0.1), "iron_hot")
    b.floor.cylinder((-1.2, 0.9, 0.0), 0.3, 0.5, "bark")  # anvil stump
    b.floor.box((-1.2, 0.9, 0.65), (0.7, 0.25, 0.3), "metal")  # anvil
    b.floor.box_minmax((4.2, 0.0, 0.05), (4.75, 3.2, 0.95), "furniture")  # workbench
    for i in range(3):
        b.floor.box((2.0, 2.6, 0.1 + i * 0.1), (1.2, 0.5, 0.08), "metal")  # bar stock
    b.bed(3.6, -2.2)
    b.table(1.5, -2.3, 1.0, 0.8)
    b.spot("anvil", (-1.2, 1.6, 0.05), 180.0)
    b.spot("forge", (-3.4, 0.6, 0.05))
    b.spot("workbench", (3.8, 1.6, 0.05), -90.0)
    b.spot("materials", (2.0, 2.0, 0.05))
    b.spot("bed", (3.6, -2.2, 0.45))


def build_healer_house(b: Building) -> None:
    w, d, h = 6.0, 6.0, 2.7
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_pink", floor_mat="floor_wood",
            north=[door(0.8), window(-1.4)], east=[window(0.5)], west=[window(-0.5)],
            south=[door(0.0, 0.9)])
    b.gable_roof(w, d, h, 1.4, "roof_thatch")
    b.floor.box_minmax((-2.8, -1.5, 0.05), (-2.4, 2.0, 1.8), "furniture")  # herb shelves
    for y in (-1.0, 0.0, 1.0):
        for z in (0.7, 1.3):
            b.floor.sphere((-2.55, y, z), 0.15, "herbs")
    b.floor.cylinder((0.0, -1.0, 0.0), 0.45, 0.7, "metal", segments=12)  # cauldron
    b.table(-0.8, 1.2, 1.2, 0.7)
    b.floor.cylinder((-0.6, 1.2, 0.79), 0.1, 0.2, "metal", segments=8)  # teapot
    b.bed(2.2, -1.8)
    for x in (-1.8, 0.0, 1.8):
        b.floor.box((x, -4.2, 0.15), (1.2, 0.8, 0.3), "floor_wood")
        b.floor.sphere((x, -4.2, 0.35), 0.35, "herbs", scale=(1.4, 0.8, 0.5))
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
    b.bed(-2.4, -1.8)
    b.table(0.5, -1.5)
    for i in range(3):
        b.floor.sphere((2.6, 1.8 - i * 0.6, 0.3), 0.3, "straw", scale=(1.0, 0.8, 1.0))  # sacks
    # Fenced yard to the east, with a gap facing the east door.
    x0, x1, y0, y1 = 3.6, 13.0, -4.0, 4.0
    for x in [x0 + i * 2.0 for i in range(int((x1 - x0) / 2.0) + 1)]:
        for y in (y0, y1):
            b.floor.box((x, y, 0.6), (0.12, 0.12, 1.2), "fence")
    for y in [y0 + i * 2.0 for i in range(int((y1 - y0) / 2.0) + 1)]:
        b.floor.box((x1, y, 0.6), (0.12, 0.12, 1.2), "fence")
    for z in (0.5, 1.0):
        for y in (y0, y1):
            b.floor.box_minmax((x0, y - 0.03, z - 0.04), (x1, y + 0.03, z + 0.04), "fence")
        b.floor.box_minmax((x1 - 0.03, y0, z - 0.04), (x1 + 0.03, y1, z + 0.04), "fence")
    b.floor.box((10.0, -3.0, 0.3), (2.0, 0.6, 0.5), "furniture")  # feed trough
    b.floor.box((7.0, 2.5, 0.5), (1.6, 1.0, 0.6), "furniture")  # cart bed
    for x in (6.4, 7.6):
        b.floor.cylinder((x, 3.05, 0.35), 0.35, 0.1, "furniture", axis="y")
    b.spot("bed", (-2.4, -1.8, 0.45))
    b.spot("sacks", (2.0, 1.2, 0.05), -90.0)
    b.spot("yard", (8.5, 0.0, 0.05))
    b.spot("cart", (7.0, 1.6, 0.05))


def build_tavern(b: Building) -> None:
    w, d, h = 10.0, 8.0, 3.2
    b.footprint = (w, d)
    b.shell(w, d, h, wall_mat="plaster_white", floor_mat="floor_wood",
            north=[door(0.0, 1.4), window(-3.0, 1.4), window(3.0, 1.4)],
            east=[window(1.0)], west=[window(-1.0)], south=[door(3.0)])
    b.gable_roof(w, d, h, 1.7, "roof_tile_dark")
    b.floor.box_minmax((-4.0, -1.2, 0.05), (0.5, -0.7, 1.1), "furniture")  # bar counter
    b.floor.box_minmax((-4.6, -3.7, 0.05), (-1.0, -3.3, 2.0), "furniture")  # back shelf
    for i, (x, y) in enumerate(((-2.5, 1.8), (0.8, 2.2), (3.0, 0.5))):
        b.table(x, y, 1.2, 1.2)
        for dx, dy in ((-0.9, 0.0), (0.9, 0.0), (0.0, 0.9)):
            b.stool(x + dx, y + dy)
        b.spot(f"table_{i}", (x, y - 0.9, 0.05))
    b.half_wall((1.5, -1.6, 0.05), (4.6, -1.4, 1.6))
    b.bed(3.6, -2.8, along_y=False)
    for x in (-2.0, 2.0):
        b.lamp_post(x, 4.6)
    b.spot("bar", (-1.8, -1.8, 0.05))
    b.spot("bed", (3.6, -2.8, 0.45))
    b.spot("lamp", (0.0, 4.6, 0.05), 180.0)


BUILDINGS = {
    "cave": build_cave,
    "firewood_depot": build_firewood_depot,
    "lumberjack_house": build_lumberjack_house,
    "bakery": build_bakery,
    "fruit_stand": build_fruit_stand,
    "guard_post": build_guard_post,
    "smithy": build_smithy,
    "healer_house": build_healer_house,
    "farm": build_farm,
    "tavern": build_tavern,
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
