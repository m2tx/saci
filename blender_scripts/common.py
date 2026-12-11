"""Shared helpers for the headless Blender generators.

Coordinate convention (Blender space, converted by the glTF exporter):
    * 1 unit = 1 metre, Z up.
    * Blender +Y becomes Godot -Z, so the FRONT of every model faces Blender +Y
      (Godot forward). "North" = front = +Y, "South" = back = -Y,
      "East" = +X, "West" = -X.
    * Origin (0, 0, 0) is the centre of the model's base.

Run through `make assets`, never imported by Godot.
"""

from __future__ import annotations

import json
import math
import zlib
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

REPO_ROOT = Path(__file__).resolve().parent.parent
MODELS_DIR = REPO_ROOT / "assets" / "models"

# Base colour of each material (linear RGB). material() turns it into a tiling texture
# whose pattern comes from MATERIAL_PATTERN.
PALETTE: dict[str, tuple[float, float, float]] = {
    "wall_plaster": (0.90, 0.85, 0.72),
    "wall_wood": (0.55, 0.38, 0.22),
    "roof_tile": (0.70, 0.30, 0.20),
    "roof_thatch": (0.75, 0.65, 0.35),
    "floor_wood": (0.45, 0.30, 0.18),
    "floor_stone": (0.50, 0.50, 0.50),
    "stone": (0.42, 0.40, 0.38),
    "rock_dark": (0.30, 0.28, 0.27),
    "rock_cliff": (0.19, 0.18, 0.17),
    "furniture": (0.60, 0.42, 0.25),
    "fabric": (0.70, 0.20, 0.20),
    "bed_sheet": (0.85, 0.85, 0.80),
    "metal": (0.30, 0.30, 0.33),
    "iron_hot": (0.90, 0.35, 0.10),
    "brick": (0.65, 0.30, 0.22),
    "fruit_orange": (0.95, 0.60, 0.10),
    "fruit_green": (0.40, 0.70, 0.20),
    "fruit_red": (0.80, 0.15, 0.10),
    "bread": (0.85, 0.60, 0.30),
    "herbs": (0.30, 0.60, 0.25),
    "leaves": (0.20, 0.45, 0.15),
    "leaves_dark": (0.09, 0.27, 0.08),
    "leaves_light": (0.36, 0.58, 0.18),
    "leaves_ipe": (0.95, 0.75, 0.08),
    "leaves_ipe_pink": (0.92, 0.42, 0.62),
    "leaves_silver": (0.55, 0.66, 0.50),
    "bark": (0.22, 0.14, 0.08),
    "bark_light": (0.62, 0.58, 0.50),
    "bark_palm": (0.45, 0.36, 0.26),
    "firewood": (0.55, 0.35, 0.18),
    "straw": (0.85, 0.75, 0.40),
    "fence": (0.50, 0.35, 0.20),
    "lamp_glow": (1.00, 0.85, 0.40),
    # Building identity (Stage 11): lime-washed plaster colours, painted trims and bands.
    "plaster_white": (0.85, 0.84, 0.78),
    "plaster_ochre": (0.78, 0.47, 0.13),
    "plaster_pink": (0.80, 0.46, 0.42),
    "plaster_blue": (0.36, 0.53, 0.76),
    "barrado_red": (0.42, 0.09, 0.06),
    "barrado_blue": (0.08, 0.20, 0.48),
    "barrado_green": (0.10, 0.30, 0.14),
    "trim_white": (0.86, 0.86, 0.83),
    "trim_blue": (0.07, 0.19, 0.50),
    "trim_green": (0.09, 0.30, 0.13),
    "trim_red": (0.45, 0.08, 0.06),
    "wall_wood_green": (0.22, 0.42, 0.24),
    "wall_log": (0.42, 0.28, 0.16),
    "wall_taipa": (0.50, 0.32, 0.19),
    "wall_masonry": (0.46, 0.43, 0.39),
    "wall_base": (0.26, 0.23, 0.20),
    "roof_tile_dark": (0.48, 0.20, 0.13),
    # Scenery (Stage 12): lake shore and the forested mountains on the horizon.
    "lake_bed": (0.10, 0.09, 0.06),
    "mud": (0.22, 0.16, 0.09),
    "grass_bank": (0.17, 0.30, 0.10),
    "reed": (0.30, 0.42, 0.14),
    "reed_head": (0.22, 0.12, 0.05),
    "forest_canopy": (0.035, 0.11, 0.03),
    "forest_canopy_light": (0.07, 0.16, 0.04),
    "rock_mountain": (0.07, 0.075, 0.05),
    # Characters (Stage 14): near-white slots that Godot tints per NPC (albedo_color × texture),
    # plus fixed materials for eyes and trade accessories.
    "skin": (0.92, 0.92, 0.92),
    "hair": (0.92, 0.92, 0.92),
    "shirt": (0.92, 0.92, 0.92),
    "pants": (0.92, 0.92, 0.92),
    "shoes": (0.92, 0.92, 0.92),
    "accent": (0.92, 0.92, 0.92),
    "accent_knit": (0.92, 0.92, 0.92),  # Stage 39: knitted accent (wool cap), tinted as `accent`
    "skin_shade": (0.92, 0.92, 0.92),  # Stage 40: ear hollows, nostrils; tinted darker than skin
    "eye_dark": (0.02, 0.015, 0.01),
    "apron_white": (0.82, 0.80, 0.74),
    "leather": (0.24, 0.13, 0.06),
    "eye_white": (0.85, 0.84, 0.80),
    # The Saci (Stage 15): fixed colours, not tinted in Godot.
    "saci_skin": (0.12, 0.065, 0.04),
    "saci_cap": (0.72, 0.035, 0.025),
    "saci_shorts": (0.50, 0.05, 0.035),
    "saci_pipe": (0.40, 0.22, 0.10),
    # Stage 41: ear hollows and nostrils, the tongue.
    "saci_skin_shade": (0.065, 0.032, 0.02),
    "saci_tongue": (0.55, 0.12, 0.12),
    # Stage 16 accessories.
    "cloth_white": (0.86, 0.85, 0.81),
    "brass": (0.60, 0.42, 0.12),
    "beads_red": (0.62, 0.04, 0.03),
    # Stage 40 clothing details.
    "button": (0.30, 0.20, 0.11),
    "sole": (0.07, 0.05, 0.04),
    # Stage 18 village props.
    "sack": (0.42, 0.33, 0.20),
    "water": (0.10, 0.22, 0.28),
    # Stage 32: the fisherman's tent and gear.
    "canvas": (0.72, 0.66, 0.50),
    "bamboo": (0.70, 0.62, 0.36),
    "fishing_line": (0.90, 0.90, 0.86),
    "fish": (0.55, 0.60, 0.62),
}

