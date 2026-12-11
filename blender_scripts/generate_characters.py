"""Generates the rigged, animated characters (Stages 14, 15 and 16).

Usage: blender --background --factory-startup --python blender_scripts/generate_characters.py

Exports to assets/models/characters/:
    villager_<kind>.glb for kind in BODY_KINDS (male, male_stout, female, female_stout)
        A cartoony low-poly villager (about 3.5 heads tall: big head, short chunky body,
        mitten hands, boots) bound to a humanoid skeleton (BONES), with recolourable
        material slots (SLOTS: near-white textures that Godot tints per NPC) and every
        signature accessory `acc_<name>` (ACCESSORIES: separate skinned meshes, shown or
        hidden per NPC). Clips (VILLAGER_CLIPS): idle, walk, run, sleep, work, alert, tired (one-shot),
        fish, irritated (one-shot), carry_idle and carry_walk (a two-handed load).
    saci.glb
        The one-legged Saci: big friendly head, floppy red cap (carapuça; `cap`, `cap_tip` bones so
        its tip sways), big clay pipe, red shorts. Fixed material slots (SACI_SLOTS). Clips
        (SACI_CLIPS): hop cycles, jump/fall/land, interact and the two-handed carry pose.
    characters.json
        Per model: bones, clips, material slots and accessories (read by the tests).

Front faces Godot -Z (Blender +Y), origin between the feet, 1 unit = 1 m. Characters are
smooth shaded (rigging.SHARP_ANGLE keeps box edges hard). Stage 39: limbs, neck and torso are
continuous surfaces blended across the joints (rigging.SkinnedBuilder.bind_chain), the mesh
resolution comes from the SEG_* constants, and cloth, knit, leather, hair and skin carry
subtle close-range textures (common.CHARACTER_PATTERN).
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from mathutils import Euler, Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common  # noqa: E402
import rigging  # noqa: E402
from common import MeshBuilder  # noqa: E402
from rigging import ROOT_OFFSET, SkinnedBuilder, wave  # noqa: E402

# This process only builds characters: their materials get the character patterns.
common.MATERIAL_PATTERN.update(common.CHARACTER_PATTERN)

OUTPUT_DIR = common.MODELS_DIR / "characters"

BONES = [
    "hips", "spine", "chest", "neck", "head",
    "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
    "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R",
]
SLOTS = ["skin", "hair", "shirt", "pants", "shoes", "accent"]
VILLAGER_CLIPS = ["idle", "walk", "run", "sleep", "work", "alert", "tired", "fish", "irritated",
                  "carry_idle", "carry_walk"]
BODY_KINDS = ["male", "male_stout", "female", "female_stout"]
# Every body carries every accessory, so any profile can wear any of them.
ACCESSORIES = [
    "acc_straw_hat", "acc_wool_cap", "acc_guard_cap", "acc_capital_helmet", "acc_baker_hat",
    "acc_headscarf", "acc_hair_bun", "acc_braids", "acc_hair_bow", "acc_goggles",
    "acc_beard", "acc_mustache", "acc_kerchief", "acc_whistle", "acc_beads", "acc_shawl",
    "acc_vest", "acc_suspenders", "acc_bar_towel", "acc_satchel", "acc_crossbelt",
    "acc_herb_pouch", "acc_baton_belt", "acc_apron", "acc_leather_apron", "acc_gloves",
]
# The character's left is Blender -X (it faces +Y).
SIDES = {"L": -1.0, "R": 1.0}
# Head ellipsoid radii as multiples of Body.head_r (x, y, z).
HEAD_SCALE = (1.0, 0.95, 1.18)

# Mesh resolution (Stage 39): segments around, rings from pole to pole. One place tunes the
# vertex budget (tests/test_models.gd).
SEG_HEAD, RINGS_HEAD = 24, 12  # heads, hat brims, hair caps
SEG_TORSO, RINGS_TORSO = 16, 6  # torso, skirt, hat crowns, domes
SEG_LIMB, RINGS_LIMB = 10, 5  # arms, legs, boots, hands
SEG_SMALL, RINGS_SMALL = 8, 4  # ears, nose, knots, thumbs, small trims
SEG_TINY = 6  # cords and the thinnest tubes
# Rings per segment of a `tube` (a joint needs a few rings to bend smoothly).
TUBE_STEPS = 3

# Per body kind. Torso rings are (z factor × scale, half_x, half_y, centre_y) from the top of
# the pelvis to the base of the neck; `lower` rings are the trousers or the skirt below it.
# `splay` moves the elbow and wrist outwards (stout arms clear the belly).
KIND_SHAPE = {
    "male": {
        "scale": 1.0, "shoulder_x": 0.22, "splay": (0.03, 0.05), "leg_x": 0.1,
        "arm_r": 0.058, "leg_r": 0.08, "hand_r": 0.075, "nose": (0.05, (0.8, 1.35, 1.0)),
        "lower": [(0.55, 0.165, 0.12, 0.0)],
        "torso": [(0.72, 0.175, 0.125, 0.0), (0.88, 0.19, 0.135, 0.005), (1.04, 0.225, 0.15, 0.01),
                  (1.16, 0.15, 0.105, 0.0)],
    },
    "male_stout": {
        "scale": 0.97, "shoulder_x": 0.25, "splay": (0.08, 0.12), "leg_x": 0.12,
        "arm_r": 0.07, "leg_r": 0.092, "hand_r": 0.082, "nose": (0.068, (1.0, 1.0, 0.95)),
        "lower": [(0.55, 0.22, 0.17, 0.01)],
        "torso": [(0.72, 0.24, 0.2, 0.02), (0.8, 0.29, 0.25, 0.05), (0.88, 0.28, 0.23, 0.04),
                  (1.04, 0.26, 0.185, 0.015), (1.16, 0.17, 0.125, 0.0)],
    },
    "female": {
        "scale": 0.955, "shoulder_x": 0.19, "splay": (0.03, 0.05), "leg_x": 0.085,
        "arm_r": 0.048, "leg_r": 0.062, "hand_r": 0.064, "nose": (0.038, (0.9, 1.1, 1.0)),
        "lower": [(0.3, 0.27, 0.24, 0.01), (0.55, 0.215, 0.175, 0.0)],
        "torso": [(0.72, 0.145, 0.11, 0.0), (0.88, 0.155, 0.115, 0.0), (1.03, 0.19, 0.14, 0.012),
                  (1.16, 0.135, 0.1, 0.0)],
    },
    "female_stout": {
        "scale": 0.93, "shoulder_x": 0.235, "splay": (0.07, 0.1), "leg_x": 0.11,
        "arm_r": 0.064, "leg_r": 0.074, "hand_r": 0.072, "nose": (0.05, (1.0, 1.0, 0.95)),
        "lower": [(0.3, 0.33, 0.3, 0.02), (0.55, 0.27, 0.23, 0.02)],
        "torso": [(0.72, 0.22, 0.18, 0.02), (0.8, 0.25, 0.21, 0.04), (0.88, 0.25, 0.2, 0.03),
                  (1.03, 0.255, 0.2, 0.025), (1.16, 0.16, 0.115, 0.0)],
    },
}


class Body:
    """Joint heights, widths and surface queries of one body kind (metres)."""

    def __init__(self, kind: str) -> None:
        shape = KIND_SHAPE[kind]
        self.kind = kind
        self.female = kind.startswith("female")
        self.stout = kind.endswith("_stout")
        s = shape["scale"]
        self.s = s
        self.hip = 0.62 * s
        self.pelvis_top = 0.72 * s
        self.chest_base = 0.88 * s
        self.neck_base = 1.16 * s
        self.head_base = 1.21 * s
        self.head_r = 0.2 * s
        self.head_center = 1.44 * s
        self.head_top = self.head_center + HEAD_SCALE[2] * self.head_r
        self.shoulder_x = shape["shoulder_x"]
        self.shoulder_z = 1.09 * s
        self.elbow_z = 0.87 * s
        self.wrist_z = 0.67 * s
        self.splay = shape["splay"]
        self.leg_x = shape["leg_x"]
        self.knee = 0.34 * s
        self.ankle = 0.1 * s
        self.arm_r = shape["arm_r"]
        self.leg_r = shape["leg_r"]
        self.hand_r = shape["hand_r"]
        self.nose = shape["nose"]
        self.lower = [(z * s, rx, ry, cy) for z, rx, ry, cy in shape["lower"]]
        self.torso = [(z * s, rx, ry, cy) for z, rx, ry, cy in shape["torso"]]
        # Every ring bottom to top: the outer surface queries interpolate between them.
        self.rings = self.lower + self.torso

    # Surface queries ------------------------------------------------------------------

    def ring_at(self, z: float) -> tuple[float, float, float]:
        """(half_x, half_y, centre_y) of the clothed body at height z."""
        rings = self.rings
        if z <= rings[0][0]:
            return rings[0][1:]
        for (z0, *a), (z1, *b) in zip(rings, rings[1:]):
            if z <= z1:
                t = (z - z0) / (z1 - z0)
                return tuple(p + (q - p) * t for p, q in zip(a, b))
        return rings[-1][1:]

    def front_y(self, z: float, x: float = 0.0) -> float:
        rx, ry, cy = self.ring_at(z)
        return cy + ry * math.sqrt(max(0.0, 1.0 - (x / rx) ** 2))

    def back_y(self, z: float, x: float = 0.0) -> float:
        rx, ry, cy = self.ring_at(z)
        return cy - ry * math.sqrt(max(0.0, 1.0 - (x / rx) ** 2))

    def head_front(self, dx: float, dz: float) -> float:
        """Y of the face surface at (dx, head_center + dz)."""
        r = self.head_r
        k = 1.0 - (dx / (HEAD_SCALE[0] * r)) ** 2 - (dz / (HEAD_SCALE[2] * r)) ** 2
        return HEAD_SCALE[1] * r * math.sqrt(max(0.0, k))

    # Skeleton ----------------------------------------------------------------------------

    def arm(self, side: str):
        x = SIDES[side]
        sx = self.shoulder_x
        elbow_dx, wrist_dx = self.splay
        return ((x * sx, 0.0, self.shoulder_z), (x * (sx + elbow_dx), -0.01, self.elbow_z),
                (x * (sx + wrist_dx), 0.0, self.wrist_z),
                (x * (sx + wrist_dx), 0.0, self.wrist_z - 0.1))

    def hand_center(self, side: str):
        wrist = self.arm(side)[2]
        return (wrist[0], 0.01, wrist[2] - 0.8 * self.hand_r)

    def leg(self, side: str):
        x = SIDES[side] * self.leg_x
        return (x, 0.0, self.hip), (x, 0.0, self.knee), (x, 0.0, self.ankle), (x, 0.15, 0.03)

    # Skinning chains (Stage 39): (bones, joints as (point, axis), blend radius per joint).

    def torso_chain(self):
        up = (0.0, 0.0, 1.0)
        return (["hips", "spine", "chest", "neck"],
                [((0, 0, self.pelvis_top), up), ((0, 0, self.chest_base), up),
                 ((0, 0, self.neck_base), up)], [0.05, 0.07, 0.02])

    def arm_chain(self, side: str):
        shoulder, elbow, wrist, hand_end = self.arm(side)
        axes = rigging.joint_axes([shoulder, elbow, wrist, hand_end])
        return (["chest", f"upper_arm.{side}", f"forearm.{side}", f"hand.{side}"],
                [(shoulder, axes[0]), (elbow, axes[1]), (wrist, axes[2])],
                [self.arm_r * 0.9, self.arm_r * 1.1, 0.03])

    def leg_chain(self, side: str):
        hip, knee, ankle, _toe = self.leg(side)
        down = (0.0, 0.0, -1.0)
        return (["hips", f"thigh.{side}", f"shin.{side}", f"foot.{side}"],
                [(hip, down), (knee, down), (ankle, down)], [0.06, self.leg_r * 0.8, 0.03])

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


def loft(m: MeshBuilder, rings: list[tuple], mat, segments: int = SEG_TORSO,
         cap_top: bool = True, cap_bottom: bool = True, x: float = 0.0) -> None:
    """Tube through elliptical rings (z, half_x, half_y, centre_y), bottom to top. `mat` is
    one material, or one per band between rings (the caps take the nearest band's)."""
    bands = [mat] * (len(rings) - 1) if isinstance(mat, str) else list(mat)
    assert len(bands) == len(rings) - 1
    verts, faces, mats = [], [], []
    for z, rx, ry, cy in rings:
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            verts.append((x + rx * math.cos(a), cy + ry * math.sin(a), z))
    for r in range(len(rings) - 1):
        for k in range(segments):
            a, b = r * segments + k, r * segments + (k + 1) % segments
            faces.append((a, b, b + segments, a + segments))
            mats.append(bands[r])
    if cap_bottom:
        faces.append(tuple(reversed(range(segments))))
        mats.append(bands[0])
    if cap_top:
        top = (len(rings) - 1) * segments
        faces.append(tuple(range(top, top + segments)))
        mats.append(bands[-1])
    m.polyhedron(verts, faces, mats)


def tube(m: MeshBuilder, points: list[tuple], radii: list[float], mat, segments: int = SEG_LIMB,
         steps: int = TUBE_STEPS, cap_start: bool = True, cap_end: bool = True) -> None:
    """One continuous round tube along a 3D polyline (a whole arm or leg), `radii` per point,
    `mat` one material or one per polyline segment. Each segment gets `steps` bands, so a
    joint blended by bind_chain bends over several rings instead of creasing."""
    pts = [Vector(p) for p in points]
    seg_mats = [mat] * (len(pts) - 1) if isinstance(mat, str) else list(mat)
    centres, widths, band_mats = [], [], []
    for i in range(len(pts) - 1):
        for k in range(steps):
            t = k / steps
            centres.append(pts[i].lerp(pts[i + 1], t))
            widths.append(radii[i] + (radii[i + 1] - radii[i]) * t)
            band_mats.append(seg_mats[i])
    centres.append(pts[-1])
    widths.append(radii[-1])
    axes = rigging.joint_axes(centres)
    # Parallel-transported side vector: the rings do not twist along a bent limb.
    side = axes[0].cross(Vector((1.0, 0.0, 0.0)))
    if side.length < 0.3:
        side = axes[0].cross(Vector((0.0, 1.0, 0.0)))
    verts = []
    for c, w, axis in zip(centres, widths, axes):
        side = (side - axis * side.dot(axis)).normalized()
        up = axis.cross(side)
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            verts.append(tuple(c + (side * math.cos(a) + up * math.sin(a)) * w))
    faces, mats = [], []
    for r in range(len(centres) - 1):
        for k in range(segments):
            a, b = r * segments + k, r * segments + (k + 1) % segments
            faces.append((a, a + segments, b + segments, b))
            mats.append(band_mats[r])
    if cap_start:
        faces.append(tuple(range(segments)))
        mats.append(band_mats[0])
    if cap_end:
        last = (len(centres) - 1) * segments
        faces.append(tuple(reversed(range(last, last + segments))))
        mats.append(band_mats[-1])
    m.polyhedron(verts, faces, mats)


def ellipsoid(m: MeshBuilder, center, radii, mat: str, segments: int = SEG_SMALL, rings: int = RINGS_SMALL,
              dome: bool = False) -> None:
    """UV ellipsoid with pole vertices; `dome` keeps only the top half (open at the bottom)."""
    cx, cy, cz = center
    rx, ry, rz = radii
    lats = [math.pi * i / (rings + 1) for i in range(1, rings + 1)]
    if dome:
        lats = [a for a in lats if a <= math.pi / 2 + 1e-6]
        if lats[-1] < math.pi / 2 - 1e-6:
            lats.append(math.pi / 2)
    verts, faces = [], []
    for a in lats:  # from the top pole downwards
        for k in range(segments):
            t = 2.0 * math.pi * k / segments
            verts.append((cx + rx * math.sin(a) * math.cos(t), cy + ry * math.sin(a) * math.sin(t),
                          cz + rz * math.cos(a)))
    n = len(lats)
    for r in range(n - 1):
        for k in range(segments):
            a, b = r * segments + k, r * segments + (k + 1) % segments
            faces.append((a, a + segments, b + segments, b))
    top = len(verts)
    verts.append((cx, cy, cz + rz))
    for k in range(segments):
        faces.append((top, k, (k + 1) % segments))
    if not dome:
        bottom = len(verts)
        verts.append((cx, cy, cz - rz))
        last = (n - 1) * segments
        for k in range(segments):
            faces.append((bottom, last + (k + 1) % segments, last + k))
    m.polyhedron(verts, faces, mat)


def ribbon(m: MeshBuilder, points: list[tuple], half_widths, thickness: float, mat: str,
           x: float = 0.0) -> None:
    """Flat strip along a (y, z) polyline, `half_widths` (one, or one per point) across x and
    `thickness` across the line: aprons, towels, bandanas."""
    if isinstance(half_widths, (int, float)):
        half_widths = [half_widths] * len(points)
    count = len(points)
    verts, faces = [], []
    for i, ((y, z), w) in enumerate(zip(points, half_widths, strict=True)):
        y0, z0 = points[max(i - 1, 0)]
        y1, z1 = points[min(i + 1, count - 1)]
        ty, tz = y1 - y0, z1 - z0
        length = math.hypot(ty, tz) or 1.0
        ny, nz = -tz / length * thickness / 2.0, ty / length * thickness / 2.0
        verts += [(x - w, y + ny, z + nz), (x + w, y + ny, z + nz),
                  (x + w, y - ny, z - nz), (x - w, y - ny, z - nz)]
    for i in range(count - 1):
        a, b = 4 * i, 4 * (i + 1)
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
    faces.append((3, 2, 1, 0))
    last = 4 * (count - 1)
    faces.append((last, last + 1, last + 2, last + 3))
    m.polyhedron(verts, faces, mat)


def strap(m: MeshBuilder, points: list[tuple], radius: float, mat: str) -> None:
    """One continuous square cord through 3D points (suspenders, bag straps, cords)."""
    pts = [Vector(p) for p in points]
    verts, faces = [], []
    for i, p in enumerate(pts):
        tangent = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = tangent.cross(Vector((1.0, 0.0, 0.0)))
        if side.length < 0.3:
            side = tangent.cross(Vector((0.0, 1.0, 0.0)))
        side.normalize()
        normal = tangent.cross(side)
        for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
            verts.append(tuple(p + (side * a + normal * b) * radius))
    for i in range(len(pts) - 1):
        a, b = 4 * i, 4 * (i + 1)
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
    faces.append((3, 2, 1, 0))
    last = 4 * (len(pts) - 1)
    faces.append((last, last + 1, last + 2, last + 3))
    m.polyhedron(verts, faces, mat)


# --- villager body ----------------------------------------------------------------------


def build_head(b: Body, m: MeshBuilder) -> None:
    """Head, face and hair (bound to `head` by the caller)."""
    r, hz = b.head_r, b.head_center
    ellipsoid(m, (0, 0, hz), tuple(k * r for k in HEAD_SCALE), "skin", segments=SEG_HEAD,
              rings=RINGS_HEAD)
    for side in ("L", "R"):
        x = SIDES[side]
        build_eye(m, x * 0.36 * r, hz + 0.06 * r, b.head_front, hz, r, "skin")
        # Arched brow, thick in the middle and tapering to the outer end.
        brow = []
        for dx, dz in ((0.17, 0.34), (0.36, 0.41), (0.55, 0.36)):
            brow.append((x * dx * r, b.head_front(x * dx * r, dz * r) + 0.035 * r, hz + dz * r))
        tube(m, brow, [0.045 * r, 0.06 * r, 0.03 * r], "hair", segments=SEG_TINY, steps=2)
        build_ear(m, x, (x * 0.98 * r, -0.05 * r, hz), r, "skin", "skin_shade")
    build_nose(m, b, r, hz)
    # Small smile: a curved, tapered line with a soft lower lip under it.
    mouth = []
    for t in (-1.0, -0.5, 0.0, 0.5, 1.0):
        dx, dz = 0.17 * r * t, -0.52 * r + 0.035 * r * t * t
        mouth.append((dx, b.head_front(dx, dz) + 0.012 * r, hz + dz))
    tube(m, mouth, [0.018 * r, 0.03 * r, 0.035 * r, 0.03 * r, 0.018 * r], "eye_dark",
         segments=SEG_TINY, steps=1)
    ellipsoid(m, (0, b.head_front(0.0, -0.62 * r) - 0.01 * r, hz - 0.62 * r),
              (0.15 * r, 0.06 * r, 0.06 * r), "skin")
    build_hair(b, m)


def build_eye(m: MeshBuilder, ex: float, ez: float, face_y, hz: float, r: float, lid: str,
              lid_drop: float = 0.0, lid_tilt: float = 0.0) -> None:
    """Eye white, round iris with pupil, a catchlight and a skin upper lid over the top.
    `face_y(dx, dz)` is the face surface; `lid_drop` lowers the lid (sleepier, cheekier),
    `lid_tilt` lowers its outer side (sign = which way)."""
    fy = face_y(ex, ez - hz)
    white = (ex, fy - 0.03 * r, ez)
    m.sphere(white, 0.22 * r, "eye_white", scale=(0.9, 0.55, 1.1), subdivisions=2)
    front = white[1] + 0.121 * r
    ellipsoid(m, (ex, front - 0.012 * r, ez - 0.01 * r), (0.11 * r, 0.03 * r, 0.135 * r), "eye_dark",
              segments=SEG_LIMB, rings=RINGS_SMALL)
    ellipsoid(m, (ex - 0.04 * r, front + 0.02 * r, ez + 0.05 * r), (0.032 * r,) * 3, "eye_white",
              segments=SEG_TINY, rings=2)
    lid_z = ez + (0.08 - lid_drop) * r
    ellipsoid(m, (ex, white[1] + 0.004 * r, lid_z), (0.215 * r, 0.14 * r, 0.25 * r - (lid_z - ez)),
              lid, segments=SEG_LIMB, rings=RINGS_SMALL, dome=True)
    if lid_tilt:
        # Outer corner pulled down: a little wedge of lid over the outer top of the eye.
        ellipsoid(m, (ex + lid_tilt * 0.09 * r, white[1] + 0.006 * r, lid_z - 0.02 * r),
                  (0.12 * r, 0.13 * r, 0.07 * r), lid)


def build_ear(m: MeshBuilder, x: float, centre, r: float, mat: str, hollow: str,
              size=(0.12, 0.18, 0.24)) -> None:
    """Ear: an outer rim with a darker hollow facing outwards."""
    cx, cy, cz = centre
    ellipsoid(m, centre, tuple(k * r for k in size), mat)
    ellipsoid(m, (cx + x * 0.05 * r, cy + 0.01 * r, cz), (0.08 * r, size[1] * 0.62 * r, size[2] * 0.66 * r),
              hollow)


def build_nose(m: MeshBuilder, b: Body, r: float, hz: float) -> None:
    nose_r, nose_scale = b.nose
    ny = b.head_front(0.0, -0.12 * r)
    centre = (0, ny + 0.4 * nose_r, hz - 0.12 * r)
    ellipsoid(m, centre, tuple(nose_r * k for k in nose_scale), "skin", segments=SEG_LIMB,
              rings=RINGS_LIMB)
    for x in (-1.0, 1.0):
        wing = (x * 0.62 * nose_r * nose_scale[0], centre[1] - 0.25 * nose_r, centre[2] - 0.35 * nose_r)
        ellipsoid(m, wing, (0.42 * nose_r, 0.42 * nose_r, 0.38 * nose_r), "skin")
        ellipsoid(m, (x * 0.3 * nose_r, centre[1] - 0.1 * nose_r, centre[2] - 0.62 * nose_r * nose_scale[2]),
                  (0.16 * nose_r, 0.14 * nose_r, 0.1 * nose_r), "skin_shade")


# Hair locks are small and soft: fewer segments keep the body inside its vertex budget.
LOCK = {"segments": SEG_TINY, "rings": 3}


def build_hair(b: Body, m: MeshBuilder) -> None:
    """A cap over the top and back, clumped locks round its lower edge and a fringe; men
    have sideburns, women wear it down to the nape."""
    r, hz = b.head_r, b.head_center
    cap_c, cap_r = (0, -0.2 * r, hz + 0.45 * r), (1.04 * r, 1.0 * r, 0.8 * r)
    ellipsoid(m, cap_c, cap_r, "hair", segments=SEG_HEAD, rings=RINGS_TORSO)
    # Locks hang from the cap's rim, round the back from ear to ear.
    count = 9
    for i in range(count):
        a = math.radians(205 + 130 * i / (count - 1))  # angle round the head, back = 270°
        x, y = math.cos(a) * 0.98 * r, -0.2 * r + math.sin(a) * 0.95 * r
        drop = 0.05 * r * (i % 2)
        ellipsoid(m, (x, y, hz + 0.05 * r - drop), (0.2 * r, 0.17 * r, 0.3 * r), "hair", **LOCK)
    # Fringe: soft locks along the front hairline, above the brows.
    for i, dx in enumerate((-0.45, -0.15, 0.15, 0.45)):
        dz = 0.72 - 0.04 * (i % 2)
        y = b.head_front(dx * r, dz * r) - 0.03 * r
        ellipsoid(m, (dx * r, y, hz + dz * r), (0.2 * r, 0.09 * r, 0.13 * r), "hair", **LOCK)
    if b.female:
        ellipsoid(m, (0, -0.45 * r, hz - 0.3 * r), (1.02 * r, 0.62 * r, 0.95 * r), "hair",
                  segments=SEG_TORSO, rings=RINGS_TORSO)
        for i in range(7):
            a = math.radians(215 + 110 * i / 6)
            x, y = math.cos(a) * 0.9 * r, -0.45 * r + math.sin(a) * 0.55 * r
            ellipsoid(m, (x, y, hz - (1.1 + 0.08 * (i % 2)) * r), (0.2 * r, 0.16 * r, 0.3 * r), "hair", **LOCK)
    else:
        for x in (-1.0, 1.0):
            ellipsoid(m, (x * 0.92 * r, 0.14 * r, hz + 0.08 * r), (0.09 * r, 0.11 * r, 0.3 * r), "hair", **LOCK)


def bind_torso(b: Body, sk: SkinnedBuilder) -> None:
    """Binds the new vertices along hips → spine → chest → neck, blended like the body's
    torso: anything worn on the trunk (clothes, straps, aprons) bends with it."""
    sk.bind_chain(*b.torso_chain())


def build_villager_body(b: Body, sk: SkinnedBuilder) -> None:
    m = sk.mesh
    waist = b.torso[0]
    pt = b.pelvis_top

    # Trousers (or the skirt) and the shirt: one surface from the legs up to the neck.
    neck_ring = (b.neck_base + 0.02, 0.075, 0.065, 0.0)
    if b.female:
        loft(m, b.lower + [(pt + 0.02, waist[1] + 0.01, waist[2] + 0.01, waist[3])], "pants")
        # A soft ruffle round the hem.
        z0, rx, ry, cy = b.lower[0]
        ruffle(m, z0 - 0.04, z0 + 0.012, rx + 0.012, ry + 0.012, cy, "pants")
        loft(m, b.torso + [neck_ring], "shirt")
    else:
        rings = b.lower + b.torso + [neck_ring]
        loft(m, rings, ["pants" if z1 <= pt + 1e-6 else "shirt"
                        for (z0, *_), (z1, *_) in zip(rings, rings[1:])])
        # Side pockets: a slanted seam on each hip.
        for x in (-1.0, 1.0):
            rx = b.ring_at(pt - 0.03)[0]
            seam = [(x * f * rx, b.front_y(z, x * f * rx) + 0.003, z)
                    for f, z in ((0.5, pt - 0.03), (0.7, pt - 0.08), (0.86, pt - 0.12))]
            strap(m, seam, 0.006, "pants")
    loft(m, [(pt - 0.02, waist[1] + 0.012, waist[2] + 0.012, waist[3]),
             (pt + 0.025, waist[1] + 0.012, waist[2] + 0.012, waist[3])], "accent")
    if not b.female:
        m.box((0, waist[3] + waist[2] + 0.02, pt + 0.002), (0.05, 0.014, 0.042), "brass")
    build_shirt_details(b, m)
    bind_torso(b, sk)

    tube(m, [(0, 0, b.neck_base - 0.02), (0, 0.005, b.neck_base + 0.03), (0, 0.01, b.head_base + 0.04)],
         [0.06, 0.06, 0.06], "skin", steps=2)
    sk.bind_chain(["chest", "neck", "head"], [((0, 0, b.neck_base), (0, 0, 1)),
                                              ((0, 0, b.head_base), (0, 0, 1))], [0.025, 0.03])

    build_head(b, m)
    sk.bind("head")

    sleeve = "shirt" if b.female else "skin"
    for side in ("L", "R"):
        shoulder, elbow, wrist, _hand = b.arm(side)
        # The shoulder ball stays on the chest; the arm tube starts inside it and blends.
        m.sphere(shoulder, b.arm_r + 0.014, "shirt", subdivisions=2)
        sk.bind("chest")
        tube(m, [shoulder, elbow, wrist], [b.arm_r, b.arm_r * 0.89, b.arm_r * 0.78], ["shirt", sleeve])
        # Sleeve cuff: above the elbow on short sleeves, at the wrist on long ones.
        if b.female:
            cuff = (Vector(elbow).lerp(Vector(wrist), 0.86), Vector(wrist), b.arm_r * 0.78 + 0.008)
        else:
            cuff = (Vector(shoulder).lerp(Vector(elbow), 0.8), Vector(shoulder).lerp(Vector(elbow), 0.97),
                    b.arm_r * 0.9 + 0.008)
        m.limb(cuff[0], cuff[1], cuff[2], "shirt", segments=SEG_LIMB)
        sk.bind_chain(*b.arm_chain(side))
        build_hand(b, m, side, "skin")
        sk.bind(f"hand.{side}")

    for side in ("L", "R"):
        hip, knee, ankle, _toe = b.leg(side)
        shin = "skin" if b.female else "pants"
        if b.female:
            # The skirt hides the thigh: the bare leg starts just above the knee.
            top = (hip[0], 0.0, knee[2] + 0.07)
            tube(m, [top, knee, ankle], [b.leg_r * 0.86, b.leg_r * 0.84, b.leg_r * 0.72], shin)
        else:
            tube(m, [hip, knee, ankle], [b.leg_r, b.leg_r * 0.87, b.leg_r * 0.72], "pants")
            # Trouser hem just above the boot.
            m.limb((ankle[0], 0.0, ankle[2] + 0.03), (ankle[0], 0.0, ankle[2] + 0.06),
                   b.leg_r * 0.72 + 0.012, "pants", segments=SEG_LIMB)
        sk.bind_chain(*b.leg_chain(side))
        build_boot(b, m, ankle)
        sk.bind(f"foot.{side}")


def ruffle(m: MeshBuilder, z0: float, z1: float, rx: float, ry: float, cy: float, mat: str,
           waves: int = 14, amp: float = 0.06) -> None:
    """Closed band whose radius waves round the body: a ruffled hem."""
    segments = waves * 3
    verts, faces = [], []
    for z in (z0, z1):
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            w = 1.0 + amp * math.sin(waves * a) * (1.0 if z == z0 else 0.4)
            verts.append((rx * w * math.cos(a), cy + ry * w * math.sin(a), z))
    for k in range(segments):
        faces.append((k, (k + 1) % segments, segments + (k + 1) % segments, segments + k))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, 2 * segments)))
    m.polyhedron(verts, faces, mat)


