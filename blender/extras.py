"""Things for the levels past Huckleberry Meadow: a cutthroat trout and a pine
squirrel (with the cone it throws), a huckleberry pie and a chili pepper to pick
up, floating logs and slabs of shale that fall to bits.

Critters face -Y in Blender (+Z in Godot), as the ones in critters.py do.
Platforms follow the ledges in scenery.py: top surface at z=0, origin at the top
centre, the long way along X and the gameplay plane at y=0.
"""
import math
import random
import bmesh
from mathutils import Matrix, Vector
from lib import Part, blob, mat, empty, align, hierarchy, tube, vertex_colours


def poly(part, pts, material, away=None, smooth=False):
    """A face through pts (points, or verts already in the mesh), wound to face
    away from the point `away` if there is one and as given if not."""
    vs = [p if isinstance(p, bmesh.types.BMVert) else part.bm.verts.new(p) for p in pts]
    if away is not None:
        cos = [v.co for v in vs]
        c = sum(cos, Vector()) / len(cos)
        n = Vector()
        for a, b in zip(cos, cos[1:] + cos[:1]):
            n += (a - c).cross(b - c)
        if n.dot(c - Vector(away)) < 0:
            vs.reverse()
    f = part.bm.faces.new(vs)
    f.material_index = part._mi(material)
    f.smooth = smooth
    return f


def fin(part, materials, outline, thick=0.012, hub=None):
    """A flat fin with `outline` for its edge: a fan of triangles on each side
    of it, `thick` proud of the middle, taking the materials in turn so that it
    looks to have rays."""
    pts = [Vector(p) for p in outline]
    c = Vector(hub) if hub is not None else sum(pts, Vector()) / len(pts)
    n = Vector()
    for a, b in zip(pts, pts[1:] + pts[:1]):
        n += (a - c).cross(b - c)
    n.normalize()
    vs = [part.bm.verts.new(p) for p in pts]
    for side in (1, -1):
        top = part.bm.verts.new(c + n * (thick * side))
        for i in range(len(vs)):
            a, b = vs[i], vs[(i + 1) % len(vs)]
            f = part.bm.faces.new((a, b, top) if side > 0 else (b, a, top))
            f.material_index = part._mi(materials[i % len(materials)])
            f.smooth = False


def dot(part, material, at, normal, r, sides=5, turn=0.0, lift=0.003):
    """A flat spot lying on a surface."""
    m = align(Vector(at) + Vector(normal) * lift, normal)
    poly(part, [m @ Vector((math.cos(turn + 2 * math.pi * k / sides) * r,
                            math.sin(turn + 2 * math.pi * k / sides) * r, 0)) for k in range(sides)], material)


def resize(root, k):
    """Scale a finished model, pivots and all."""
    for ob in hierarchy(root):
        if ob.type == "MESH":
            ob.data.transform(Matrix.Scale(k, 4))
        ob.location *= k
    return root


# ---------------------------------------------------------------------------
# critters


