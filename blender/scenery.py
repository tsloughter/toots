"""Rocky Mountain scenery, platforms and pickups.

Ground/ledge pieces: top surface at z=0, gameplay plane at y=0, camera side is -Y.
"""
import math
import random
import bmesh
from mathutils import Vector, noise
from lib import Part, mat, empty, align, face_key, TRS, tube, feather, vertex_colours


def fbm(v, octaves=4):
    total, amp, freq = 0.0, 0.5, 1.0
    for _ in range(octaves):
        total += amp * noise.noise(v * freq)
        amp *= 0.5
        freq *= 2.0
    return total


def rock_chunk(part, materials, rng, loc=(0, 0, 0), scale=(1, 1, 1), rough=0.28, subdiv=2,
               rot=(0, 0, 0), cut_top=False):
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    seed = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    for v in tmp.verts:
        v.co *= 1.0 + rough * 2.0 * fbm(v.co * 1.3 + seed, 3)
    if cut_top:
        geom = list(tmp.verts) + list(tmp.edges) + list(tmp.faces)
        bmesh.ops.bisect_plane(tmp, geom=geom, plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_outer=True)
        # the cut runs straight through the icosphere's equator verts and leaves
        # doubled verts and zero-area faces along it: weld them before capping
        bmesh.ops.remove_doubles(tmp, verts=tmp.verts, dist=1e-6)
        bmesh.ops.holes_fill(tmp, edges=[e for e in tmp.edges if e.is_boundary])
    groups = {}
    for f in sorted(tmp.faces, key=face_key):
        groups.setdefault(rng.choice(materials), []).append(f)
    m = TRS(loc, rot, scale)
    # merge per material so each face keeps its tone
    for material, faces in groups.items():
        t2 = bmesh.new()
        vmap = {}
        for f in faces:
            vs = []
            for v in f.verts:
                if v not in vmap:
                    vmap[v] = t2.verts.new(v.co)
                vs.append(vmap[v])
            t2.faces.new(vs)
        part.merge(t2, m, material, smooth=False)
    tmp.free()


def rock_mats():
    return [mat("rock_a", "#8a8d92", 0.95), mat("rock_b", "#74777d", 0.95), mat("rock_c", "#9b9c9a", 0.95)]


def rock(seed, squash=0.7):
    def fn():
        rng = random.Random(seed)
        root = empty("rock")
        p = Part("rock_mesh")
        rock_chunk(p, rock_mats(), rng, loc=(0, 0, 0.32), scale=(0.6, 0.5, 0.6 * squash))
        rock_chunk(p, rock_mats(), rng, loc=(0.45, 0.1, 0.16), scale=(0.3, 0.3, 0.26), subdiv=1)
        p.finish(parent=root)
        return root
    return fn


