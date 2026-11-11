extends RefCounted
## The ground of the trail map: a low-poly model of the range, in the style of
## the Blender mountains but made here, so that the trail and the level circles
## can be laid over it straight from the tables in map.gd. Building it takes a
## moment, so map.gd does it once and keeps it (Game.map_terrain).

const X0 := -58.0
const X1 := 58.0
const Z0 := -46.0
const Z1 := 23.0
const CELL := 0.7
const STEP := 0.3               ## how far apart the points along the trail are
const WATER := 0.12
const SNOW_LINE := 5.4
const TREE_LINE := 2.4

const SNOW := [Color("f4f8fc"), Color("e6eef7")]
const ROCK := [Color("7f8794"), Color("5f6876")]
const FOREST := [Color("2a4d3a"), Color("213f32")]
const MEADOW := [Color("69a94a"), Color("5c9c43")]
const WOODS := [Color("3c7340"), Color("356a3c")]
const SCREE := [Color("9a8f7c"), Color("877d6c")]
const SAND := Color("c9b98a")

var mesh: ArrayMesh
var trail := PackedVector3Array()   ## the whole trail, first circle to last, a point every STEP
var stops := PackedInt32Array()     ## where along `trail` each level's circle is
var summit := Vector3.ZERO          ## the top of the first mountain in the table
var slide := PackedVector3Array()   ## the bolter's chute: from the summit down past the last circle
var trees: Array[Transform3D] = []

var _nx := 0                        ## cells across, and deep
var _nz := 0
var _xz := PackedVector2Array()     ## where each grid point is drawn (most are nudged off the grid a bit)
var _h := PackedFloat32Array()
var _peak := PackedFloat32Array()   ## how much of each point's height is mountain
var _road := PackedFloat32Array()   ## how firmly each point was levelled for the trail, 0 to 1
var _scar := PackedFloat32Array()   ## and for the slide
var _peaks: Array
var _lake: Vector3
var _rng := RandomNumberGenerator.new()
var _ridge := FastNoiseLite.new()
var _fbm := FastNoiseLite.new()
var _roll := FastNoiseLite.new()


func build(levels: Array, peaks: Array, lake: Vector3) -> void:
	_peaks = peaks
	_lake = lake
	_rng.seed = 1910
	_ridge.noise_type = FastNoiseLite.TYPE_PERLIN
	_ridge.fractal_type = FastNoiseLite.FRACTAL_NONE
	_ridge.frequency = 0.5
	_ridge.seed = 3
	_fbm.noise_type = FastNoiseLite.TYPE_PERLIN
	_fbm.fractal_octaves = 4
	_fbm.frequency = 0.3
	_fbm.seed = 7
	_roll.noise_type = FastNoiseLite.TYPE_PERLIN
	_roll.fractal_type = FastNoiseLite.FRACTAL_NONE
	_roll.frequency = 0.07
	_roll.seed = 11

	_nx = int((X1 - X0) / CELL)
	_nz = int((Z1 - Z0) / CELL)
	var count := (_nx + 1) * (_nz + 1)
	_xz.resize(count)
	_h.resize(count)
	_peak.resize(count)
	_road.resize(count)
	_scar.resize(count)
	for j in _nz + 1:
		for i in _nx + 1:
			var p := Vector2(X0 + i * CELL, Z0 + j * CELL)
			var hv := _raw(p.x, p.y)
			var at := j * (_nx + 1) + i
			_xz[at] = p
			_h[at] = hv.x
			_peak[at] = hv.y

	# the top of the big mountain, wherever the noise put it
	var big: Array = peaks[0]
	var top := -1.0
	for at in count:
		if _h[at] > top and _xz[at].distance_to(Vector2(big[0], big[1])) < 4.0:
			top = _h[at]
			summit = Vector3(_xz[at].x, 0, _xz[at].y)

	var path := _lay_trail(levels)

	# The slide first, so the trail gets the last word where they cross. Each is
	# levelled to its own smoothed height, which leaves a bench across a slope.
	var down := (path[-1] - Vector2(summit.x, summit.z)).normalized()
	var chute := PackedVector2Array()
	var foot := Vector2(summit.x, summit.z)
	while chute.size() < 60 and (chute.size() < 8 or _raw(foot.x, foot.y).y > 1.2):
		chute.append(foot)
		foot += down * STEP
	var lie := _heights_along(chute)
	var even := _smoothed(lie.duplicate(), 12)
	for i in chute.size():
		# run out into the ground as it is at the bottom, rather than end in a step
		even[i] = lerpf(lie[i], even[i], clampf((chute.size() - 1 - i) / 12.0, 0.0, 1.0))
	_carve(chute, even, 1.2, 2.2, _scar)
	var level_at := _smoothed(_heights_along(path), 7)
	_carve(path, level_at, 1.3, 2.8, _road)
	var stop_at := PackedVector2Array()
	var stop_h := PackedFloat32Array()
	for s in stops:
		stop_at.append(path[s])
		stop_h.append(level_at[s])
	_carve(stop_at, stop_h, 1.8, 3.3, _road)

	for q in path:
		trail.append(Vector3(q.x, height_at(q.x, q.y), q.y))
	for q in chute:
		slide.append(Vector3(q.x, height_at(q.x, q.y), q.y))
	summit.y = height_at(summit.x, summit.z)
	# Nudge the grid points about so the ground doesn't look like graph paper,
	# but not near the trail or the slide: there height_at() has to give
	# exactly the surface that is drawn, for things to lie on.
	for j in range(1, _nz):
		for i in range(1, _nx):
			var at := j * (_nx + 1) + i
			if _road[at] == 0.0 and _scar[at] == 0.0:
				_xz[at] += Vector2(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.2, 0.2)) * CELL
	_build_mesh()
	_plant_trees()


