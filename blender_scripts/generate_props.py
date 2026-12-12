"""Generates props: stealable items, furniture, firewood piles, village clutter (barrels,
crates, hay, cart...), the torch post, the door panel, trees and undergrowth.

Usage: blender --background --factory-startup --python blender_scripts/generate_props.py

Each prop is exported to assets/models/props/<name>.glb with one visible mesh
named <name>. Static props also carry a `<name>_col` StaticBody3D (from a
`-colonly` object). Stealable items (axe, bread, fruit_crate, scale, lantern,
smith_hammer, herb_basket, egg_basket, cachaca_jug, errand_basket, fishing_rod) have no
collision: Godot wraps them in their own interactable body. fish_bucket (Joselino carries it)
has none either, nor door_panel (InteractiveDoor collides with its own box).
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


# --- door panel (Stage 48) ------------------------------------------------------------
# InteractiveDoor scales this model to its panel size (DOOR_MODEL_SIZE in interactive_door.gd)
# and tints the `door_wood` planks per building. Origin: bottom centre of the panel; the hinge
# edge is -x, the outer face +y (Godot -Z, the door's outward side).
DOOR_PANEL_WIDTH, DOOR_PANEL_HEIGHT = 1.0, 2.08
DOOR_PLANKS, DOOR_PLANK_THICK, DOOR_CORE_THICK = 6, 0.05, 0.03


def _strap_hinge(m: MeshBuilder, x0: float, z: float, length: float, y: float) -> None:
    """Iron strap hinge on the outer face: a knuckle at the hinge edge, a strap that
    tapers to a rounded end, and three nail heads."""
    m.cylinder((x0, y - 0.01, z - 0.045), 0.016, 0.09, "metal", segments=8)  # knuckle
    m.polyhedron(*_tapered_strap(x0, x0 + length, z, 0.05, 0.026, y), "metal")
    m.cylinder((x0 + length, y, z), 0.016, 0.006, "metal", segments=8, axis="y")  # rounded end
    for f in (0.15, 0.5, 0.82):
        m.box((x0 + length * f, y + 0.007, z), (0.014, 0.004, 0.014), "metal")


def _tapered_strap(x0: float, x1: float, z: float, h0: float, h1: float, y: float):
    """Closed flat bar along x, `h0` tall at x0 and `h1` at x1, 6 mm thick from y."""
    verts = []
    for yy in (y, y + 0.006):
        verts += [(x0, yy, z - h0 / 2), (x1, yy, z - h1 / 2), (x1, yy, z + h1 / 2), (x0, yy, z + h0 / 2)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return verts, faces


def door_panel(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Board door: vertical planks over a thinner core (so the joints read as grooves),
    a Z-brace of two ledges and a diagonal on the inner face, iron strap hinges on the
    hinge side and a ring pull outside, a thumb latch inside."""
    w, h = DOOR_PANEL_WIDTH, DOOR_PANEL_HEIGHT
    hw = w / 2.0
    rng = random.Random(48)
    m.box((0.0, 0.0, h / 2), (w - 0.004, DOOR_CORE_THICK, h - 0.004), "door_wood")
    plank = w / DOOR_PLANKS
    for i in range(DOOR_PLANKS):
        x = -hw + plank * (i + 0.5)
        thick = DOOR_PLANK_THICK + rng.uniform(-0.004, 0.002)
        top = h - rng.uniform(0.0, 0.012)
        m.box((x, rng.uniform(-0.002, 0.002), top / 2), (plank - 0.01, thick, top), "door_wood")
    # Z-brace on the inner face (-y): two ledges and a diagonal rising away from the hinges.
    back = -DOOR_PLANK_THICK / 2
    ledge_t, ledge_h = 0.035, 0.15
    lows, highs = 0.32, h - 0.32
    for z in (lows, highs):
        m.box((0.0, back - ledge_t / 2, z), (w - 0.1, ledge_t, ledge_h), "door_wood")
    m.beam((-hw + 0.1, back - ledge_t / 2, lows + ledge_h / 2), (hw - 0.1, back - ledge_t / 2, highs - ledge_h / 2),
           0.13, ledge_t, "door_wood", up=(0.0, 1.0, 0.0))
    # Outer face (+y): strap hinges from the hinge edge, ring pull on the latch side.
    front = DOOR_PLANK_THICK / 2
    for z in (lows, highs):
        _strap_hinge(m, -hw + 0.01, z, w * 0.62, front)
    ring_x, ring_z = hw - 0.16, 1.0
    m.box((ring_x, front + 0.003, ring_z + 0.02), (0.07, 0.006, 0.09), "metal")  # back plate
    m.cylinder((ring_x, front, ring_z + 0.045), 0.012, 0.03, "metal", segments=6, axis="y")  # staple
    segments, radius = 8, 0.045
    for k in range(segments):
        a0 = math.tau * k / segments
        a1 = math.tau * (k + 1) / segments
        m.limb((ring_x + math.sin(a0) * radius, front + 0.02, ring_z + math.cos(a0) * radius),
               (ring_x + math.sin(a1) * radius, front + 0.02, ring_z + math.cos(a1) * radius),
               0.007, "metal", segments=4)
    m.box((ring_x, front + 0.003, ring_z - 0.12), (0.05, 0.006, 0.07), "metal")  # keyhole plate
    m.box((ring_x, front + 0.007, ring_z - 0.125), (0.008, 0.002, 0.025), "rock_dark")  # keyhole
    # Inner face: thumb latch bar across to the jamb, a lift handle and its staple.
    latch_y = back - 0.012
    m.box((hw - 0.17, latch_y, ring_z + 0.05), (0.32, 0.012, 0.022), "metal")
    m.box((hw - 0.3, latch_y - 0.004, ring_z + 0.05), (0.03, 0.02, 0.05), "metal")  # pivot plate
    m.box((hw - 0.06, latch_y - 0.012, ring_z + 0.05), (0.025, 0.012, 0.06), "metal")  # keeper
    m.beam((hw - 0.2, latch_y - 0.005, ring_z - 0.05), (hw - 0.2, latch_y - 0.05, ring_z - 0.12), 0.018, 0.012,
           "metal", up=(0.0, 0.0, 1.0))  # handle
    m.beam((hw - 0.2, latch_y - 0.005, ring_z - 0.25), (hw - 0.2, latch_y - 0.05, ring_z - 0.16), 0.018, 0.012,
           "metal", up=(0.0, 0.0, 1.0))
    m.box((hw - 0.2, latch_y - 0.05, ring_z - 0.14), (0.018, 0.012, 0.06), "metal")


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
# forest stays walkable between trunks. Stage 45: smooth trunks with a flared foot and
# curved roots (`MeshBuilder.branch`), two-level branching, crowns of layered
# `leaf_clump`s lit from above.