def pine(seed, height=4.2, young=False, snowy=False):
    """A ponderosa pine: orange plated bark split by dark furrows, whorls of
    branches turning up at the ends, and long needles in brushes at the twig
    tips. A young one is darker in the bark and feathered nearly to the ground."""
    def fn():
        rng = random.Random(seed)
        crng = random.Random(seed + 100)     # colours, kept apart from the shapes
        root = empty("pine")
        p = Part("pine_mesh")
        furrow = mat("pine_furrow", "#2b1c15", 0.9)
        if young:
            plates = [mat("pine_plate_young_a", "#6a4a38", 0.9), mat("pine_plate_young_b", "#59392b", 0.9),
                      mat("pine_plate_young_c", "#7d5238", 0.9)]
        else:
            plates = [mat("pine_plate_a", "#b9693a", 0.9), mat("pine_plate_b", "#a2552f", 0.9),
                      mat("pine_plate_c", "#c98149", 0.9)]
        plate_side = mat("pine_plate_side", "#74402a", 0.9)
        limb = mat("pine_limb", "#4a3a31", 0.9)
        sunlit = [mat("pine_needle_a", "#6b8c3d", 0.9), mat("pine_needle_b", "#577f39", 0.9), mat("pine_needle_c", "#497235", 0.9)]
        shaded = [sunlit[2], mat("pine_needle_d", "#38602f", 0.9), mat("pine_needle_e", "#2a4e2a", 0.9)]
        dead = mat("pine_needle_dead", "#b08a4c", 0.9)
        cone_m = mat("pine_cone", "#7a4b2a", 0.9)
        snow = mat("snow_matte", "#f4f8fc", 0.9)
        Z = Vector((0, 0, 1))
        SIDES = 8
        FACET = 2 * math.pi / SIDES

        r0 = height * (0.034 if young else 0.046)
        lean = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * height * 0.014
        crown_base = height * (0.13 if young else 0.4)
        reach = height * (0.27 if young else 0.25)

        def centre(z):                       # a gentle S-bend up the trunk
            t = z / height
            return Vector((lean.x * math.sin(t * 2.6), lean.y * math.sin(t * 2.1 + 1.0), z))

        def radius(z):
            t = min(1.0, z / height)
            flare = 1.0 + 0.5 * max(0.0, 1.0 - z / (r0 * 2.4)) ** 2
            return r0 * (0.9 * (1.0 - t) ** 0.8 + 0.1) * flare

        # ---- trunk: eight flat facets, dark as the furrows up to the crown
        levels = [0.0, r0 * 0.8, r0 * 2.4] + [crown_base * f for f in (0.45, 0.75, 1.0, 1.25)]
        levels += [crown_base * 1.25 + (height - crown_base * 1.25) * i / 4 for i in range(1, 5)]
        rings = [[p.bm.verts.new(centre(z) + Vector((math.cos(k * FACET), math.sin(k * FACET), 0)) * radius(z))
                  for k in range(SIDES)] for z in levels]
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(SIDES):
                f = p.bm.faces.new((a[k], a[(k + 1) % SIDES], b[(k + 1) % SIDES], b[k]))
                f.material_index = p._mi(furrow if levels[i] < crown_base * 1.2 else limb)
                f.smooth = False
        p.bm.faces.new(rings[-1]).material_index = p._mi(limb)

        def on_trunk(angle, z, out):
            # a point on the flat facet under `angle`, `out` proud of it
            phi = angle - (math.floor(angle / FACET) + 0.5) * FACET
            rad = radius(z) * math.cos(FACET / 2) / math.cos(phi) + out
            return centre(z) + Vector((math.cos(angle), math.sin(angle), 0)) * rad

        # ---- bark: a column of raised plates up each facet
        for j in range(SIDES):
            z = rng.uniform(0.0, r0)
            while z < crown_base * 1.2:
                h = r0 * rng.uniform(1.2, 2.6)
                a0 = (j + 0.5 - rng.uniform(0.38, 0.45)) * FACET
                a1 = (j + 0.5 + rng.uniform(0.38, 0.45)) * FACET
                lift = radius(z) * 0.13
                tilt = [rng.uniform(-0.12, 0.12) * h for _ in range(4)]
                corners = ((a0, z + tilt[0]), (a1, z + tilt[1]), (a1, z + h + tilt[2]), (a0, z + h + tilt[3]))
                base = [on_trunk(a, zz, 0.002) for a, zz in corners]
                mid = sum(base, Vector()) / 4
                out = Vector((math.cos((j + 0.5) * FACET), math.sin((j + 0.5) * FACET), 0))
                bv = [p.bm.verts.new(v) for v in base]
                tv = [p.bm.verts.new(mid + (v - mid) * rng.uniform(0.7, 0.84) + out * lift) for v in base]
                faces = [(tv, crng.choice(plates))]
                faces += [((bv[i], bv[(i + 1) % 4], tv[(i + 1) % 4], tv[i]), plate_side) for i in range(4)]
                for vs, m in faces:
                    f = p.bm.faces.new(vs)
                    f.material_index = p._mi(m)
                    f.smooth = False
                z += h + r0 * rng.uniform(0.12, 0.28)
        if not young:
            for _ in range(3):                                                 # stubs of branches long since shed
                a = rng.uniform(0, 2 * math.pi)
                at = on_trunk(a, crown_base * rng.uniform(0.35, 0.95), -0.02)
                d = Vector((math.cos(a), math.sin(a), 0.35))
                p.cone(limb, r1=r0 * 0.22, r2=r0 * 0.12, depth=r0 * rng.uniform(0.5, 1.1), segs=5, matrix=align(at, d), smooth=False)

        # ---- foliage: a bottle-brush of needles at the end of each twig
        needle = height * (0.105 if young else 0.095)

        def brush(at, axis, light, size=1.0):
            axis = axis.normalized()
            palette = sunlit if crng.random() < light else shaded
            stem = needle * 0.7 * size
            count = 8
            for i in range(count):
                s = (i + rng.random()) / count
                base = at - axis * (stem * (1.0 - s))
                u = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
                radial = u - axis * u.dot(axis)
                if radial.length < 0.05:
                    radial = axis.orthogonal()
                d = (axis * (0.3 + 0.9 * s) + radial.normalized()).normalized()
                L = needle * size * rng.uniform(0.8, 1.2)
                e1 = d.orthogonal().normalized()
                e2 = d.cross(e1)
                a0 = rng.uniform(0, 2.1)
                ring = [p.bm.verts.new(base + (e1 * math.cos(a0 + k * 2.0944) + e2 * math.sin(a0 + k * 2.0944)) * needle * 0.11)
                        for k in range(3)]
                tip = p.bm.verts.new(base + d * L - Z * (L * 0.14))
                m = dead if crng.random() < 0.03 else crng.choice(palette)
                for k in range(3):
                    f = p.bm.faces.new((ring[k], ring[(k + 1) % 3], tip))
                    f.material_index = p._mi(m)
                    f.smooth = False
            if snowy:
                p.cone(snow, r1=needle * 0.62 * size, r2=needle * 0.22 * size, depth=needle * 0.26, segs=5,
                       matrix=TRS(tuple(at - axis * (stem * 0.5) + Z * needle * 0.1), rot=(rng.uniform(-12, 12), rng.uniform(-12, 12), rng.uniform(0, 72))),
                       smooth=False)
            elif not young and crng.random() < 0.07:
                p.sphere(cone_m, loc=tuple(at - axis * stem - Z * needle * 0.2), scale=(needle * 0.2, needle * 0.2, needle * 0.3),
                         segs=6, rings=4, smooth=False)

        def along(points, s):
            (a, b, c) = points
            return a + (b - a) * (s * 2) if s < 0.5 else b + (c - b) * (s * 2 - 1)

        whorls = max(4, round((height - crown_base) / (needle * 0.95)))
        for w in range(whorls):
            t = w / (whorls - 1)                                               # 0 at the bottom of the crown, 1 at the top
            z = crown_base + (height * 0.95 - crown_base) * t ** 0.92
            if young:
                span = reach * (1.0 - 0.88 * t)
            else:
                span = reach * (0.78 + 1.1 * t if t < 0.2 else 1.0 - 1.1 * (t - 0.2))
            count = 5 if t < 0.7 else 4 if t < 0.9 else 3
            turn = rng.uniform(0, 2 * math.pi)
            for b in range(count):
                az = turn + 2 * math.pi * b / count + rng.uniform(-0.35, 0.35)
                out = Vector((math.cos(az), math.sin(az), 0))
                L = span * rng.uniform(0.8, 1.1)
                rise = -0.08 + 0.8 * t                                         # low boughs sag, high ones reach up
                start = centre(z) + out * (radius(z) * 0.4)
                bough = (start, start + out * (L * 0.55) + Z * (L * (0.55 * rise - 0.04)),
                         start + out * L + Z * (L * (rise + 0.2)))
                thick = max(r0 * 0.12, radius(z) * 0.42)
                # no end caps: one is inside the trunk, the other inside a brush of needles
                tube(p, limb, bough, [(thick, thick), (thick * 0.6, thick * 0.6), (thick * 0.25, thick * 0.25)],
                     around=4, side=out.cross(Z), smooth=False, caps=False)
                light = 0.3 + 0.5 * t
                brush(bough[2], bough[2] - bough[1] + Z * (L * 0.2), light + 0.15, 1.1)
                twigs = 1 if L < needle * 1.2 else 2 if L < needle * 1.9 else 3 if L < needle * 2.4 else 4
                for k in range(twigs):
                    s = 0.22 + 0.7 * (k + rng.random()) / twigs
                    at = along(bough, s)
                    a2 = az + rng.choice((-1, 1)) * rng.uniform(0.7, 1.4)
                    d = Vector((math.cos(a2), math.sin(a2), rng.uniform(0.3, 0.7)))
                    end = at + d.normalized() * (L * rng.uniform(0.22, 0.4))
                    tube(p, limb, (at, end), [(thick * 0.3, thick * 0.3), (thick * 0.15, thick * 0.15)], around=3,
                         side=d.cross(Z), smooth=False, caps=False)
                    brush(end, d, light)
        top = centre(height)
        brush(top + Z * needle * 0.5, Z, 0.9, 1.2)                             # the leader
        for k in range(3):
            a = rng.uniform(0, 2 * math.pi)
            d = Vector((math.cos(a), math.sin(a), 0.9))
            brush(top - Z * needle * 0.6 + d * needle * 0.8, d, 0.8)
        p.finish(parent=root)
        return vertex_colours(root)
    return fn