def trout():
    """A cutthroat trout in mid leap, centred on its body. The tail (the fin and
    the wrist of the body it grows from) turns about Z at its root to wag."""
    rng = random.Random(19)
    root = empty("trout")
    G = 0.3                              # all of it as wet as the rest, so each part is one surface
    back = mat("trout_back", "#55632a", G)
    olive = mat("trout_olive", "#7f8632", G)
    gold = mat("trout_gold", "#d2aa3a", G)
    rose = mat("trout_rose", "#e2667a", G)
    pale = mat("trout_pale", "#efdc9c", G)
    belly = mat("trout_belly", "#f8f1de", G)
    spot = mat("trout_spot", "#1b1711", G)
    slash = mat("trout_slash", "#ea2f16", G)
    gum = mat("trout_mouth", "#5e121d", G)
    fins = [mat("trout_fin", "#dc9632", G), mat("trout_fin_dark", "#bf782b", G)]
    back_fins = [olive, mat("trout_fin_olive", "#99933a", G)]
    iris = mat("trout_iris", "#f6d458", G)
    pupil = mat("trout_pupil", "#060606", G)
    shine = mat("eye_shine", "#ffffff", 0.2, emit=1.0)

    N = 16
    ANG = [2 * math.pi * (j + 0.5) / N for j in range(N)]     # 0 is the top of the back, 90 degrees the left side

    def ring(part, y, w, h, cz, idx=range(N)):
        return [part.bm.verts.new((w * math.sin(ANG[j]), y, cz + h * math.cos(ANG[j]))) for j in idx]

    def below(j):
        # how far round from the top of the back the strip between verts j and j+1 is
        a = math.degrees(ANG[j]) + 180.0 / N
        return min(a, 360.0 - a)

    def tone(j, gill=False):
        a = below(j)
        if a < 12:
            return back
        if a < 35:
            return olive
        if a < 80:
            return rose if gill and a > 60 else gold
        if a < 100:
            return rose
        if a < 125:
            return pale
        return belly

    def strip(part, a, b, tones, wrap=None):
        # skin between ring a and ring b, which is further along +Y
        for q in range(len(a) - 1):
            poly(part, (a[q], a[q + 1], b[q + 1], b[q]), tones[q], smooth=True)
        if wrap:      # close the ring with a flat face of its own
            poly(part, [v.co.copy() for v in (a[-1], a[0], b[0], b[-1])], wrap)

    # ---- body: (y, half width, half height, centre z) from the jaw hinge to the tail
    BODY = [(-0.37, 0.097, 0.118, 0.004), (-0.27, 0.122, 0.152, 0.004), (-0.12, 0.137, 0.172, 0.0),
            (0.03, 0.132, 0.166, 0.0), (0.16, 0.1, 0.13, 0.0), (0.27, 0.065, 0.085, 0.0)]
    body = Part("body")
    rings = [ring(body, *s) for s in BODY]
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        tones = [tone(j, gill=i == 0) for j in range(N)]
        if i == 0:
            tones[4] = tones[N - 6] = slash                    # the slash runs back under the gill cover
        strip(body, a + a[:1], b + b[:1], tones)
    poly(body, [v.co.copy() for v in rings[-1]], pale)         # inside the tail

    # ---- head: the upper jaw carries on from the body, the lower one hangs open
    HEAD = [(-0.43, 0.082, 0.094, 0.0), (-0.475, 0.062, 0.066, -0.003), (-0.5, 0.036, 0.035, -0.006)]
    UP = [11, 12, 13, 14, 15, 0, 1, 2, 3, 4]
    LOW = [4, 5, 6, 7, 8, 9, 10, 11]
    prev = [rings[0][j] for j in UP]
    for s in HEAD:
        cur = ring(body, *s, idx=UP)
        strip(body, cur, prev, [gold if 80 < below(j) < 100 else tone(j) for j in UP], wrap=gum)
        prev = cur
    poly(body, [v.co.copy() for v in reversed(prev)], olive)

    hinge = rings[0][4].co.copy()
    gape = math.radians(20)
    prev = [rings[0][j] for j in LOW]
    for i, s in enumerate(HEAD):
        cur = ring(body, *s, idx=LOW)
        for v in cur:
            dy, dz = v.co.y - hinge.y, v.co.z - hinge.z
            v.co.y = hinge.y + dy * math.cos(gape) - dz * math.sin(gape)
            v.co.z = hinge.z + dy * math.sin(gape) + dz * math.cos(gape)
        tones = [belly if below(j) > 150 or i == 2 else slash if i == 0 or below(j) > 125 else pale for j in LOW]
        strip(body, cur, prev, tones, wrap=gum)
        prev = cur
    poly(body, [v.co.copy() for v in reversed(prev)], belly)

    bvh = body.bvh()

    def surf(origin, direction):
        hit, n, _, _ = bvh.ray_cast(Vector(origin), Vector(direction).normalized())
        return hit, n

    eye_parts = []
    for sx, side in ((1, "L"), (-1, "R")):
        hit, n = surf((sx, -0.402, 0.05), (-sx, 0, 0))
        n = (n + Vector((0, -0.25, 0.1))).normalized()          # looking a little forwards
        m = align(hit, n)
        e = Part("eye_" + side)
        e.sphere(iris, loc=(0, 0, -0.002), scale=(0.043, 0.043, 0.02), segs=10, rings=6, matrix=m)
        e.sphere(pupil, loc=(0, 0, 0.011), scale=(0.026, 0.026, 0.012), segs=8, rings=4, matrix=m)
        e.sphere(shine, loc=tuple(hit + n * 0.02 + Vector((0, -0.008, 0.009))), scale=0.008, segs=6, rings=4)
        eye_parts.append((e, hit.copy()))

    # ---- spots, thick towards the tail as a cutthroat's are
    for i in range(34):
        y = -0.33 + 0.58 * rng.random() ** 0.62
        a = math.radians(rng.uniform(6, 80)) * rng.choice((-1, 1))
        hit, n = surf((math.sin(a), y, math.cos(a)), (-math.sin(a), 0, -math.cos(a)))
        dot(body, spot, hit, n, rng.uniform(0.01, 0.018), turn=rng.uniform(0, 1.2))

    # ---- fins
    def top(y, dz=0.0):
        return Vector((0, y, surf((0, y, 1), (0, 0, -1))[0].z + dz))

    def bottom(y, dz=0.0):
        return Vector((0, y, surf((0, y, -1), (0, 0, 1))[0].z + dz))

    def paddle(part, materials, at, along, across, length, width):
        along = Vector(along).normalized()
        across = Vector(across)
        across = (across - along * across.dot(along)).normalized()
        at = Vector(at)
        fin(part, materials, [at - across * (width * 0.2), at + along * (length * 0.5) - across * (width * 0.5),
                              at + along * (length * 0.95) - across * (width * 0.2),
                              at + along * length + across * (width * 0.2),
                              at + along * (length * 0.55) + across * (width * 0.5), at + across * (width * 0.2)],
            thick=0.01)

    fin(body, back_fins, [top(-0.11, -0.02), top(-0.07, 0.06), top(-0.01, 0.085), top(0.065, 0.07), top(0.09, -0.02)],
        thick=0.012)                                                                        # dorsal
    fin(body, back_fins, [top(0.185, -0.01), top(0.222, 0.036), top(0.24, -0.01)], thick=0.008)   # adipose
    fin(body, fins, [bottom(0.115, 0.02), bottom(0.14, -0.06), bottom(0.2, -0.05), bottom(0.225, 0.02)],
        thick=0.01)                                                                         # anal
    for sx in (-1, 1):
        paddle(body, fins, (sx * 0.1, -0.255, -0.085), (sx * 0.5, 0.75, -0.5), (0, 0.5, 0.85), 0.16, 0.095)
        paddle(body, fins, (sx * 0.06, 0.03, -0.14), (sx * 0.35, 0.8, -0.55), (sx * 0.9, 0, 0.4), 0.11, 0.07)
    body_ob = body.finish(parent=root)
    for e, at in eye_parts:
        e.finish(origin=tuple(at), parent=body_ob)

    # ---- tail: starts inside the body, so wagging it opens no gap
    tail = Part("tail")
    TAIL = [(0.2, 0.078, 0.106, 0.0), (0.27, 0.065, 0.085, 0.0), (0.33, 0.045, 0.062, 0.0), (0.375, 0.026, 0.05, 0.0)]
    rings = [ring(tail, *s) for s in TAIL]
    for a, b in zip(rings, rings[1:]):
        strip(tail, a + a[:1], b + b[:1], [tone(j) for j in range(N)])
    poly(tail, [v.co.copy() for v in reversed(rings[0])], pale)
    poly(tail, [v.co.copy() for v in rings[-1]], gold)
    bvh = tail.bvh()
    for i in range(7):
        y = rng.uniform(0.2, 0.36)
        a = math.radians(rng.uniform(6, 80)) * rng.choice((-1, 1))
        hit, n = surf((math.sin(a), y, math.cos(a)), (-math.sin(a), 0, -math.cos(a)))
        dot(tail, spot, hit, n, rng.uniform(0.01, 0.016), turn=rng.uniform(0, 1.2))
    fin(tail, [gold, back_fins[1]],
        [(0, 0.35, 0.05), (0, 0.44, 0.14), (0, 0.5, 0.168), (0, 0.488, 0.08), (0, 0.468, 0.0),
         (0, 0.488, -0.08), (0, 0.5, -0.168), (0, 0.44, -0.14), (0, 0.35, -0.05)], thick=0.02, hub=(0, 0.415, 0))
    bvh = tail.bvh()
    for sx in (-1, 1):
        for y, z in ((0.43, 0.085), (0.455, 0.045), (0.435, -0.02), (0.46, -0.075), (0.42, -0.1), (0.475, 0.125)):
            hit, n = surf((sx, y + rng.uniform(-0.008, 0.008), z + rng.uniform(-0.008, 0.008)), (-sx, 0, 0))
            dot(tail, spot, hit, n, rng.uniform(0.009, 0.013), turn=rng.uniform(0, 1.2))
    tail.finish(origin=(0, 0.25, 0), parent=root)
    return vertex_colours(root)


