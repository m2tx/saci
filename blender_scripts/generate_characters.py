"""Generates the rigged, animated characters (Stages 14 and 15).

Usage: blender --background --factory-startup --python blender_scripts/generate_characters.py

Exports to assets/models/characters/:
    villager_male.glb, villager_female.glb
        A low-poly villager body bound to a humanoid skeleton (BONES), with recolourable
        material slots (SLOTS: near-white textures that Godot tints per NPC) and trade
        accessories `acc_<name>` (separate skinned meshes, hidden or shown per NPC).
        Clips (VILLAGER_CLIPS): idle, walk, run, sleep, work, alert, all looping in place.
    saci.glb
        The one-legged Saci: red pointed cap (`cap`, `cap_tip` bones so its tip sways), clay
        pipe, red shorts. Fixed material slots (SACI_SLOTS). Clips (SACI_CLIPS): hop cycles,
        jump/fall/land, interact and the two-handed carry pose; root fixed in place.
    characters.json
        Per model: bones, clips, material slots and accessories (read by the tests).

Front faces Godot -Z (Blender +Y), origin between the feet, 1 unit = 1 m.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common  # noqa: E402
import rigging  # noqa: E402
from common import MeshBuilder  # noqa: E402
from rigging import ROOT_OFFSET, SkinnedBuilder, wave  # noqa: E402

OUTPUT_DIR = common.MODELS_DIR / "characters"

BONES = [
    "hips", "spine", "chest", "neck", "head",
    "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
    "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R",
]
SLOTS = ["skin", "hair", "shirt", "pants", "shoes", "accent"]
VILLAGER_CLIPS = ["idle", "walk", "run", "sleep", "work", "alert"]
# Accessories per body: female ones are worn by Clara, Bia and Zulmira, male by the rest.
ACCESSORIES = {
    "male": ["acc_straw_hat", "acc_flannel_hat", "acc_guard_cap", "acc_capital_helmet",
             "acc_beard", "acc_leather_apron", "acc_vest"],
    "female": ["acc_apron", "acc_headscarf", "acc_straw_hat"],
}
# The character's left is Blender -X (it faces +Y).
SIDES = {"L": -1.0, "R": 1.0}


class Body:
    """Joint heights and widths of one body type (metres)."""

    def __init__(self, kind: str) -> None:
        self.kind = kind
        s = 1.0 if kind == "male" else 0.955
        self.s = s
        self.hip = 0.92 * s
        self.pelvis_top = 1.02 * s
        self.chest_base = 1.2 * s
        self.neck_base = 1.42 * s
        self.head_base = 1.52 * s
        self.head_top = 1.74 * s
        self.head_center = 1.62 * s
        self.shoulder_x = 0.21 if kind == "male" else 0.18
        self.shoulder_z = 1.39 * s
        self.elbow_z = 1.12 * s
        self.wrist_z = 0.88 * s
        self.leg_x = 0.1 if kind == "male" else 0.085
        self.knee = 0.5 * s
        self.ankle = 0.1 * s
        # Torso half-widths (x) and half-depths (y).
        self.waist = (0.17, 0.11) if kind == "male" else (0.145, 0.1)
        self.chest = (0.21, 0.125) if kind == "male" else (0.18, 0.125)

    def arm(self, side: str):
        x = SIDES[side]
        sx = self.shoulder_x
        return ((x * sx, 0.0, self.shoulder_z), (x * (sx + 0.03), -0.01, self.elbow_z),
                (x * (sx + 0.05), 0.0, self.wrist_z), (x * (sx + 0.05), 0.0, self.wrist_z - 0.1))

    def leg(self, side: str):
        x = SIDES[side] * self.leg_x
        return (x, 0.0, self.hip), (x, 0.0, self.knee), (x, 0.0, self.ankle), (x, 0.15, 0.03)

    def bones(self) -> list[tuple]:
        result = [
            ("hips", (0, 0, self.hip), (0, 0, self.pelvis_top), None),
            ("spine", (0, 0, self.pelvis_top), (0, 0, self.chest_base), "hips"),
            ("chest", (0, 0, self.chest_base), (0, 0, self.neck_base), "spine"),
            ("neck", (0, 0, self.neck_base), (0, 0, self.head_base), "chest"),
            ("head", (0, 0, self.head_base), (0, 0, self.head_top), "neck"),
        ]
        for side in ("L", "R"):
            shoulder, elbow, wrist, hand_end = self.arm(side)
            result += [
                (f"upper_arm.{side}", shoulder, elbow, "chest"),
                (f"forearm.{side}", elbow, wrist, f"upper_arm.{side}"),
                (f"hand.{side}", wrist, hand_end, f"forearm.{side}"),
            ]
        for side in ("L", "R"):
            hip, knee, ankle, toe = self.leg(side)
            result += [
                (f"thigh.{side}", hip, knee, "hips"),
                (f"shin.{side}", knee, ankle, f"thigh.{side}"),
                (f"foot.{side}", ankle, toe, f"shin.{side}"),
            ]
        return result


# --- shapes -------------------------------------------------------------------------------


def loft(m: MeshBuilder, rings: list[tuple], mat: str, segments: int = 10,
         cap_top: bool = True, cap_bottom: bool = True) -> None:
    """Closed tube through elliptical rings (z, half_x, half_y, centre_y), bottom to top."""
    verts, faces = [], []
    for z, rx, ry, cy in rings:
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            verts.append((rx * math.cos(a), cy + ry * math.sin(a), z))
    for r in range(len(rings) - 1):
        for k in range(segments):
            a, b = r * segments + k, r * segments + (k + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    if cap_bottom:
        faces.append(tuple(reversed(range(segments))))
    if cap_top:
        top = (len(rings) - 1) * segments
        faces.append(tuple(range(top, top + segments)))
    m.polyhedron(verts, faces, mat)


def slab(m: MeshBuilder, profile: list[tuple], half_widths: list[float], thickness: float,
         mat: str) -> None:
    """Thin closed panel through a (y, z) polyline, `half_widths` along x per point."""
    verts, faces = [], []
    for (y, z), w in zip(profile, half_widths, strict=True):
        verts += [(-w, y, z), (w, y, z), (w, y - thickness, z), (-w, y - thickness, z)]
    for i in range(len(profile) - 1):
        a, b = 4 * i, 4 * (i + 1)
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
    faces.append((3, 2, 1, 0))
    last = 4 * (len(profile) - 1)
    faces.append((last, last + 1, last + 2, last + 3))
    m.polyhedron(verts, faces, mat)


# --- villager body ----------------------------------------------------------------------


def build_villager_body(b: Body, sk: SkinnedBuilder) -> None:
    m = sk.mesh
    s = b.s
    female = b.kind == "female"
    wx, wy = b.waist
    cx, cy = b.chest

    # Pelvis (trousers) or the top of the skirt, and a leather belt.
    if female:
        loft(m, [(0.42 * s, 0.29, 0.25, 0.01), (0.85 * s, 0.215, 0.165, 0.0),
                 (b.pelvis_top + 0.02, wx + 0.01, wy + 0.01, 0.0)], "pants", segments=12)
    else:
        loft(m, [(0.84 * s, 0.16, 0.105, 0.0), (b.pelvis_top, wx, wy, 0.0)], "pants")
    loft(m, [(b.pelvis_top - 0.02, wx + 0.012, wy + 0.012, 0.0),
             (b.pelvis_top + 0.025, wx + 0.012, wy + 0.012, 0.0)], "accent")
    sk.bind("hips")

    loft(m, [(b.pelvis_top, wx, wy, 0.0), (b.chest_base, wx + 0.012, wy + 0.006, 0.0)], "shirt")
    sk.bind("spine")

    loft(m, [(b.chest_base, wx + 0.012, wy + 0.006, 0.0), (1.33 * s, cx, cy, 0.005),
             (b.neck_base, cx - 0.04, cy - 0.015, 0.0), (b.neck_base + 0.03, 0.07, 0.06, 0.0)],
         "shirt")
    if female:
        for side in ("L", "R"):
            m.sphere((SIDES[side] * 0.06, 0.085, 1.29 * s), 0.06, "shirt", scale=(1.0, 0.8, 0.85))
    for side in ("L", "R"):
        m.sphere(b.arm(side)[0], 0.054, "shirt", subdivisions=2)
    sk.bind("chest")

    m.limb((0, 0, b.neck_base), (0, 0.01, b.head_base + 0.03), 0.05, "skin", segments=8)
    sk.bind("neck")

    hz = b.head_center
    m.sphere((0, 0.005, hz), 0.11, "skin", scale=(0.92, 1.0, 1.12), subdivisions=2)
    m.sphere((0, 0.105, hz - 0.02), 0.022, "skin", scale=(0.8, 1.2, 1.2))
    for side in ("L", "R"):
        x = SIDES[side]
        m.sphere((x * 0.1, 0.0, hz - 0.01), 0.025, "skin", scale=(0.5, 0.8, 1.0))
        m.sphere((x * 0.038, 0.096, hz + 0.02), 0.014, "eye_dark")
    m.sphere((0, -0.02, hz + 0.06), 0.115, "hair", scale=(0.97, 1.0, 0.7), subdivisions=2)
    if female:
        m.sphere((0, -0.06, hz - 0.04), 0.1, "hair", scale=(1.0, 0.7, 1.3), subdivisions=2)
        m.sphere((0, -0.11, hz + 0.06), 0.05, "hair")
    sk.bind("head")

    for side in ("L", "R"):
        shoulder, elbow, wrist, _hand = b.arm(side)
        m.limb(shoulder, elbow, 0.052, "shirt", radius_end=0.046)
        sk.bind(f"upper_arm.{side}")
        m.sphere(elbow, 0.046, "shirt")
        m.limb(elbow, wrist, 0.043, "shirt" if female else "skin", radius_end=0.036)
        sk.bind(f"forearm.{side}")
        m.sphere((wrist[0], 0.0, wrist[2] - 0.05), 0.045, "skin", scale=(0.65, 0.9, 1.25))
        sk.bind(f"hand.{side}")

    for side in ("L", "R"):
        hip, knee, ankle, _toe = b.leg(side)
        if not female:
            m.limb(hip, knee, 0.075, "pants", radius_end=0.06)
        sk.bind(f"thigh.{side}")
        m.sphere(knee, 0.058, "skin" if female else "pants")
        m.limb(knee, ankle, 0.054, "skin" if female else "pants", radius_end=0.043)
        sk.bind(f"shin.{side}")
        m.sphere(ankle, 0.048, "shoes")
        m.box((ankle[0], 0.045, 0.045), (0.1, 0.24, 0.09), "shoes")
        sk.bind(f"foot.{side}")


# --- accessories --------------------------------------------------------------------------


def acc_straw_hat(b: Body, sk: SkinnedBuilder) -> None:
    top = b.head_center + 0.09
    sk.mesh.cylinder((0, 0, top), 0.21, 0.018, "straw", segments=16)
    sk.mesh.cylinder((0, 0, top), 0.115, 0.11, "straw", segments=12, radius_top=0.1)
    sk.mesh.cylinder((0, 0, top + 0.01), 0.117, 0.028, "leather", segments=12)
    sk.bind("head")


def acc_flannel_hat(b: Body, sk: SkinnedBuilder) -> None:
    hz = b.head_center
    sk.mesh.sphere((0, -0.01, hz + 0.07), 0.122, "accent", scale=(1.0, 1.0, 0.78), subdivisions=2)
    sk.mesh.cylinder((0, -0.01, hz + 0.035), 0.124, 0.045, "accent", segments=12)
    sk.mesh.sphere((0, -0.01, hz + 0.17), 0.03, "accent")
    sk.bind("head")


def acc_guard_cap(b: Body, sk: SkinnedBuilder) -> None:
    hz = b.head_center
    sk.mesh.cylinder((0, -0.005, hz + 0.04), 0.118, 0.075, "accent", segments=12)
    sk.mesh.cylinder((0, -0.005, hz + 0.115), 0.128, 0.022, "accent", segments=12)
    sk.mesh.box((0, 0.115, hz + 0.045), (0.17, 0.085, 0.012), "leather")
    sk.bind("head")


def acc_capital_helmet(b: Body, sk: SkinnedBuilder) -> None:
    hz = b.head_center
    sk.mesh.sphere((0, 0, hz + 0.06), 0.13, "metal", scale=(1.0, 1.05, 0.82), subdivisions=2)
    sk.mesh.cylinder((0, 0, hz + 0.035), 0.19, 0.015, "metal", segments=16)
    sk.mesh.box((0, 0, hz + 0.17), (0.02, 0.22, 0.05), "accent")
    sk.bind("head")


def acc_beard(b: Body, sk: SkinnedBuilder) -> None:
    hz = b.head_center
    sk.mesh.sphere((0, 0.065, hz - 0.07), 0.085, "hair", scale=(1.1, 0.7, 0.9), subdivisions=2)
    sk.mesh.box((0, 0.112, hz - 0.045), (0.09, 0.025, 0.022), "hair")
    sk.bind("head")


def acc_headscarf(b: Body, sk: SkinnedBuilder) -> None:
    hz = b.head_center
    sk.mesh.sphere((0, -0.02, hz + 0.045), 0.127, "accent", scale=(1.0, 1.18, 0.82), subdivisions=2)
    sk.mesh.sphere((0, -0.15, hz - 0.03), 0.045, "accent")
    sk.mesh.limb((0.0, -0.15, hz - 0.05), (0.03, -0.17, hz - 0.17), 0.025, "accent", radius_end=0.01)
    sk.mesh.limb((0.0, -0.15, hz - 0.05), (-0.03, -0.16, hz - 0.16), 0.025, "accent", radius_end=0.01)
    sk.bind("head")


def acc_vest(b: Body, sk: SkinnedBuilder) -> None:
    s = b.s
    wx, wy = b.waist
    cx, cy = b.chest
    loft(sk.mesh, [(b.pelvis_top + 0.02, wx + 0.02, wy + 0.015, 0.0),
                   (b.chest_base, wx + 0.03, wy + 0.02, 0.0)], "accent")
    sk.bind("spine")
    loft(sk.mesh, [(b.chest_base, wx + 0.03, wy + 0.02, 0.0), (1.33 * s, cx + 0.012, cy + 0.012, 0.005),
                   (b.neck_base - 0.01, cx - 0.03, cy - 0.005, 0.0)], "accent")
    sk.bind("chest")


def _apron(b: Body, sk: SkinnedBuilder, mat: str, skirt_profile: list[tuple],
           skirt_widths: list[float]) -> None:
    s = b.s
    cy = b.chest[1]
    slab(sk.mesh, [(cy + 0.015, b.chest_base), (cy + 0.022, 1.36 * s)], [0.11, 0.1], 0.012, mat)
    sk.bind("chest")
    slab(sk.mesh, skirt_profile, skirt_widths, 0.012, mat)
    sk.bind("hips")


def acc_apron(b: Body, sk: SkinnedBuilder) -> None:
    s = b.s
    _apron(b, sk, "apron_white",
           [(0.125, b.pelvis_top + 0.02), (0.185, 0.85 * s), (0.235, 0.58 * s)], [0.15, 0.17, 0.18])


def acc_leather_apron(b: Body, sk: SkinnedBuilder) -> None:
    s = b.s
    _apron(b, sk, "leather",
           [(0.128, b.pelvis_top + 0.02), (0.13, 0.84 * s), (0.135, 0.6 * s)], [0.16, 0.17, 0.17])


ACCESSORY_BUILDERS = {
    "acc_straw_hat": acc_straw_hat, "acc_flannel_hat": acc_flannel_hat,
    "acc_guard_cap": acc_guard_cap, "acc_capital_helmet": acc_capital_helmet,
    "acc_beard": acc_beard, "acc_headscarf": acc_headscarf, "acc_vest": acc_vest,
    "acc_apron": acc_apron, "acc_leather_apron": acc_leather_apron,
}


# --- villager clips ---------------------------------------------------------------------


def _limbs(pose: dict, side: str, thigh=0.0, shin=0.0, foot=0.0, arm=(0.0, 0.0), forearm=0.0) -> None:
    """Sets one side's leg and arm. `arm` is (forward swing, outward spread) in degrees."""
    out = -SIDES[side]  # +Y rotation spreads the left arm outward, -Y the right one.
    pose[f"thigh.{side}"] = (thigh, 0.0, 0.0)
    pose[f"shin.{side}"] = (shin, 0.0, 0.0)
    pose[f"foot.{side}"] = (foot, 0.0, 0.0)
    pose[f"upper_arm.{side}"] = (arm[0], out * arm[1], 0.0)
    pose[f"forearm.{side}"] = (forearm, 0.0, 0.0)