def mountain(seed, peaks, snowline=0.52, treeline=0.2):
    """Jagged low-poly massif about 2 units across; scale it up in the game."""
    def fn():
        rng = random.Random(seed)
        off = Vector((seed * 13.7, seed * 7.1, seed * 3.3))
        root = empty("mountain")
        p = Part("mountain_mesh")
        snow = mat("snow", "#f4f8fc", 0.6)
        rock_l = mat("mtn_rock_light", "#7f8794", 0.95)
        rock_d = mat("mtn_rock_dark", "#5f6876", 0.95)
        forest = mat("mtn_forest", "#2a4d3a", 0.95)
        forest_d = mat("mtn_forest_dark", "#213f32", 0.95)
        N = 34
        span = 1.3

        def height(x, y):
            v = 0.0
            for px, py, ph, pr in peaks:
                d = math.hypot(x - px, (y - py) * 1.25) / pr
                v = max(v, ph * max(0.0, 1.0 - d) ** 1.2)
            q = Vector((x * 2.6, y * 2.6, 0.0)) + off
            ridge = 1.0 - abs(noise.noise(q * 1.7))
            return v * (0.72 + 0.4 * ridge + 0.5 * fbm(q, 4))

        grid = []
        for j in range(N + 1):
            row = []
            for i in range(N + 1):
                x = -span + 2 * span * i / N + rng.uniform(-0.02, 0.02)
                y = -span + 2 * span * j / N + rng.uniform(-0.02, 0.02)
                row.append(p.bm.verts.new((x, y, max(0.0, height(x, y)))))
            grid.append(row)
        for j in range(N):
            for i in range(N):
                a, b, c, d = grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]
                tris = ((a, b, c), (a, c, d)) if (i + j) % 2 else ((a, b, d), (b, c, d))
                for t in tris:
                    if max(v.co.z for v in t) <= 0.004:
                        continue
                    f = p.bm.faces.new(t)
                    f.smooth = False
                    f.normal_update()
                    cz = sum(v.co.z for v in t) / 3
                    cx = sum(v.co.x for v in t) / 3
                    wob = 0.07 * noise.noise(Vector((cx * 5, cz * 5, seed)))
                    if cz > snowline + wob and f.normal.z > 0.42:
                        m = snow
                    elif cz < treeline + wob:
                        m = forest if rng.random() < 0.6 else forest_d
                    else:
                        m = rock_l if rng.random() < 0.55 else rock_d
                    f.material_index = p._mi(m)
        for v in list(p.bm.verts):
            if not v.link_faces:
                p.bm.verts.remove(v)
        p.finish(parent=root)
        return root
    return fn