# Texture pattern per material; anything missing uses "plain".
MATERIAL_PATTERN: dict[str, str] = {
    "wall_plaster": "plaster",
    "wall_wood": "planks", "floor_wood": "planks", "furniture": "planks",
    "fence": "planks", "firewood": "planks",
    "roof_tile": "tiles",
    "roof_thatch": "thatch", "straw": "thatch",
    "brick": "bricks",
    "floor_stone": "stones", "stone": "rock", "rock_dark": "rock", "rock_cliff": "rock",
    "bark": "bark", "bark_light": "bark", "bark_palm": "bark",
    "leaves": "leaves", "leaves_dark": "leaves", "leaves_light": "leaves",
    "leaves_ipe": "leaves", "leaves_ipe_pink": "leaves", "leaves_silver": "leaves",
    "herbs": "leaves",
    "fabric": "plaster", "bed_sheet": "plaster", "bread": "plaster", "sack": "plaster",
    "canvas": "plaster",
    "plaster_white": "plaster_wall", "plaster_ochre": "plaster_wall",
    "plaster_pink": "plaster_wall", "plaster_blue": "plaster_wall",
    "barrado_red": "plaster_wall", "barrado_blue": "plaster_wall", "barrado_green": "plaster_wall",
    "trim_white": "painted", "trim_blue": "painted", "trim_green": "painted",
    "trim_red": "painted", "wall_wood_green": "painted",
    "wall_log": "logs", "wall_taipa": "taipa",
    "wall_masonry": "masonry", "wall_base": "masonry",
    "roof_tile_dark": "tiles_moss",
    "lake_bed": "silt", "mud": "wet_earth", "grass_bank": "leaves",
    "reed": "leaves", "forest_canopy": "leaves", "forest_canopy_light": "leaves",
}
# Character materials (Stage 39), merged into MATERIAL_PATTERN only by
# generate_characters.py: it runs in its own Blender process, so the props and buildings that
# share `leather` keep their textures. Character patterns average a brightness of 1, so the
# Godot tint (albedo_color × texture) keeps its colour.
CHARACTER_PATTERN: dict[str, str] = {
    # Skin stays plain (one texel): its faint mottling did not pay for the UV-seam vertex
    # splits over the head, hands and limbs (Stage 40).
    "hair": "hair_strands",
    "shirt": "cloth", "pants": "cloth", "accent": "cloth", "cloth_white": "cloth",
    "apron_white": "cloth", "saci_shorts": "cloth",
    "accent_knit": "knit", "saci_cap": "knit",
    "shoes": "leather_grain", "leather": "leather_grain",
}
# Patterns that also get a normal map (relief from their brightness field) and its strength.
NORMAL_STRENGTH: dict[str, float] = {
    "planks": 2.5, "bricks": 4.0, "stones": 4.0, "rock": 3.0, "tiles": 4.0, "tiles_moss": 4.0,
    "thatch": 3.0, "bark": 3.0, "plaster_wall": 1.5, "painted": 2.0, "logs": 5.0,
    "taipa": 2.5, "masonry": 5.0, "silt": 1.5, "wet_earth": 2.0,
    "cloth": 0.6, "knit": 0.5, "leather_grain": 0.8, "hair_strands": 1.2,
}
# Colour revealed where a pattern's accent mask is set (fallen plaster, chipped paint...).
ACCENT_COLOR: dict[str, tuple[float, float, float]] = {
    "plaster_wall": (0.50, 0.30, 0.18),  # adobe / brick under the plaster
    "painted": (0.40, 0.27, 0.15),  # bare wood under the paint
    "taipa": (0.70, 0.58, 0.28),  # straw in the mud
    "tiles_moss": (0.12, 0.22, 0.06),  # moss
    "silt": (0.07, 0.10, 0.04),  # algae film on the lake bed
    "wet_earth": (0.36, 0.30, 0.20),  # dry, paler crust above the waterline
}
TEXTURE_SIZE = 512
# World size covered by one texture tile (box-projected UVs, see MeshBuilder.to_object).
TEXTURE_TILE_METRES = 1.5

