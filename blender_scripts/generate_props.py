"""Generates whitebox props: stealable items, furniture, firewood piles and trees.

Usage: blender --background --factory-startup --python blender_scripts/generate_props.py

Each prop is exported to assets/models/props/<name>.glb with one visible mesh
named <name>. Static props also carry a `<name>_col` StaticBody3D (from a
`-colonly` object). Stealable items (axe, bread, fruit_crate, scale, lantern)
have no collision: Godot wraps them in their own interactable body.
Origin is the centre of the base; front faces Godot -Z.
"""

from __future__ import annotations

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


def tree(m: MeshBuilder, col: MeshBuilder | None) -> None:
    m.cylinder((0.0, 0.0, 0.0), 0.25, 3.2, "bark", radius_top=0.18)
    m.sphere((0.0, 0.0, 3.8), 1.6, "leaves", scale=(1.0, 1.0, 0.9))
    m.sphere((0.8, 0.4, 3.2), 1.0, "leaves")
    m.sphere((-0.7, -0.5, 3.4), 1.1, "leaves")
    col.cylinder((0.0, 0.0, 0.0), 0.3, 3.2, "bark", segments=8)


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
    "anvil": (anvil, True),
    "bed": (bed, True),
    "firewood_full": (firewood_full, True),
    "firewood_medium": (firewood_medium, True),
    "firewood_low": (firewood_low, True),
    "tree": (tree, True),
    "tree_stump": (tree_stump, True),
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