def squirrel():
    """A red squirrel sitting up on its haunches with its paws at its chest and
    its tail curled up behind it, about to throw something."""
    rng = random.Random(31)
    root = empty("squirrel")
    coat = [mat("squirrel_fur_light", "#d47230", 0.9), mat("squirrel_fur", "#b5562a", 0.9),
            mat("squirrel_fur_dark", "#8e4023", 0.9)]
    white = mat("squirrel_white", "#f6f0e4", 0.9)
    dusk = mat("squirrel_dusk", "#4d2b1c", 0.9)
    paw_m = mat("squirrel_paw", "#523427", 0.9)
    pink = mat("squirrel_ear", "#d49682", 0.9)
    nose_m = mat("squirrel_nose", "#2a1b1a", 0.9)
    whisker = mat("squirrel_whisker", "#f0e8da", 0.9)
    black = mat("eye_black", "#060606", 0.1)
    shine = mat("eye_shine", "#ffffff", 0.2, emit=1.0)
    down = Vector((0, 0.45, -0.9)).normalized()

    def flow(p, n):
        t = down - n * down.dot(n)
        return t.normalized() if t.length > 0.05 else Vector((0, 0, -1))

    def fur(p, n):
        # darker down the spine, brighter on the flanks and cheeks
        if n.y > 0.45 and abs(n.x) < 0.6:
            return [coat[1], coat[2]]
        return [coat[0], coat[1]] if abs(n.x) > 0.5 or n.z > 0.5 else [coat[1], coat[1], coat[0]]

    def grounded(part):
        for v in part.bm.verts:
            v.co.z = max(v.co.z, 0.004)

    # ---- body: upright, heavy in the haunches, white down the front
    def body_shape(p):
        m = coat[0]
        p.sphere(m, loc=(0, 0.07, 0.15), scale=(0.15, 0.165, 0.15), segs=20, rings=12)       # haunches
        p.sphere(m, loc=(0, 0.02, 0.265), scale=(0.125, 0.125, 0.15), segs=20, rings=12)     # belly
        p.sphere(m, loc=(0, -0.015, 0.355), scale=(0.1, 0.1, 0.095), segs=16, rings=10)      # chest
        for sx in (-1, 1):
            p.sphere(m, loc=(sx * 0.12, 0.0, 0.115), scale=(0.07, 0.125, 0.105), segs=14, rings=10)   # thighs

    def bib(p, n):
        return n.y < -0.35 and abs(p.x) < 0.085 and p.z > 0.05

    def body_coat(p, n):
        return [white] if bib(p, n) else fur(p, n)

    body = blob("body", body_shape, voxel=0.025, smooth_iter=6, tris=1200)
    samples = body.sample_surface(105, rng)
    body.decimate(360)
    body.bm.normal_update()
    for f in body.bm.faces:
        c = f.calc_center_median()
        f.material_index = body._mi(white if bib(c, f.normal) else coat[2] if c.z < 0.2 else coat[1])
    body.tufts(samples, body_coat, rng, length=(0.05, 0.085), radius=(0.03, 0.042), droop=1.0, flow=flow, lift=0.26,
               jitter=0.22,
               scale_fn=lambda p, n: 0.0 if n.z < -0.8 else 0.7 if bib(p, n) else 1.0)
    for sx in (-1, 1):                                                                       # long hind feet
        body.sphere(paw_m, loc=(sx * 0.105, -0.1, 0.022), scale=(0.036, 0.085, 0.022), segs=8, rings=6)
    grounded(body)
    body.finish(origin=(0, 0.03, 0.2), parent=root)

    # ---- head: round, big dark eyes in white rings, pale muzzle
    skull = Vector((0, -0.055, 0.46))

    def head_shape(p):
        m = coat[0]
        p.sphere(m, loc=tuple(skull), scale=(0.105, 0.115, 0.098), segs=20, rings=12)
        p.sphere(m, loc=(0, -0.15, 0.435), scale=(0.058, 0.07, 0.052), segs=14, rings=10)             # muzzle
        for sx in (-1, 1):
            p.sphere(m, loc=(sx * 0.055, -0.105, 0.425), scale=(0.058, 0.065, 0.052), segs=14, rings=10)   # cheeks

    def chin(p):
        return (p.y < -0.125 and p.z < 0.445) or (p.y < -0.04 and p.z < 0.405)

    head = blob("head", head_shape, voxel=0.018, smooth_iter=5, tris=1000)
    bvh = head.bvh()
    samples = head.sample_surface(52, rng)
    head.decimate(330)
    for f in head.bm.faces:
        c = f.calc_center_median()
        f.material_index = head._mi(white if chin(c) else coat[1])

    def surf(origin, direction):
        hit, n, _, _ = bvh.ray_cast(Vector(origin), Vector(direction).normalized())
        return hit, n

    bare = []
    extras = []
    for sx, side in ((1, "L"), (-1, "R")):
        d = Vector((sx * 0.78, -0.58, 0.2)).normalized()
        hit, n = surf(skull + d, -d)
        bare.append((hit, 0.055))
        m = align(hit, n)
        head.sphere(white, scale=(0.044, 0.05, 0.012), segs=10, rings=4, matrix=m)                    # eye ring
        e = Part("eye_" + side)
        e.sphere(black, loc=(0, 0, 0.005), scale=(0.031, 0.034, 0.022), segs=10, rings=6, matrix=m)
        e.sphere(shine, loc=tuple(hit + n * 0.024 + Vector((0, -0.01, 0.012))), scale=0.009, segs=6, rings=4)
        extras.append((e, hit.copy()))

        d = Vector((sx * 0.62, 0.2, 0.76)).normalized()                                               # ears
        hit, n = surf(skull + d, -d)
        bare.append((hit, 0.04))
        base = hit - n * 0.012
        m = align(base, (sx * 0.32, 0.08, 1.0), up=(0, -1, 0))
        e = Part("ear_" + side)
        e.sphere(coat[1], loc=(0, 0, 0.05), scale=(0.04, 0.018, 0.06), segs=8, rings=6, matrix=m)
        e.sphere(pink, loc=(0, 0.011, 0.048), scale=(0.025, 0.011, 0.042), segs=6, rings=4, matrix=m)
        for dx, lean, length in ((-0.016, -16, 0.06), (0.0, 0, 0.08), (0.016, 16, 0.06)):             # the tuft
            e.cone(coat[2], loc=(dx, -0.002, 0.082), r1=0.014, r2=0.0, depth=length, rot=(0, lean, 0), segs=3,
                   matrix=m, caps=False, smooth=False)
        extras.append((e, base))

        for i in range(2):                                                                            # whiskers
            d = Vector((sx * 0.8, -0.5, -0.1 + 0.2 * i)).normalized()
            hit, n = surf(Vector((0, -0.15, 0.435)) + d, -d)
            head.cone(whisker, r1=0.004, r2=0.0, depth=0.1, segs=3, caps=False, smooth=False,
                      matrix=align(hit - n * 0.004, (sx * 0.9, -0.35, -0.2 + 0.3 * i)))

    hit, n = surf((0, -3, 0.448), (0, 1, 0))                                                          # nose
    bare.append((hit, 0.035))
    head.sphere(nose_m, loc=(0, 0.004, 0.0), scale=(0.021, 0.014, 0.015), segs=8, rings=5, matrix=align(hit, n))

    def head_fur(p, n):
        for c, r in bare:
            if (p - c).length < r:
                return 0.0
        return 0.55 if p.y < -0.1 else 1.0

    head.tufts(samples, lambda p, n: [white] if chin(p) else fur(p, n), rng, length=(0.045, 0.075),
               radius=(0.026, 0.036), droop=1.0, flow=flow, lift=0.26, jitter=0.22, scale_fn=head_fur)
    head_ob = head.finish(origin=(0, -0.02, 0.39), parent=root)
    for e, at in extras:
        e.finish(origin=tuple(at), parent=head_ob)

    # ---- arms: hinged at the shoulders, paws together under the chin
    for sx, side in ((1, "L"), (-1, "R")):
        a = Part("arm_" + side)
        shoulder = Vector((sx * 0.098, -0.03, 0.36))
        elbow = Vector((sx * 0.118, -0.085, 0.285))
        wrist = Vector((sx * 0.05, -0.15, 0.3))
        tube(a, coat[1], (shoulder, elbow, wrist), [(0.04, 0.04), (0.034, 0.034), (0.023, 0.023)], around=6)
        samples = [s for s in a.sample_surface(14, rng) if s[1].x * sx > -0.3]
        a.sphere(paw_m, loc=tuple(wrist + Vector((-sx * 0.004, -0.014, 0.0))), scale=(0.022, 0.028, 0.02), segs=6, rings=4)
        a.tufts(samples, [coat[0], coat[1]], rng, length=(0.04, 0.07), radius=(0.022, 0.03), droop=1.0, flow=flow, lift=0.3)
        a.finish(origin=tuple(shoulder), parent=root)

    # ---- tail: a fat plume up the back, curling over at the top
    path = [Vector(v) for v in ((0, 0.17, 0.1), (0, 0.3, 0.1), (0, 0.4, 0.17), (0, 0.44, 0.3),
                                (0, 0.4, 0.43), (0, 0.42, 0.52), (0, 0.5, 0.545))]
    radii = (0.05, 0.075, 0.1, 0.11, 0.105, 0.085, 0.04)

    def along(p, n):
        i = min(range(len(path) - 1), key=lambda k: (p - (path[k] + path[k + 1]) * 0.5).length)
        return (path[i + 1] - path[i]).normalized()

    def tail_coat(p, n):
        # dark down the middle of the back of it, pale at the fringe
        if abs(n.x) < 0.35:
            return [coat[1], coat[2], coat[2], dusk]
        return [coat[0], coat[0], coat[1]]

    t = Part("tail")
    tube(t, coat[2], path, [(r * 1.15, r) for r in radii], around=7)
    samples = [s for s in t.sample_surface(118, rng) if s[0].z > 0.1 or s[0].y > 0.24]
    t.tufts(samples, tail_coat, rng, length=(0.08, 0.125), radius=(0.038, 0.052), droop=1.0, flow=along, lift=0.5,
            jitter=0.18)
    grounded(t)
    t.finish(origin=(0, 0.19, 0.1), parent=root)
    return vertex_colours(resize(root, 0.92))       # 0.62 to the tips of its ears