GREEN = ("leaves_shade", "leaves", "leaves_sun")
GREEN_DARK = ("leaves_shade", "leaves_dark", "leaves")
IPE_YELLOW = ("leaves_ipe_dark", "leaves_ipe", "leaves_ipe")
IPE_PINK = ("leaves_ipe_pink_dark", "leaves_ipe_pink", "leaves_ipe_pink")


def _trunk_collider(col: MeshBuilder, height: float) -> None:
    col.cylinder((0.0, 0.0, 0.0), 0.3, height, "bark", segments=8)


def _polar(a: float, reach: float, z: float, around=(0.0, 0.0)) -> tuple[float, float, float]:
    return (around[0] + math.cos(a) * reach, around[1] + math.sin(a) * reach, z)


def _trunk(m: MeshBuilder, rng: random.Random, height: float, radius: float,
           mat: str = "tree_bark", rings: int = 7, bend: float = 0.2, flare: float = 1.6,
           taper: float = 0.45, segments: int = 9, wobble: float = 0.06):
    """Smooth, gently S-curved trunk with a flared foot (from just under the ground).
    Returns its centre-line points and radii, bottom to top."""
    a = rng.uniform(0.0, math.tau)
    d1 = (math.cos(a), math.sin(a))
    d2 = (-d1[1], d1[0])
    phase = rng.uniform(-0.5, 0.5)
    heights = [-0.1, 0.12, 0.35] + [0.35 + (height - 0.35) * i / (rings - 2) for i in range(1, rings - 1)]
    points, radii = [], []
    for z in heights:
        t = max(z, 0.0) / height
        s1 = bend * math.sin(math.pi * t + phase) * t
        s2 = bend * 0.5 * math.sin(2.0 * math.pi * t)
        points.append((d1[0] * s1 + d2[0] * s2, d1[1] * s1 + d2[1] * s2, z))
        radii.append(radius * (1.0 - taper * t) * (1.0 + (flare - 1.0) * math.exp(-max(z, 0.0) / 0.22)))
    m.branch(points, radii, mat, segments=segments, wobble=wobble, seed=rng.uniform(0, 50))
    return points, radii