func height_at(x: float, z: float) -> float:
	var fx := clampf((x - X0) / CELL, 0.0, _nx - 0.001)
	var fz := clampf((z - Z0) / CELL, 0.0, _nz - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	# the same two triangles _build_mesh() makes of this cell
	var a := _h[j * (_nx + 1) + i]
	var b := _h[j * (_nx + 1) + i + 1]
	var d := _h[(j + 1) * (_nx + 1) + i]
	var c := _h[(j + 1) * (_nx + 1) + i + 1]
	if (i + j) % 2:
		return a + (b - a) * u + (c - b) * v if u >= v else a + (c - d) * u + (d - a) * v
	return a + (b - a) * u + (d - a) * v if u + v <= 1.0 else c + (d - c) * (1.0 - u) + (b - c) * (1.0 - v)


func _nearest(x: float, z: float) -> int:
	var i := clampi(roundi((x - X0) / CELL), 0, _nx)
	var j := clampi(roundi((z - Z0) / CELL), 0, _nz)
	return j * (_nx + 1) + i


func _raw(x: float, z: float) -> Vector2:
	## (height, how much of it is mountain) before any levelling.
	var v := 0.0
	for pk in _peaks:
		var dx: float = x - pk[0]
		var r: float = pk[3]
		if absf(dx) >= r:
			continue
		var d := Vector2(dx, (z - pk[1]) * 1.15).length() / r
		if d < 1.0:
			v = maxf(v, pk[2] * pow(1.0 - d, 1.15))
	if v > 0.0:
		v *= 0.74 + 0.4 * (1.0 - absf(_ridge.get_noise_2d(x, z))) + 0.5 * _fbm.get_noise_2d(x, z)
	var ground := 0.5 + 0.3 * _roll.get_noise_2d(x, z)
	var shore := Vector2(x - _lake.x, z - _lake.y).length()
	ground -= 1.3 * (1.0 - smoothstep(_lake.z * 0.55, _lake.z * 1.25, shore))
	# sink to nothing at the edges, where the flat far country takes over
	var edge := minf(minf(x - X0, X1 - x), minf(z - Z0, Z1 - z))
	return Vector2((ground + v) * smoothstep(0.0, 6.0, edge), v)


func _lay_trail(levels: Array) -> PackedVector2Array:
	## A smooth curve through every circle and bend, as points STEP apart.
	var ctrl := PackedVector2Array()
	for l in levels:
		for v in l.via:
			ctrl.append(v)
		ctrl.append(l.pos)
	var dense := PackedVector2Array()
	for s in ctrl.size() - 1:
		var p1 := ctrl[s]
		var p2 := ctrl[s + 1]
		var n := maxi(4, int(p1.distance_to(p2) / 0.08))
		for q in n:
			dense.append(p1.cubic_interpolate(p2, ctrl[maxi(s - 1, 0)], ctrl[mini(s + 2, ctrl.size() - 1)],
					float(q) / n))
	dense.append(ctrl[-1])
	var path := PackedVector2Array([dense[0]])
	var want := STEP
	var gone := 0.0
	for i in range(1, dense.size()):
		var seg := dense[i - 1].distance_to(dense[i])
		while gone + seg >= want:
			path.append(dense[i - 1].lerp(dense[i], (want - gone) / seg))
			want += STEP
		gone += seg
	for l in levels:
		var best := 0
		for i in path.size():
			if path[i].distance_squared_to(l.pos) < path[best].distance_squared_to(l.pos):
				best = i
		stops.append(best)
	return path


func _heights_along(points: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in points:
		out.append(height_at(p.x, p.y))
	return out


func _smoothed(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var out := values
	for _pass in 2:
		var src := out.duplicate()
		for i in src.size():
			var total := 0.0
			var n := 0
			for k in range(maxi(i - reach, 0), mini(i + reach, src.size() - 1) + 1):
				total += src[k]
				n += 1
			out[i] = total / n
	return out


func _carve(points: PackedVector2Array, targets: PackedFloat32Array, inner: float, outer: float,
		mark: PackedFloat32Array) -> void:
	## Level the ground to targets[k] within `inner` of points[k], easing back to
	## what was there by `outer`. Where two points reach, the nearer one wins.
	var weight := PackedFloat32Array()
	var target := PackedFloat32Array()
	weight.resize(_h.size())
	target.resize(_h.size())
	for k in points.size():
		var p := points[k]
		var i0 := maxi(int((p.x - outer - X0) / CELL), 0)
		var i1 := mini(int((p.x + outer - X0) / CELL) + 1, _nx)
		var j0 := maxi(int((p.y - outer - Z0) / CELL), 0)
		var j1 := mini(int((p.y + outer - Z0) / CELL) + 1, _nz)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var at := j * (_nx + 1) + i
				var w := 1.0 - smoothstep(inner, outer, _xz[at].distance_to(p))
				if w > weight[at]:
					weight[at] = w
					target[at] = targets[k]
	for at in _h.size():
		if weight[at] > 0.0:
			_h[at] = lerpf(_h[at], target[at], weight[at])
			mark[at] = maxf(mark[at], weight[at])


func _build_mesh() -> void:
	# Flat-shaded: every triangle gets its own three corners, normal and colour.
	var count := _nx * _nz * 6
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	verts.resize(count)
	normals.resize(count)
	colours.resize(count)
	var k := 0
	var corner := PackedInt32Array([0, 0, 0, 0, 0, 0])
	for j in _nz:
		for i in _nx:
			var a := j * (_nx + 1) + i
			var b := a + 1
			var d := a + _nx + 1
			var c := d + 1
			if (i + j) % 2:
				corner[0] = a; corner[1] = b; corner[2] = c; corner[3] = a; corner[4] = c; corner[5] = d
			else:
				corner[0] = a; corner[1] = b; corner[2] = d; corner[3] = b; corner[4] = c; corner[5] = d
			for t in 2:
				var i0 := corner[t * 3]
				var i1 := corner[t * 3 + 1]
				var i2 := corner[t * 3 + 2]
				var p0 := Vector3(_xz[i0].x, _h[i0], _xz[i0].y)
				var p1 := Vector3(_xz[i1].x, _h[i1], _xz[i1].y)
				var p2 := Vector3(_xz[i2].x, _h[i2], _xz[i2].y)
				var n := (p2 - p0).cross(p1 - p0).normalized()
				var col := _colour((p0 + p1 + p2) / 3.0, n, (_peak[i0] + _peak[i1] + _peak[i2]) / 3.0,
						(_scar[i0] + _scar[i1] + _scar[i2]) / 3.0)
				verts[k] = p0
				verts[k + 1] = p1
				verts[k + 2] = p2
				for q in 3:
					normals[k + q] = n
					colours[k + q] = col
				k += 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.95
	mesh.surface_set_material(0, paint)


func _colour(at: Vector3, normal: Vector3, peak: float, scar: float) -> Color:
	var pick := _rng.randi() % 2
	if scar > 0.45 and peak > 0.4:
		return SCREE[pick]
	if at.y < WATER + 0.1 and Vector2(at.x - _lake.x, at.z - _lake.y).length() < _lake.z * 1.6:
		return SAND
	var wobble := 0.9 * _fbm.get_noise_2d(at.x * 1.6 + 40.0, at.z * 1.6)
	if peak < 0.35:
		# open meadow, darker where the woods are; all woods out towards the edges
		var edge := minf(minf(at.x - X0, X1 - at.x), minf(at.z - Z0, Z1 - at.z))
		return WOODS[pick] if _wooded(at.x, at.z) or edge < 8.0 else MEADOW[pick]
	if at.y > SNOW_LINE + wobble and normal.y > 0.45:
		return SNOW[pick]
	if at.y < TREE_LINE + wobble:
		return FOREST[pick]
	return ROCK[pick]


func _wooded(x: float, z: float) -> bool:
	return _roll.get_noise_2d(x * 1.9 + 100.0, z * 1.9) > 0.12


func _plant_trees() -> void:
	for n in 3400:
		var x := _rng.randf_range(X0 + 2.0, X1 - 2.0)
		var z := _rng.randf_range(Z0 + 2.0, Z1 - 2.0)
		var size := _rng.randf_range(0.8, 1.35)
		var tall := _rng.randf_range(0.9, 1.3)
		var yaw := _rng.randf() * TAU
		var luck := _rng.randf()
		var at := _nearest(x, z)
		if _road[at] > 0.25 or _scar[at] > 0.25:
			continue
		var y := height_at(x, z)
		if y < WATER + 0.25:
			continue
		var chance := 0.8 if _wooded(x, z) else 0.07
		if _peak[at] > 0.35:
			chance = 0.85 if y < TREE_LINE + 0.3 else 0.0
		if luck > chance or absf(height_at(x + 0.5, z) - y) > 0.7 or absf(height_at(x, z + 0.5) - y) > 0.7:
			continue
		trees.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size * tall, size)),
				Vector3(x, y - 0.06, z)))