def pinecone():
    """A ponderosa cone, point up: rings of woody scales over a dark core."""
    root = empty("pinecone")
    p = Part("pinecone_mesh")
    core = mat("cone_core", "#3a2416", 0.9)
    faces = [mat("cone_scale_a", "#a8703c", 0.9), mat("cone_scale_b", "#8c5830", 0.9), mat("cone_scale_c", "#c08a50", 0.9)]
    under = mat("cone_scale_under", "#5a3a23", 0.9)
    H = 0.34
    PROFILE = [(0.0, 0.045), (0.1, 0.085), (0.28, 0.1), (0.5, 0.09), (0.7, 0.066), (0.86, 0.04), (1.0, 0.012)]

    def radius(t):
        for a, b in zip(PROFILE, PROFILE[1:]):
            if t <= b[0]:
                return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0])
        return PROFILE[-1][1]

    def at(r, angle, t):
        return Vector((r * math.cos(angle), r * math.sin(angle), (t - 0.5) * H))

    # the core, a little inside the feet of the scales
    SIDES = 7
    levels = (0.0, 0.14, 0.4, 0.7, 0.97)
    rings = [[p.bm.verts.new(at(radius(t) * 0.93, 2 * math.pi * k / SIDES, t)) for k in range(SIDES)] for t in levels]
    for a, b in zip(rings, rings[1:]):
        for k in range(SIDES):
            j = (k + 1) % SIDES
            poly(p, (a[k], a[j], b[j], b[k]), core, away=(0, 0, 0))
    poly(p, rings[0], core, away=(0, 0, 0))
    poly(p, rings[-1], core, away=(0, 0, 0))
    # each scale is a little wedge standing out of it: two lit faces on top
    # that run back in under the row above, and a dark one underneath
    rows = [(0.02, 7), (0.15, 7), (0.29, 7), (0.43, 7), (0.57, 6), (0.7, 5), (0.82, 4)]
    for i, (t, count) in enumerate(rows):
        t2 = rows[i + 1][0] if i + 1 < len(rows) else 0.97
        half = math.pi / count
        r = radius(t)
        for k in range(count):
            a = 2 * math.pi * (k + 0.5 * (i % 2)) / count
            left, right = at(r, a - half, t), at(r, a + half, t)
            tip = at(r + 0.036, a, t + (t2 - t) * 0.5)
            back = at(radius(t2) * 0.78, a, t2 + 0.01)
            mid = (left + right + tip + back) / 4
            poly(p, (left, right, tip), under, away=mid)
            poly(p, (right, back, tip), faces[(i + k) % 3], away=mid)
            poly(p, (back, left, tip), faces[(i + k + 1) % 3], away=mid)
    p.cone(under, loc=(0, 0, -H * 0.5 - 0.004), r1=0.022, r2=0.03, depth=0.03, segs=4, smooth=False)    # stalk
    p.transform(Matrix.Translation((0, 0, -0.008)))
    p.finish(parent=root)
    return vertex_colours(root)