def build_shirt_details(b: Body, m: MeshBuilder) -> None:
    """Collar with points at the front and a button placket down the chest."""
    nb = b.neck_base
    loft(m, [(nb - 0.005, 0.088, 0.078, 0.0), (nb + 0.04, 0.094, 0.084, 0.004)], "shirt")
    for x in (-1.0, 1.0):
        ribbon(m, [(b.front_y(nb + 0.005, x * 0.04) + 0.008, nb + 0.03),
                   (b.front_y(nb - 0.05, x * 0.045) + 0.01, nb - 0.05)], [0.032, 0.006], 0.008, "shirt",
               x=x * 0.04)
    top = nb - 0.09
    for i in range(3):
        z = top - i * (top - b.chest_base + 0.02) / 2.0
        m.cylinder((0, b.front_y(z) - 0.002, z), 0.012, 0.012, "button", segments=SEG_SMALL, axis="y")


def build_boot(b: Body, m: MeshBuilder, ankle) -> None:
    """Rounded boot with a dark sole sticking out a little, laces across the instep."""
    boot = (0.075, 0.15, 0.065) if not b.female else (0.062, 0.125, 0.056)
    k = 1.12 if b.stout else 1.0
    bx, by, bz = boot[0] * k, boot[1] * k, boot[2]
    cz = bz - 0.004
    ellipsoid(m, (ankle[0], 0.045, cz), (bx, by, bz), "shoes", segments=SEG_LIMB, rings=RINGS_LIMB)
    m.limb((ankle[0], -0.01, 0.03), (ankle[0], 0.0, ankle[2] + 0.03), b.leg_r * 0.8, "shoes",
           segments=SEG_LIMB)
    ellipsoid(m, (ankle[0], 0.045, 0.01), (bx * 1.06, by * 1.04, 0.017), "sole", segments=SEG_LIMB,
              rings=RINGS_SMALL)
    for y in (0.05, 0.08, 0.11):
        top = cz + bz * math.sqrt(max(0.0, 1.0 - ((y * k - 0.045) / by) ** 2)) + 0.002
        strap(m, [(ankle[0] - 0.022, y * k, top - 0.006), (ankle[0], y * k + 0.006, top),
                  (ankle[0] + 0.022, y * k, top - 0.006)], 0.004, "sole")