def idle_pose(t: float) -> dict:
    breath = wave(t)
    pose = {"chest": (1.5 * breath, 0.0, 0.0), "head": (-2.0, 0.0, 4.0 * wave(t, 1, 0.2)),
            "spine": (-1.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.004 + 0.004 * breath)}
    for side in ("L", "R"):
        _limbs(pose, side, arm=(2.0, 5.0 + 1.5 * breath), forearm=10.0)
    return pose


def _gait(t: float, thigh: float, knee: float, arm: float, forearm: float, lean: float,
          bob: float) -> dict:
    s, c = wave(t), wave(t, 1, 0.25)
    pose = {"hips": (0.0, 0.0, 5.0 * s), "chest": (0.0, 0.0, -7.0 * s),
            "spine": (-lean, 0.0, 0.0), "head": (lean * 0.6, 0.0, 2.0 * s),
            ROOT_OFFSET: (0.0, 0.0, bob * wave(t, 2, 0.25) - bob)}
    _limbs(pose, "L", thigh=thigh * s, shin=-(5.0 + knee * max(0.0, c)), foot=6.0 * max(0.0, -s),
           arm=(-arm * s, 6.0), forearm=forearm + 10.0 * max(0.0, -s))
    _limbs(pose, "R", thigh=-thigh * s, shin=-(5.0 + knee * max(0.0, -c)), foot=6.0 * max(0.0, s),
           arm=(arm * s, 6.0), forearm=forearm + 10.0 * max(0.0, s))
    return pose