def _along(points, f: float) -> tuple[float, float, float]:
    """Point at fraction `f` of the way up a polyline (by index)."""
    x = f * (len(points) - 1)
    i = min(int(x), len(points) - 2)
    k = x - i
    a, b = points[i], points[i + 1]
    return tuple(a[j] + (b[j] - a[j]) * k for j in range(3))


def _roots(m: MeshBuilder, rng: random.Random, radius: float, mat: str = "tree_bark",
           count: int = 5) -> None:
    """Curved buttress roots: from high on the flare, arching down into the ground."""
    for i in range(count):
        a = (i + rng.uniform(-0.25, 0.25)) * math.tau / count
        reach = radius * rng.uniform(2.2, 3.0)
        side = rng.uniform(-0.25, 0.25)
        pts = [_polar(a, radius * 0.4, radius * 2.0),
               _polar(a + side * 0.3, radius * 1.2, radius * 0.9),
               _polar(a + side * 0.7, reach * 0.75, radius * 0.25),
               _polar(a + side, reach, -0.08)]
        m.branch(pts, [radius * 0.42, radius * 0.34, radius * 0.2, radius * 0.08], mat,
                 segments=6)


def _bough(m: MeshBuilder, rng: random.Random, start, end, r0: float, r1: float,
           mat: str = "tree_bark", lift: float = 0.25, segments: int = 6) -> tuple:
    """Branch from `start` to `end`, bowed upwards in the middle; returns `end`."""
    mid = tuple((start[j] + end[j]) / 2.0 for j in range(3))
    mid = (mid[0] + rng.uniform(-0.1, 0.1), mid[1] + rng.uniform(-0.1, 0.1), mid[2] + lift)
    m.branch([start, mid, end], [r0, (r0 + r1) / 2.0, r1], mat, segments=segments)
    return end


def _moss(m: MeshBuilder, rng: random.Random, points, radii, count: int = 2) -> None:
    """Flat moss cushions hugging the lower trunk."""
    for i in range(count):
        f = rng.uniform(0.15, 0.4)
        c = _along(points, f)
        r = radii[int(f * (len(radii) - 1))]
        a = rng.uniform(0.0, math.tau)
        m.blob(_polar(a, r * 0.85, c[2], c), 0.16, "moss", scale=(0.7, 0.7, 1.5),
               roughness=0.3, seed=rng.uniform(0, 50), subdivisions=2)