# ---------------------------------------------------------------------------
# pickups


def heart(theta):
    """How far the outline of a heart is from its middle, looking `theta` round
    from straight up (the cleft). About 32 across and 29 tall."""
    theta = theta % (2 * math.pi)
    want = theta if theta <= math.pi else 2 * math.pi - theta
    prev = (0.0, 5.0)
    for i in range(1, 401):
        t = math.pi * i / 400
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        cur = (math.atan2(x, y), math.hypot(x, y))
        if cur[0] >= want:
            k = (want - prev[0]) / max(cur[0] - prev[0], 1e-9)
            return prev[1] + (cur[1] - prev[1]) * k
        prev = cur
    return prev[1]


def pie():
    """A huckleberry pie in its tin, lying flat: a heart cut out of the top
    crust shows the filling. The point of the heart is towards -Y, so tipped up
    to face the camera it is the right way up."""
    root = empty("pie")
    p = Part("pie_mesh")
    tin = mat("tin", "#c9ccd2", 0.25, metal=0.9)
    crust = [mat("pie_crust", "#d5953d", 0.9), mat("pie_crust_light", "#e6b45c", 0.9)]
    browned = mat("pie_crust_brown", "#a9682a", 0.9)
    juice = mat("pie_juice", "#4a1746", 0.9)
    filling = mat("huckleberry", "#3a2580", 0.2, emit=0.12)
    Z = Vector((0, 0, 1))

    # ---- tin
    SEGS = 18
    low = [p.bm.verts.new((0.235 * math.cos(2 * math.pi * k / SEGS), 0.235 * math.sin(2 * math.pi * k / SEGS), 0.0))
           for k in range(SEGS)]
    high = [p.bm.verts.new((0.318 * math.cos(2 * math.pi * k / SEGS), 0.318 * math.sin(2 * math.pi * k / SEGS), 0.112))
            for k in range(SEGS)]
    for k in range(SEGS):
        j = (k + 1) % SEGS
        poly(p, (low[k], low[j], high[j], high[k]), tin, smooth=True)
    poly(p, [v.co.copy() for v in reversed(low)], tin)

    # ---- top crust: a low dome with the heart let into it
    N = 24
    RIM, RISE, TOP = 0.31, 0.058, 0.118
    S = 0.0108
    mid = Vector((0, 0.022, 0))

    def dome(v, drop=0.0):
        r = math.hypot(v.x, v.y)
        return Vector((v.x, v.y, TOP + RISE * (1.0 - (r / RIM) ** 2) - drop))

    edge, half, rim, well = [], [], [], []
    for k in range(N):
        a = 2 * math.pi * k / N
        d = Vector((math.sin(a), math.cos(a), 0))
        h = mid + d * (heart(a) * S)
        o = d * RIM
        edge.append(p.bm.verts.new(dome(h)))
        half.append(p.bm.verts.new(dome(h + (o - h) * 0.5)))
        rim.append(p.bm.verts.new(dome(o)))
        well.append(dome(mid + d * (heart(a) * S * 0.9), 0.04))
    for k in range(N):
        j = (k + 1) % N
        poly(p, (edge[k], half[k], half[j], edge[j]), crust[1], away=(0, 0, -1), smooth=True)
        poly(p, (half[k], rim[k], rim[j], half[j]), crust[0], away=(0, 0, -1), smooth=True)
        poly(p, (edge[k].co.copy(), edge[j].co.copy(), well[j], well[k]), juice, away=well[k] * 3 - Z)
        poly(p, (well[k], well[j], dome(mid, 0.026)), filling, away=(0, 0, -1), smooth=True)
    for x, y, r in ((-0.07, 0.07, 0.03), (0.075, 0.065, 0.032), (0.005, -0.02, 0.034)):      # berries in the juice
        p.sphere(filling, loc=tuple(dome(Vector((x, y, 0)), 0.04)), scale=(r, r, r * 0.8), segs=6, rings=4)

    # ---- crimped edge: a fluted roll round the rim, browned on every other pinch
    FLUTES = 26
    prev = None
    first = None
    for k in range(FLUTES + 1):
        if k == FLUTES:
            cur = first
        else:
            a = 2 * math.pi * k / FLUTES
            d = Vector((math.cos(a), math.sin(a), 0))
            fat = 0.034 if k % 2 else 0.021
            c = d * 0.318 + Z * 0.116
            cur = [p.bm.verts.new(c + d * (fat * math.cos(b)) + Z * (fat * 0.8 * math.sin(b)))
                   for b in (math.radians(t) for t in (-35, 55, 130, 215))]
        if first is None:
            first = cur
        if prev:
            for q in range(4):
                r = (q + 1) % 4
                poly(p, (prev[q], cur[q], cur[r], prev[r]), browned if k % 2 else crust[0],
                     away=(0, 0, 0.116))
        prev = cur
    p.transform(Matrix.Translation((0, 0, -0.088)))
    p.finish(parent=root)
    return vertex_colours(root)