def walk_pose(t: float) -> dict:
    return _gait(t, thigh=26.0, knee=38.0, arm=22.0, forearm=14.0, lean=3.0, bob=0.022)


def run_pose(t: float) -> dict:
    return _gait(t, thigh=46.0, knee=80.0, arm=42.0, forearm=75.0, lean=12.0, bob=0.045)


def sleep_pose(t: float) -> dict:
    breath = wave(t)
    pose = {"chest": (2.5 * breath, 0.0, 0.0), "head": (4.0, 0.0, 8.0)}
    for side in ("L", "R"):
        _limbs(pose, side, thigh=4.0, shin=-6.0, arm=(4.0, 7.0), forearm=22.0)
    return pose


def work_pose(t: float) -> dict:
    s = wave(t)
    pose = {"spine": (-9.0 - 4.0 * s, 0.0, 0.0), "chest": (-3.0, 0.0, 3.0 * s),
            "head": (-14.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.01 - 0.008 * s)}
    _limbs(pose, "L", arm=(52.0 + 20.0 * s, 8.0), forearm=48.0 - 22.0 * s, thigh=3.0, shin=-4.0)
    _limbs(pose, "R", arm=(52.0 - 20.0 * s, 8.0), forearm=48.0 + 22.0 * s, thigh=3.0, shin=-4.0)
    return pose