def build_hand(b: Body, m: MeshBuilder, side: str, mat: str, grow: float = 1.0) -> None:
    """Mitten hand: knuckle bulge across the back, a two-part thumb pointing forward."""
    x = SIDES[side]
    hr = b.hand_r * grow
    cx, cy, cz = b.hand_center(side)
    ellipsoid(m, (cx, cy, cz), (0.72 * hr, 0.92 * hr, 1.0 * hr), mat, segments=SEG_LIMB,
              rings=RINGS_LIMB)
    ellipsoid(m, (cx + x * 0.2 * hr, cy, cz - 0.12 * hr), (0.58 * hr, 0.86 * hr, 0.34 * hr), mat,
              segments=SEG_LIMB, rings=RINGS_SMALL)
    base = (cx - x * 0.35 * hr, cy + 0.62 * hr, cz + 0.28 * hr)
    tip = (cx - x * 0.4 * hr, cy + 0.92 * hr, cz + 0.02 * hr)
    ellipsoid(m, base, (0.3 * hr, 0.34 * hr, 0.36 * hr), mat)
    ellipsoid(m, tip, (0.24 * hr, 0.26 * hr, 0.28 * hr), mat)


# --- accessories --------------------------------------------------------------------------
# Hats sit above head_center + 0.45 r (the brows are at + 0.38 r); body items follow the
# clothed surface through Body.front_y / back_y.