def hill(seed):
    """Forested foothill for the middle distance."""
    def fn():
        rng = random.Random(seed)
        root = empty("hill")
        p = Part("hill_mesh")
        greens = [mat("hill_a", "#2f5a3c", 0.95), mat("hill_b", "#28503a", 0.95), mat("hill_c", "#38683f", 0.95)]
        rock_chunk(p, greens, rng, loc=(0, 0, -0.1), scale=(1.0, 0.7, 0.55), rough=0.2, subdiv=3)
        geom = list(p.bm.verts) + list(p.bm.edges) + list(p.bm.faces)
        bmesh.ops.bisect_plane(p.bm, geom=geom, plane_co=(0, 0, 0), plane_no=(0, 0, -1), clear_outer=True)
        # stud it with tiny trees so it reads as forest
        dark = [mat("pine_a", "#1f4a2c", 0.9), mat("pine_c", "#173d27", 0.9)]
        for pt, n in p.sample_surface(140, rng):
            if n.z < 0.35 or pt.z < 0.03:
                continue
            p.cone(rng.choice(dark), loc=pt, r1=0.035, r2=0.0, depth=rng.uniform(0.1, 0.16), segs=5, smooth=False)
        p.finish(parent=root)
        return root
    return fn


def cloud(seed):
    def fn():
        rng = random.Random(seed)
        root = empty("cloud")
        p = Part("cloud_mesh")
        white = mat("cloud", "#ffffff", 1.0, emit=0.25)
        x = -0.9
        for i in range(5):
            r = rng.uniform(0.35, 0.6) * (1.0 - 0.25 * abs(i - 2))
            p.sphere(white, loc=(x, rng.uniform(-0.1, 0.1), r * 0.55), scale=(r * 1.2, r * 0.8, r * 0.8), segs=12, rings=8)
            x += r * 1.0
        p.sphere(white, loc=(-0.1, 0, 0.12), scale=(1.15, 0.45, 0.2), segs=12, rings=6)
        p.finish(parent=root)
        return root
    return fn