def alert_pose(t: float) -> dict:
    look = wave(t)
    pose = {"head": (3.0, 0.0, 38.0 * look), "chest": (2.0, 0.0, 12.0 * look),
            "spine": (1.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.012)}
    for side in ("L", "R"):
        _limbs(pose, side, thigh=8.0, shin=-14.0, foot=6.0, arm=(14.0, 12.0), forearm=32.0)
    return pose


# (clip, frames at 24 fps, pose, samples)
VILLAGER_CLIP_SPECS = [
    ("idle", 72, idle_pose, 8),
    ("walk", 26, walk_pose, 8),
    ("run", 16, run_pose, 8),
    ("sleep", 96, sleep_pose, 6),
    ("work", 32, work_pose, 8),
    ("alert", 96, alert_pose, 8),
]


def generate_villager(kind: str) -> dict:
    rigging.reset_scene_for_character()
    body = Body(kind)
    armature = rigging.build_armature("Armature", body.bones())
    sk = SkinnedBuilder(BONES)
    build_villager_body(body, sk)
    sk.to_object(f"villager_{kind}", armature)
    for acc in ACCESSORIES[kind]:
        acc_sk = SkinnedBuilder(BONES)
        ACCESSORY_BUILDERS[acc](body, acc_sk)
        acc_sk.to_object(acc, armature)
    for name, frames, pose_at, samples in VILLAGER_CLIP_SPECS:
        rigging.add_clip(armature, name, frames, pose_at, samples)
    common.export_glb(OUTPUT_DIR / f"villager_{kind}.glb", animations=True)
    return {"bones": BONES, "clips": VILLAGER_CLIPS, "slots": SLOTS,
            "accessories": ACCESSORIES[kind], "height": round(body.head_top + 0.0, 3)}