def acc_straw_hat(b: Body, sk: SkinnedBuilder) -> None:
    r, hz = b.head_r, b.head_center
    m = sk.mesh
    m.cylinder((0, -0.12 * r, hz + 0.55 * r), 1.85 * r, 0.09 * r, "straw", segments=SEG_HEAD)
    m.cylinder((0, -0.12 * r, hz + 0.55 * r), 1.12 * r, 0.8 * r, "straw", segments=SEG_TORSO,
               radius_top=0.92 * r)
    m.cylinder((0, -0.12 * r, hz + 0.62 * r), 1.14 * r, 0.17 * r, "leather", segments=SEG_TORSO,
               radius_top=1.1 * r)
    # Band knot with two short tails on the left side.
    knot = (-1.13 * r, -0.12 * r, hz + 0.7 * r)
    ellipsoid(m, knot, (0.06 * r, 0.12 * r, 0.1 * r), "leather")
    for dy in (-0.1, 0.1):
        m.limb(knot, (knot[0] - 0.02 * r, knot[1] + dy * r, knot[2] - 0.22 * r), 0.05 * r, "leather",
               radius_end=0.03 * r, segments=SEG_TINY)
    sk.bind("head")


def acc_wool_cap(b: Body, sk: SkinnedBuilder) -> None:
    """Lumberjack's knitted cap (gorro) with a pompom."""
    r, hz = b.head_r, b.head_center
    ellipsoid(sk.mesh, (0, -0.16 * r, hz + 0.45 * r), (1.12 * r, 1.14 * r, 0.95 * r), "accent_knit",
              segments=SEG_TORSO, rings=RINGS_TORSO, dome=True)
    sk.mesh.cylinder((0, -0.16 * r, hz + 0.43 * r), 1.17 * r, 0.24 * r, "accent_knit", segments=SEG_TORSO)
    ellipsoid(sk.mesh, (0, -0.2 * r, hz + 1.42 * r), (0.26 * r, 0.26 * r, 0.24 * r), "accent_knit")
    sk.bind("head")


def acc_guard_cap(b: Body, sk: SkinnedBuilder) -> None:
    """Guard's kepi: tall crown, flat top, leather visor and band, brass badge."""
    r, hz = b.head_r, b.head_center
    m = sk.mesh
    m.cylinder((0, -0.12 * r, hz + 0.45 * r), 1.13 * r, 0.62 * r, "accent", segments=SEG_TORSO,
               radius_top=1.2 * r)
    m.cylinder((0, -0.12 * r, hz + 0.45 * r), 1.15 * r, 0.16 * r, "leather", segments=SEG_TORSO)
    m.box((0, 0.98 * r, hz + 0.5 * r), (1.3 * r, 0.6 * r, 0.07 * r), "leather")
    m.box((0, 1.04 * r, hz + 0.8 * r), (0.26 * r, 0.06 * r, 0.26 * r), "brass")
    sk.bind("head")


def acc_capital_helmet(b: Body, sk: SkinnedBuilder) -> None:
    r, hz = b.head_r, b.head_center
    ellipsoid(sk.mesh, (0, -0.12 * r, hz + 0.45 * r), (1.16 * r, 1.2 * r, 0.95 * r), "metal",
              segments=SEG_TORSO, rings=RINGS_TORSO, dome=True)
    sk.mesh.cylinder((0, -0.12 * r, hz + 0.43 * r), 1.5 * r, 0.06 * r, "metal", segments=SEG_HEAD)
    sk.mesh.box((0, -0.12 * r, hz + 1.4 * r), (0.14 * r, 1.5 * r, 0.3 * r), "accent")
    sk.bind("head")


def acc_baker_hat(b: Body, sk: SkinnedBuilder) -> None:
    """Puffy white baker's toque."""
    r, hz = b.head_r, b.head_center
    sk.mesh.cylinder((0, -0.12 * r, hz + 0.45 * r), 1.1 * r, 0.5 * r, "cloth_white", segments=SEG_TORSO,
                     radius_top=1.14 * r)
    ellipsoid(sk.mesh, (0, -0.12 * r, hz + 1.2 * r), (1.4 * r, 1.4 * r, 0.62 * r), "cloth_white",
              segments=SEG_TORSO, rings=RINGS_TORSO)
    sk.bind("head")


def acc_headscarf(b: Body, sk: SkinnedBuilder) -> None:
    """Scarf tied at the nape, two tails hanging."""
    r, hz = b.head_r, b.head_center
    ellipsoid(sk.mesh, (0, -0.18 * r, hz + 0.42 * r), (1.14 * r, 1.16 * r, 0.92 * r), "accent",
              segments=SEG_TORSO, rings=RINGS_TORSO, dome=True)
    sk.mesh.cylinder((0, -0.18 * r, hz + 0.3 * r), 1.15 * r, 0.14 * r, "accent", segments=SEG_TORSO,
                     radius_top=1.14 * r)
    knot = (0, -1.25 * r, hz + 0.1 * r)
    ellipsoid(sk.mesh, knot, (0.3 * r, 0.22 * r, 0.24 * r), "accent")
    for x in (-1.0, 1.0):
        sk.mesh.limb(knot, (x * 0.22 * r, -1.35 * r, hz - 0.65 * r), 0.16 * r, "accent",
                     radius_end=0.06 * r, segments=SEG_TINY)
    sk.bind("head")


def acc_hair_bun(b: Body, sk: SkinnedBuilder) -> None:
    r, hz = b.head_r, b.head_center
    ellipsoid(sk.mesh, (0, -0.98 * r, hz + 0.62 * r), (0.45 * r, 0.4 * r, 0.42 * r), "hair",
              segments=SEG_LIMB, rings=RINGS_LIMB)
    sk.bind("head")


def acc_braids(b: Body, sk: SkinnedBuilder) -> None:
    r, hz = b.head_r, b.head_center
    for x in (-1.0, 1.0):
        for i, (dz, size) in enumerate(((-0.55, 0.24), (-0.95, 0.22), (-1.32, 0.19))):
            ellipsoid(sk.mesh, (x * (0.82 + 0.04 * i) * r, -0.62 * r, hz + dz * r),
                      (size * r, size * r, size * 1.2 * r), "hair")
        ellipsoid(sk.mesh, (x * 0.9 * r, -0.62 * r, hz - 1.55 * r), (0.12 * r, 0.12 * r, 0.1 * r),
                  "accent")
    sk.bind("head")


def acc_hair_bow(b: Body, sk: SkinnedBuilder) -> None:
    r, hz = b.head_r, b.head_center
    center = (0.5 * r, -0.25 * r, hz + 1.12 * r)
    for x in (-1.0, 1.0):
        ellipsoid(sk.mesh, (center[0] + x * 0.3 * r, center[1], center[2]), (0.3 * r, 0.12 * r, 0.22 * r),
                  "accent")
    ellipsoid(sk.mesh, center, (0.12 * r, 0.14 * r, 0.13 * r), "accent")
    sk.bind("head")


def acc_goggles(b: Body, sk: SkinnedBuilder) -> None:
    """Smith's goggles pushed up on the forehead."""
    r, hz = b.head_r, b.head_center
    m = sk.mesh
    m.cylinder((0, -0.16 * r, hz + 0.44 * r), 1.13 * r, 0.15 * r, "leather", segments=SEG_TORSO)
    for x in (-1.0, 1.0):
        y = b.head_front(0.4 * r, 0.6 * r)
        m.cylinder((x * 0.4 * r, y, hz + 0.6 * r), 0.26 * r, 0.26 * r, "brass", segments=SEG_LIMB, axis="y")
        m.cylinder((x * 0.4 * r, y + 0.1 * r, hz + 0.6 * r), 0.19 * r, 0.18 * r, "eye_dark",
                   segments=SEG_LIMB, axis="y")
        m.sphere((x * 0.4 * r - 0.07 * r, y + 0.28 * r, hz + 0.67 * r), 0.045 * r, "eye_white",
                 subdivisions=1)
    sk.bind("head")


def _mustache(b: Body, m: MeshBuilder, size: float = 1.0) -> None:
    r, hz = b.head_r, b.head_center
    z = hz - 0.34 * r
    y = b.head_front(0.0, -0.34 * r) + 0.05 * r
    ellipsoid(m, (0, y, z), (0.2 * r * size, 0.12 * r, 0.12 * r * size), "hair")
    for x in (-1.0, 1.0):
        end = (x * 0.62 * r * size, b.head_front(0.6 * r, -0.48 * r) + 0.04 * r, z - 0.14 * r)
        m.limb((x * 0.08 * r, y, z), end, 0.13 * r * size, "hair", radius_end=0.05 * r, segments=SEG_SMALL)


def acc_mustache(b: Body, sk: SkinnedBuilder) -> None:
    _mustache(b, sk.mesh)
    sk.bind("head")


def acc_beard(b: Body, sk: SkinnedBuilder) -> None:
    """Full bushy beard with sideburns and a mustache."""
    r, hz = b.head_r, b.head_center
    ellipsoid(sk.mesh, (0, 0.55 * r, hz - 0.62 * r), (0.92 * r, 0.6 * r, 0.7 * r), "hair",
              segments=SEG_TORSO, rings=RINGS_TORSO)
    for x in (-1.0, 1.0):
        ellipsoid(sk.mesh, (x * 0.84 * r, 0.12 * r, hz - 0.2 * r), (0.22 * r, 0.42 * r, 0.5 * r),
                  "hair")
    _mustache(b, sk.mesh, 1.1)
    sk.bind("head")