GRASS = ("grass", "#5fa043", 0.95)
GRASS_D = ("grass_dark", "#4a8738", 0.95)
DIRT = ("dirt", "#6b4a30", 0.95)


def fringe(part, grass_mats, rng, x0, x1, y, z, teeth_w=0.33):
    """Zig-zag grass hanging over the front edge."""
    n = max(2, round((x1 - x0) / teeth_w))
    w = (x1 - x0) / n
    for i in range(n):
        a = x0 + i * w
        d = rng.uniform(0.14, 0.34)
        vs = [part.bm.verts.new((a, y, z)), part.bm.verts.new((a + w * rng.uniform(0.35, 0.65), y - 0.02, z - d)),
              part.bm.verts.new((a + w, y, z))]
        f = part.bm.faces.new(vs)
        f.material_index = part._mi(rng.choice(grass_mats))
        f.smooth = False


def ground(seed, depth=18.0, front=-2.0, back=7.0):
    """2-wide cliff tile. Edges at x=+-1 are undisplaced so tiles butt together."""
    def fn():
        rng = random.Random(seed)
        root = empty("ground")
        p = Part("ground_mesh")
        grass = [mat(*GRASS), mat(*GRASS_D)]
        dirt = mat(*DIRT)
        rocks = [mat("cliff_a", "#7d7770", 0.95), mat("cliff_b", "#6c6761", 0.95), mat("cliff_c", "#8b857c", 0.95)]
        strata = mat("cliff_strata", "#59544f", 0.95)
        # grass cap with a slightly bumpy top behind the walk line
        p.box(grass[0], loc=(0, (front + back) / 2 - 0.1, -0.11), scale=(1.0, (back - front) / 2 + 0.1, 0.11))
        fringe(p, grass, rng, -1.0, 1.0, front - 0.21, -0.2)
        p.box(dirt, loc=(0, (front + back) / 2 - 0.03, -0.42), scale=(1.0, (back - front) / 2 + 0.03, 0.2))
        # rock face
        cols, rows = 4, 14
        top = -0.6
        off = Vector((seed * 9.1, 0, seed * 4.7))
        verts = []
        for j in range(rows + 1):
            z = top - (depth + top) * (j / rows) ** 1.25
            row = []
            for i in range(cols + 1):
                x = -1.0 + 2.0 * i / cols
                edge = 1.0 - abs(x)
                bulge = (0.3 + 0.9 * fbm(Vector((x * 1.1, 0, z * 0.45)) + off, 3)) * min(1.0, edge * 2.2)
                jx = rng.uniform(-0.12, 0.12) if 0 < i < cols else 0.0
                row.append(p.bm.verts.new((x + jx, front - max(0.0, bulge) * 0.75, z)))
            verts.append(row)
        for j in range(rows):
            band = strata if rng.random() < 0.18 else None
            for i in range(cols):
                a, b, c, d = verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]
                for t in (((a, d, c), (a, c, b)) if (i + j) % 2 else ((a, d, b), (d, c, b))):
                    f = p.bm.faces.new(t)
                    f.smooth = False
                    f.material_index = p._mi(band or rng.choice(rocks))
        # shelf from the top of the bulging face back to the wall, so you can't
        # see down behind it (the face is a single-sided sheet)
        lip = [v if abs(v.co.y - front) < 1e-6 else p.bm.verts.new((v.co.x, front, top)) for v in verts[0]]
        for i in range(cols):
            ring = list(dict.fromkeys((verts[0][i], verts[0][i + 1], lip[i + 1], lip[i])))
            if len(ring) >= 3:
                f = p.bm.faces.new(ring)
                f.smooth = False
                f.material_index = p._mi(rocks[1])
        # plain sides (only seen at the lip of a hole)
        for sx in (-1, 1):
            p.box(rocks[1], loc=(sx * 0.995, (front + back) / 2, (top - depth) / 2),
                  scale=(0.005, (back - front) / 2, (depth + top) / 2))
        p.finish(parent=root)
        return root
    return fn