# --- the Saci -----------------------------------------------------------------------------

SACI_BONES = [
    "hips", "spine", "chest", "neck", "head", "cap", "cap_tip",
    "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
    "thigh", "shin", "foot",
]
SACI_SLOTS = ["saci_skin", "saci_cap", "saci_shorts", "saci_pipe"]
SACI_CLIPS = ["idle", "hop", "sneak_idle", "sneak_hop", "jump", "fall", "land", "interact",
              "carry_idle", "carry_hop"]
# Joints (metres). The single leg stands under the middle of the body.
SACI_HIP, SACI_KNEE, SACI_ANKLE = 0.5, 0.27, 0.06
SACI_PELVIS_TOP, SACI_CHEST_BASE, SACI_NECK_BASE, SACI_HEAD_BASE = 0.58, 0.7, 0.84, 0.89
SACI_HEAD_CENTER, SACI_HEAD_TOP = 0.985, 1.09
SACI_CAP_BASE, SACI_CAP_MID, SACI_CAP_TIP = 1.03, (0.0, -0.02, 1.2), (0.0, -0.11, 1.4)
SACI_SHOULDER_X, SACI_SHOULDER_Z = 0.13, 0.82


def saci_arm(side: str):
    x = SIDES[side]
    return ((x * SACI_SHOULDER_X, 0.0, SACI_SHOULDER_Z), (x * 0.15, -0.01, 0.65),
            (x * 0.16, 0.0, 0.5), (x * 0.16, 0.0, 0.43))