def tree_broadleaf(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(11)
    points, radii = _trunk(m, rng, 3.1, 0.3)
    _roots(m, rng, 0.3)
    _moss(m, rng, points, radii)
    top = points[-1]
    m.leaf_clump((top[0], top[1], 4.8), 1.45, GREEN, scale=(1.2, 1.2, 0.75), seed=1)
    for i in range(3):
        a = i * math.tau / 3 + rng.uniform(-0.4, 0.4)
        start = _along(points, rng.uniform(0.72, 0.9))
        end = _bough(m, rng, start, _polar(a, 1.4, rng.uniform(3.9, 4.3), top), 0.15, 0.08)
        m.leaf_clump((end[0], end[1], end[2] + 0.35), rng.uniform(1.0, 1.15), GREEN,
                     scale=(1.1, 1.1, 0.8), seed=i + 2)
        for j in (-1, 1):  # twigs carrying the outer, smaller clumps
            b = a + j * rng.uniform(0.5, 0.8)
            tip = _bough(m, rng, end, _polar(b, 0.85, end[2] + rng.uniform(0.2, 0.6), end),
                         0.07, 0.03, lift=0.15, segments=5)
            m.leaf_clump((tip[0], tip[1], tip[2] + 0.2), rng.uniform(0.6, 0.75),
                         GREEN, scale=(1.0, 1.0, 0.8),
                         seed=10 + 2 * i + j, subdivisions=2)
    _trunk_collider(col, 3.0)


def _ipe(m: MeshBuilder, col: MeshBuilder | None, tones: tuple, seed: int) -> None:
    rng = random.Random(seed)
    points, radii = _trunk(m, rng, 3.7, 0.22, bend=0.3, rings=8)
    _roots(m, rng, 0.22, count=4)
    top = points[-1]
    # Open vase crown: limbs climbing outwards, flowers massed on top, few leaves.
    for i in range(4):
        a = i * math.tau / 4 + rng.uniform(-0.3, 0.3)
        start = _along(points, rng.uniform(0.82, 0.95))
        end = _bough(m, rng, start, _polar(a, 1.5, top[2] + rng.uniform(0.6, 1.0), top),
                     0.1, 0.05, lift=0.1)
        m.leaf_clump((end[0], end[1], end[2] + 0.3), rng.uniform(0.9, 1.05), tones,
                     scale=(1.2, 1.2, 0.8), seed=seed + i)
        b = a + rng.choice((-1, 1)) * 0.7
        tip = _bough(m, rng, end, _polar(b, 0.8, end[2] + 0.3, end), 0.05, 0.025,
                     lift=0.1, segments=5)
        m.leaf_clump((tip[0], tip[1], tip[2] + 0.15), 0.6, tones, scale=(1.1, 1.1, 0.85),
                     seed=seed + 10 + i, subdivisions=2)
        if i % 2 == 0:
            m.leaf_clump((end[0] * 0.8 + top[0] * 0.2, end[1] * 0.8 + top[1] * 0.2, end[2] - 0.35),
                         0.5, GREEN, scale=(1.3, 1.3, 0.5), seed=seed + 20 + i, subdivisions=2)
    m.leaf_clump((top[0], top[1], top[2] + 1.35), 1.15, tones, scale=(1.2, 1.2, 0.8),
                 seed=seed + 9)
    _trunk_collider(col, 3.8)


def tree_ipe(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _ipe(m, col, IPE_YELLOW, 23)


def tree_ipe_pink(m: MeshBuilder, col: MeshBuilder | None) -> None:
    _ipe(m, col, IPE_PINK, 29)


def tree_araucaria(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(31)
    height = 9.0
    points, _ = _trunk(m, rng, height, 0.28, rings=8, bend=0.08, flare=1.4, taper=0.65,
                       wobble=0.04)
    _roots(m, rng, 0.28, count=4)
    # Candelabra crown: whorls of upward-curving branches, longest near the top, each
    # ending in a flat cup of needles.
    whorls = ((6.4, 1.6, 5), (7.3, 2.1, 6), (8.2, 2.5, 6), (8.9, 1.5, 4))
    for level, (z, reach, count) in enumerate(whorls):
        centre = _along(points, z / height)
        for i in range(count):
            a = (i + 0.5 * level) * math.tau / count + rng.uniform(-0.2, 0.2)
            mid = _polar(a, reach * 0.6, z - 0.05, centre)
            tip = _polar(a, reach, z + 0.55, centre)
            m.branch([(centre[0], centre[1], z), mid, tip], [0.07, 0.05, 0.03], "tree_bark",
                     segments=5)
            m.leaf_clump((tip[0], tip[1], tip[2] + 0.12), 0.6, ("needles", "leaves_dark", "leaves"),
                         scale=(1.3, 1.3, 0.4), seed=level * 10 + i, subdivisions=2,
                         roughness=0.2)
    m.leaf_clump((points[-1][0], points[-1][1], height + 0.1), 0.45,
                 ("needles", "leaves_dark", "leaves"), scale=(1.0, 1.0, 0.6), seed=77,
                 subdivisions=2)
    _trunk_collider(col, height)


def _palmate(m: MeshBuilder, rng: random.Random, centre, yaw: float, mat: str) -> None:
    """Embaúba leaf: seven long lobes fanned out round the end of its stalk."""
    for k in range(7):
        a = yaw + (k - 3) * 0.42 + rng.uniform(-0.05, 0.05)
        m.leaf(centre, a, 0.05, 1.15 * (1.0 - abs(k - 3) * 0.1), 0.36, mat, droop=0.35,
               fold=0.25, steps=3)


def tree_embauba(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(41)
    # Pale, slender trunk with darker rings at the nodes.
    points, radii = _trunk(m, rng, 6.0, 0.16, mat="bark_light", rings=9, bend=0.25,
                           flare=1.5, taper=0.4, segments=8, wobble=0.03)
    for p, r in list(zip(points, radii))[3:-1]:
        m.cylinder((p[0], p[1], p[2] - 0.03), r * 1.08, 0.06, "tree_bark", segments=8,
                   smooth=True)
    top = points[-1]
    # Candelabra of few thick branches, each holding an umbrella of palmate leaves.
    for i in range(5):
        a = i * math.tau / 5 + rng.uniform(-0.3, 0.3)
        end = _bough(m, rng, _along(points, rng.uniform(0.85, 0.95)),
                     _polar(a, rng.uniform(1.0, 1.3), top[2] + rng.uniform(0.3, 0.8), top),
                     0.07, 0.04, mat="bark_light", lift=0.15)
        for j in range(3):
            yaw = a + (j - 1) * 1.1 + rng.uniform(-0.2, 0.2)
            stalk = _polar(yaw, 0.45, end[2] + 0.15, end)
            m.limb(end, stalk, 0.015, "bark_light", radius_end=0.01, segments=4)
            _palmate(m, rng, stalk, yaw, ("leaves_silver", "leaves")[(i + j) % 2])
    m.branch([top, (top[0], top[1], top[2] + 0.5)], [0.06, 0.02], "leaves_silver", segments=5)
    _trunk_collider(col, 6.0)


def tree_palm(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(53)
    height, lean = 6.5, 1.2
    points, radii = [], []
    rings = 18
    for i in range(rings + 1):
        t = i / rings
        points.append((lean * t * t, 0.0, -0.1 + (height + 0.1) * t))
        r = 0.2 - 0.05 * t
        radii.append(r * (1.12 if i % 2 else 1.0) * (1.0 + 0.3 * math.exp(-t * 18.0)))
    m.branch(points, radii, "bark_palm", segments=8)
    top = points[-1]
    m.sphere(top, 0.25, "bark_palm", subdivisions=2, smooth=True)
    for i in range(10):
        yaw = i * math.tau / 10 + rng.uniform(-0.15, 0.15)
        m.pinnate(top, yaw, rng.uniform(2.3, 2.8), "leaves_light" if i % 2 else "leaves",
                  rise=0.7, droop=1.9, pairs=9, leaflet_length=0.6, leaflet_width=0.12,
                  leaflet_steps=2, leaflet_angle=0.75, rachis_width=0.05)
    for i in range(3):  # old fronds hanging dry under the crown
        yaw = (i + 0.5) * math.tau / 3
        m.pinnate((top[0], top[1], top[2] - 0.15), yaw, 1.6, "bark_palm", rise=-0.3, droop=1.2,
                  pairs=6, leaflet_length=0.4, leaflet_width=0.08, leaflet_angle=0.4)
    _trunk_collider(col, height)


# Kept for compatibility: the classic broadleaf tree.
tree = tree_broadleaf


# --- undergrowth (visual only, no collision) ------------------------------------------


def _stems(m: MeshBuilder, rng: random.Random, count: int, reach: float, height: float) -> None:
    for i in range(count):
        a = i * math.tau / count + rng.uniform(-0.3, 0.3)
        m.branch([(0.0, 0.0, -0.05), _polar(a, reach * 0.5, height * 0.5), _polar(a, reach, height)],
                 [0.035, 0.025, 0.015], "tree_bark", segments=4)


def bush_a(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Dense rounded shrub."""
    rng = random.Random(61)
    _stems(m, rng, 3, 0.3, 0.4)
    m.leaf_clump((0.0, 0.0, 0.6), 0.55, GREEN, scale=(1.1, 1.1, 0.9), seed=61)
    for i in range(5):
        a = i * math.tau / 5 + rng.uniform(-0.3, 0.3)
        m.leaf_clump(_polar(a, 0.5, rng.uniform(0.32, 0.5)), rng.uniform(0.36, 0.44),
                     GREEN_DARK if i % 2 else GREEN, scale=(1.0, 1.0, 0.85), seed=62 + i,
                     subdivisions=2)


def bush_b(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Taller flowering shrub."""
    rng = random.Random(67)
    tones = ("leaves_dark", "herbs", "leaves_light")
    _stems(m, rng, 3, 0.25, 0.5)
    m.leaf_clump((0.0, 0.0, 0.95), 0.5, tones, scale=(1.0, 1.0, 1.2), seed=67)
    for i in range(3):
        a = i * math.tau / 3 + rng.uniform(-0.3, 0.3)
        m.leaf_clump(_polar(a, 0.35, 0.55), rng.uniform(0.42, 0.5), tones, seed=68 + i,
                     subdivisions=2)
    for i in range(14):  # small flowers dotted over the outside
        a = rng.uniform(0.0, math.tau)
        z = rng.uniform(0.55, 1.35)
        reach = 0.62 if z < 0.9 else 0.5 * math.sqrt(max(0.1, 1.0 - ((z - 0.95) / 0.65) ** 2))
        m.sphere(_polar(a, reach + 0.05, z), 0.05,
                 "leaves_ipe_pink" if i % 3 else "flower_white", subdivisions=1, smooth=True)


def fern(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(71)
    for i in range(11):
        yaw = i * math.tau / 11 + rng.uniform(-0.2, 0.2)
        m.pinnate((0.0, 0.0, 0.05), yaw, rng.uniform(0.9, 1.2), "leaves" if i % 3 else "herbs",
                  rise=1.2, droop=1.15, pairs=7, leaflet_length=0.26, leaflet_width=0.1,
                  leaflet_angle=1.0, rachis_width=0.025)
    # A young frond still curled up in the middle (fiddlehead).
    curl = [(0.0, 0.0, 0.0), (0.0, 0.02, 0.25), (0.02, 0.05, 0.4)]
    for k in range(6):
        a = k * 0.9
        curl.append((0.02 + 0.05 * math.sin(a) * (1 - k / 7), 0.05 + 0.05 * (1 - math.cos(a)) * (1 - k / 7),
                     0.45 + 0.04 * math.sin(a + 1.0)))
    m.branch(curl, [0.015] * (len(curl) - 1) + [0.022], "herbs", segments=5)


def plant_taioba(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Clump of big heart-shaped leaves on long stalks (taioba / elephant ear)."""
    rng = random.Random(83)
    for i in range(6):
        yaw = i * math.tau / 6 + rng.uniform(-0.25, 0.25)
        h = rng.uniform(0.55, 0.85)
        reach = rng.uniform(0.25, 0.4)
        tip = _polar(yaw, reach, h)
        m.branch([(0.0, 0.0, -0.03), _polar(yaw, reach * 0.3, h * 0.6), tip],
                 [0.025, 0.02, 0.014], "leaves", segments=4)
        m.leaf(tip, yaw, rng.uniform(0.0, 0.25), rng.uniform(0.6, 0.75), rng.uniform(0.5, 0.6),
               "leaves_broad", droop=0.45, fold=0.25, steps=5, shape="heart")


def plant_banana(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Small wild banana (bananeira-do-mato): soft green pseudo-trunk, long split leaves."""
    rng = random.Random(89)
    m.branch([(0.0, 0.0, -0.05), (0.02, 0.0, 0.5), (0.04, 0.02, 1.1)], [0.13, 0.11, 0.08],
             "banana_stem", segments=8)
    top = (0.04, 0.02, 1.1)
    for i in range(6):
        yaw = i * math.tau / 6 + rng.uniform(-0.3, 0.3)
        length = rng.uniform(1.3, 1.7)
        pitch = rng.uniform(0.5, 0.8)
        # Wind tears the blade: two halves, slightly apart, along the same midrib.
        for side in (-1.0, 1.0):
            m.leaf(top, yaw + side * 0.06, pitch, length, rng.uniform(0.2, 0.25), "banana_leaf",
                   droop=0.55, fold=0.1, steps=5)
    m.leaf((top[0], top[1], top[2] - 0.2), rng.uniform(0, math.tau), -0.9, 0.9, 0.3, "bark_palm",
           droop=0.2, fold=0.2, steps=3)  # a dead leaf hanging down


def grass_tuft(m: MeshBuilder, col: MeshBuilder | None) -> None:
    """Clump of thin arching grass blades."""
    rng = random.Random(97)
    for i in range(18):
        yaw = rng.uniform(0.0, math.tau)
        base = _polar(yaw, rng.uniform(0.0, 0.08), 0.0)
        m.leaf(base, yaw, rng.uniform(1.05, 1.4), rng.uniform(0.45, 0.75), rng.uniform(0.04, 0.06),
               "grass_tuft" if i % 3 else "leaves_light", droop=0.5, fold=0.0, steps=3,
               shape="blade")


def tree_stump(m: MeshBuilder, col: MeshBuilder | None) -> None:
    rng = random.Random(101)
    points = [(0.0, 0.0, -0.1), (0.0, 0.0, 0.12), (0.0, 0.0, 0.4)]
    m.branch(points, [0.42, 0.36, 0.28], "tree_bark", segments=9, wobble=0.06, seed=3)
    _roots(m, rng, 0.28, count=4)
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
    "door_panel": (door_panel, False),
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
    "plant_taioba": (plant_taioba, False),
    "plant_banana": (plant_banana, False),
    "grass_tuft": (grass_tuft, False),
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