def ledge(width, seed):
    """Floating grass-topped slab, `width` units wide."""
    def fn():
        rng = random.Random(seed)
        root = empty("ledge")
        p = Part("ledge_mesh")
        grass = [mat(*GRASS), mat(*GRASS_D)]
        rocks = [mat("cliff_a", "#7d7770", 0.95), mat("cliff_b", "#6c6761", 0.95), mat("cliff_c", "#8b857c", 0.95)]
        hw = width / 2
        p.box(grass[0], loc=(0, 0, -0.09), scale=(hw, 1.25, 0.09), bevel=0.04)
        fringe(p, grass, rng, -hw + 0.05, hw - 0.05, -1.26, -0.15, teeth_w=0.3)
        rock_chunk(p, rocks, rng, loc=(0, 0, -0.16), scale=(hw * 0.96, 1.15, 0.75), rough=0.22, subdiv=2, cut_top=True)
        rock_chunk(p, rocks, rng, loc=(rng.uniform(-0.3, 0.3) * hw, 0.1, -0.5), scale=(hw * 0.5, 0.7, 0.75),
                   rough=0.25, subdiv=2, cut_top=True)
        p.finish(parent=root)
        return root
    return fn


def berry():
    """A sprig of three huckleberries, each hanging from its own stalk under a
    little green star of a calyx."""
    root = empty("berry")
    p = Part("berry_mesh")
    skin = mat("huckleberry", "#32226f", 0.2, emit=0.1)
    scar = mat("huckleberry_scar", "#150d2c", 0.5)
    green = mat("huckleberry_stem", "#7f9659", 0.7)
    leaf = mat("leaf", "#4f9a3c", 0.7)
    leaf_tip = mat("leaf_light", "#69ad48", 0.7)
    Z = Vector((0, 0, 1))
    fork = Vector((0.0, 0.0, 0.2))
    for i, (r, off, z) in enumerate(((0.15, 0.12, -0.1), (0.13, 0.125, -0.03), (0.112, 0.12, 0.03))):
        a = math.radians(250 + i * 120)
        c = Vector((math.cos(a) * off, math.sin(a) * off, z))
        n = ((fork - c).normalized() + Z * 0.8).normalized()           # the way its stalk leaves it
        m = align(c, n)
        p.sphere(skin, scale=(r, r, r * 0.95), segs=14, rings=9, matrix=m)
        # the scar underneath: a shallow cone poking through the skin, its rim buried
        p.cone(scar, loc=(0, 0, -r * 0.9), r1=r * 0.22, r2=0.0, depth=r * 0.075, rot=(180, 0, 0), segs=6, caps=False, matrix=m)

        def cap(polar, turn, proud):
            pa, ta = math.radians(polar), math.radians(turn)
            return p.bm.verts.new(m @ (Vector((math.sin(pa) * math.cos(ta), math.sin(pa) * math.sin(ta), math.cos(pa))) * (r * proud)))
        # proud enough that a sepal, which is flat from the apex to its point,
        # clears the faceted skin under its middle
        apex = cap(0, 0, 1.05)
        dips = [cap(20, k * 72 - 36, 1.03) for k in range(5)]
        for k in range(5):                                               # five pointed sepals
            f = p.bm.faces.new((apex, dips[k], cap(50, k * 72, 1.09), dips[(k + 1) % 5]))
            f.material_index = p._mi(green)
            f.smooth = False
        top = c + n * (r * 0.98)
        tube(p, green, (top, top + n * 0.05 + (fork - top) * 0.25, fork),
             [(0.021, 0.021), (0.013, 0.013), (0.012, 0.012)], around=5, side=n.orthogonal())
    tip = Vector((0.03, 0.01, 0.36))
    tube(p, green, (fork - Z * 0.01, fork + Vector((0.025, 0.0, 0.08)), tip), [(0.016, 0.016), (0.014, 0.014), (0.012, 0.012)], around=5)
    for a, length in ((20, 0.2), (200, 0.16)):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0.25))
        feather(p, leaf, leaf_tip, tip - Z * 0.03, d, Z, length, length * 0.55, finger=0.35, curl=-0.22, thick=0.012)
    p.finish(parent=root)
    return vertex_colours(root)          # everything but the glowing skin becomes one surface