def saci_bones() -> list[tuple]:
    result = [
        ("hips", (0, 0, SACI_HIP), (0, 0, SACI_PELVIS_TOP), None),
        ("spine", (0, 0, SACI_PELVIS_TOP), (0, 0, SACI_CHEST_BASE), "hips"),
        ("chest", (0, 0, SACI_CHEST_BASE), (0, 0, SACI_NECK_BASE), "spine"),
        ("neck", (0, 0, SACI_NECK_BASE), (0, 0, SACI_HEAD_BASE), "chest"),
        ("head", (0, 0, SACI_HEAD_BASE), (0, 0, SACI_HEAD_TOP), "neck"),
        ("cap", (0, 0, SACI_CAP_BASE), SACI_CAP_MID, "head"),
        ("cap_tip", SACI_CAP_MID, SACI_CAP_TIP, "cap"),
    ]
    for side in ("L", "R"):
        shoulder, elbow, wrist, hand_end = saci_arm(side)
        result += [
            (f"upper_arm.{side}", shoulder, elbow, "chest"),
            (f"forearm.{side}", elbow, wrist, f"upper_arm.{side}"),
            (f"hand.{side}", wrist, hand_end, f"forearm.{side}"),
        ]
    result += [
        ("thigh", (0, 0, SACI_HIP), (0, 0, SACI_KNEE), "hips"),
        ("shin", (0, 0, SACI_KNEE), (0, 0, SACI_ANKLE), "thigh"),
        ("foot", (0, 0, SACI_ANKLE), (0, 0.13, 0.02), "shin"),
    ]
    return result


def build_saci_body(sk: SkinnedBuilder) -> None:
    m = sk.mesh
    loft(m, [(0.4, 0.115, 0.085, 0.0), (SACI_PELVIS_TOP + 0.02, 0.12, 0.088, 0.0)], "saci_shorts")
    loft(m, [(SACI_PELVIS_TOP - 0.01, 0.124, 0.092, 0.0), (SACI_PELVIS_TOP + 0.025, 0.124, 0.092, 0.0)],
         "saci_shorts")
    sk.bind("hips")

    loft(m, [(SACI_PELVIS_TOP, 0.11, 0.08, 0.0), (0.64, 0.12, 0.092, 0.006),
             (SACI_CHEST_BASE, 0.115, 0.08, 0.0)], "saci_skin")
    sk.bind("spine")

    loft(m, [(SACI_CHEST_BASE, 0.115, 0.08, 0.0), (0.78, 0.13, 0.085, 0.0),
             (SACI_NECK_BASE, 0.1, 0.07, 0.0), (SACI_NECK_BASE + 0.02, 0.045, 0.04, 0.0)], "saci_skin")
    for side in ("L", "R"):
        m.sphere(saci_arm(side)[0], 0.04, "saci_skin", subdivisions=2)
    sk.bind("chest")

    m.limb((0, 0, SACI_NECK_BASE), (0, 0.005, SACI_HEAD_BASE + 0.03), 0.035, "saci_skin", segments=8)
    sk.bind("neck")

    hz = SACI_HEAD_CENTER
    m.sphere((0, 0.01, hz), 0.11, "saci_skin", scale=(0.95, 1.0, 1.05), subdivisions=2)
    m.sphere((0, 0.11, hz - 0.015), 0.02, "saci_skin", scale=(0.9, 1.1, 1.0))
    m.sphere((0, -0.01, hz + 0.035), 0.112, "eye_dark", scale=(0.98, 1.0, 0.75), subdivisions=2)
    for side in ("L", "R"):
        x = SIDES[side]
        m.sphere((x * 0.105, 0.0, hz - 0.005), 0.028, "saci_skin", scale=(0.45, 0.8, 1.0))
        m.sphere((x * 0.04, 0.093, hz + 0.015), 0.021, "eye_white", scale=(1.0, 0.6, 1.1))
        m.sphere((x * 0.04, 0.106, hz + 0.013), 0.011, "eye_dark")
    m.box((0.0, 0.1, hz - 0.05), (0.05, 0.012, 0.012), "eye_white")  # grin
    # Clay pipe in the corner of the mouth.
    m.limb((0.02, 0.1, hz - 0.05), (0.06, 0.17, hz - 0.05), 0.007, "saci_pipe", segments=6)
    m.cylinder((0.06, 0.17, hz - 0.06), 0.022, 0.045, "saci_pipe", segments=8, radius_top=0.026)
    sk.bind("head")

    m.cylinder((0, 0, SACI_CAP_BASE - 0.005), 0.12, 0.035, "saci_cap", segments=12)
    m.limb((0, 0, SACI_CAP_BASE), SACI_CAP_MID, 0.112, "saci_cap", radius_end=0.066, segments=12)
    sk.bind("cap")
    m.limb(SACI_CAP_MID, SACI_CAP_TIP, 0.066, "saci_cap", radius_end=0.012, segments=12)
    sk.bind("cap_tip")

    for side in ("L", "R"):
        shoulder, elbow, wrist, _hand = saci_arm(side)
        m.limb(shoulder, elbow, 0.033, "saci_skin", radius_end=0.029)
        sk.bind(f"upper_arm.{side}")
        m.sphere(elbow, 0.029, "saci_skin")
        m.limb(elbow, wrist, 0.028, "saci_skin", radius_end=0.024)
        sk.bind(f"forearm.{side}")
        m.sphere((wrist[0], 0.0, wrist[2] - 0.035), 0.032, "saci_skin", scale=(0.65, 0.9, 1.2))
        sk.bind(f"hand.{side}")

    m.limb((0, 0, SACI_HIP + 0.04), (0, 0, SACI_KNEE), 0.055, "saci_skin", radius_end=0.045)
    sk.bind("thigh")
    m.sphere((0, 0, SACI_KNEE), 0.044, "saci_skin")
    m.limb((0, 0, SACI_KNEE), (0, 0, SACI_ANKLE), 0.042, "saci_skin", radius_end=0.033)
    sk.bind("shin")
    m.sphere((0, 0, SACI_ANKLE), 0.036, "saci_skin")
    m.box((0, 0.04, 0.03), (0.075, 0.17, 0.06), "saci_skin")
    sk.bind("foot")