def acc_kerchief(b: Body, sk: SkinnedBuilder) -> None:
    """Farmer's neck bandana knotted with its point down the chest."""
    nb = b.neck_base
    loft(sk.mesh, [(nb - 0.01, 0.105, 0.095, 0.0), (nb + 0.045, 0.085, 0.078, 0.005)], "accent")
    z2 = nb - 0.15
    ribbon(sk.mesh, [(b.front_y(nb - 0.005) + 0.004, nb - 0.005), (b.front_y(z2) + 0.012, z2)],
           [0.1, 0.012], 0.012, "accent")
    bind_torso(b, sk)


def acc_whistle(b: Body, sk: SkinnedBuilder) -> None:
    """Brass whistle on a cord around the guard's neck."""
    nb = b.neck_base
    z1 = nb - 0.17
    y1 = b.front_y(z1) + 0.012
    strap(sk.mesh, [(-0.075, b.front_y(nb, 0.075) + 0.008, nb + 0.01), (0.0, y1, z1),
                    (0.075, b.front_y(nb, 0.075) + 0.008, nb + 0.01)], 0.006, "leather")
    sk.mesh.cylinder((-0.03, y1 + 0.022, z1 - 0.025), 0.02, 0.06, "brass", segments=SEG_LIMB, axis="x")
    sk.mesh.box((-0.04, y1 + 0.022, z1 - 0.005), (0.02, 0.025, 0.02), "brass")
    bind_torso(b, sk)


def acc_beads(b: Body, sk: SkinnedBuilder) -> None:
    """Healer's necklace of red and white beads (guias)."""
    nb = b.neck_base
    count = 11
    for i in range(count):
        t = -1.0 + 2.0 * i / (count - 1)
        x = 0.1 * t
        z = nb + 0.005 - 0.16 * (1.0 - t * t)
        y = b.front_y(z, x) + 0.016
        mat = "beads_red" if i % 2 == 0 else "cloth_white"
        sk.mesh.sphere((x, y, z), 0.016, mat, subdivisions=1)
    bind_torso(b, sk)


def acc_shawl(b: Body, sk: SkinnedBuilder) -> None:
    """White shawl over the shoulders, knotted in front."""
    reach = b.shoulder_x + b.arm_r + 0.03
    z1, z2 = b.shoulder_z - 0.15, b.shoulder_z + 0.03
    _rx1, ry1, cy1 = b.ring_at(z1)
    _rx2, ry2, cy2 = b.ring_at(z2)
    loft(sk.mesh, [(z1, reach, ry1 + 0.045, cy1), (z2, reach - 0.015, ry2 + 0.04, cy2),
                   (b.neck_base + 0.02, 0.105, 0.095, 0.0)], "cloth_white", segments=SEG_TORSO,
         cap_top=False, cap_bottom=False)
    ellipsoid(sk.mesh, (0, cy1 + ry1 + 0.05, z1 + 0.01), (0.05, 0.035, 0.04), "cloth_white")
    bind_torso(b, sk)


def acc_vest(b: Body, sk: SkinnedBuilder) -> None:
    """Tavern keeper's vest with brass buttons."""
    grow = [(z, rx + 0.018, ry + 0.018, cy) for z, rx, ry, cy in b.torso]
    loft(sk.mesh, [ring for ring in grow if ring[0] <= b.chest_base + 1e-6], "accent",
         cap_top=False, cap_bottom=False)
    bind_torso(b, sk)
    top = b.neck_base - 0.04
    rx, ry, cy = b.ring_at(top)
    loft(sk.mesh, [ring for ring in grow if b.chest_base - 1e-6 <= ring[0] < top]
         + [(top, rx + 0.018, ry + 0.018, cy)], "accent", cap_top=False, cap_bottom=False)
    for z in (b.pelvis_top + 0.05, b.chest_base + 0.0, b.chest_base + 0.09):
        sk.mesh.cylinder((0, b.front_y(z) + 0.016, z), 0.012, 0.01, "brass", segments=SEG_SMALL, axis="y")
    bind_torso(b, sk)


def acc_suspenders(b: Body, sk: SkinnedBuilder) -> None:
    pt, cb, mid = b.pelvis_top, b.chest_base, 1.04 * b.s
    lift = 0.012
    for x in (-1.0, 1.0):
        strap(sk.mesh, [(x * 0.09, b.front_y(pt, 0.09) + lift, pt),
                        (x * 0.1, b.front_y(cb, 0.1) + lift, cb)], 0.016, "accent")
        strap(sk.mesh, [(x * 0.06, b.back_y(pt, 0.06) - lift, pt),
                        (x * 0.08, b.back_y(cb, 0.08) - lift, cb)], 0.016, "accent")
    bind_torso(b, sk)
    for x in (-1.0, 1.0):
        strap(sk.mesh, [(x * 0.1, b.front_y(cb, 0.1) + lift, cb),
                        (x * 0.11, b.front_y(mid, 0.11) + lift, mid),
                        (x * 0.115, 0.0, b.neck_base + 0.02),
                        (x * 0.1, b.back_y(mid, 0.1) - lift, mid),
                        (x * 0.08, b.back_y(cb, 0.08) - lift, cb)], 0.016, "accent")
        sk.mesh.box((x * 0.1, b.front_y(cb, 0.1) + lift + 0.01, cb), (0.03, 0.012, 0.03), "brass")
    bind_torso(b, sk)


def acc_bar_towel(b: Body, sk: SkinnedBuilder) -> None:
    """White bar towel over the left shoulder."""
    x0 = -0.72 * b.shoulder_x
    sz = b.shoulder_z
    top = b.neck_base + 0.015
    points = [(b.back_y(sz - 0.24, x0) - 0.01, sz - 0.24), (b.back_y(sz - 0.04, x0) - 0.012, sz - 0.04),
              (0.0, top), (b.front_y(sz - 0.04, x0) + 0.012, sz - 0.04),
              (b.front_y(sz - 0.27, x0) + 0.01, sz - 0.27)]
    ribbon(sk.mesh, points, 0.055, 0.012, "cloth_white", x=x0)
    bind_torso(b, sk)


def _cross_strap(b: Body, sk: SkinnedBuilder, to_side: float, mat: str, radius: float) -> None:
    """Strap from one shoulder across the chest and back to the opposite hip."""
    nb, pt = b.neck_base, b.pelvis_top
    s = to_side
    zs = [b.chest_base + 0.17, b.chest_base + 0.05, b.pelvis_top + 0.06]
    xs = [-s * 0.06, s * 0.05, s * 0.16]
    front = [(-s * 0.12, 0.0, nb + 0.02)]
    back = [(-s * 0.12, 0.0, nb + 0.02)]
    for x, z in zip(xs, zs):
        rx = b.ring_at(z)[0]
        x = max(-rx * 0.9, min(rx * 0.9, x))
        front.append((x, b.front_y(z, x) + 0.014, z))
        back.append((x, b.back_y(z, x) - 0.014, z))
    hip_x = s * (b.ring_at(pt - 0.04)[0] + 0.01)
    front.append((hip_x, 0.02, pt - 0.04))
    back.append((hip_x, 0.0, pt - 0.04))
    strap(sk.mesh, front, radius, mat)
    strap(sk.mesh, back, radius, mat)


def acc_satchel(b: Body, sk: SkinnedBuilder) -> None:
    """Errand bag on a strap from the left shoulder to the right hip."""
    _cross_strap(b, sk, 1.0, "leather", 0.014)
    bind_torso(b, sk)
    rx = b.ring_at(b.pelvis_top - 0.08)[0]
    sk.mesh.box((rx + 0.04, 0.02, b.pelvis_top - 0.1), (0.07, 0.2, 0.16), "leather")
    sk.mesh.box((rx + 0.077, 0.02, b.pelvis_top - 0.05), (0.012, 0.2, 0.07), "accent")
    bind_torso(b, sk)


def acc_crossbelt(b: Body, sk: SkinnedBuilder) -> None:
    """Soldier's white crossbelt with a brass plate, and a leather belt."""
    _cross_strap(b, sk, -1.0, "cloth_white", 0.02)
    z = b.chest_base + 0.07
    x = b.ring_at(z)[0] * 0.0
    sk.mesh.box((x, b.front_y(z, x) + 0.03, z), (0.05, 0.012, 0.05), "brass")
    bind_torso(b, sk)
    _belt(b, sk)
    bind_torso(b, sk)


def _belt(b: Body, sk: SkinnedBuilder) -> None:
    pt = b.pelvis_top
    rx, ry, cy = b.ring_at(pt)
    loft(sk.mesh, [(pt - 0.025, rx + 0.022, ry + 0.022, cy), (pt + 0.03, rx + 0.022, ry + 0.022, cy)],
         "leather", cap_top=False, cap_bottom=False)
    sk.mesh.box((0, cy + ry + 0.028, pt + 0.002), (0.06, 0.014, 0.05), "brass")


def acc_herb_pouch(b: Body, sk: SkinnedBuilder) -> None:
    """Healer's herb pouch at the left hip, sprigs poking out."""
    _cross_strap(b, sk, -1.0, "leather", 0.012)
    bind_torso(b, sk)
    rx = b.ring_at(b.pelvis_top - 0.1)[0]
    c = (-(rx + 0.05), 0.02, b.pelvis_top - 0.12)
    ellipsoid(sk.mesh, c, (0.055, 0.09, 0.1), "leather")
    for dy, dz in ((-0.03, 0.12), (0.02, 0.14), (0.05, 0.1)):
        ellipsoid(sk.mesh, (c[0], c[1] + dy, c[2] + dz), (0.03, 0.03, 0.05), "herbs")
    bind_torso(b, sk)


def acc_baton_belt(b: Body, sk: SkinnedBuilder) -> None:
    """Guard's leather belt with a wooden baton at the right hip."""
    _belt(b, sk)
    pt = b.pelvis_top
    rx = b.ring_at(pt)[0] + 0.035
    sk.mesh.limb((rx, 0.06, pt + 0.04), (rx + 0.01, 0.1, pt - 0.32), 0.022, "leather", segments=SEG_SMALL)
    bind_torso(b, sk)


def _apron(b: Body, sk: SkinnedBuilder, mat: str, bottom: float, bib_top: float, wide: float) -> None:
    lift = 0.016
    pt, cb = b.pelvis_top, b.chest_base

    def panel(z_top: float, z_bottom: float, w_top: float, w_bottom: float, steps: int) -> None:
        zs = [z_top + (z_bottom - z_top) * i / steps for i in range(steps + 1)]
        ws = [w_top + (w_bottom - w_top) * i / steps for i in range(steps + 1)]
        ribbon(sk.mesh, [(b.front_y(z) + lift, z) for z in zs], ws, 0.012, mat)

    w = 0.04 if b.stout else 0.0
    panel(bib_top, cb, 0.1 + w * 0.5, 0.11 + w, 2)
    for x in (-1.0, 1.0):
        sk.mesh.limb((x * 0.085, b.front_y(bib_top) + lift, bib_top),
                     (x * 0.07, 0.0, b.neck_base + 0.02), 0.009, mat, segments=SEG_TINY)
    bind_torso(b, sk)
    panel(cb, pt + 0.03, 0.11 + w, 0.12 + w, 2)
    bind_torso(b, sk)
    rx, ry, cy = b.ring_at(pt)
    loft(sk.mesh, [(pt + 0.0, rx + 0.016, ry + 0.016, cy), (pt + 0.035, rx + 0.016, ry + 0.016, cy)],
         mat, cap_top=False, cap_bottom=False)
    panel(pt + 0.03, bottom, 0.12 + w, wide + w, 3)
    # Patch pocket on the skirt of the apron.
    zp = pt - 0.07
    ribbon(sk.mesh, [(b.front_y(z) + lift + 0.01, z) for z in (zp, zp - 0.04, zp - 0.08)],
           0.05 + w * 0.3, 0.008, mat)
    # Ties: a bow at the small of the back, two tails hanging.
    by = b.back_y(pt + 0.015) - 0.02
    ellipsoid(sk.mesh, (0, by, pt + 0.015), (0.02, 0.018, 0.02), mat)
    for x in (-1.0, 1.0):
        ellipsoid(sk.mesh, (x * 0.035, by - 0.004, pt + 0.02), (0.03, 0.012, 0.02), mat)
        strap(sk.mesh, [(x * 0.01, by, pt + 0.005), (x * 0.025, by - 0.006, pt - 0.08),
                        (x * 0.035, by - 0.004, pt - 0.15)], 0.007, mat)
    bind_torso(b, sk)


