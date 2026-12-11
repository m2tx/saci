"""Generates props: stealable items, furniture, firewood piles, village clutter (barrels,
crates, hay, cart...), the torch post, trees and undergrowth.

Usage: blender --background --factory-startup --python blender_scripts/generate_props.py

Each prop is exported to assets/models/props/<name>.glb with one visible mesh
named <name>. Static props also carry a `<name>_col` StaticBody3D (from a
`-colonly` object). Stealable items (axe, bread, fruit_crate, scale, lantern,
smith_hammer, herb_basket, egg_basket, cachaca_jug, errand_basket, fishing_rod) have no
collision: Godot wraps them in their own interactable body. fish_bucket (Joselino carries it)
has none either.
Origin is the centre of the base; front faces Godot -Z.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import common  # noqa: E402
from common import MeshBuilder  # noqa: E402

OUTPUT_DIR = common.MODELS_DIR / "props"


def axe(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.cylinder((0.0, 0.0, 0.0), 0.025, 0.9, "furniture", segments=8)
    m.box((0.08, 0.0, 0.8), (0.18, 0.03, 0.14), "metal")


def bread(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.sphere((0.0, 0.0, 0.07), 0.15, "bread", scale=(1.6, 0.9, 0.5), subdivisions=2)


def fruit_crate(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.box((0.0, 0.0, 0.14), (0.6, 0.4, 0.28), "furniture")
    for i, mat in enumerate(("fruit_orange", "fruit_green", "fruit_red")):
        for j in (-1, 1):
            m.sphere((-0.18 + i * 0.18, j * 0.09, 0.32), 0.08, mat)


def scale(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.box((0.0, 0.0, 0.03), (0.3, 0.2, 0.06), "furniture")
    m.cylinder((0.0, 0.0, 0.06), 0.015, 0.4, "metal", segments=6)
    m.box((0.0, 0.0, 0.47), (0.5, 0.02, 0.02), "metal")
    for x in (-0.24, 0.24):
        m.cylinder((x, 0.0, 0.25), 0.1, 0.02, "metal", segments=12)


def smith_hammer(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Mestre Otto's forging hammer, lying on its side (handle along x)."""
    m.cylinder((-0.2, 0.0, 0.03), 0.022, 0.36, "furniture", segments=8, axis="x")
    m.box((0.19, 0.0, 0.045), (0.07, 0.16, 0.08), "metal")
    m.cylinder((0.19, 0.08, 0.045), 0.035, 0.03, "metal", segments=8, axis="y")


def _basket(m: MeshBuilder, radius: float, height: float, handle: bool = True) -> None:
    """Woven straw basket flaring out to the rim, with an optional arched handle."""
    m.cylinder((0.0, 0.0, 0.0), radius * 0.8, height, "straw", segments=12, radius_top=radius)
    m.cylinder((0.0, 0.0, height - 0.02), radius + 0.01, 0.03, "fence", segments=12)
    if handle:
        arch = 0.16
        for i in range(7):
            a0 = math.pi * i / 7
            a1 = math.pi * (i + 1) / 7
            p0 = (math.cos(a0) * radius, 0.0, height + math.sin(a0) * arch)
            p1 = (math.cos(a1) * radius, 0.0, height + math.sin(a1) * arch)
            m.limb(p0, p1, 0.012, "fence")


def herb_basket(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Dona Zulmira's basket of freshly picked herbs."""
    _basket(m, 0.17, 0.13)
    rng = random.Random(41)
    for _ in range(7):
        x, y = rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1)
        m.sphere((x, y, 0.15), rng.uniform(0.05, 0.07), "herbs", scale=(1.0, 1.0, 0.7))