SACI_THIGH_LENGTH = SACI_HIP - SACI_KNEE
SACI_SHIN_LENGTH = SACI_KNEE - SACI_ANKLE


def _saci_leg(pose: dict, thigh: float, knee: float, toe: float = 0.0, lift: float = 0.0) -> None:
    """Thigh forward and knee bend (negative) in degrees; the foot stays level, `toe` points it.

    Also sets the hips' height: a bent leg is shorter, so the body drops by exactly that much
    and the foot stays on the ground; `lift` raises the whole body off it (hops).
    """
    pose["thigh"] = (thigh, 0.0, 0.0)
    pose["shin"] = (knee, 0.0, 0.0)
    pose["foot"] = (-(thigh + knee) - toe, 0.0, 0.0)
    bent = (SACI_THIGH_LENGTH * math.cos(math.radians(thigh))
            + SACI_SHIN_LENGTH * math.cos(math.radians(thigh + knee)))
    pose[ROOT_OFFSET] = (0.0, 0.0, lift - (SACI_THIGH_LENGTH + SACI_SHIN_LENGTH - bent))


def _saci_arms(pose: dict, swing: float = 4.0, spread: float = 8.0, forearm: float = 14.0,
               carry: bool = False) -> None:
    for side in ("L", "R"):
        out = -SIDES[side]
        if carry:
            # Both hands under the carried item in front of the chest.
            pose[f"upper_arm.{side}"] = (48.0, -out * 12.0, 0.0)
            pose[f"forearm.{side}"] = (58.0, 0.0, 0.0)
        else:
            pose[f"upper_arm.{side}"] = (swing, out * spread, 0.0)
            pose[f"forearm.{side}"] = (forearm, 0.0, 0.0)


def saci_idle_pose(t: float, carry: bool = False) -> dict:
    b = wave(t)
    pose = {"chest": (2.0 * b, 0.0, 0.0), "head": (3.0 + 2.0 * wave(t, 1, 0.3), 0.0, 7.0 * wave(t, 1, 0.15)),
            "cap_tip": (8.0 * wave(t, 1, 0.4), 0.0, 6.0 * wave(t, 2))}
    _saci_leg(pose, 7.0 + 1.5 * b, -14.0 - 3.0 * b)
    _saci_arms(pose, carry=carry)
    return pose


def saci_hop_pose(t: float, carry: bool = False) -> dict:
    up = math.sin(math.pi * t)  # 0 on the ground, 1 at the top of the hop
    crouch = (1.0 - up) ** 2
    pose = {"spine": (-6.0 - 8.0 * crouch, 0.0, 0.0), "chest": (-2.0, 0.0, 0.0),
            "head": (8.0 + 6.0 * crouch, 0.0, 0.0),
            "cap_tip": (16.0 * math.cos(2.0 * math.pi * t), 0.0, 0.0)}
    _saci_leg(pose, 10.0 + 22.0 * crouch, -(8.0 + 44.0 * crouch), toe=14.0 * up, lift=0.12 * up)
    _saci_arms(pose, swing=-30.0 * math.cos(2.0 * math.pi * t), spread=12.0, forearm=20.0 + 12.0 * up,
               carry=carry)
    return pose


def saci_sneak_idle_pose(t: float) -> dict:
    pose = {"spine": (-16.0, 0.0, 0.0), "chest": (1.5 * wave(t), 0.0, 0.0),
            "head": (12.0, 0.0, 16.0 * wave(t)), "cap_tip": (10.0, 0.0, 5.0 * wave(t, 1, 0.2))}
    _saci_leg(pose, 32.0, -56.0)
    _saci_arms(pose, swing=14.0, spread=14.0, forearm=46.0)
    return pose


def saci_sneak_hop_pose(t: float) -> dict:
    up = abs(math.sin(2.0 * math.pi * t))  # two small hops per cycle
    crouch = 1.0 - up
    pose = {"spine": (-18.0, 0.0, 0.0), "head": (13.0, 0.0, 0.0),
            "cap_tip": (10.0 * math.cos(4.0 * math.pi * t) + 6.0, 0.0, 0.0)}
    _saci_leg(pose, 26.0 + 10.0 * crouch, -(44.0 + 20.0 * crouch), toe=8.0 * up, lift=0.05 * up)
    _saci_arms(pose, swing=16.0 + 6.0 * up, spread=14.0, forearm=44.0)
    return pose