def pepper():
    """A red-hot chili hanging by its stalk, the tip curling off to one side."""
    root = empty("pepper")
    p = Part("pepper_mesh")
    red = mat("chili_red", "#e6160d", 0.2, emit=0.3)
    stem = mat("chili_stem", "#5c9433", 0.6)
    cap = mat("chili_cap", "#4a7f2b", 0.6)
    Z = Vector((0, 0, 1))
    # (x, z, radius) down the middle of it
    line = [(-0.035, 0.196, 0.03), (-0.035, 0.18, 0.072), (-0.036, 0.135, 0.108), (-0.04, 0.06, 0.112),
            (-0.04, -0.02, 0.1), (-0.028, -0.1, 0.083), (0.0, -0.17, 0.062), (0.045, -0.23, 0.041),
            (0.1, -0.275, 0.021), (0.145, -0.298, 0.004)]
    tube(p, red, [(x, 0, z) for x, z, r in line], [(r, r) for x, z, r in line], around=12, side=(0, 1, 0))
    top = Vector((line[0][0], 0, line[0][1]))
    # the calyx: a green star lying on the shoulders
    apex = p.bm.verts.new(top + Z * 0.016)
    collar, star = [], []
    for k in range(12):
        a = 2 * math.pi * (k + 0.5) / 12
        d = Vector((math.cos(a), math.sin(a), 0))
        collar.append(p.bm.verts.new(top + d * 0.082 - Z * 0.004))
        r, z = (0.121, -0.066) if k % 2 else (0.096, -0.026)
        star.append(p.bm.verts.new(top + d * r + Z * z))
    for k in range(12):
        j = (k + 1) % 12
        poly(p, (apex, collar[k], collar[j]), cap, away=top - Z)
        poly(p, (collar[k], star[k], star[j], collar[j]), cap if k % 2 else stem, away=top - Z * 0.2)
    tube(p, stem, [top + Z * 0.005, top + Vector((0.008, 0, 0.055)), top + Vector((0.04, 0, 0.102))],
         [(0.03, 0.03), (0.022, 0.022), (0.027, 0.027)], around=6, side=(0, 1, 0), smooth=False)
    p.finish(parent=root)
    return vertex_colours(root)


# ---------------------------------------------------------------------------
# platforms