def egg_basket(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Seu Tadeu's basket of eggs from the farm."""
    _basket(m, 0.16, 0.11)
    for i, (x, y) in enumerate(((-0.06, -0.05), (0.06, -0.05), (0.0, 0.06), (-0.08, 0.05), (0.08, 0.05))):
        m.sphere((x, y, 0.12 + (i % 2) * 0.01), 0.04, "bed_sheet", scale=(1.0, 1.0, 1.3))


def cachaca_jug(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Zé da Noite's clay jug of cachaça with a cork and a small loop handle."""
    m.sphere((0.0, 0.0, 0.14), 0.13, "brick", scale=(1.0, 1.0, 1.1), subdivisions=2)
    m.cylinder((0.0, 0.0, 0.0), 0.08, 0.04, "brick", segments=12)
    m.cylinder((0.0, 0.0, 0.26), 0.045, 0.08, "brick", segments=10, radius_top=0.035)
    m.cylinder((0.0, 0.0, 0.33), 0.03, 0.04, "furniture", segments=8)
    m.limb((0.04, 0.0, 0.3), (0.13, 0.0, 0.24), 0.014, "brick")
    m.limb((0.13, 0.0, 0.24), (0.12, 0.0, 0.16), 0.014, "brick")


def errand_basket(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Bia's errand basket, covered with a red-checked cloth."""
    _basket(m, 0.19, 0.14)
    m.box((0.0, 0.0, 0.15), (0.3, 0.28, 0.03), "fabric")


# Joselino's rod: a 2.2 m bamboo pole lying along x (butt at -x), as it rests on its rack.
# FISHING_ROD_GRIP in npc_appearance.gd holds it by the grip, 0.25 m from the butt.
ROD_LENGTH = 2.2


def fishing_rod(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Joselino's bamboo fishing rod with a wooden reel, its line wound round the tip."""
    x0 = -ROD_LENGTH / 2
    m.limb((x0, 0.0, 0.03), (x0 + ROD_LENGTH, 0.0, 0.03), 0.018, "bamboo", radius_end=0.006, segments=6)
    for k in range(1, 5):  # bamboo nodes
        x = x0 + k * ROD_LENGTH / 5
        m.cylinder((x - 0.012, 0.0, 0.03), 0.02 - 0.003 * k, 0.024, "furniture", segments=6, axis="x")
    m.cylinder((x0 + 0.08, 0.0, 0.03), 0.022, 0.3, "fence", segments=8, axis="x")  # cork grip
    m.cylinder((x0 + 0.42, -0.04, 0.03), 0.045, 0.03, "furniture", segments=10, axis="y")  # reel
    m.cylinder((x0 + 0.42, -0.035, 0.03), 0.03, 0.035, "fishing_line", segments=10, axis="y")
    tip = x0 + ROD_LENGTH
    m.limb((tip - 0.02, 0.0, 0.03), (tip - 0.02, 0.0, -0.0), 0.003, "fishing_line", segments=4)
    m.box((tip - 0.02, 0.0, 0.0), (0.015, 0.015, 0.012), "metal")  # hook and sinker


# The Saci's throwing stone (GDD §4.5): a fist-sized lumpy pebble resting on its flat side.
# Its centre is STONE_CENTER_Z up (ThrownStone offsets the model by it); radius ~ ThrownStone.RADIUS.
STONE_CENTER_Z = 0.045


def stone(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """A small irregular stone lying around the forest and outside the houses."""
    m.blob((0.0, 0.0, STONE_CENTER_Z), 0.06, "stone", scale=(1.15, 1.0, 0.8), roughness=0.18, seed=3.0)


def fish_bucket(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Joselino's wooden bucket with a rope handle and a fish tail sticking out."""
    m.cylinder((0.0, 0.0, 0.0), 0.15, 0.3, "furniture", segments=12, radius_top=0.18)
    for z in (0.05, 0.24):
        m.cylinder((0.0, 0.0, z), 0.165 + z * 0.1, 0.025, "metal", segments=12)
    m.cylinder((0.0, 0.0, 0.26), 0.165, 0.01, "water", segments=12)
    m.limb((0.02, 0.0, 0.25), (0.06, 0.02, 0.38), 0.025, "fish", radius_end=0.01, segments=6)
    m.box((0.07, 0.025, 0.4), (0.05, 0.01, 0.05), "fish")  # tail fin
    arch = 0.14
    for i in range(7):
        a0, a1 = math.pi * i / 7, math.pi * (i + 1) / 7
        p0 = (math.cos(a0) * 0.18, 0.0, 0.3 + math.sin(a0) * arch)
        p1 = (math.cos(a1) * 0.18, 0.0, 0.3 + math.sin(a1) * arch)
        m.limb(p0, p1, 0.008, "fence")


def anvil(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.cylinder((0.0, 0.0, 0.0), 0.3, 0.5, "bark", segments=10)
    m.box((0.0, 0.0, 0.65), (0.5, 0.22, 0.3), "metal")
    m.cylinder((0.25, 0.0, 0.72), 0.1, 0.25, "metal", radius_top=0.0, axis="x")
    col.box((0.0, 0.0, 0.4), (0.7, 0.6, 0.8), "metal")


def lantern(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.box((0.0, 0.0, 0.02), (0.18, 0.18, 0.04), "metal")
    m.box((0.0, 0.0, 0.14), (0.14, 0.14, 0.2), "lamp_glow")
    m.cylinder((0.0, 0.0, 0.24), 0.11, 0.08, "metal", radius_top=0.0, segments=4)


def bed(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.box((0.0, 0.0, 0.2), (1.0, 2.0, 0.4), "furniture")
    m.box((0.0, 0.0, 0.46), (0.9, 1.9, 0.12), "bed_sheet")
    m.box((0.0, -0.75, 0.57), (0.6, 0.3, 0.1), "bed_sheet")
    col.box((0.0, 0.0, 0.26), (1.0, 2.0, 0.52), "furniture")


def _firewood(m: MeshBuilder, col: MeshBuilder, layers: list[int]) -> None:
    radius, length = 0.12, 1.0
    for level, count in enumerate(layers):
        z = radius + level * radius * 1.8
        start = -(count - 1) * radius
        for i in range(count):
            m.cylinder((-length / 2, start + i * 2 * radius, z), radius, length,
                       "firewood", segments=8, axis="x")
    width = layers[0] * 2 * radius
    height = radius * 2 + (len(layers) - 1) * radius * 1.8
    col.box((0.0, 0.0, height / 2), (length, width, height), "firewood")


def firewood_full(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _firewood(m, col, [6, 5, 4, 3, 2])


def firewood_medium(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _firewood(m, col, [6, 5])


def firewood_low(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _firewood(m, col, [3])


# Woodpile shelter (Stage 23): the village's firewood stands under it at the lumberjack's
# house. The wall side is -x; the piles (firewood_* props, placed in Godot) rest on the deck.
WOODPILE_DECK_HEIGHT = 0.32


def woodpile_shelter(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Raised plank deck on sleeper logs, four posts and a lean-to thatch roof."""
    depth, length, deck = 1.6, 4.2, WOODPILE_DECK_HEIGHT
    for y in (-length / 2 + 0.3, 0.0, length / 2 - 0.3):
        m.cylinder((-depth / 2, y, 0.11), 0.11, depth, "bark", segments=8, axis="x")
    for i in range(7):
        y = -length / 2 + (i + 0.5) * length / 7
        m.box((0.0, y, deck - 0.05), (depth, length / 7 - 0.03, 0.08), "floor_wood")
    high, low = 2.5, 2.1
    for x, top in ((-depth / 2 + 0.08, high), (depth / 2 - 0.08, low)):
        for y in (-length / 2 + 0.08, length / 2 - 0.08):
            m.box((x, y, top / 2), (0.12, 0.12, top), "fence")
    # Lean-to roof sloping away from the wall (rotated thin box built as a polyhedron).
    overhang = 0.25
    x0, x1 = -depth / 2 - 0.05, depth / 2 + overhang
    z0, z1 = high + 0.05, low - 0.05
    y0, y1 = -length / 2 - overhang, length / 2 + overhang
    t = 0.1
    verts = [
        (x0, y0, z0), (x1, y0, z1), (x1, y1, z1), (x0, y1, z0),
        (x0, y0, z0 + t), (x1, y0, z1 + t), (x1, y1, z1 + t), (x0, y1, z0 + t),
    ]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    m.polyhedron(verts, faces, "roof_thatch")
    col.box((0.0, 0.0, deck / 2), (depth, length, deck), "floor_wood")
    for x, top in ((-depth / 2 + 0.08, high), (depth / 2 - 0.08, low)):
        for y in (-length / 2 + 0.08, length / 2 - 0.08):
            col.box((x, y, top / 2), (0.12, 0.12, top), "fence")


# --- village clutter (Stage 18): static, with simple box/cylinder colliders -------------


def _barrel(m: MeshBuilder, x: float, y: float, z: float = 0.0, lying: bool = False) -> None:
    """A 0.9 m barrel with a bulging middle and three iron hoops; base centre at (x, y, z).
    Lying barrels point along X, resting on z."""
    r, h = 0.3, 0.9
    axis = "x" if lying else "z"
    if lying:
        base = lambda t: (x - h / 2 + t, y, z + r)  # noqa: E731
    else:
        base = lambda t: (x, y, z + t)  # noqa: E731
    m.cylinder(base(0.0), r * 0.88, 0.2, "firewood", radius_top=r, axis=axis)
    m.cylinder(base(0.2), r, 0.5, "firewood", axis=axis)
    m.cylinder(base(0.7), r, 0.2, "firewood", radius_top=r * 0.88, axis=axis)
    for t, hr in ((0.08, 0.9), (0.42, 1.0), (0.8, 0.9)):
        m.cylinder(base(t), r * hr + 0.012, 0.05, "metal", axis=axis)
    m.cylinder(base(h), r * 0.8, 0.01, "furniture", axis=axis)


def barrel(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _barrel(m, 0.0, 0.0)
    col.cylinder((0.0, 0.0, 0.0), 0.3, 0.9, "firewood", segments=8)


def barrel_stack(m: MeshBuilder, col: MeshBuilder | None) -> None:
    for x in (-0.32, 0.32):
        _barrel(m, x, 0.0)
    _barrel(m, 0.0, 0.0, 0.9, lying=True)
    col.box((0.0, 0.0, 0.75), (1.3, 0.62, 1.5), "firewood")


def _crate(m: MeshBuilder, x: float, y: float, z: float, size: float, yaw_mat: str = "furniture") -> None:
    m.box((x, y, z + size / 2), (size, size, size), yaw_mat)
    # Darker corner battens.
    for dx in (-1, 1):
        for dy in (-1, 1):
            m.box((x + dx * size / 2, y + dy * size / 2, z + size / 2), (0.06, 0.06, size + 0.01), "fence")


def crate(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _crate(m, 0.0, 0.0, 0.0, 0.7)
    col.box((0.0, 0.0, 0.35), (0.76, 0.76, 0.7), "furniture")


def crate_stack(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _crate(m, -0.38, 0.0, 0.0, 0.7)
    _crate(m, 0.38, 0.05, 0.0, 0.7)
    _crate(m, -0.1, 0.0, 0.7, 0.6)
    col.box((0.0, 0.0, 0.65), (1.5, 0.8, 1.3), "furniture")


def hay_bale(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.box((0.0, 0.0, 0.25), (1.0, 0.5, 0.5), "straw")
    for x in (-0.25, 0.25):
        m.box((x, 0.0, 0.25), (0.03, 0.52, 0.52), "leather")  # twine
    col.box((0.0, 0.0, 0.25), (1.0, 0.5, 0.5), "straw")


def water_trough(m: MeshBuilder, col: MeshBuilder | None) -> None:
    length, width, height, wall = 1.8, 0.6, 0.55, 0.06
    m.box((0.0, 0.0, 0.05), (length, width, 0.1), "wall_log")
    for y in (-1, 1):
        m.box((0.0, y * (width - wall) / 2, height / 2), (length, wall, height), "wall_log")
    for x in (-1, 1):
        m.box((x * (length - wall) / 2, 0.0, height / 2), (wall, width, height), "wall_log")
    m.box((0.0, 0.0, height - 0.1), (length - 2 * wall, width - 2 * wall, 0.02), "water")
    col.box((0.0, 0.0, height / 2), (length, width, height), "wall_log")


def cart(m: MeshBuilder, col: MeshBuilder | None) -> None:
    # Bed and side boards; wheels on the X axle; shafts forward (+Y).
    m.box((0.0, 0.0, 0.62), (1.2, 1.6, 0.08), "furniture")
    for x in (-1, 1):
        m.box((x * 0.57, 0.0, 0.8), (0.06, 1.6, 0.3), "furniture")
    for y in (-1, 1):
        m.box((0.0, y * 0.77, 0.8), (1.2, 0.06, 0.3), "furniture")
    m.cylinder((-0.75, -0.1, 0.4), 0.04, 1.5, "metal", axis="x", segments=6)
    for x in (-0.7, 0.66):
        m.cylinder((x, -0.1, 0.4), 0.4, 0.06, "fence", axis="x", segments=12)
        m.cylinder((x - 0.01, -0.1, 0.4), 0.1, 0.08, "metal", axis="x", segments=8)
    for x in (-0.35, 0.35):
        m.limb((x, 0.7, 0.6), (x * 0.8, 1.9, 0.25), 0.04, "fence", segments=6)
    # A few sacks in the bed.
    m.sphere((-0.2, 0.2, 0.82), 0.22, "sack", scale=(1.3, 1.0, 0.7))
    m.sphere((0.25, -0.3, 0.82), 0.22, "sack", scale=(1.0, 1.3, 0.7))
    col.box((0.0, 0.1, 0.5), (1.5, 2.0, 1.0), "furniture")


def sack_pile(m: MeshBuilder, col: MeshBuilder | None) -> None:
    for (x, y, z, sx, sy) in ((-0.3, 0.0, 0.2, 1.0, 1.4), (0.3, 0.05, 0.2, 1.4, 1.0),
                              (0.0, -0.05, 0.52, 1.2, 1.2)):
        m.sphere((x, y, z), 0.26, "sack", scale=(sx, sy, 0.8), subdivisions=2)
        m.cylinder((x, y, z + 0.18), 0.05, 0.08, "leather", segments=6)
    col.box((0.0, 0.0, 0.35), (1.2, 0.75, 0.7), "sack")


## Height of the torch bowl's rim: Godot's Torch flame sits here (tools/build_main_world.gd).
TORCH_FLAME_HEIGHT = 2.3


def torch_post(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Wooden post with an iron bowl on top: the flame and its light are added in Godot."""
    m.cylinder((0.0, 0.0, 0.0), 0.12, 0.25, "stone", radius_top=0.1, segments=8)
    m.cylinder((0.0, 0.0, 0.0), 0.07, 2.1, "fence", radius_top=0.055, segments=8)
    m.cylinder((0.0, 0.0, 2.1), 0.03, 0.08, "metal", segments=6)
    m.cylinder((0.0, 0.0, 2.15), 0.06, 0.15, "metal", radius_top=0.16, segments=10)
    m.cylinder((0.0, 0.0, TORCH_FLAME_HEIGHT - 0.04), 0.13, 0.03, "bark", segments=10)  # charcoal
    for i in range(4):
        a = i * math.tau / 4 + math.pi / 4
        m.limb((math.cos(a) * 0.05, math.sin(a) * 0.05, 1.9),
               (math.cos(a) * 0.15, math.sin(a) * 0.15, 2.2), 0.012, "metal", segments=4)
    col.cylinder((0.0, 0.0, 0.0), 0.12, 2.3, "fence", segments=8)


# --- trees (Atlantic forest inspired) -----------------------------------------------
# Every tree has a trunk collider of radius 0.3 m at the origin, like tree_stump, so the
# forest stays walkable between trunks.


def _trunk_collider(col: MeshBuilder, height: float) -> None:
    col.cylinder((0.0, 0.0, 0.0), 0.3, height, "bark", segments=8)


def _roots(m: MeshBuilder, rng: random.Random, radius: float, mat: str, count: int = 5) -> None:
    for i in range(count):
        a = (i + rng.uniform(-0.25, 0.25)) * math.tau / count
        reach = radius * rng.uniform(1.8, 2.5)
        m.limb((math.cos(a) * reach, math.sin(a) * reach, -0.05),
               (math.cos(a) * radius * 0.3, math.sin(a) * radius * 0.3, radius * 2.2),
               radius * 0.45, mat, radius_end=radius * 0.2, segments=6)


def _crooked_trunk(m: MeshBuilder, rng: random.Random, height: float, radius: float,
                   mat: str, pieces: int, wobble: float, joint_mat: str | None = None):
    """Trunk built from tapered pieces that drift sideways; returns the top point.
    Joints are rounded with a sphere in `joint_mat` (default: the trunk material)."""
    point = (0.0, 0.0, 0.0)
    r = radius
    for i in range(1, pieces + 1):
        t = i / pieces
        nxt = (point[0] + rng.uniform(-wobble, wobble), point[1] + rng.uniform(-wobble, wobble),
               height * t)
        r_next = radius * (1.0 - 0.45 * t)
        m.limb(point, nxt, r, mat, radius_end=r_next)
        m.sphere(nxt, r_next * (1.15 if joint_mat else 1.05), joint_mat or mat)
        point, r = nxt, r_next
    return point


def tree_broadleaf(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(11)
    top = _crooked_trunk(m, rng, 3.0, 0.3, "bark", 3, 0.12)
    _roots(m, rng, 0.3, "bark")
    clumps = [(top[0], top[1], 4.6, 1.5)]
    for i in range(3):
        a = i * math.tau / 3 + rng.uniform(-0.4, 0.4)
        end = (top[0] + math.cos(a) * 1.4, top[1] + math.sin(a) * 1.4, rng.uniform(3.9, 4.5))
        m.limb((top[0], top[1], top[2] - 0.4), end, 0.14, "bark", radius_end=0.06)
        clumps.append((*end[:2], end[2] + 0.3, rng.uniform(1.0, 1.25)))
    for i in range(3):
        a = rng.uniform(0, math.tau)
        clumps.append((top[0] + math.cos(a) * 1.0, top[1] + math.sin(a) * 1.0,
                       rng.uniform(4.6, 5.3), rng.uniform(0.8, 1.0)))
    for i, (x, y, z, r) in enumerate(clumps):
        mat = ("leaves", "leaves_dark", "leaves_light")[i % 3]
        m.blob((x, y, z), r, mat, scale=(1.0, 1.0, 0.8), seed=i + 1)
    _trunk_collider(col, 3.0)


def _ipe(m: MeshBuilder, col: MeshBuilder | None, flower: str, seed: int) -> None:
    rng = random.Random(seed)
    top = _crooked_trunk(m, rng, 3.8, 0.22, "bark", 4, 0.25)
    _roots(m, rng, 0.22, "bark", 4)
    for i in range(4):
        a = i * math.tau / 4 + rng.uniform(-0.3, 0.3)
        end = (top[0] + math.cos(a) * 1.6, top[1] + math.sin(a) * 1.6, top[2] + rng.uniform(0.5, 1.0))
        m.limb(top, end, 0.1, "bark", radius_end=0.04, segments=6)
        m.blob((end[0], end[1], end[2] + 0.3), rng.uniform(0.9, 1.15), flower,
               scale=(1.2, 1.2, 0.55), seed=seed + i)
    m.blob((top[0], top[1], top[2] + 1.1), 1.3, flower, scale=(1.2, 1.2, 0.5), seed=seed + 9)
    m.blob((top[0], top[1], top[2] + 0.5), 0.7, "leaves_light", scale=(1.3, 1.3, 0.5), seed=seed + 7)
    _trunk_collider(col, 3.8)


def tree_ipe(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _ipe(m, col, "leaves_ipe", 23)


def tree_ipe_pink(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _ipe(m, col, "leaves_ipe_pink", 29)


def tree_araucaria(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(31)
    height = 9.0
    m.cylinder((0.0, 0.0, 0.0), 0.28, height, "bark", radius_top=0.1, segments=10)
    _roots(m, rng, 0.28, "bark", 4)
    # Candelabra crown: whorls of upward-curving branches, longest at the top.
    for level, (z, reach) in enumerate(((6.4, 1.6), (7.3, 2.1), (8.2, 2.5), (8.9, 1.4))):
        count = 6 if level < 3 else 4
        for i in range(count):
            a = (i + 0.5 * level) * math.tau / count + rng.uniform(-0.2, 0.2)
            mid = (math.cos(a) * reach * 0.6, math.sin(a) * reach * 0.6, z + 0.1)
            tip = (math.cos(a) * reach, math.sin(a) * reach, z + 0.6)
            m.limb((0.0, 0.0, z), mid, 0.07, "bark", radius_end=0.05, segments=5)
            m.limb(mid, tip, 0.05, "bark", radius_end=0.03, segments=5)
            m.blob((tip[0], tip[1], tip[2] + 0.15), 0.55, "leaves_dark",
                   scale=(1.3, 1.3, 0.55), seed=level * 10 + i, subdivisions=1)
    _trunk_collider(col, height)


def tree_embauba(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(41)
    # Pale trunk with darker rings at the nodes.
    top = _crooked_trunk(m, rng, 6.0, 0.16, "bark_light", 6, 0.12, joint_mat="bark")
    for i in range(4):
        a = i * math.tau / 4 + rng.uniform(-0.3, 0.3)
        end = (top[0] + math.cos(a) * 0.9, top[1] + math.sin(a) * 0.9, top[2] + 0.7)
        m.limb((top[0], top[1], top[2] - 0.2), end, 0.06, "bark_light", radius_end=0.04, segments=6)
        # Umbrella of large palmate leaves.
        for j in range(5):
            yaw = a + (j - 2) * 0.55
            m.frond(end, yaw, 1.5, 0.9, "leaves_silver", rise=0.25, droop=0.8, steps=4)
    _trunk_collider(col, 6.0)


def tree_palm(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(53)
    height, lean = 6.5, 1.2
    point = (0.0, 0.0, 0.0)
    pieces = 9
    for i in range(1, pieces + 1):
        t = i / pieces
        nxt = (lean * t * t, 0.0, height * t)
        r = 0.2 - 0.05 * t
        m.limb(point, nxt, r * 1.12, "bark_palm", radius_end=r, segments=8)  # segment ridge
        point = nxt
    for i in range(10):
        yaw = i * math.tau / 10 + rng.uniform(-0.15, 0.15)
        m.frond(point, yaw, rng.uniform(2.3, 2.8), 0.7,
                "leaves_light" if i % 2 else "leaves", rise=0.6, droop=1.8, steps=7)
    m.sphere(point, 0.28, "bark_palm")
    _trunk_collider(col, height)


# Kept for compatibility: the classic broadleaf tree.
tree = tree_broadleaf


# --- undergrowth (visual only, no collision) ------------------------------------------


def bush_a(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(61)
    for i in range(4):
        a = i * math.tau / 4
        m.blob((math.cos(a) * 0.4, math.sin(a) * 0.4, rng.uniform(0.35, 0.5)),
               rng.uniform(0.45, 0.6), ("leaves_dark", "leaves")[i % 2], scale=(1.0, 1.0, 0.8),
               seed=i + 61)


def bush_b(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(67)
    for i in range(3):
        a = i * math.tau / 3
        m.blob((math.cos(a) * 0.3, math.sin(a) * 0.3, 0.55), rng.uniform(0.5, 0.65),
               "leaves_light" if i else "herbs", scale=(1.0, 1.0, 1.1), seed=i + 67)
    m.blob((0.0, 0.0, 1.0), 0.4, "leaves", seed=70)


def fern(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(71)
    for i in range(8):
        yaw = i * math.tau / 8 + rng.uniform(-0.2, 0.2)
        m.frond((0.0, 0.0, 0.05), yaw, rng.uniform(0.9, 1.2), 0.35, "herbs",
                rise=0.7, droop=0.8, steps=5)


def tree_stump(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.cylinder((0.0, 0.0, 0.0), 0.3, 0.4, "bark", radius_top=0.27)
    m.cylinder((0.0, 0.0, 0.4), 0.25, 0.01, "firewood")
    col.cylinder((0.0, 0.0, 0.0), 0.3, 0.4, "bark", segments=8)


# name -> (builder function, has static collision)
PROPS = {
    "axe": (axe, False),
    "bread": (bread, False),
    "fruit_crate": (fruit_crate, False),
    "scale": (scale, False),
    "lantern": (lantern, False),
    "smith_hammer": (smith_hammer, False),
    "herb_basket": (herb_basket, False),
    "egg_basket": (egg_basket, False),
    "cachaca_jug": (cachaca_jug, False),
    "errand_basket": (errand_basket, False),
    "fishing_rod": (fishing_rod, False),
    "fish_bucket": (fish_bucket, False),
    "stone": (stone, False),
    "anvil": (anvil, True),
    "bed": (bed, True),
    "firewood_full": (firewood_full, True),
    "firewood_medium": (firewood_medium, True),
    "firewood_low": (firewood_low, True),
    "barrel": (barrel, True),
    "barrel_stack": (barrel_stack, True),
    "crate": (crate, True),
    "crate_stack": (crate_stack, True),
    "hay_bale": (hay_bale, True),
    "water_trough": (water_trough, True),
    "cart": (cart, True),
    "sack_pile": (sack_pile, True),
    "torch_post": (torch_post, True),
    "woodpile_shelter": (woodpile_shelter, True),
    "tree": (tree, True),
    "tree_broadleaf": (tree_broadleaf, True),
    "tree_ipe": (tree_ipe, True),
    "tree_ipe_pink": (tree_ipe_pink, True),
    "tree_araucaria": (tree_araucaria, True),
    "tree_embauba": (tree_embauba, True),
    "tree_palm": (tree_palm, True),
    "tree_stump": (tree_stump, True),
    "bush_a": (bush_a, False),
    "bush_b": (bush_b, False),
    "fern": (fern, False),
}


def main() -> None:
    for name, (build, has_collision) in PROPS.items():
        common.reset_scene()
        visual = MeshBuilder()
        collision = MeshBuilder() if has_collision else None
        build(visual, collision)
        visual.to_object(name)
        if collision is not None:
            col_obj = collision.to_object(f"{name}_col_source")
            common.merged_collision(f"{name}_col", [col_obj])
            bpy.data.objects.remove(col_obj)
        common.export_glb(OUTPUT_DIR / f"{name}.glb")


main()