DOOR_BOTTOM, DOOR_TOP = 0.0, 2.1
WINDOW_BOTTOM, WINDOW_TOP = 0.9, 1.8


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name: str) -> bpy.types.Material:
    """Material with a generated, packed albedo texture (exported into the .glb)."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    color = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    if mat.node_tree is None:
        mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
        tex = nodes.new("ShaderNodeTexImage")
        albedo, normal = _texture_images(name, color)
        tex.image = albedo
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if normal is not None:
            normal_tex = nodes.new("ShaderNodeTexImage")
            normal_tex.image = normal
            normal_map = nodes.new("ShaderNodeNormalMap")
            mat.node_tree.links.new(normal_tex.outputs["Color"], normal_map.inputs["Color"])
            mat.node_tree.links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


# --- procedural textures --------------------------------------------------------------


def _tile_noise(rng: np.random.Generator, size: int, cells_u: int, cells_v: int) -> np.ndarray:
    """Tiling value noise in [0, 1], shape (size, size) indexed [v, u]."""
    grid = rng.random((cells_v, cells_u))
    def axis(cells: int):
        x = np.arange(size) * cells / size
        i0 = np.floor(x).astype(int)
        f = x - i0
        f = f * f * (3.0 - 2.0 * f)
        return i0 % cells, (i0 + 1) % cells, f
    v0, v1, fv = axis(cells_v)
    u0, u1, fu = axis(cells_u)
    a = grid[v0][:, u0] * (1 - fu) + grid[v0][:, u1] * fu
    b = grid[v1][:, u0] * (1 - fu) + grid[v1][:, u1] * fu
    return a * (1 - fv[:, None]) + b * fv[:, None]


def _fbm(rng: np.random.Generator, size: int, cells_u: int, cells_v: int,
         octaves: int = 4) -> np.ndarray:
    total = np.zeros((size, size))
    weight, norm = 1.0, 0.0
    for _ in range(octaves):
        total += _tile_noise(rng, size, cells_u, cells_v) * weight
        norm += weight
        weight *= 0.5
        cells_u, cells_v = cells_u * 2, cells_v * 2
    return total / norm


def _cells(size: int, rows: int, cols: int, stagger: float):
    """Row/column index and in-cell coordinates (0..1) for a staggered grid."""
    v = np.arange(size)[:, None] * rows / size
    row = np.floor(v).astype(int)
    u = np.arange(size)[None, :] * cols / size + (row % 2) * stagger
    col = np.floor(u).astype(int) % cols
    return row % rows, col, v - row, u - np.floor(u)


def _jitter(rng: np.random.Generator, row, col, rows: int, cols: int,
            amount: float, hue: float) -> np.ndarray:
    """Per-cell brightness and slight per-channel tint, shape (size, size, 3)."""
    value = 1.0 + (rng.random((rows, cols)) - 0.5) * 2.0 * amount
    tint = 1.0 + (rng.random((rows, cols, 3)) - 0.5) * 2.0 * hue
    return (value[..., None] * tint)[row, col]


def _pattern(kind: str, rng: np.random.Generator, n: int):
    """Returns (brightness (n, n), tint (n, n, 3) or None, accent mix (n, n) or None)."""
    fine = _fbm(rng, n, 8, 8)
    if kind == "planks":
        rows = 8
        row, _, fv, _ = _cells(n, rows, 1, 0.0)
        grain = _fbm(rng, n, 2, 48, 3)
        seam = np.clip(np.minimum(fv, 1 - fv) * 18.0, 0.0, 1.0)
        bright = (0.82 + 0.3 * grain) * (0.55 + 0.45 * seam)
        return bright, _jitter(rng, row, np.zeros_like(row), rows, 1, 0.12, 0.05), None
    if kind in ("bricks", "stones"):
        rows, cols = (10, 5) if kind == "bricks" else (5, 3)
        row, col, fv, fu = _cells(n, rows, cols, 0.5)
        edge = np.minimum(np.minimum(fv, 1 - fv) * rows, np.minimum(fu, 1 - fu) * cols)
        mortar = np.clip(edge * (14.0 if kind == "bricks" else 7.0) - 0.4, 0.0, 1.0)
        bright = (0.8 + 0.35 * fine) * (0.45 + 0.55 * mortar)
        return bright, _jitter(rng, row, col, rows, cols, 0.14, 0.025), None
    if kind == "rock":
        # Natural rock: large mottling, branching cracks, warm lichen patches.
        big = _fbm(rng, n, 3, 3)
        cracks = np.clip(np.abs(_fbm(rng, n, 5, 5, 3) - 0.5) * 22.0, 0.0, 1.0)
        bright = (0.7 + 0.5 * big) * (0.5 + 0.5 * cracks) * (0.9 + 0.2 * fine)
        lichen = np.clip((_fbm(rng, n, 4, 4) - 0.6) * 4.0, 0.0, 0.5)
        return bright, None, lichen
    if kind == "tiles":
        rows, cols = 10, 8
        row, col, fv, fu = _cells(n, rows, cols, 0.5)
        curve = 0.75 + 0.25 * np.sin(fu * math.pi)
        shadow = 0.6 + 0.4 * np.clip(fv * 6.0, 0.0, 1.0)
        bright = curve * shadow * (0.85 + 0.25 * fine)
        return bright, _jitter(rng, row, col, rows, cols, 0.12, 0.05), None
    if kind == "thatch":
        strands = _fbm(rng, n, 64, 3, 3)
        row, _, fv, _ = _cells(n, 6, 1, 0.0)
        bright = (0.65 + 0.55 * strands) * (0.7 + 0.3 * fv)
        return bright, _jitter(rng, row, np.zeros_like(row), 6, 1, 0.06, 0.04), None
    if kind == "bark":
        streaks = _fbm(rng, n, 24, 2, 3)
        bright = 0.6 + 0.6 * streaks * (0.7 + 0.3 * fine)
        return bright, None, None
    if kind == "leaves":
        blotch = _fbm(rng, n, 6, 6)
        speck = _tile_noise(rng, n, 48, 48)
        accent = np.clip((blotch - 0.5) * 5.0, 0.0, 1.0)
        bright = 0.75 + 0.35 * speck
        return bright, None, accent
    if kind == "plaster":
        return 0.9 + 0.18 * _fbm(rng, n, 4, 4), None, None
    if kind == "plaster_wall":
        # Lime wash: soft mottling, darker hairline cracks, patches of fallen plaster.
        mottle = _fbm(rng, n, 4, 4)
        line = np.clip(np.abs(_fbm(rng, n, 8, 8, 5) - 0.5) * 150.0, 0.0, 1.0)
        gate = np.clip((_fbm(rng, n, 3, 3) - 0.56) * 8.0, 0.0, 1.0)
        cracks = 1.0 - (1.0 - line) * gate
        bright = (0.88 + 0.2 * mottle) * (0.8 + 0.2 * cracks) * (0.97 + 0.06 * fine)
        patches = np.clip((_fbm(rng, n, 3, 3, 5) - 0.68) * 10.0, 0.0, 1.0)
        bright *= 1.0 - 0.15 * patches
        return bright, None, patches
    if kind == "painted":
        # Painted planks: wood grain shows through faintly, paint chips reveal bare wood.
        rows = 6
        row, _, fv, _ = _cells(n, rows, 1, 0.0)
        grain = _fbm(rng, n, 2, 40, 3)
        seam = np.clip(np.minimum(fv, 1 - fv) * 20.0, 0.0, 1.0)
        bright = (0.9 + 0.12 * grain) * (0.6 + 0.4 * seam)
        chips = np.clip((_fbm(rng, n, 10, 10, 4) - 0.66) * 9.0, 0.0, 1.0)
        return bright, _jitter(rng, row, np.zeros_like(row), rows, 1, 0.05, 0.02), chips
    if kind == "logs":
        rows = 5
        row, _, fv, _ = _cells(n, rows, 1, 0.0)
        round_ = np.sqrt(np.clip(np.sin(fv * math.pi), 0.0, 1.0))
        grain = _fbm(rng, n, 3, 56, 3)
        gap = np.clip(np.minimum(fv, 1 - fv) * 14.0, 0.0, 1.0)
        bright = (0.45 + 0.6 * round_) * (0.8 + 0.3 * grain) * (0.35 + 0.65 * gap)
        return bright, _jitter(rng, row, np.zeros_like(row), rows, 1, 0.14, 0.05), None
    if kind == "taipa":
        # Wattle and daub: lumpy mud over a stick lattice, flecks of straw.
        lumps = _fbm(rng, n, 5, 5)
        _, _, fv, fu = _cells(n, 5, 4, 0.0)
        sticks = np.minimum(np.minimum(fv, 1 - fv) * 5, np.minimum(fu, 1 - fu) * 4)
        wobble = _fbm(rng, n, 8, 8, 3) - 0.5
        sticks = 0.93 + 0.07 * np.clip(sticks * 6.0 + wobble * 3.0, 0.0, 1.0)
        bright = (0.65 + 0.55 * lumps) * sticks * (0.85 + 0.3 * fine)
        straw = np.clip((_tile_noise(rng, n, 96, 32) - 0.8) * 6.0, 0.0, 0.9)
        return bright, None, straw
    if kind == "masonry":
        # Irregular rubble stone: warped staggered cells, deep mortar joints.
        rows, cols = 6, 4
        warp = (_fbm(rng, n, 4, 4, 3) - 0.5) * 0.35
        v = (np.arange(n)[:, None] / n + warp) * rows
        row = np.floor(v).astype(int)
        u = (np.arange(n)[None, :] / n + (_fbm(rng, n, 4, 4, 3) - 0.5) * 0.25) * cols + (row % 2) * 0.5
        col = np.floor(u).astype(int)
        fv, fu = v - row, u - col
        edge = np.minimum(np.minimum(fv, 1 - fv) * rows, np.minimum(fu, 1 - fu) * cols)
        mortar = np.clip(edge * 6.0 - 0.35, 0.0, 1.0)
        bulge = np.sqrt(np.clip(edge * 2.0, 0.0, 1.0))
        bright = (0.75 + 0.4 * fine) * (0.4 + 0.6 * mortar) * (0.85 + 0.15 * bulge)
        return bright, _jitter(rng, row % rows, col % cols, rows, cols, 0.18, 0.04), None
    if kind == "silt":
        # Lake bed: soft settled mud, no structure; a few half-buried pebbles and algae.
        mottle = _fbm(rng, n, 3, 3)
        pebbles = np.clip((_fbm(rng, n, 20, 20, 2) - 0.68) * 6.0, 0.0, 1.0)
        bright = (0.8 + 0.35 * mottle) * (0.95 + 0.1 * fine) * (1.0 + 0.25 * pebbles)
        algae = np.clip((_fbm(rng, n, 4, 4) - 0.55) * 3.0, 0.0, 0.6)
        return bright, None, algae
    if kind == "wet_earth":
        # Bare muddy bank, like the village's dirt roads: lumps, darker wet hollows,
        # scattered grit, paler dry crust in patches.
        lumps = _fbm(rng, n, 6, 6)
        hollows = np.clip((_fbm(rng, n, 3, 3) - 0.55) * 4.0, 0.0, 1.0)
        grit = _tile_noise(rng, n, 64, 64)
        bright = (0.75 + 0.45 * lumps) * (1.0 - 0.3 * hollows) * (0.9 + 0.2 * grit)
        crust = np.clip((_fbm(rng, n, 4, 4) - 0.6) * 3.0, 0.0, 0.5) * (1.0 - hollows)
        return bright, None, crust
    if kind in ("skin", "cloth", "knit", "leather_grain", "hair_strands"):
        bright = _character_pattern(kind, rng, n, fine)
        return bright / float(bright.mean()), None, None
    if kind == "tiles_moss":
        bright, tint, _ = _pattern("tiles", rng, n)
        moss = np.clip((_fbm(rng, n, 4, 4) - 0.6) * 4.0, 0.0, 0.7) * np.clip(bright - 0.5, 0.0, 1.0)
        return bright, tint, moss
    return 0.94 + 0.12 * fine, None, None


def _character_pattern(kind: str, rng: np.random.Generator, n: int, fine: np.ndarray) -> np.ndarray:
    """Subtle close-range detail for the characters (Stage 39), brightness only."""
    if kind == "skin":
        # Faint warm mottling; no relief.
        return 0.97 + 0.06 * _fbm(rng, n, 4, 4)
    if kind == "cloth":
        # Plain weave: threads alternate over and under on a checker of cells.
        cells = 24
        row, col, fv, fu = _cells(n, cells, cells, 0.0)
        over = (row + col) % 2 == 0
        weave = np.where(over, np.sin(np.pi * fv), np.sin(np.pi * fu))
        return (0.92 + 0.08 * weave) * (0.96 + 0.08 * fine)
    if kind == "knit":
        # Stockinette: columns of V-shaped stitches.
        rows, cols = 14, 14
        _row, _col, fv, fu = _cells(n, rows, cols, 0.0)
        leg = np.abs(fu - 0.5) * 2.0  # 0 in the middle of the column, 1 at its edges
        stitch = np.sin(np.pi * np.clip(fv + 0.45 * (1.0 - leg), 0.0, 1.0))
        bump = np.sin(np.pi * fu) * (0.55 + 0.45 * stitch)
        return (0.8 + 0.22 * bump) * (0.95 + 0.1 * fine)
    if kind == "leather_grain":
        pores = np.clip((_tile_noise(rng, n, 72, 72) - 0.72) * 4.0, 0.0, 1.0)
        return (0.88 + 0.16 * _fbm(rng, n, 6, 6)) * (1.0 - 0.12 * pores)
    # hair_strands: long strands run along v (down the head on the box-projected sides).
    strands = _fbm(rng, n, 96, 3, 3)
    return (0.8 + 0.3 * strands) * (0.96 + 0.08 * fine)


def _linear_to_srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def _texture_images(name: str, color):
    """Packed albedo image and, for relief patterns, a tangent-space normal map (or None)."""
    image = bpy.data.images.get(f"{name}_albedo")
    if image is not None:
        return image, bpy.data.images.get(f"{name}_normal")
    n = TEXTURE_SIZE
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    kind = MATERIAL_PATTERN.get(name, "plain")
    bright, tint, accent = _pattern(kind, rng, n)
    base = np.array(color)
    rgb = np.broadcast_to(base, (n, n, 3)).copy()
    if accent is not None:
        if kind in ACCENT_COLOR:
            other = np.array(ACCENT_COLOR[kind])
        else:
            # Leaves: blend towards a lighter, yellower variant of the base colour.
            other = np.clip(base * np.array([1.45, 1.3, 0.9]) + 0.03, 0.0, 1.0)
        rgb = rgb * (1 - accent[..., None]) + other * accent[..., None]
    rgb *= bright[..., None]
    if tint is not None:
        rgb *= tint
    pixels = np.ones((n, n, 4), dtype=np.float32)
    pixels[..., :3] = _linear_to_srgb(rgb)
    image = _packed_image(f"{name}_albedo", pixels)
    normal = None
    if kind in NORMAL_STRENGTH:
        normal = _packed_image(f"{name}_normal", _normal_pixels(bright, NORMAL_STRENGTH[kind]))
        normal.colorspace_settings.name = "Non-Color"
    return image, normal


def _normal_pixels(height: np.ndarray, strength: float) -> np.ndarray:
    """Tiling tangent-space (OpenGL, +Y up) normal map from a height field indexed [v, u]."""
    n = height.shape[0]
    h = height / max(float(height.max()), 1e-6)
    du = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * n / 64.0
    dv = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * n / 64.0
    normal = np.stack([-du * strength, -dv * strength, np.ones_like(h)], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    pixels = np.ones((n, n, 4), dtype=np.float32)
    pixels[..., :3] = normal * 0.5 + 0.5
    return pixels


def _packed_image(name: str, pixels: np.ndarray) -> bpy.types.Image:
    n = pixels.shape[0]
    image = bpy.data.images.new(name, n, n, alpha=False)
    image.pixels.foreach_set(pixels.ravel())
    image.file_format = "PNG"
    image.pack()
    return image


def _faces_of(verts: list) -> set:
    return {f for v in verts for f in v.link_faces}


class MeshBuilder:
    """Accumulates primitives into one bmesh, with per-face materials."""

    def __init__(self) -> None:
        self.bm = bmesh.new()
        self.materials: list[str] = []

    def is_empty(self) -> bool:
        return len(self.bm.verts) == 0

    def _assign(self, faces, mat: str) -> None:
        if mat not in self.materials:
            self.materials.append(mat)
        index = self.materials.index(mat)
        for face in faces:
            face.material_index = index

    def box(self, center, size, mat: str) -> None:
        """Axis-aligned box. `center` and `size` are (x, y, z)."""
        matrix = Matrix.LocRotScale(Vector(center), None, Vector(size))
        result = bmesh.ops.create_cube(self.bm, size=1.0, matrix=matrix)
        self._assign(_faces_of(result["verts"]), mat)

    def box_minmax(self, lo, hi, mat: str) -> None:
        lo, hi = Vector(lo), Vector(hi)
        self.box((lo + hi) / 2.0, hi - lo, mat)

    def cylinder(self, base, radius: float, height: float, mat: str,
                 segments: int = 10, radius_top: float | None = None,
                 axis: str = "z") -> None:
        """Cylinder (or cone) standing on `base` along the given axis."""
        top = radius if radius_top is None else radius_top
        rotation = {
            "z": Matrix.Identity(3),
            "x": Matrix.Rotation(math.radians(90), 3, "Y"),
            "y": Matrix.Rotation(math.radians(-90), 3, "X"),
        }[axis]
        offset = rotation @ Vector((0.0, 0.0, height / 2.0))
        matrix = Matrix.Translation(Vector(base) + offset) @ rotation.to_4x4()
        result = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segments,
            radius1=radius, radius2=top, depth=height, matrix=matrix)
        self._assign(_faces_of(result["verts"]), mat)

    def sphere(self, center, radius: float, mat: str, scale=(1.0, 1.0, 1.0),
               subdivisions: int = 1) -> None:
        matrix = Matrix.LocRotScale(Vector(center), None, Vector(scale))
        result = bmesh.ops.create_icosphere(
            self.bm, subdivisions=subdivisions, radius=radius, matrix=matrix)
        self._assign(_faces_of(result["verts"]), mat)

    def blob(self, center, radius: float, mat: str, scale=(1.0, 1.0, 1.0),
             roughness: float = 0.25, seed: float = 0.0, subdivisions: int = 2) -> None:
        """Icosphere pushed in and out by smooth noise: an irregular leaf clump."""
        matrix = Matrix.Diagonal(Vector(scale)).to_4x4()
        result = bmesh.ops.create_icosphere(
            self.bm, subdivisions=subdivisions, radius=radius, matrix=matrix)
        offset = Vector((seed * 7.31, seed * 3.17, seed * 5.53))
        for v in result["verts"]:
            n = noise.noise(v.co * (2.2 / radius) + offset)
            v.co = v.co * (1.0 + roughness * n) + Vector(center)
        self._assign(_faces_of(result["verts"]), mat)

    def limb(self, start, end, radius: float, mat: str, radius_end: float | None = None,
             segments: int = 8) -> None:
        """Tapered cylinder from `start` to `end`: branches, roots, curved trunks."""
        a, b = Vector(start), Vector(end)
        direction = b - a
        rotation = Vector((0.0, 0.0, 1.0)).rotation_difference(direction.normalized())
        matrix = Matrix.Translation((a + b) / 2.0) @ rotation.to_matrix().to_4x4()
        result = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segments, radius1=radius,
            radius2=radius if radius_end is None else radius_end,
            depth=direction.length, matrix=matrix)
        self._assign(_faces_of(result["verts"]), mat)

    def frond(self, base, yaw: float, length: float, width: float, mat: str,
              rise: float = 0.3, droop: float = 0.9, steps: int = 6) -> None:
        """Flat drooping leaf strip (rendered double-sided): palm and fern fronds."""
        forward = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        side = Vector((-forward.y, forward.x, 0.0))
        verts = []
        for i in range(steps + 1):
            t = i / steps
            p = Vector(base) + forward * length * t + Vector((0.0, 0.0, rise * t - droop * t * t))
            w = width * math.sin(math.pi * min(0.95, 0.15 + t)) * 0.5
            verts += [p - side * w, p + side * w]
        faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(steps)]
        self.polyhedron(verts, faces, mat)

    def polyhedron(self, verts, faces, mat: str | list[str]) -> None:
        """Faces over shared vertices; `mat` is one material, or one per face."""
        bm_verts = [self.bm.verts.new(v) for v in verts]
        new_faces = [self.bm.faces.new([bm_verts[i] for i in f]) for f in faces]
        if isinstance(mat, str):
            self._assign(new_faces, mat)
        else:
            for face, face_mat in zip(new_faces, mat, strict=True):
                self._assign([face], face_mat)

    def to_object(self, name: str) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self._box_project_uvs()
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        for mat in self.materials:
            mesh.materials.append(material(mat))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


    def _box_project_uvs(self) -> None:
        """Each face takes the UVs of the axis plane it faces most: constant texel
        density in metres on every model, without hand-made UVs."""
        uv_layer = self.bm.loops.layers.uv.verify()
        for face in self.bm.faces:
            n = face.normal
            axis = max(range(3), key=lambda i: abs(n[i]))
            for loop in face.loops:
                co = loop.vert.co
                uv = {0: (co.y, co.z), 1: (co.x, co.z), 2: (co.x, co.y)}[axis]
                loop[uv_layer].uv = (uv[0] / TEXTURE_TILE_METRES, uv[1] / TEXTURE_TILE_METRES)


def add_empty(name: str, location, yaw_degrees: float = 0.0) -> bpy.types.Object:
    """Empty exported as a Node3D. Identity yaw faces Godot -Z (Blender +Y)."""
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "ARROWS"
    obj.location = Vector(location)
    obj.rotation_euler = (0.0, 0.0, math.radians(yaw_degrees))
    bpy.context.scene.collection.objects.link(obj)
    return obj


def merged_collision(name: str, sources: list[bpy.types.Object]) -> bpy.types.Object | None:
    """Joins the source meshes into one `-colonly` object.

    Godot's importer turns it into a StaticBody3D with a trimesh shape named
    without the suffix (e.g. `bakery_col`) and drops the visible mesh.
    """
    bm = bmesh.new()
    for src in sources:
        if src is not None:
            bm.from_mesh(src.data)
    if len(bm.verts) == 0:
        bm.free()
        return None
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{name}-colonly", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def noise2(x: float, y: float, scale: float, seed: float) -> float:
    """Smooth 2D noise in about -1..1 (Blender's Perlin noise on a 3D slice)."""
    return noise.noise(Vector((x * scale + seed * 7.31, y * scale + seed * 3.17, seed * 5.53)))


def fbm2(x: float, y: float, scale: float, seed: float, octaves: int = 3) -> float:
    total, amplitude = 0.0, 1.0
    for i in range(octaves):
        total += amplitude * noise2(x, y, scale * 2 ** i, seed + i)
        amplitude *= 0.5
    return total


def ridged2(x: float, y: float, scale: float, seed: float) -> float:
    """0..1 noise with sharp crests: ridges and gullies down the slopes."""
    return 1.0 - abs(fbm2(x, y, scale, seed))


def export_glb(path: Path, animations: bool = False) -> None:
    """Exports the scene. With `animations`, every action becomes one glTF animation
    named after it (skinned characters); otherwise no animation data is written."""
    path.parent.mkdir(parents=True, exist_ok=True)
    extra = {}
    if animations:
        extra = {
            "export_animations": True,
            "export_animation_mode": "ACTIONS",
            "export_skins": True,
            "export_force_sampling": True,
            "export_def_bones": False,
            "export_anim_single_armature": True,
        }
    else:
        extra = {"export_animations": False}
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
        use_selection=False,
        **extra,
    )
    print(f"exported {path.relative_to(REPO_ROOT)}")


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
    print(f"wrote {path.relative_to(REPO_ROOT)}")
