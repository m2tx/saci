"""Generates the landscape scenery around the village (GDD §3): the lake and the distant
mountains that close the horizon.

Usage: blender --background --factory-startup --python blender_scripts/generate_scenery.py

Outputs to assets/models/scenery/:
    lake.glb        `lake_shore` (bed, low earth bank, rocks, reeds), `lake_bank_col` (the
                    bank surface and rocks, walkable) and `lake_col`, a solid invisible
                    block over the water up to LAKE_COL_HEIGHT: the Saci cannot enter the
                    lake. The water surface is built in Godot (shader) from the
                    outline in scenery.json.
    mountain_<v>.glb  forested mountains for the horizon, no collision (out of reach).
    scenery.json    lake `outline` (waterline, local Godot x/z) and `water_level`.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common  # noqa: E402
from common import MeshBuilder, fbm2, noise2, ridged2  # noqa: E402

OUTPUT_DIR = common.MODELS_DIR / "scenery"

# --- lake -------------------------------------------------------------------------
# The ground in Godot is a flat plane at y = 0 that cannot be cut, so the lake sits in a
# low earth bank: bed just above the ground, water at WATER_LEVEL, bank top a little higher.
LAKE_AXES = (11.0, 7.0)  # waterline semi-axes along x / y
LAKE_SEGMENTS = 64
WATER_LEVEL = 0.3
LAKE_COL_HEIGHT = 3.0  # above the Saci's jump (~1.3 m)
# Shore profile: (offset from the waterline in metres, height). Negative = under water.
SHORE_PROFILE = (
    (-0.4 * LAKE_AXES[1], 0.04),
    (-1.2, 0.08),
    (-0.4, 0.2),
    (0.0, WATER_LEVEL + 0.04),
    (0.9, WATER_LEVEL + 0.08),
    (2.8, -0.02),  # sinks under the grass plane: the bank blends into the meadow
)
BANK_COLLISION_FIRST_RING = 2  # SHORE_PROFILE index where the bank's collision starts


def _lake_radius(theta: float) -> float:
    ax, ay = LAKE_AXES
    base = 1.0 / math.sqrt((math.cos(theta) / ax) ** 2 + (math.sin(theta) / ay) ** 2)
    c, s = math.cos(theta), math.sin(theta)
    return base * (1.0 + 0.14 * noise2(c, s, 1.3, 11.0) + 0.05 * noise2(c, s, 4.0, 12.0))


def _shore_material(offset: float, height: float) -> str:
    if offset < -1.0:
        return "lake_bed"
    return "mud" if offset < 1.0 else "grass_bank"


def build_lake() -> dict:
    angles = [math.tau * i / LAKE_SEGMENTS for i in range(LAKE_SEGMENTS)]
    radii = [_lake_radius(a) for a in angles]
    rings = len(SHORE_PROFILE)
    shore = MeshBuilder()
    verts: list[tuple[float, float, float]] = []
    for theta, r in zip(angles, radii):
        for offset, height in SHORE_PROFILE:
            rr = max(0.5, r + offset)
            wobble = 0.03 * noise2(theta, offset, 3.0, 13.0) if offset > -1.0 else 0.0
            verts.append((math.cos(theta) * rr, math.sin(theta) * rr, height + wobble))
    centre = len(verts)
    verts.append((0.0, 0.0, 0.03))
    faces, materials = [], []
    n = LAKE_SEGMENTS
    for i in range(n):
        j = (i + 1) % n
        for k in range(rings - 1):
            faces.append((i * rings + k, j * rings + k, j * rings + k + 1, i * rings + k + 1))
            offset, height = SHORE_PROFILE[k + 1]
            materials.append(_shore_material(offset, height))
        faces.append((j * rings, i * rings, centre))
        materials.append("lake_bed")
    shore.polyhedron(verts, faces, materials)

    # The bank stands above the flat ground: it collides so the Saci and the NPCs walk up
    # it. Only the rings from just under the waterline outwards (the bed lies under the
    # water block), plus the rocks.
    bank = MeshBuilder()
    first = BANK_COLLISION_FIRST_RING
    bank_faces = [(i * rings + k, ((i + 1) % n) * rings + k, ((i + 1) % n) * rings + k + 1,
                   i * rings + k + 1) for i in range(n) for k in range(first, rings - 1)]
    bank.polyhedron(verts, bank_faces, "mud")

    rng = random.Random(1907)
    # Rocks half sunk in the bank, reed clumps at the water's edge.
    for i in range(14):
        theta = rng.uniform(0.0, math.tau)
        r = _lake_radius(theta) + rng.uniform(-0.3, 1.2)
        size = rng.uniform(0.35, 0.9)
        centre_xyz = (math.cos(theta) * r, math.sin(theta) * r, WATER_LEVEL - 0.05)
        mat = rng.choice(("stone", "rock_dark"))
        for builder in (shore, bank):
            builder.blob(centre_xyz, size, mat, scale=(1.0, 0.8, 0.55), seed=i)
    for i in range(22):
        theta = rng.uniform(0.0, math.tau)
        r = _lake_radius(theta) + rng.uniform(-0.6, 0.3)
        cx, cy = math.cos(theta) * r, math.sin(theta) * r
        for blade in range(rng.randint(5, 9)):
            yaw = rng.uniform(0.0, math.tau)
            lean = rng.uniform(0.05, 0.25)
            base = (cx + rng.uniform(-0.3, 0.3), cy + rng.uniform(-0.3, 0.3), 0.15)
            tip = (base[0] + math.cos(yaw) * lean, base[1] + math.sin(yaw) * lean,
                   base[2] + rng.uniform(1.0, 1.8))
            shore.limb(base, tip, 0.025, "reed", radius_end=0.008, segments=4)
            if blade % 3 == 0:  # cattail head
                shore.limb(tip, (tip[0], tip[1], tip[2] - 0.22), 0.04, "reed_head", segments=6)
    shore.to_object("lake_shore")
    bank_obj = bank.to_object("lake_bank_col_source")
    common.merged_collision("lake_bank_col", [bank_obj])
    bpy.data.objects.remove(bank_obj)

    # Solid block over the water (just inside the waterline): the bank stays walkable.
    col = MeshBuilder()
    col_verts = []
    for theta, r in zip(angles, radii):
        col_verts.append((math.cos(theta) * (r - 0.1), math.sin(theta) * (r - 0.1), -0.2))
    for theta, r in zip(angles, radii):
        col_verts.append((math.cos(theta) * (r - 0.1), math.sin(theta) * (r - 0.1), LAKE_COL_HEIGHT))
    col_faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    col_faces.append(tuple(reversed(range(n))))
    col_faces.append(tuple(range(n, 2 * n)))
    col.polyhedron(col_verts, col_faces, "stone")
    col_obj = col.to_object("lake_col_source")
    common.merged_collision("lake_col", [col_obj])
    bpy.data.objects.remove(col_obj)

    outline = [[round(math.cos(t) * r, 3), round(-math.sin(t) * r, 3)] for t, r in zip(angles, radii)]
    return {"outline": outline, "water_level": WATER_LEVEL}


# --- distant mountains ------------------------------------------------------------
# Rounded hills under rain forest (Serra do Mar style), rock only on the steepest faces.
# name -> base semi-axes (x, y), peak height, seed, extra summits (x, y, height, radius)
MOUNTAINS = {
    "mountain_a": ((75.0, 50.0), 55.0, 1.0, ((-28.0, 8.0, 14.0, 20.0),)),
    "mountain_b": ((60.0, 45.0), 40.0, 2.0, ((24.0, -6.0, 22.0, 17.0), (-20.0, 10.0, 10.0, 15.0))),
    "mountain_c": ((90.0, 40.0), 32.0, 3.0, ((-42.0, 0.0, 14.0, 22.0), (40.0, 4.0, 12.0, 20.0))),
}
MOUNTAIN_SEGMENTS = 72
MOUNTAIN_RINGS = (1.0, 0.94, 0.86, 0.76, 0.65, 0.54, 0.43, 0.33, 0.24, 0.16, 0.09, 0.04)


def _mountain_height(x: float, y: float, s: float, peak: float, seed: float, summits) -> float:
    """`s`: fraction of the way from the centre to the base outline."""
    foot = min(1.0, (1.0 - s) * 6.0)
    h = peak * (0.5 + 0.5 * math.cos(math.pi * s))  # bell: round top, gentle foot
    for sx, sy, sh, sr in summits:
        h += sh * math.exp(-((x - sx) ** 2 + (y - sy) ** 2) / (sr * sr)) * foot
    h += (8.0 * (ridged2(x, y, 0.025, seed) - 0.6) + 3.0 * fbm2(x, y, 0.08, seed + 5.0)) * foot
    return max(h, -2.0)


def _mountain_material(points) -> str:
    """Rain forest on the gentle slopes, bare rock on cliffs and high ridges."""
    a, b, c = (Vector(p) for p in points[:3])
    normal = (b - a).cross(c - a)
    if normal.length < 1e-9:
        return "forest_canopy"
    slope = abs(normal.normalized().z)
    centre = sum((Vector(p) for p in points), Vector()) / len(points)
    variation = noise2(centre.x, centre.y, 0.05, 21.0)
    if slope < 0.42 + 0.08 * variation:
        return "rock_mountain"  # plain texture: a normal map on faces this big reads as glare
    return "forest_canopy_light" if variation > 0.35 else "forest_canopy"


def build_mountain(axes, peak: float, seed: float, summits) -> MeshBuilder:
    ax, ay = axes
    rings = len(MOUNTAIN_RINGS)
    verts: list[tuple[float, float, float]] = []
    for i in range(MOUNTAIN_SEGMENTS):
        theta = math.tau * i / MOUNTAIN_SEGMENTS
        c, s = math.cos(theta), math.sin(theta)
        radius = 1.0 / math.sqrt((c / ax) ** 2 + (s / ay) ** 2)
        radius *= 1.0 + 0.18 * noise2(c, s, 1.2, seed + 30.0)
        for k, f in enumerate(MOUNTAIN_RINGS):
            x, y = c * radius * f, s * radius * f
            if k > 0:
                x += 3.0 * noise2(x, y, 0.05, seed + 40.0)
                y += 3.0 * noise2(x, y, 0.05, seed + 41.0)
            z = -3.0 if k == 0 else _mountain_height(x, y, f, peak, seed, summits)
            verts.append((x, y, z))
    apex = len(verts)
    verts.append((0.0, 0.0, _mountain_height(0.0, 0.0, 0.0, peak, seed, summits)))
    n = MOUNTAIN_SEGMENTS
    faces: list[tuple[int, ...]] = []
    for i in range(n):
        j = (i + 1) % n
        for k in range(rings - 1):
            faces.append((i * rings + k, j * rings + k, j * rings + k + 1, i * rings + k + 1))
        faces.append((i * rings + rings - 1, j * rings + rings - 1, apex))
    m = MeshBuilder()
    m.polyhedron(verts, faces, [_mountain_material([verts[v] for v in f]) for f in faces])
    return m


def main() -> None:
    common.reset_scene()
    metadata = {"lake": build_lake()}
    common.export_glb(OUTPUT_DIR / "lake.glb")
    for name, (axes, peak, seed, summits) in MOUNTAINS.items():
        common.reset_scene()
        build_mountain(axes, peak, seed, summits).to_object(name)
        common.export_glb(OUTPUT_DIR / f"{name}.glb")
    common.write_json(OUTPUT_DIR / "scenery.json", metadata)


main()