def saci_jump_pose(t: float) -> dict:
    pose = {"spine": (-10.0 + 12.0 * t, 0.0, 0.0), "head": (6.0 - 10.0 * t, 0.0, 0.0),
            "cap_tip": (-20.0 * t, 0.0, 0.0)}
    _saci_leg(pose, 22.0 - 30.0 * t, -(44.0 - 38.0 * t), toe=25.0 * t, lift=0.04 * t)
    _saci_arms(pose, swing=-30.0 + 120.0 * t, spread=12.0 + 10.0 * t, forearm=20.0)
    return pose


def saci_fall_pose(t: float) -> dict:
    flail = wave(t)
    pose = {"spine": (4.0, 0.0, 0.0), "head": (-4.0, 0.0, 0.0),
            "cap_tip": (-26.0 + 6.0 * flail, 0.0, 4.0 * wave(t, 1, 0.25))}
    _saci_leg(pose, 30.0, -36.0, toe=-6.0)
    for side in ("L", "R"):
        out = -SIDES[side]
        pose[f"upper_arm.{side}"] = (40.0 + 10.0 * flail * SIDES[side], out * 38.0, 0.0)
        pose[f"forearm.{side}"] = (22.0, 0.0, 0.0)
    return pose


def saci_land_pose(t: float) -> dict:
    crouch = math.sin(math.pi * min(t * 1.3, 1.0))
    pose = {"spine": (-4.0 - 14.0 * crouch, 0.0, 0.0), "head": (4.0 + 10.0 * crouch, 0.0, 0.0),
            "cap_tip": (-10.0 + 30.0 * crouch, 0.0, 0.0)}
    _saci_leg(pose, 7.0 + 26.0 * crouch, -(14.0 + 44.0 * crouch))
    _saci_arms(pose, swing=4.0 - 12.0 * crouch, spread=8.0 + 20.0 * crouch, forearm=14.0 + 10.0 * crouch)
    return pose


def saci_interact_pose(t: float) -> dict:
    reach = math.sin(math.pi * t)
    pose = {"spine": (-12.0 * reach, 0.0, 0.0), "chest": (0.0, 0.0, 8.0 * reach),
            "head": (-8.0 * reach, 0.0, 0.0), "cap_tip": (14.0 * reach, 0.0, 0.0)}
    _saci_leg(pose, 7.0 + 10.0 * reach, -(14.0 + 14.0 * reach))
    _saci_arms(pose)
    pose["upper_arm.R"] = (4.0 + 72.0 * reach, -8.0 * reach, 0.0)
    pose["forearm.R"] = (14.0 - 4.0 * reach, 0.0, 0.0)
    return pose


# (clip, frames at 24 fps, pose, samples, loops)
SACI_CLIP_SPECS = [
    ("idle", 64, saci_idle_pose, 8, True),
    ("hop", 12, saci_hop_pose, 8, True),
    ("sneak_idle", 48, saci_sneak_idle_pose, 8, True),
    ("sneak_hop", 24, saci_sneak_hop_pose, 12, True),
    ("jump", 6, saci_jump_pose, 4, False),
    ("fall", 16, saci_fall_pose, 8, True),
    ("land", 8, saci_land_pose, 5, False),
    ("interact", 10, saci_interact_pose, 5, False),
    ("carry_idle", 64, lambda t: saci_idle_pose(t, carry=True), 8, True),
    ("carry_hop", 12, lambda t: saci_hop_pose(t, carry=True), 8, True),
]


def generate_saci() -> dict:
    rigging.reset_scene_for_character()
    armature = rigging.build_armature("Armature", saci_bones())
    sk = SkinnedBuilder(SACI_BONES)
    build_saci_body(sk)
    sk.to_object("saci", armature)
    for name, frames, pose_at, samples, loop in SACI_CLIP_SPECS:
        rigging.add_clip(armature, name, frames, pose_at, samples, loop=loop)
    common.export_glb(OUTPUT_DIR / "saci.glb", animations=True)
    return {"bones": SACI_BONES, "clips": SACI_CLIPS, "slots": SACI_SLOTS, "accessories": [],
            "height": SACI_HEAD_TOP,
            "looping": [name for name, _f, _p, _s, loop in SACI_CLIP_SPECS if loop]}


def main() -> None:
    metadata = {}
    for kind in ("male", "female"):
        metadata[f"villager_{kind}"] = generate_villager(kind)
    metadata["saci"] = generate_saci()
    common.write_json(OUTPUT_DIR / "characters.json", metadata)


main()