def log(length, seed):
    """A floating log `length` units long, worn flat on top where things have
    stood on it. Lies along X; the front of it (-Y) is the side the game sees."""
    def fn():
        rng = random.Random(seed)
        root = empty("log")
        p = Part("log_mesh")
        bark = [mat("log_bark_a", "#6b4a31", 0.95), mat("log_bark_b", "#5a3c28", 0.95), mat("log_bark_c", "#7a573a", 0.95)]
        furrow = mat("log_furrow", "#2c1c13", 0.95)
        worn = [mat("log_worn_a", "#a8855a", 0.95), mat("log_worn_b", "#9a774d", 0.95)]
        cut = mat("log_cut", "#e0c592", 0.95)
        ring_m = mat("log_ring", "#b48c56", 0.95)
        moss = [mat("log_moss", "#6a9a3c", 0.95), mat("log_moss_dark", "#527f33", 0.95)]
        # the section, looking along the log: the top first, then round by the back
        SECTION = [(-0.5, 0.0), (0.5, 0.0), (0.86, -0.13), (1.0, -0.43), (0.88, -0.73), (0.48, -0.9),
                   (-0.48, -0.9), (-0.88, -0.73), (-1.0, -0.43), (-0.86, -0.13)]
        TOP, FRONT = 0, (9, 8, 7)                      # sides of the section, each from a vertex to the next
        E = len(SECTION)
        hl = length / 2
        n = int(length)
        stations = []
        for i in range(n + 1):
            k = 1.0 - 0.06 * i / n                     # the top of the tree was this way
            x = -hl + length * i / n
            ring = []
            for y, z in SECTION:
                dx = rng.uniform(-0.07, 0.07) if 0 < i < n else 0.0
                if z == 0.0:
                    ring.append(p.bm.verts.new((x + dx, y * rng.uniform(0.9, 1.06), 0.0)))
                else:
                    ring.append(p.bm.verts.new((x + dx, y * k * rng.uniform(0.93, 1.05), z * k * rng.uniform(0.93, 1.05))))
            stations.append(ring)

        def axis(i, u=0.5):
            return Vector((-hl + length * (i + u) / n, 0, -0.45))

        for i in range(n):
            a, b = stations[i], stations[i + 1]
            for e in range(E):
                m = rng.choice(worn) if e == TOP else rng.choice(bark)
                poly(p, (a[e], a[(e + 1) % E], b[(e + 1) % E], b[e]), m, away=axis(i))

        def on(i, e, u, v, lift=0.006):
            a, b = stations[i], stations[i + 1]
            p0 = a[e].co.lerp(b[e].co, u)
            p1 = a[(e + 1) % E].co.lerp(b[(e + 1) % E].co, u)
            nrm = (b[e].co - a[e].co).cross(a[(e + 1) % E].co - a[e].co).normalized()
            at = p0.lerp(p1, v)
            if nrm.dot(at - axis(i, u)) < 0:
                nrm = -nrm
            return at + nrm * lift

        # furrows in the bark, and a split or two in the worn top
        for i in range(n):
            for e in FRONT + (TOP,):
                if e == 9 and rng.random() < 0.5:
                    continue
                u0 = rng.uniform(0.04, 0.35)
                u1 = u0 + rng.uniform(0.4, 0.6)
                v = rng.uniform(0.3, 0.7)
                w = 0.035 if e == TOP else 0.09
                tilt = rng.uniform(-0.12, 0.12)
                um = (u0 + u1) / 2 + rng.uniform(-0.1, 0.1)
                poly(p, (on(i, e, u0, v - tilt), on(i, e, um, v - w), on(i, e, u1, v + tilt), on(i, e, um, v + w)),
                     furrow, away=axis(i))

        # sawn ends: pale wood with a couple of growth rings
        for i, sx in ((0, -1), (n, 1)):
            ring = [v.co.copy() for v in stations[i]]
            c = sum(ring, Vector()) / E
            c.y += rng.uniform(-0.08, 0.08)            # the pith is never quite in the middle
            for layer, (k, m) in enumerate(((1.0, cut), (0.74, ring_m), (0.64, cut), (0.4, ring_m), (0.3, cut))):
                poly(p, [c + (v - c) * k + Vector((sx * 0.006 * layer, 0, 0)) for v in ring], m, away=axis(n / 2 - 0.5))

        # the stub of a branch, snapped off short
        at = on(1, 8, 0.45, 0.62, lift=-0.05)
        d = Vector((0.6, -0.6, 0.42)).normalized()
        m = align(at, d)
        p.cone(bark[1], r1=0.17, r2=0.12, depth=0.3, segs=5, matrix=m, caps=False, smooth=False)
        p.cone(cut, loc=(0, 0, 0.3), r1=0.12, r2=0.0, depth=0.07, segs=5, matrix=m, caps=False, smooth=False)

        # moss creeping up over the front edge at the other end
        i = n - 1
        poly(p, (on(i, TOP, 0.2, 0.0, 0.01), on(i, TOP, 0.82, 0.0, 0.01), on(i, TOP, 0.7, 0.3, 0.01),
                 on(i, TOP, 0.42, 0.42, 0.01), on(i, TOP, 0.14, 0.24, 0.01)), moss[0], away=axis(i))
        poly(p, (on(i, 9, 0.24, 1.0, 0.01), on(i, 9, 0.8, 1.0, 0.01), on(i, 9, 0.66, 0.25, 0.01),
                 on(i, 9, 0.34, 0.1, 0.01)), moss[1], away=axis(i))
        p.finish(parent=root)
        return vertex_colours(root)
    return fn


