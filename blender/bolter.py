"""The Slide-Rock Bolter, after the drawing in Cox's "Fearsome Creatures of the
Lumberwoods" (1910): a whale of a thing that hooks its tail over the crest of a
mountain, waits, and then lets go and slides down the scree with its mouth open.

Blender front is -Y (becomes +Z in Godot). It lies on its belly at z=0, snout
at y=-2.6, tail hooks out past y=3.5. Two parts: body (with the lower jaw, a
scoop that rides on the ground) and head (the upper jaw and eyes), whose origin
is the jaw hinge so the game can open the mouth by turning it about X.
"""
import math
import random
from mathutils import Vector
from lib import Part, mat, empty, tube, vertex_colours

HINGE = (0.0, -0.75, 0.5)
SEAM = 0.5                      # height where the jaws meet


def build():
    rng = random.Random(11)
    root = empty("bolter")
    back = mat("bolter_back", "#59616d", 0.9)
    stripe = mat("bolter_stripe", "#434a55", 0.9)
    belly = mat("bolter_belly", "#c9c2ae", 0.9)
    lip = mat("bolter_lip", "#8f8a80", 0.9)
    mouth = mat("bolter_mouth", "#a3202c", 0.6)
    throat = mat("bolter_throat", "#3a0a12", 0.9)
    tongue = mat("bolter_tongue", "#d4526a", 0.6)
    tooth = mat("bolter_tooth", "#f6efd8", 0.3)
    hook = mat("bolter_hook", "#2a2d33", 0.6)
    eye = mat("bolter_eye", "#ffd23f", 0.3, emit=0.8)
    pupil = mat("bolter_pupil", "#070707", 0.3)

    body = Part("body")

    # ---- the long body: faceted like a slab of rock, striped along its length
    around = 14
    stations = [  # y, half width, half height, centre z
        (-0.95, 0.80, 0.42, 0.55), (-0.45, 1.00, 0.66, 0.66), (0.2, 0.96, 0.66, 0.64),
        (0.9, 0.80, 0.56, 0.54), (1.6, 0.60, 0.42, 0.42), (2.2, 0.42, 0.29, 0.31),
        (2.75, 0.27, 0.18, 0.22), (3.15, 0.19, 0.12, 0.17),
    ]
    rings = []
    for y, w, h, cz in stations:
        ring = []
        for j in range(around):
            a = 2 * math.pi * (j + 0.5) / around
            s, c = math.sin(a), math.cos(a)
            z = cz + h * (s if s > 0 else s * 0.72)          # flat underneath
            k = 1.0 + rng.uniform(-0.035, 0.035)             # a little craggy
            ring.append(body.bm.verts.new((w * c * k, y + rng.uniform(-0.04, 0.04), z * k)))
        rings.append(ring)

    def skin(j):
        a = 2 * math.pi * (j + 1.0) / around
        if math.sin(a) < -0.3:
            return belly
        return stripe if j % 2 else back

    for a, b in zip(rings, rings[1:]):
        for j in range(around):
            k = (j + 1) % around
            f = body.bm.faces.new((a[j], b[j], b[k], a[k]))
            f.material_index = body._mi(skin(j))
            f.smooth = False
    body.bm.faces.new(list(reversed(rings[-1]))).material_index = body._mi(back)
    body.bm.faces.new(rings[0]).material_index = body._mi(throat)      # down the gullet

    # ---- lower jaw: a shovel that scoops up whatever is at the bottom of the hill
    jaw_c = Vector((0, -1.5, SEAM))
    jaw_r = (0.93, 1.12)
    body.sphere(belly, loc=jaw_c, scale=(jaw_r[0], jaw_r[1], 0.42), segs=14, rings=8,
                cut=((0, 0, 0), (0, 0, 1)), smooth=False)
    body.sphere(mouth, loc=jaw_c + Vector((0, 0.02, 0.012)), scale=(jaw_r[0] - 0.09, jaw_r[1] - 0.09, 0.02),
                segs=14, rings=4, smooth=False)
    body.sphere(tongue, loc=(0, -1.45, SEAM + 0.03), scale=(0.34, 0.7, 0.07), segs=10, rings=6)
    body.sphere(throat, loc=(0, -0.8, SEAM + 0.1), scale=(0.6, 0.3, 0.3), segs=10, rings=6)

    def teeth(part, centre, radii, count, up, length, spread=105.0):
        for i in range(count):
            phi = math.radians(-spread + 2 * spread * i / (count - 1))
            edge = 1.0 - 0.25 * abs(i - (count - 1) / 2) / ((count - 1) / 2)      # biggest in front
            at = centre + Vector((radii[0] * math.sin(phi), -radii[1] * math.cos(phi), 0))
            part.cone(tooth, loc=at, r1=0.075, r2=0.0, depth=length * edge * rng.uniform(0.85, 1.1),
                      rot=(0 if up else 180, 0, 0), segs=5, smooth=False)

    teeth(body, jaw_c + Vector((0, 0, -0.02)), (jaw_r[0] - 0.1, jaw_r[1] - 0.1), 13, True, 0.34)

    # ---- flippers
    for sx in (-1, 1):
        body.sphere(stripe, loc=(sx * 1.12, 0.35, 0.2), scale=(0.5, 0.26, 0.06), rot=(0, sx * 12, sx * -32),
                    segs=8, rings=5, smooth=False)

    # ---- the tail: a divided flipper, each half ending in a grab-hook
    for sx in (-1, 1):
        body.sphere(back, loc=(sx * 0.3, 3.4, 0.16), scale=(0.24, 0.5, 0.07), rot=(0, 0, sx * -32),
                    segs=8, rings=5, smooth=False)
        path = [(sx * 0.5, 3.7, 0.16), (sx * 0.85, 3.98, 0.14), (sx * 1.14, 3.86, 0.02),
                (sx * 1.24, 3.55, -0.2), (sx * 1.16, 3.26, -0.45)]
        tube(body, hook, path, [(0.11, 0.1), (0.1, 0.09), (0.085, 0.075), (0.06, 0.05), (0.012, 0.012)],
             around=6, smooth=False)
    body.finish(parent=root)

    # ---- upper jaw and the top of the head
    head = Part("head")
    top_c = Vector((0, -1.5, SEAM))
    top_r = (1.0, 1.2)
    head.sphere(back, loc=top_c, scale=(top_r[0], top_r[1], 0.58), segs=14, rings=8,
                cut=((0, 0, 0), (0, 0, -1)), smooth=False)
    head.sphere(lip, loc=top_c + Vector((0, 0, 0.03)), scale=(top_r[0] + 0.03, top_r[1] + 0.03, 0.06),
                segs=14, rings=4, smooth=False)
    head.sphere(mouth, loc=top_c + Vector((0, 0.02, -0.012)), scale=(top_r[0] - 0.08, top_r[1] - 0.08, 0.02),
                segs=14, rings=4, smooth=False)
    teeth(head, top_c + Vector((0, 0, 0.02)), (top_r[0] - 0.05, top_r[1] - 0.05), 14, False, 0.3)
    # small eyes, set high and wide on knobs of their own
    for sx in (-1, 1):
        at = Vector((sx * 0.5, -1.25, SEAM + 0.44))
        head.sphere(stripe, loc=at, scale=(0.2, 0.22, 0.17), segs=8, rings=5, smooth=False)
        head.sphere(eye, loc=at + Vector((sx * 0.05, -0.08, 0.06)), scale=0.13, segs=10, rings=6)
        head.sphere(pupil, loc=at + Vector((sx * 0.075, -0.16, 0.1)), scale=(0.035, 0.05, 0.085), segs=6, rings=4)
    # a low crest down the middle of the skull
    for i in range(4):
        y = -1.9 + i * 0.36
        head.cone(stripe, loc=(0, y, SEAM + 0.5 - 0.05 * abs(i - 1.5)), r1=0.13, r2=0.0, depth=0.22,
                  rot=(-25, 0, 0), segs=4, smooth=False)
    head.finish(origin=HINGE, parent=root)
    return vertex_colours(root)


def register(asset):
    asset("bolter", view=(-0.75, -1.0, 0.75), zoom=1.25)(build)
