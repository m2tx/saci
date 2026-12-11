"""Skeletons, rigid skinning and keyframed clips for the characters (Stage 14).

Coordinates follow common.py: Z up, front = Blender +Y (Godot -Z), origin between the feet.

* `build_armature(bones)` makes an armature object from (name, head, tail, parent) tuples.
* `SkinnedBuilder` wraps a MeshBuilder: primitives added before `bind(bone)` are fully
  weighted to that bone (rigid parts); `bind_chain(bones, joints, radius)` blends them
  between neighbouring bones across each joint (Stage 39: continuous limbs and torso, no
  seams at the joints; never more than two bones per vertex).
* `add_clip(armature, name, frames, pose_at, samples)` keys every bone of every sampled
  pose into one action named `name` (one glTF animation per action on export).

Poses are written in armature axes, relative to the rest pose and assuming the parent is
at rest: {bone: (rx, ry, rz) degrees}, X = side axis (+X swings a hanging limb forward),
Y = forward axis, Z = up axis (turns). `"root_offset"` moves the hips (metres).
"""

from __future__ import annotations

import math

import bpy
from mathutils import Euler, Vector

import common
from common import MeshBuilder

ROOT_OFFSET = "root_offset"
# Edges whose faces meet at more than this (degrees) are shaded hard: box edges, cylinder caps.
SHARP_ANGLE = 62.0
# World size of one texture tile on a character (box-projected UVs, as on the buildings but
# much finer): cloth weave, knit, leather grain and hair strands read at close range.
CHARACTER_TILE_METRES = 0.25


def joint_axes(points: list) -> list[Vector]:
    """Per point of a polyline, the direction a joint there bends around: the bisector of
    the incoming and outgoing segments (only the outgoing one at the start, incoming at
    the end)."""
    pts = [Vector(p) for p in points]
    axes = []
    for i, p in enumerate(pts):
        out = (pts[i + 1] - p).normalized() if i + 1 < len(pts) else None
        inc = (p - pts[i - 1]).normalized() if i > 0 else None
        if out is None:
            out = inc
        if inc is None:
            inc = out
        axes.append((out + inc).normalized())
    return axes


def _smoothstep(x: float) -> float:
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def chain_weights(bones: list[str], joints: list[tuple], radius) -> callable:
    """Weight function along a chain: `bones[0]` before `joints[0]`, `bones[k]` between
    joints k-1 and k, `bones[-1]` after the last. Each joint is (point, axis); a vertex
    within `radius` (one value, or one per joint) of the nearest joint's plane is
    smoothstep-blended between the two bones meeting there."""
    assert len(bones) == len(joints) + 1
    radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(joints)
    planes = [(Vector(p), Vector(a).normalized()) for p, a in joints]

    def weights_at(co) -> dict:
        d = [(co - p).dot(a) for p, a in planes]
        passed = 0
        while passed < len(d) and d[passed] > 0.0:
            passed += 1
        near = [j for j in (passed - 1, passed) if 0 <= j < len(d)]
        j = min(near, key=lambda k: abs(d[k] / radii[k]))
        t = _smoothstep(0.5 + 0.5 * d[j] / radii[j])
        if t <= 1e-3 or t >= 1.0 - 1e-3:
            return {bones[passed]: 1.0}
        return {bones[j]: 1.0 - t, bones[j + 1]: t}

    return weights_at


def build_armature(name: str, bones: list[tuple]) -> bpy.types.Object:
    """Armature from (bone, head, tail, parent or None) tuples, in parent-first order."""
    data = bpy.data.armatures.new(name)
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone_name, head, tail, parent in bones:
        edit_bone = data.edit_bones.new(bone_name)
        edit_bone.head = Vector(head)
        edit_bone.tail = Vector(tail)
        edit_bone.roll = 0.0
        if parent is not None:
            edit_bone.parent = data.edit_bones[parent]
            edit_bone.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pose_bone in obj.pose.bones:
        pose_bone.rotation_mode = "QUATERNION"
    return obj