def acc_apron(b: Body, sk: SkinnedBuilder) -> None:
    _apron(b, sk, "apron_white", 0.4 * b.s, 1.03 * b.s, 0.17)


def acc_leather_apron(b: Body, sk: SkinnedBuilder) -> None:
    _apron(b, sk, "leather", 0.3 * b.s, 1.07 * b.s, 0.17)


def acc_gloves(b: Body, sk: SkinnedBuilder) -> None:
    """Smith's thick leather gloves."""
    for side in ("L", "R"):
        wrist = b.arm(side)[2]
        build_hand(b, sk.mesh, side, "leather", grow=1.14)
        sk.mesh.limb((wrist[0], 0.005, wrist[2] + 0.05), (wrist[0], 0.008, wrist[2] - 0.02),
                     b.arm_r * 1.12, "leather", radius_end=b.arm_r * 1.25, segments=SEG_SMALL)
        sk.bind(f"hand.{side}")


ACCESSORY_BUILDERS = {name: globals()[name] for name in ACCESSORIES}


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
            "spine": (-1.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.003 + 0.003 * breath)}
    for side in ("L", "R"):
        _limbs(pose, side, arm=(2.0, 5.0 + 1.5 * breath), forearm=10.0)
    return pose


def _gait(t: float, thigh: float, knee: float, arm: float, forearm: float, lean: float,
          bob: float) -> dict:
    s, c = wave(t), wave(t, 1, 0.25)
    pose = {"hips": (0.0, 0.0, 6.0 * s), "chest": (0.0, 0.0, -8.0 * s),
            "spine": (-lean, 0.0, 0.0), "head": (lean * 0.6, 0.0, 3.0 * s),
            ROOT_OFFSET: (0.0, 0.0, bob * wave(t, 2, 0.25) - bob)}
    _limbs(pose, "L", thigh=thigh * s, shin=-(5.0 + knee * max(0.0, c)), foot=6.0 * max(0.0, -s),
           arm=(-arm * s, 8.0), forearm=forearm + 10.0 * max(0.0, -s))
    _limbs(pose, "R", thigh=-thigh * s, shin=-(5.0 + knee * max(0.0, -c)), foot=6.0 * max(0.0, s),
           arm=(arm * s, 8.0), forearm=forearm + 10.0 * max(0.0, s))
    return pose


def walk_pose(t: float) -> dict:
    return _gait(t, thigh=34.0, knee=42.0, arm=28.0, forearm=14.0, lean=3.0, bob=0.022)


def run_pose(t: float) -> dict:
    return _gait(t, thigh=50.0, knee=85.0, arm=46.0, forearm=75.0, lean=12.0, bob=0.04)


def sleep_pose(t: float) -> dict:
    breath = wave(t)
    pose = {"chest": (2.5 * breath, 0.0, 0.0), "head": (4.0, 0.0, 8.0)}
    for side in ("L", "R"):
        _limbs(pose, side, thigh=4.0, shin=-6.0, arm=(4.0, 7.0), forearm=22.0)
    return pose


def work_pose(t: float) -> dict:
    s = wave(t)
    pose = {"spine": (-9.0 - 4.0 * s, 0.0, 0.0), "chest": (-3.0, 0.0, 3.0 * s),
            "head": (-14.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.008 - 0.006 * s)}
    _limbs(pose, "L", arm=(52.0 + 20.0 * s, 8.0), forearm=48.0 - 22.0 * s, thigh=3.0, shin=-4.0)
    _limbs(pose, "R", arm=(52.0 - 20.0 * s, 8.0), forearm=48.0 + 22.0 * s, thigh=3.0, shin=-4.0)
    return pose


def alert_pose(t: float) -> dict:
    look = wave(t)
    pose = {"head": (3.0, 0.0, 38.0 * look), "chest": (2.0, 0.0, 12.0 * look),
            "spine": (1.0, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.01)}
    for side in ("L", "R"):
        _limbs(pose, side, thigh=8.0, shin=-14.0, foot=6.0, arm=(14.0, 12.0), forearm=32.0)
    return pose


def tired_pose(t: float) -> dict:
    """Out of breath: bends forward and drops the head twice, upright at t = 0, 0.5 and 1."""
    b = 0.5 - 0.5 * math.cos(4.0 * math.pi * t)
    pose = {"spine": (-35.0 * b, 0.0, 0.0), "chest": (-10.0 * b + 1.5 * wave(t, 4), 0.0, 0.0),
            "head": (-25.0 * b, 0.0, 0.0), ROOT_OFFSET: (0.0, 0.0, -0.03 * b)}
    for side in ("L", "R"):
        _limbs(pose, side, thigh=6.0 * b, shin=-12.0 * b, arm=(20.0 + 30.0 * b, 10.0),
               forearm=20.0 + 15.0 * b)
    return pose


def fish_pose(t: float) -> dict:
    """Fishing: both hands hold the rod forward at the waist, the weight on one leg; now and
    then (t 0.7-0.85) a little tug lifts the rod tip."""
    breath = wave(t)
    tug = math.sin(math.pi * min(max((t - 0.7) / 0.15, 0.0), 1.0)) ** 2
    pose = {"spine": (-3.0, 0.0, 0.0), "chest": (1.0 * breath, 0.0, -6.0),
            "head": (-8.0, 0.0, 3.0 * wave(t, 1, 0.3)), "hips": (0.0, 0.0, 4.0),
            ROOT_OFFSET: (0.0, 0.0, -0.004 + 0.002 * breath)}
    _limbs(pose, "R", thigh=-2.0, shin=-3.0, arm=(34.0 + 14.0 * tug, 6.0), forearm=58.0 + 16.0 * tug)
    _limbs(pose, "L", thigh=6.0, shin=-8.0, arm=(26.0 + 8.0 * tug, -4.0), forearm=74.0 + 6.0 * tug)
    return pose


def irritated_pose(t: float) -> dict:
    """Irritated: shakes the head and a raised fist, the other hand on the hip; neutral at
    both ends (it plays once each time he stops while searching)."""
    e = math.sin(math.pi * t) ** 2
    shake = math.sin(6.0 * math.pi * t)
    pose = {"spine": (-5.0 * e, 0.0, 0.0), "chest": (2.0 * e, 0.0, 8.0 * e * shake),
            "head": (6.0 * e, 0.0, 24.0 * e * shake), ROOT_OFFSET: (0.0, 0.0, -0.01 * e)}
    _limbs(pose, "R", thigh=4.0 * e, shin=-6.0 * e, arm=(2.0 + 110.0 * e, 5.0 + 15.0 * e),
           forearm=10.0 + (70.0 + 18.0 * shake) * e)
    _limbs(pose, "L", thigh=2.0 * e, shin=-4.0 * e, arm=(2.0 - 14.0 * e, 5.0 + 32.0 * e),
           forearm=10.0 + 85.0 * e)
    return pose


def _carry_arms(pose: dict, lift: float = 0.0) -> None:
    """Both forearms forward under a load hugged in front of the belly (a crate, the scale):
    NpcAppearance.CHEST_CARRY_OFFSETS puts the item on the hands of this pose."""
    for side in ("L", "R"):
        out = -SIDES[side]
        pose[f"upper_arm.{side}"] = (34.0 + lift, -out * 9.0, 0.0)
        pose[f"forearm.{side}"] = (62.0, 0.0, 0.0)


def carry_idle_pose(t: float) -> dict:
    pose = idle_pose(t)
    pose["spine"] = (2.0, 0.0, 0.0)  # leans back a little against the weight
    _carry_arms(pose, 1.0 * wave(t))
    return pose


def carry_walk_pose(t: float) -> dict:
    """The walk with the arms locked under the load and less twist in the chest."""
    pose = walk_pose(t)
    s = wave(t)
    pose["chest"] = (0.0, 0.0, -3.0 * s)
    pose["spine"] = (1.0, 0.0, 0.0)
    _carry_arms(pose, 2.0 * wave(t, 2, 0.25))
    return pose


# (clip, frames at 24 fps, pose, samples). Short legs: walk and run cycles are quicker than a
# realistic body's (NpcAppearance.walk_clip_speed / run_clip_speed match their stride).
VILLAGER_CLIP_SPECS = [
    ("idle", 72, idle_pose, 8),
    ("walk", 18, walk_pose, 8),
    ("run", 14, run_pose, 8),
    ("sleep", 96, sleep_pose, 6),
    ("work", 32, work_pose, 8),
    ("alert", 96, alert_pose, 8),
    ("tired", 48, tired_pose, 12),
    ("fish", 96, fish_pose, 16),
    ("irritated", 48, irritated_pose, 16),
    ("carry_idle", 72, carry_idle_pose, 8),
    ("carry_walk", 18, carry_walk_pose, 8),
]
# Clips that play once (and hold their last pose) instead of cycling.
VILLAGER_ONE_SHOT = {"tired", "irritated"}


def generate_villager(kind: str) -> dict:
    rigging.reset_scene_for_character()
    body = Body(kind)
    armature = rigging.build_armature("Armature", body.bones())
    sk = SkinnedBuilder(BONES)
    build_villager_body(body, sk)
    counts = {f"villager_{kind}": len(sk.mesh.bm.verts)}
    sk.to_object(f"villager_{kind}", armature)
    for acc in ACCESSORIES:
        acc_sk = SkinnedBuilder(BONES)
        ACCESSORY_BUILDERS[acc](body, acc_sk)
        counts[acc] = len(acc_sk.mesh.bm.verts)
        acc_sk.to_object(acc, armature)
    print(f"villager_{kind} vertices: {counts}")
    for name, frames, pose_at, samples in VILLAGER_CLIP_SPECS:
        rigging.add_clip(armature, name, frames, pose_at, samples,
                         loop=name not in VILLAGER_ONE_SHOT)
    common.export_glb(OUTPUT_DIR / f"villager_{kind}.glb", animations=True)
    return {"bones": BONES, "clips": VILLAGER_CLIPS, "slots": SLOTS,
            "accessories": ACCESSORIES, "height": round(body.head_top, 3)}


# --- the Saci -----------------------------------------------------------------------------