def beans():
    root = empty("beans")
    p = Part("beans_mesh")
    tin = mat("tin", "#c9ccd2", 0.25, metal=0.9)
    label = mat("bean_label", "#c7402a", 0.6)
    cream = mat("bean_cream", "#f3e3b8", 0.6)
    bean = mat("bean_brown", "#8a4a22", 0.35)
    p.cone(tin, loc=(0, 0, -0.26), r1=0.2, r2=0.2, depth=0.52, segs=20)
    p.cone(label, loc=(0, 0, -0.2), r1=0.205, r2=0.205, depth=0.4, segs=20, caps=False)
    p.cone(cream, loc=(0, 0, -0.09), r1=0.208, r2=0.208, depth=0.18, segs=20, caps=False)
    for z in (-0.26, 0.24):
        p.torus(tin, loc=(0, 0, z), R=0.2, r=0.016, segs=20, tube=6)
    # a fat bean on the label, front and back
    for sy in (-1, 1):
        p.sphere(bean, loc=(0, sy * 0.2, 0.0), scale=(0.1, 0.035, 0.06), rot=(0, 20, 0), segs=12, rings=8)
        p.sphere(cream, loc=(0.01, sy * 0.225, 0.02), scale=(0.035, 0.012, 0.018), rot=(0, 20, 0), segs=8, rings=6)
    p.finish(parent=root)
    return root


def summit():
    """Goal: a cairn with a flag on the summit."""
    rng = random.Random(11)
    root = empty("summit")
    p = Part("cairn")
    rm = rock_mats()
    z = 0.0
    for i, s in enumerate((0.55, 0.45, 0.36, 0.27, 0.19)):
        rock_chunk(p, rm, rng, loc=(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), z + s * 0.4),
                   scale=(s, s * 0.9, s * 0.45), subdiv=1, rough=0.2, rot=(0, 0, rng.uniform(0, 90)))
        z += s * 0.72
    wood = mat("wood", "#7a5a3a", 0.9)
    p.cone(wood, loc=(0, 0.05, 0.3), r1=0.045, r2=0.035, depth=3.4, segs=8)
    p.sphere(mat("gold", "#f5c542", 0.3, metal=0.8), loc=(0, 0.05, 3.74), scale=0.08, segs=10, rings=8)
    p.finish(parent=root)
    f = Part("flag")
    red = mat("flag_red", "#d83a2e", 0.8)
    white = mat("flag_white", "#f6f2e8", 0.8)
    # wavy pennant made of strips so the game can wiggle the whole thing
    n = 10
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        w0, w1 = math.sin(t0 * 7) * 0.07 * t0, math.sin(t1 * 7) * 0.07 * t1
        h0, h1 = 0.38 * (1 - t0 * 0.75), 0.38 * (1 - t1 * 0.75)
        o = Vector((0.04, 0.05, 3.3))
        vs = [f.bm.verts.new(o + Vector(c)) for c in ((t0 * 1.3, w0, -h0), (t1 * 1.3, w1, -h1),
                                                     (t1 * 1.3, w1, h1), (t0 * 1.3, w0, h0))]
        for order in (vs, list(reversed(vs))):
            try:
                face = f.bm.faces.new(order)
            except ValueError:
                face = f.bm.faces.new([f.bm.verts.new(v.co + Vector((0, 0.002, 0))) for v in order])
            face.material_index = f._mi(white if i in (2, 3) else red)
            face.smooth = True
    f.finish(origin=(0.04, 0.05, 3.3), parent=root)
    return root