class SkinnedBuilder:
    """MeshBuilder whose vertices are bound, part by part, to one bone each."""

    def __init__(self, bones: list[str]) -> None:
        self.mesh = MeshBuilder()
        self.bones = list(bones)
        self._deform = self.mesh.bm.verts.layers.deform.verify()

    def bind(self, bone: str) -> None:
        """Weights every vertex added since the last bind to `bone`.

        New vertices are found by having no weight yet, not by index: bmesh ops such as
        create_cone free temporary vertices, and later vertices reuse those slots, so
        they do not always come last in iteration order.
        """
        index = self.bones.index(bone)
        for vert in self.mesh.bm.verts:
            weights = vert[self._deform]
            if len(weights) == 0:
                weights[index] = 1.0

    def bind_weights(self, weights_at) -> None:
        """Weights every still-unweighted vertex by `weights_at(co)` -> {bone: weight}."""
        for vert in self.mesh.bm.verts:
            weights = vert[self._deform]
            if len(weights) == 0:
                for bone, weight in weights_at(vert.co).items():
                    weights[self.bones.index(bone)] = weight

    def bind_chain(self, bones: list[str], joints: list[tuple], radius) -> None:
        """Binds the new vertices along a bone chain, blended across each joint (see
        `chain_weights`)."""
        self.bind_weights(chain_weights(bones, joints, radius))

    def to_object(self, name: str, armature: bpy.types.Object) -> bpy.types.Object:
        """Smooth-shaded mesh (edges sharper than SHARP_ANGLE stay hard). Patterned
        materials keep box-projected UVs at CHARACTER_TILE_METRES; plain ones (eyes, brass,
        beads...) put every UV on one texel, so they add no UV-seam vertex splits."""
        unbound = sum(1 for vert in self.mesh.bm.verts if len(vert[self._deform]) == 0)
        assert unbound == 0, f"{name}: {unbound} unbound vertices"
        obj = self.mesh.to_object(name)
        for bone in self.bones:
            obj.vertex_groups.new(name=bone)
        for poly in obj.data.polygons:
            poly.use_smooth = True
        obj.data.set_sharp_from_angle(angle=math.radians(SHARP_ANGLE))
        uv_data = obj.data.uv_layers.active.data
        scale = common.TEXTURE_TILE_METRES / CHARACTER_TILE_METRES
        for poly in obj.data.polygons:
            patterned = common.MATERIAL_PATTERN.get(obj.data.materials[poly.material_index].name,
                                                    "plain") != "plain"
            for loop in poly.loop_indices:
                uv = uv_data[loop].uv
                uv_data[loop].uv = (uv[0] * scale, uv[1] * scale) if patterned else (0.5, 0.5)
        obj.parent = armature
        modifier = obj.modifiers.new("Armature", "ARMATURE")
        modifier.object = armature
        return obj


def _set_pose(armature: bpy.types.Object, pose: dict) -> None:
    for pose_bone in armature.pose.bones:
        rest = pose_bone.bone.matrix_local.to_quaternion()
        degrees = pose.get(pose_bone.name, (0.0, 0.0, 0.0))
        rotation = Euler([math.radians(a) for a in degrees], "XYZ").to_quaternion()
        pose_bone.rotation_quaternion = rest.inverted() @ rotation @ rest
        pose_bone.location = (0.0, 0.0, 0.0)
        if pose_bone.parent is None and ROOT_OFFSET in pose:
            pose_bone.location = rest.inverted() @ Vector(pose[ROOT_OFFSET])


def add_clip(armature: bpy.types.Object, name: str, frames: int, pose_at,
             samples: int = 8, loop: bool = True) -> bpy.types.Action:
    """Keys `pose_at(t)` (t in 0..1) at `samples` evenly spaced frames, every bone.

    A looping clip repeats its first pose on the last frame so it cycles seamlessly.
    """
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    if armature.animation_data is None:
        armature.animation_data_create()
    armature.animation_data.action = action
    keys = samples + 1 if loop else samples
    for i in range(keys):
        t = (i % samples) / samples if loop else i / max(samples - 1, 1)
        frame = 1 + round(i * frames / samples) if loop else 1 + round(t * frames)
        _set_pose(armature, pose_at(t))
        for pose_bone in armature.pose.bones:
            pose_bone.keyframe_insert("rotation_quaternion", frame=frame)
            if pose_bone.parent is None:
                pose_bone.keyframe_insert("location", frame=frame)
    track = armature.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, action)
    armature.animation_data.action = None
    _set_pose(armature, {})
    return action


def wave(t: float, cycles: float = 1.0, phase: float = 0.0) -> float:
    """sin(2π(cycles·t + phase)): the building block of every cyclic pose."""
    return math.sin(2.0 * math.pi * (cycles * t + phase))


def reset_scene_for_character() -> None:
    common.reset_scene()
    bpy.context.scene.render.fps = 24