SACI_BONES = [
    "hips", "spine", "chest", "neck", "head", "cap", "cap_tip",
    "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
    "thigh", "shin", "foot",
]
SACI_SLOTS = ["saci_skin", "saci_cap", "saci_shorts", "saci_pipe"]
SACI_CLIPS = ["idle", "hop", "sneak_idle", "sneak_hop", "jump", "fall", "land", "interact",
              "carry_idle", "carry_hop", "throw", "throw_aim", "throw_aim_hop"]
# Joints (metres). The single leg stands under the middle of the body; the big head is
# about 40% of the height. Shoulder to chest base stays 0.12 m so the carry pose's hands
# still meet at the CarryAnchor (saci.tscn).
SACI_HIP, SACI_KNEE, SACI_ANKLE = 0.4, 0.23, 0.06
SACI_PELVIS_TOP, SACI_CHEST_BASE, SACI_NECK_BASE, SACI_HEAD_BASE = 0.47, 0.55, 0.69, 0.71
SACI_HEAD_R = 0.19
SACI_HEAD_CENTER = 0.88
SACI_HEAD_TOP = round(SACI_HEAD_CENTER + 1.15 * SACI_HEAD_R, 3)
SACI_CAP_BASE, SACI_CAP_MID, SACI_CAP_TIP = 0.97, (0.0, -0.05, 1.21), (0.0, -0.3, 1.13)
SACI_SHOULDER_X, SACI_SHOULDER_Z = 0.12, 0.67
SACI_HAND_R = 0.05


def saci_arm(side: str):
    x = SIDES[side]
    return ((x * SACI_SHOULDER_X, 0.0, SACI_SHOULDER_Z), (x * 0.145, -0.01, 0.51),
            (x * 0.16, 0.0, 0.37), (x * 0.16, 0.0, 0.3))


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


def _saci_face_y(dx: float, dz: float) -> float:
    r = SACI_HEAD_R
    return 0.95 * r * math.sqrt(max(0.0, 1.0 - (dx / r) ** 2 - (dz / (1.15 * r)) ** 2))


def build_saci_body(sk: SkinnedBuilder) -> None:
    m = sk.mesh
    up, down = (0.0, 0.0, 1.0), (0.0, 0.0, -1.0)
    torso_chain = (["hips", "spine", "chest", "neck"],
                   [((0, 0, SACI_PELVIS_TOP), up), ((0, 0, SACI_CHEST_BASE), up),
                    ((0, 0, SACI_NECK_BASE), up)], [0.03, 0.04, 0.015])

    # Shorts: waistband with a drawstring knot, frayed hem.
    loft(m, [(0.3, 0.11, 0.095, 0.0), (SACI_PELVIS_TOP + 0.02, 0.118, 0.1, 0.005)], "saci_shorts")
    loft(m, [(SACI_PELVIS_TOP - 0.005, 0.122, 0.104, 0.005), (SACI_PELVIS_TOP + 0.03, 0.122, 0.104, 0.005)],
         "saci_shorts")
    ruffle(m, 0.285, 0.31, 0.114, 0.099, 0.0, "saci_shorts", waves=17, amp=0.09)
    knot = (0.0, 0.112, SACI_PELVIS_TOP + 0.012)
    ellipsoid(m, knot, (0.014, 0.01, 0.011), "cloth_white")
    for x in (-1.0, 1.0):
        strap(m, [knot, (x * 0.012, 0.114, SACI_PELVIS_TOP - 0.02), (x * 0.018, 0.112, SACI_PELVIS_TOP - 0.05)],
              0.003, "cloth_white")
    # A little potbelly and the chest, one surface blended across the spine.
    loft(m, [(SACI_PELVIS_TOP, 0.11, 0.095, 0.005), (0.51, 0.122, 0.11, 0.015),
             (SACI_CHEST_BASE, 0.112, 0.088, 0.005), (0.62, 0.118, 0.085, 0.0),
             (SACI_NECK_BASE, 0.085, 0.065, 0.0), (SACI_NECK_BASE + 0.02, 0.045, 0.04, 0.0)], "saci_skin")
    sk.bind_chain(*torso_chain)
    for side in ("L", "R"):
        m.sphere(saci_arm(side)[0], 0.038, "saci_skin", subdivisions=2)
    sk.bind("chest")

    tube(m, [(0, 0, SACI_NECK_BASE - 0.01), (0, 0.003, SACI_NECK_BASE + 0.01), (0, 0.005, SACI_HEAD_BASE + 0.05)],
         [0.04, 0.04, 0.04], "saci_skin", steps=2)
    sk.bind_chain(["chest", "neck", "head"], [((0, 0, SACI_NECK_BASE), up), ((0, 0, SACI_HEAD_BASE), up)],
                  [0.012, 0.02])

    build_saci_head(m)
    sk.bind("head")
    build_saci_cap(m, sk)

    for side in ("L", "R"):
        x = SIDES[side]
        shoulder, elbow, wrist, hand_end = saci_arm(side)
        tube(m, [shoulder, elbow, wrist], [0.03, 0.027, 0.023], "saci_skin")
        axes = rigging.joint_axes([shoulder, elbow, wrist, hand_end])
        sk.bind_chain(["chest", f"upper_arm.{side}", f"forearm.{side}", f"hand.{side}"],
                      [(shoulder, axes[0]), (elbow, axes[1]), (wrist, axes[2])], [0.03, 0.03, 0.015])
        hr = SACI_HAND_R
        c = (wrist[0], 0.01, wrist[2] - 0.8 * hr)
        ellipsoid(m, c, (0.72 * hr, 0.92 * hr, hr), "saci_skin", segments=SEG_LIMB, rings=RINGS_LIMB)
        ellipsoid(m, (c[0] + x * 0.2 * hr, c[1], c[2] - 0.12 * hr), (0.58 * hr, 0.86 * hr, 0.34 * hr),
                  "saci_skin", segments=SEG_LIMB, rings=RINGS_SMALL)
        ellipsoid(m, (c[0] - x * 0.35 * hr, c[1] + 0.62 * hr, c[2] + 0.28 * hr), (0.3 * hr, 0.34 * hr, 0.36 * hr),
                  "saci_skin")
        ellipsoid(m, (c[0] - x * 0.4 * hr, c[1] + 0.92 * hr, c[2] + 0.02 * hr), (0.24 * hr, 0.26 * hr, 0.28 * hr),
                  "saci_skin")
        sk.bind(f"hand.{side}")

    # The one leg: a single blended tube from inside the shorts to the ankle.
    tube(m, [(0, 0, SACI_HIP + 0.04), (0, 0, SACI_KNEE), (0, 0, SACI_ANKLE)], [0.058, 0.047, 0.036], "saci_skin")
    sk.bind_chain(["hips", "thigh", "shin", "foot"],
                  [((0, 0, SACI_HIP), down), ((0, 0, SACI_KNEE), down), ((0, 0, SACI_ANKLE), down)],
                  [0.04, 0.04, 0.02])
    m.sphere((0, 0, SACI_ANKLE), 0.04, "saci_skin")
    ellipsoid(m, (0, 0.05, 0.035), (0.055, 0.11, 0.04), "saci_skin", segments=SEG_LIMB, rings=RINGS_LIMB)
    for i, tx in enumerate((-0.033, -0.012, 0.01, 0.03)):
        size = 0.02 if i == 0 else 0.016
        ellipsoid(m, (tx, 0.142 - 0.006 * abs(i - 0.6), 0.022), (size, size * 1.15, size), "saci_skin")
    sk.bind("foot")


def build_saci_head(m: MeshBuilder) -> None:
    r, hz = SACI_HEAD_R, SACI_HEAD_CENTER
    ellipsoid(m, (0, 0, hz), (r, 0.95 * r, 1.15 * r), "saci_skin", segments=SEG_HEAD, rings=RINGS_HEAD)
    for side in ("L", "R"):
        x = SIDES[side]
        # Big friendly eyes; the lids sit a little low and slant down to the nose: sly, not cross.
        build_eye(m, x * 0.37 * r, hz + 0.08 * r, _saci_face_y, hz, r * 1.14, "saci_skin",
                  lid_drop=0.05, lid_tilt=-x)
        build_ear(m, x, (x * 0.98 * r, -0.05 * r, hz), r, "saci_skin", "saci_skin_shade",
                  size=(0.12, 0.2, 0.26))
    nose = (0, _saci_face_y(0, -0.15 * r) + 0.12 * r, hz - 0.15 * r)
    ellipsoid(m, nose, (0.2 * r, 0.2 * r, 0.18 * r), "saci_skin", segments=SEG_LIMB, rings=RINGS_LIMB)
    for x in (-1.0, 1.0):
        ellipsoid(m, (x * 0.07 * r, nose[1] + 0.06 * r, nose[2] - 0.13 * r), (0.04 * r, 0.035 * r, 0.025 * r),
                  "saci_skin_shade")
    # Wide grin: an open dark mouth, a row of upper teeth and the tip of the tongue.
    def arc(t: float, lift: float = 0.0, out: float = 0.0) -> tuple:
        dx, dz = 0.55 * r * t, -0.52 * r + 0.26 * r * t * t + lift
        return (dx, _saci_face_y(dx, dz) + out, hz + dz)
    ts = (-1.0, -0.6, -0.25, 0.0, 0.25, 0.6, 1.0)
    tube(m, [arc(t, out=0.002) for t in ts], [0.03 * r, 0.06 * r, 0.085 * r, 0.095 * r, 0.085 * r, 0.06 * r, 0.03 * r],
         "eye_dark", segments=SEG_SMALL, steps=1)
    teeth = (-0.62, -0.3, 0.0, 0.3, 0.62)
    tube(m, [arc(t, lift=0.045 * r, out=0.018 * r) for t in teeth], [0.025 * r, 0.035 * r, 0.035 * r, 0.035 * r, 0.025 * r],
         "eye_white", segments=SEG_TINY, steps=1)
    ellipsoid(m, (0.06 * r, _saci_face_y(0.06 * r, -0.6 * r) + 0.01 * r, hz - 0.58 * r), (0.15 * r, 0.05 * r, 0.06 * r),
              "saci_tongue")
    # Big clay pipe in the corner of the mouth: black mouthpiece, stem, bowl with a rim and a
    # charred inside. The bowl top stays where PipeSmoke (saci.tscn) is attached.
    corner = Vector((0.45 * r, _saci_face_y(0.45 * r, -0.45 * r), hz - 0.45 * r))
    bowl = Vector((1.05 * r, corner[1] + 0.45 * r, hz - 0.62 * r))
    m.limb(corner, corner.lerp(bowl, 0.18), 0.015, "eye_dark", segments=SEG_SMALL)
    m.limb(corner.lerp(bowl, 0.15), bowl, 0.012, "saci_pipe", radius_end=0.014, segments=SEG_SMALL)
    m.cylinder((bowl[0], bowl[1], bowl[2] - 0.035), 0.034, 0.072, "saci_pipe", segments=SEG_LIMB,
               radius_top=0.042)
    m.cylinder((bowl[0], bowl[1], bowl[2] + 0.033), 0.046, 0.012, "saci_pipe", segments=SEG_LIMB)
    m.cylinder((bowl[0], bowl[1], bowl[2] + 0.038), 0.034, 0.008, "eye_dark", segments=SEG_LIMB)
    ellipsoid(m, (bowl[0], bowl[1], bowl[2] - 0.04), (0.03, 0.03, 0.012), "saci_pipe")


