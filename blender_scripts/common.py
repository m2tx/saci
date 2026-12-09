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
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
MODELS_DIR = REPO_ROOT / "assets" / "models"

# Whitebox palette: one flat colour per material (linear RGB).
PALETTE: dict[str, tuple[float, float, float]] = {
    "wall_plaster": (0.90, 0.85, 0.72),
    "wall_wood": (0.55, 0.38, 0.22),
    "roof_tile": (0.70, 0.30, 0.20),
    "roof_thatch": (0.75, 0.65, 0.35),
    "floor_wood": (0.45, 0.30, 0.18),
    "floor_stone": (0.50, 0.50, 0.50),
    "stone": (0.42, 0.40, 0.38),
    "rock_dark": (0.30, 0.28, 0.27),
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
    "bark": (0.35, 0.22, 0.12),
    "firewood": (0.55, 0.35, 0.18),
    "straw": (0.85, 0.75, 0.40),
    "fence": (0.50, 0.35, 0.20),
    "lamp_glow": (1.00, 0.85, 0.40),
}

DOOR_BOTTOM, DOOR_TOP = 0.0, 2.1
WINDOW_BOTTOM, WINDOW_TOP = 0.9, 1.8


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name: str) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    color = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
    return mat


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

    def polyhedron(self, verts, faces, mat: str) -> None:
        bm_verts = [self.bm.verts.new(v) for v in verts]
        new_faces = [self.bm.faces.new([bm_verts[i] for i in f]) for f in faces]
        self._assign(new_faces, mat)

    def to_object(self, name: str) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        for mat in self.materials:
            mesh.materials.append(material(mat))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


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


def export_glb(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        use_selection=False,
    )
    print(f"exported {path.relative_to(REPO_ROOT)}")


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")
    print(f"wrote {path.relative_to(REPO_ROOT)}")
