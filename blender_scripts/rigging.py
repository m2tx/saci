"""Skeletons, rigid skinning and keyframed clips for the characters (Stage 14).

Coordinates follow common.py: Z up, front = Blender +Y (Godot -Z), origin between the feet.

* `build_armature(bones)` makes an armature object from (name, head, tail, parent) tuples.
* `SkinnedBuilder` wraps a MeshBuilder: primitives added before `bind(bone)` are fully
  weighted to that bone (rigid skinning: low-poly parts that overlap at the joints).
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

    def to_object(self, name: str, armature: bpy.types.Object) -> bpy.types.Object:
        """Smooth-shaded mesh (edges sharper than SHARP_ANGLE stay hard) with every UV on
        one texel: character textures are plain colours, so UV seams would only split
        vertices on export."""
        unbound = sum(1 for vert in self.mesh.bm.verts if len(vert[self._deform]) == 0)
        assert unbound == 0, f"{name}: {unbound} unbound vertices"
        obj = self.mesh.to_object(name)
        for bone in self.bones:
            obj.vertex_groups.new(name=bone)
        for poly in obj.data.polygons:
            poly.use_smooth = True
        obj.data.set_sharp_from_angle(angle=math.radians(SHARP_ANGLE))
        for loop_uv in obj.data.uv_layers.active.data:
            loop_uv.uv = (0.5, 0.5)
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