def signpost():
    """Checkpoint trail marker."""
    root = empty("signpost")
    p = Part("post")
    wood = mat("wood", "#7a5a3a", 0.9)
    wood_d = mat("wood_dark", "#5e432b", 0.9)
    p.cone(wood_d, r1=0.07, r2=0.06, depth=1.5, segs=7, smooth=False)
    p.box(wood, loc=(0.12, -0.05, 1.2), scale=(0.5, 0.03, 0.16), bevel=0.02)
    p.cone(wood, loc=(0.62, -0.05, 1.2), r1=0.2, r2=0.0, depth=0.22, segs=3, rot=(0, 90, 0), scale=(0.8, 0.15, 1), smooth=False)
    p.finish(parent=root)
    m = Part("marker")
    m.box(mat("marker_off", "#9aa0a6", 0.6), loc=(0, -0.09, 1.2), scale=(0.11, 0.012, 0.11), rot=(0, 45, 0))
    m.finish(parent=root)
    return root


def register(asset):
    asset("rock_a", zoom=1.3)(rock(1))
    asset("rock_b", zoom=1.3)(rock(2, squash=1.1))
    asset("pine_a", zoom=1.2)(pine(1, 4.6))
    asset("pine_b", zoom=1.2)(pine(2, 2.9, young=True))
    asset("pine_snow", zoom=1.2)(pine(3, 4.8, snowy=True))
    asset("mountain_a", view=(0.0, -1.0, 0.18), zoom=1.3)(mountain(1, [(0, 0, 1.0, 1.15), (0.55, 0.1, 0.62, 0.7), (-0.6, 0.05, 0.5, 0.65)]))
    asset("mountain_b", view=(0.0, -1.0, 0.18), zoom=1.3)(mountain(2, [(-0.35, 0, 0.9, 0.95), (0.4, 0.05, 0.98, 0.9)], snowline=0.5))
    asset("mountain_c", view=(0.0, -1.0, 0.18), zoom=1.3)(mountain(3, [(0.1, 0, 0.72, 1.2), (-0.65, 0.1, 0.52, 0.6), (0.75, 0, 0.45, 0.55)], snowline=0.46))
    asset("hill", view=(0.0, -1.0, 0.3), zoom=1.3)(hill(4))
    asset("cloud_a", zoom=1.2)(cloud(1))
    asset("cloud_b", zoom=1.2)(cloud(5))
    asset("ground_a", view=(-0.5, -1.0, 0.4), zoom=1.0)(ground(1))
    asset("ground_b", view=(-0.5, -1.0, 0.4), zoom=1.0)(ground(2))
    asset("ground_c", view=(-0.5, -1.0, 0.4), zoom=1.0)(ground(3))
    asset("ledge_2", view=(-0.4, -1.0, 0.4))(ledge(2, 21))
    asset("ledge_3", view=(-0.4, -1.0, 0.4))(ledge(3, 22))
    asset("ledge_4", view=(-0.4, -1.0, 0.4))(ledge(4, 23))
    asset("berry", zoom=1.3)(berry)
    asset("beans", zoom=1.3)(beans)
    asset("summit", view=(-0.3, -1.0, 0.2))(summit)
    asset("signpost", view=(-0.3, -1.0, 0.2), zoom=1.2)(signpost)