def slab(width, seed, count):
    """A crumbling ledge of shale, `width` units wide: bare pale rock, already
    cracked through into `count` pieces (chunk_0, chunk_1, ...) for the game to
    shake loose. Each piece has its origin at its own middle."""
    def fn():
        rng = random.Random(seed)
        root = empty("slab")
        tops = [mat("shale_top_a", "#b3a88f", 0.95), mat("shale_top_b", "#a69b83", 0.95), mat("shale_top_c", "#bdb298", 0.95)]
        upper = [mat("shale_a", "#93897a", 0.95), mat("shale_c", "#9f9583", 0.95)]
        lower = [mat("shale_b", "#7a7265", 0.95), mat("shale_d", "#6c655a", 0.95)]
        under = mat("shale_under", "#5b554b", 0.95)
        wall = mat("shale_crack_wall", "#3d3832", 0.95)
        hair = mat("shale_crack", "#2a2622", 0.95)
        hw, D, T, GAP = width / 2, 1.25, 0.45, 0.07

        # the cracks, from front to back, and the two ends
        lines = []
        for k in range(count + 1):
            x = -hw + width * k / count
            if 0 < k < count:
                x += rng.uniform(-0.08, 0.08)
                zig = rng.choice((-1, 1)) * rng.uniform(0.1, 0.16)
                lines.append([(x - zig * 0.5, -D), (x + zig, -0.42 + rng.uniform(-0.18, 0.18)),
                              (x - zig, 0.42 + rng.uniform(-0.18, 0.18)), (x + zig * 0.5, D)])
            else:
                s = 1 if k == 0 else -1
                lines.append([(x, -D), (x + s * rng.uniform(0.0, 0.07), -0.4), (x + s * rng.uniform(0.0, 0.07), 0.45), (x, D)])

        for k in range(count):
            p = Part("chunk_%d" % k)
            left = [(x + (GAP / 2 if k > 0 else 0), y) for x, y in lines[k]]
            right = [(x - (GAP / 2 if k < count - 1 else 0), y) for x, y in lines[k + 1]]
            outline = left + right[::-1]
            # the front and back edges are a little ragged
            outline = [(x, y - math.copysign(rng.uniform(0.0, 0.07), y) if abs(y) == D else y) for x, y in outline]
            cracked = [k > 0] * 3 + [False] + [k < count - 1] * 3 + [False]     # which sides face a neighbour
            M = len(outline)
            cx = sum(x for x, y in outline) / M
            cy = sum(y for x, y in outline) / M
            mid = Vector((cx, cy, -T / 2))
            seam = -rng.uniform(0.15, 0.24)

            def level(z, grow, wobble):
                out = []
                for i, (x, y) in enumerate(outline):
                    # a corner on a crack keeps to its own side of it
                    g = min(grow, 0.0) if cracked[i] or cracked[i - 1] else grow
                    g += rng.uniform(-0.02, 0.0)
                    d = Vector((x - cx, y - cy, 0))
                    out.append(Vector((x, y, 0)) + d.normalized() * g + Vector((0, 0, z + rng.uniform(-wobble, wobble))))
                return out

            top = [p.bm.verts.new((x, y, 0.0)) for x, y in outline]
            bed = [p.bm.verts.new(v) for v in level(seam, 0.035, 0.02)]
            base = [p.bm.verts.new(v) for v in level(-T, -0.1, 0.05)]
            poly(p, top, tops[(k + seed) % 3], away=mid)
            poly(p, base, under, away=mid)
            for i in range(M):
                j = (i + 1) % M
                poly(p, (top[i], top[j], bed[j], bed[i]), wall if cracked[i] else upper[(i + k) % 2], away=mid)
                poly(p, (bed[i], bed[j], base[j], base[i]), wall if cracked[i] else lower[(i + k) % 2], away=mid)

            # hairline cracks running in from the breaks, and one down the front
            for i in ([1, 2] if k > 0 else []) + ([5, 6] if k < count - 1 else []):
                if rng.random() < 0.3:
                    continue
                x, y = outline[i]
                d = Vector((cx - x, cy - y + rng.uniform(-0.5, 0.5), 0)).normalized()
                side = Vector((-d.y, d.x, 0)) * 0.03
                at = Vector((x, y, 0.004))
                poly(p, (at - side - d * 0.02, at + side - d * 0.02, at + d * rng.uniform(0.25, 0.45)), hair, away=mid)
            f = rng.uniform(0.3, 0.7)
            a = top[7].co.lerp(top[0].co, f)
            b = bed[7].co.lerp(bed[0].co, f + rng.uniform(-0.12, 0.12))
            out = Vector((0, -0.006, 0))
            poly(p, (a + Vector((-0.03, 0, 0)) + out, a + Vector((0.03, 0, 0)) + out, a.lerp(b, 0.9) + out), hair, away=mid)

            lo = Vector((min(v.co.x for v in p.bm.verts), min(v.co.y for v in p.bm.verts), min(v.co.z for v in p.bm.verts)))
            hi = Vector((max(v.co.x for v in p.bm.verts), max(v.co.y for v in p.bm.verts), max(v.co.z for v in p.bm.verts)))
            p.finish(origin=tuple((lo + hi) / 2), parent=root)
        return vertex_colours(root)
    return fn


def register(asset):
    asset("trout", view=(-1.0, -0.6, 0.3), zoom=1.35)(trout)
    asset("squirrel", view=(-1.0, -0.6, 0.25), zoom=1.3)(squirrel)
    asset("pinecone", view=(-0.5, -1.0, 0.4), zoom=1.3)(pinecone)
    asset("pie", view=(-0.25, -1.0, 0.85), zoom=1.3)(pie)
    asset("pepper", view=(-0.25, -1.0, 0.2), zoom=1.3)(pepper)
    asset("log_3", view=(-0.4, -1.0, 0.4))(log(3, 31))
    asset("log_4", view=(-0.4, -1.0, 0.4))(log(4, 32))
    asset("slab_2", view=(-0.4, -1.0, 0.4))(slab(2, 41, 3))
    asset("slab_3", view=(-0.4, -1.0, 0.4))(slab(3, 42, 4))