def build_saci_cap(m: MeshBuilder, sk: SkinnedBuilder) -> None:
    """Carapuça: a turned-up brim band, then one lofted cone through the cap and cap_tip
    bones with soft fold rings and a little wobble, and a seam down its side."""
    m.cylinder((0, -0.02, SACI_CAP_BASE - 0.04), 0.208, 0.07, "saci_cap", segments=SEG_HEAD, radius_top=0.203)
    ellipsoid(m, (0, -0.02, SACI_CAP_BASE + 0.03), (0.208, 0.208, 0.018), "saci_cap", segments=SEG_HEAD,
              rings=RINGS_SMALL)
    sk.bind("cap")
    base, mid, tip = Vector((0, -0.02, SACI_CAP_BASE)), Vector(SACI_CAP_MID), Vector(SACI_CAP_TIP)
    points, radii = [], []
    count = 12
    for i in range(count + 1):
        t = i / count
        if t <= 0.5:
            u = t / 0.5
            p = base.lerp(mid, u)
            w = 0.195 + (0.088 - 0.195) * u
        else:
            u = (t - 0.5) / 0.5
            # The tip curls down behind: a quadratic curve through the mid joint.
            p = mid.lerp(tip, u) + Vector((0.0, 0.0, 0.05 * math.sin(math.pi * u)))
            w = 0.088 + (0.012 - 0.088) * u ** 0.8
        fold = 1.0 + 0.06 * math.sin(7.0 * math.pi * t) * (1.0 - t)
        p = p + Vector((0.008 * math.sin(5.0 * t + 1.0), 0.0, 0.0))
        points.append(p)
        radii.append(w * fold)
    tube(m, points, radii, "saci_cap", segments=SEG_TORSO, steps=1, cap_start=False)
    # The cap's path stays in the x = 0 plane (plus a slight wobble), so +X is always across it.
    seam = [tuple(p + Vector((w + 0.002, 0.0, 0.0))) for p, w in zip(points[1:-1], radii[1:-1])]
    strap(m, seam, 0.004, "saci_cap")
    sk.bind_chain(["cap", "cap_tip"], [(mid, rigging.joint_axes([base, mid, tip])[1])], 0.05)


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


def _smooth(x: float) -> float:
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def _to_quat(degrees: tuple) -> Quaternion:
    return Euler([math.radians(a) for a in degrees], "XYZ").to_quaternion()


def _to_degrees(q: Quaternion) -> tuple:
    return tuple(math.degrees(a) for a in q.to_euler("XYZ"))


def _blend_poses(a: dict, b: dict, k: float) -> dict:
    """Per-bone blend of two pose dicts (missing bones are the rest pose): rotations take the
    shortest path (quaternion slerp), so a limb swings the way it would, not the Euler way."""
    zero = (0.0, 0.0, 0.0)
    result = {}
    for bone in set(a) | set(b):
        p, q = a.get(bone, zero), b.get(bone, zero)
        if bone == ROOT_OFFSET:
            result[bone] = tuple(x + (y - x) * k for x, y in zip(p, q))
        else:
            result[bone] = _to_degrees(_to_quat(p).slerp(_to_quat(q), k))
    return result


def _saci_arm_towards(side: str, elbow_dir: tuple, wrist_dir: tuple) -> dict:
    """Upper arm and forearm rotations that point the upper arm along `elbow_dir` and the forearm
    along `wrist_dir` (directions in the chest's frame: +X right, +Y forward, +Z up)."""
    shoulder, elbow, wrist, _hand = (Vector(p) for p in saci_arm(side))
    upper = (elbow - shoulder).normalized().rotation_difference(Vector(elbow_dir).normalized())
    # A child's rotation applies after its parent's: forearm = upper @ local.
    fore_world = (wrist - elbow).normalized().rotation_difference(Vector(wrist_dir).normalized())
    return {f"upper_arm.{side}": _to_degrees(upper),
            f"forearm.{side}": _to_degrees(upper.inverted() @ fore_world)}


# The throw's key poses (upper body only; the leg is set per phase). Cocked: the elbow out to the
# side a little above the shoulder and the forearm up and back (the big head leaves no room for a
# straight-up arm), so the hand with the stone is high behind the head; the left arm points at
# the target, the chest is turned so the right shoulder is back and the weight is back; the head
# turns against the chest to keep looking ahead.
SACI_THROW_COCKED = {
    "spine": (8.0, 0.0, 0.0), "chest": (0.0, 0.0, -28.0), "head": (-6.0, 0.0, 22.0),
    "cap_tip": (-16.0, 0.0, 6.0),
    **_saci_arm_towards("R", (1.0, -0.1, 0.4), (0.7, -0.3, 0.75)),
    "upper_arm.L": (70.0, -15.0, 0.0), "forearm.L": (15.0, 0.0, 0.0),
}
# Mid-whip: the chest has turned square, the elbow comes forward at shoulder height and the hand
# is at its highest, above the shoulder: the stone comes over the top.
SACI_THROW_OVER = {
    "spine": (-4.0, 0.0, 0.0), "chest": (0.0, 0.0, 4.0), "head": (2.0, 0.0, -4.0),
    "cap_tip": (6.0, 0.0, 0.0),
    **_saci_arm_towards("R", (0.7, 0.55, 0.45), (-0.05, 0.35, 0.95)),
    "upper_arm.L": (20.0, -18.0, 0.0), "forearm.L": (25.0, 0.0, 0.0),
}
# Release: the chest has turned through, the body leans into the throw and the arm is straight,
# reaching forward and up; the left arm pulls down and back.
SACI_THROW_RELEASE = {
    "spine": (-18.0, 0.0, 0.0), "chest": (0.0, 0.0, 30.0), "head": (10.0, 0.0, -22.0),
    "cap_tip": (26.0, 0.0, -8.0),
    **_saci_arm_towards("R", (0.1, 0.9, 0.45), (0.0, 0.95, 0.25)),
    "upper_arm.L": (-30.0, -22.0, 0.0), "forearm.L": (30.0, 0.0, 0.0),
}
# Follow-through: the arm keeps going down and across the body.
SACI_THROW_FOLLOW = {
    "spine": (-22.0, 0.0, 0.0), "chest": (0.0, 0.0, 36.0), "head": (14.0, 0.0, -26.0),
    "cap_tip": (18.0, 0.0, -4.0),
    **_saci_arm_towards("R", (-0.25, 0.75, -0.6), (-0.75, 0.4, -0.5)),
    "upper_arm.L": (-36.0, -26.0, 0.0), "forearm.L": (34.0, 0.0, 0.0),
}


def _saci_rest_upper() -> dict:
    pose = {"spine": (0.0, 0.0, 0.0), "chest": (0.0, 0.0, 0.0), "head": (3.0, 0.0, 0.0)}
    _saci_arms(pose)
    return pose


def _saci_cocked(t: float) -> dict:
    """The cocked pose with a light breathing bob and a little waggle of the throwing arm."""
    b, w = wave(t), wave(t, 2, 0.1)
    pose = dict(SACI_THROW_COCKED)
    pose["chest"] = (1.5 * b, 0.0, -28.0)
    arm = _blend_poses(SACI_THROW_COCKED, SACI_THROW_OVER, 0.04 * (1.0 + w))
    pose["upper_arm.R"], pose["forearm.R"] = arm["upper_arm.R"], arm["forearm.R"]
    pose["cap_tip"] = (-16.0 + 4.0 * wave(t, 1, 0.3), 0.0, 6.0)
    return pose


def saci_throw_aim_pose(t: float) -> dict:
    """Held while aiming: cocked, standing with the knee loaded."""
    pose = _saci_cocked(t)
    b = wave(t)
    _saci_leg(pose, 12.0 + 1.5 * b, -26.0 - 3.0 * b)
    return pose


def saci_throw_aim_hop_pose(t: float) -> dict:
    """Hopping while aiming: the hop's leg and body bounce under the cocked upper body."""
    hop = saci_hop_pose(t)
    pose = _saci_cocked(t)
    for bone in ("thigh", "shin", "foot", ROOT_OFFSET):
        pose[bone] = hop[bone]
    pose["spine"] = (8.0 + hop["spine"][0] * 0.5, 0.0, 0.0)
    return pose


def saci_throw_pose(t: float) -> dict:
    """Overarm throw with the right hand, from the cocked aim pose: the chest and spine lead the
    whip and the arm follows over the top (release ~0.3), then it carries on down across the
    body (~0.55) and the Saci settles back to standing."""
    if t < 0.3:
        u = t / 0.3
        # The body turns first, the arm lags and catches up: a whip.
        body, arm = _smooth(u ** 0.7), _smooth(u ** 1.4)
        pose = _blend_poses(SACI_THROW_COCKED, SACI_THROW_RELEASE, body)
        if arm < 0.5:
            arm_pose = _blend_poses(SACI_THROW_COCKED, SACI_THROW_OVER, arm / 0.5)
        else:
            arm_pose = _blend_poses(SACI_THROW_OVER, SACI_THROW_RELEASE, (arm - 0.5) / 0.5)
        for bone in ("upper_arm.R", "forearm.R"):
            pose[bone] = arm_pose[bone]
        _saci_leg(pose, 12.0 + 12.0 * body, -26.0 - 6.0 * body, toe=10.0 * body)
    elif t < 0.55:
        k = _smooth((t - 0.3) / 0.25)
        pose = _blend_poses(SACI_THROW_RELEASE, SACI_THROW_FOLLOW, k)
        _saci_leg(pose, 24.0 + 4.0 * k, -32.0 - 6.0 * k, toe=10.0 * (1.0 - k))
    else:
        k = _smooth((t - 0.55) / 0.45)
        pose = _blend_poses(SACI_THROW_FOLLOW, _saci_rest_upper(), k)
        pose["cap_tip"] = (18.0 * (1.0 - k) - 6.0 * math.sin(math.pi * k), 0.0, 0.0)
        _saci_leg(pose, 28.0 - 21.0 * k, -38.0 + 24.0 * k)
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
    ("throw", 12, saci_throw_pose, 12, False),
    ("throw_aim", 48, saci_throw_aim_pose, 8, True),
    ("throw_aim_hop", 12, saci_throw_aim_hop_pose, 8, True),
]


def generate_saci() -> dict:
    rigging.reset_scene_for_character()
    armature = rigging.build_armature("Armature", saci_bones())
    sk = SkinnedBuilder(SACI_BONES)
    build_saci_body(sk)
    print(f"saci vertices: {len(sk.mesh.bm.verts)}")
    sk.to_object("saci", armature)
    for name, frames, pose_at, samples, loop in SACI_CLIP_SPECS:
        rigging.add_clip(armature, name, frames, pose_at, samples, loop=loop)
    common.export_glb(OUTPUT_DIR / "saci.glb", animations=True)
    return {"bones": SACI_BONES, "clips": SACI_CLIPS, "slots": SACI_SLOTS, "accessories": [],
            "height": SACI_HEAD_TOP,
            "looping": [name for name, _f, _p, _s, loop in SACI_CLIP_SPECS if loop]}


def main() -> None:
    metadata = {}
    for kind in BODY_KINDS:
        metadata[f"villager_{kind}"] = generate_villager(kind)
    metadata["saci"] = generate_saci()
    common.write_json(OUTPUT_DIR / "characters.json", metadata)


if __name__ == "__main__":
    main()
