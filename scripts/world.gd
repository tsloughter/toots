extends Node3D
## Builds the Rockies: sky, sun, haze, distant ranges, foothills, and the
## level geometry itself from the tables in level.gd.

const Level := preload("res://scripts/level.gd")

## How long a crumbling slab shakes before it drops, and stays gone.
const CRUMBLE_SHAKE := 0.5
const CRUMBLE_GONE := 3.2

var level: Level
var ledges: Array[PhysicsBody3D] = []    ## one-way platforms, managed by main.gd: ledges, movers and slabs
var kill_y := -20.0
var min_x := -14.0

var _movers: Array[AnimatableBody3D] = []
var _crumbles: Array[StaticBody3D] = []
var _clock := 0.0               ## physics time, which the movers keep
var _ice: StandardMaterial3D

static var _cache := {}         ## loaded models, shared with the map
var _rng := RandomNumberGenerator.new()
var _clouds: Array[Node3D] = []
var _snow: StandardMaterial3D


static func model(model_name: String) -> Node3D:
	if not _cache.has(model_name):
		_cache[model_name] = load("res://models/%s.glb" % model_name)
		# the materials belong to the model, so setting them up on one copy does for all
		var first: Node = _cache[model_name].instantiate()
		_use_paint(first)
		first.free()
	return _cache[model_name].instantiate()


static func _use_paint(node: Node) -> void:
	## Some models carry their colours on their vertices (see vertex_colours in
	## blender/lib.py), which the importer doesn't always switch on.
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var m := node.mesh.surface_get_material(i) as BaseMaterial3D
			if m and m.resource_name.begins_with("paint"):
				m.vertex_color_use_as_albedo = true
	for c in node.get_children():
		_use_paint(c)


func place(model_name: String, pos: Vector3, size := Vector3.ONE, yaw := 0.0, parent: Node = self) -> Node3D:
	var m := model(model_name)
	parent.add_child(m)
	m.position = pos
	m.scale = size
	m.rotation.y = yaw
	return m


func build(p_level: Level) -> void:
	level = p_level
	# every level gets its own scatter of trees and rocks, the same each time
	_rng.seed = 20261109 + hash(level.get_script().resource_path) % 100000
	_snow = StandardMaterial3D.new()
	_snow.albedo_color = Color("f4f8fc")
	_snow.roughness = 0.6
	_ice = StandardMaterial3D.new()
	_ice.albedo_color = Color("bfe3f5")
	_ice.roughness = 0.12
	_ice.metallic = 0.25
	_build_environment()
	var x0 := 1e9
	var x1 := -1e9
	for seg in level.ground:
		x0 = minf(x0, seg[0])
		x1 = maxf(x1, seg[1])
	_build_background(x0, x1)
	_build_ground()
	_build_ledges()
	_build_movers()
	_build_crumbles()
	_build_water()
	_build_wind()
	min_x = x0 + 2.0


func floor_near(x: float) -> float:
	## Lowest ground top within a screen or so of x: used to decide how far
	## Toots can fall before he counts as lost down a hole.
	var lowest := 1e9
	for seg in level.ground:
		if seg[1] > x - 16.0 and seg[0] < x + 16.0:
			lowest = minf(lowest, seg[2])
	return lowest if lowest < 1e8 else kill_y + 13.0


func water_at(x: float) -> float:
	## The surface of the creek at x, or -INF where there is none.
	for w in level.water:
		if x > w[0] and x < w[1]:
			return w[2]
	return -INF


func is_ice(x: float) -> bool:
	for i in level.ice:
		if x >= i[0] and x <= i[1]:
			return true
	return false


func wind_at(at: Vector3) -> Vector2:
	var push := Vector2.ZERO
	for w in level.wind:
		if at.x > w[0] and at.x < w[1] and at.y > w[2] and at.y < w[3]:
			push += Vector2(w[4], w[5])
	return push


func _process(delta: float) -> void:
	for c in _clouds:
		c.position.x += delta * c.get_meta("drift")
		if c.position.x > 900.0:
			c.position.x = -500.0


# ------------------------------------------------------------------ sky
static func sky_environment() -> Environment:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2a69c2")
	sky_mat.sky_horizon_color = Color("c2def4")
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color("c2def4")
	sky_mat.ground_bottom_color = Color("8fb3cf")
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# blue mountain haze: the further the range, the paler it gets
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("b3cee8")
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 720.0
	env.fog_density = 0.9
	env.fog_sky_affect = 0.0
	return env


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.environment = sky_environment()
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -34, 0)
	sun.light_color = Color("fff2da")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	# Everything that takes a shadow is 14 to 26 units from the camera, so one
	# shadow map covers it. Split four ways (the default) the trees were drawn
	# into several of them each frame, and into a coarser one at that.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 36.0
	add_child(sun)


# ------------------------------------------------------------------ backdrop
func _build_background(x0: float, x1: float) -> void:
	var back := Node3D.new()
	back.name = "Backdrop"
	add_child(back)
	var peaks := ["mountain_a", "mountain_b", "mountain_c"]

	# valley floor far below
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 1400)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("2c5038")
	floor_mat.roughness = 1.0
	pm.material = floor_mat
	plane.mesh = pm
	plane.position = Vector3((x0 + x1) * 0.5, -46, -640)
	back.add_child(plane)

	# the great snowy wall on the horizon
	var x := x0 - 620.0
	while x < x1 + 620.0:
		var s := _rng.randf_range(78, 118)
		place(peaks[_rng.randi() % 3], Vector3(x, -46, -470 + _rng.randf_range(-45, 45)),
				Vector3(s * 1.2, s, s), _yaw(), back)
		x += s * _rng.randf_range(1.0, 1.5)
	# a nearer, lower range
	x = x0 - 330.0
	while x < x1 + 330.0:
		var s := _rng.randf_range(38, 58)
		place(peaks[_rng.randi() % 3], Vector3(x, -42, -235 + _rng.randf_range(-30, 30)),
				Vector3(s * 1.3, s * 0.85, s), _yaw(), back)
		x += s * _rng.randf_range(1.2, 1.9)
	# forested foothills
	x = x0 - 160.0
	while x < x1 + 160.0:
		var s := _rng.randf_range(28, 44)
		place("hill", Vector3(x, _rng.randf_range(-36, -26), _rng.randf_range(-125, -75)),
				Vector3(s, s * _rng.randf_range(0.8, 1.2), s), _rng.randf() * TAU, back)
		x += s * _rng.randf_range(0.9, 1.4)
	# clouds
	for i in 16:
		var s := _rng.randf_range(14, 30)
		var c := place("cloud_a" if i % 2 == 0 else "cloud_b",
				Vector3(_rng.randf_range(-500, 900), _rng.randf_range(45, 120), _rng.randf_range(-420, -170)),
				Vector3(s, s * 0.7, s), 0.0, back)
		c.set_meta("drift", _rng.randf_range(1.0, 3.0))
		_clouds.append(c)


func _yaw() -> float:
	return (PI if _rng.randf() < 0.5 else 0.0) + _rng.randf_range(-0.5, 0.5)


# ------------------------------------------------------------------ level
func _build_ground() -> void:
	var tiles := ["ground_a", "ground_b", "ground_c"]
	var lowest := 1e9
	for seg in level.ground:
		var a: float = seg[0]
		var b: float = seg[1]
		var top: float = seg[2]
		lowest = minf(lowest, top)
		var snowy := top >= level.snow_line
		var x := a
		while x < b - 0.01:
			var t := place(tiles[_rng.randi() % 3], Vector3(x + 1.0, top, 0))
			if is_ice(x + 1.0):
				_regrass(t, _ice)
			elif snowy:
				_regrass(t, _snow)
			x += 2.0
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(b - a, 24.0, 4.0)
		shape.shape = box
		body.add_child(shape)
		body.position = Vector3((a + b) * 0.5, top - 12.0, 0)
		add_child(body)
		_decorate(a, b, top, snowy)
	kill_y = lowest - 13.0


func _decorate(a: float, b: float, top: float, snowy: bool) -> void:
	var length := b - a
	for i in int(length / 2.4):
		var kind := "pine_snow" if snowy else ("pine_a" if _rng.randf() < 0.6 else "pine_b")
		var s := _rng.randf_range(0.8, 1.5)
		place(kind, Vector3(_rng.randf_range(a + 0.6, b - 0.6), top - 0.05, _rng.randf_range(-6.4, -2.3)),
				Vector3(s, s * _rng.randf_range(0.9, 1.2), s), _rng.randf() * TAU)
	for i in int(length / 5.0):
		var s := _rng.randf_range(0.5, 1.2)
		place("rock_a" if _rng.randf() < 0.5 else "rock_b",
				Vector3(_rng.randf_range(a + 0.8, b - 0.8), top - 0.08, _rng.randf_range(-5.5, -1.3)),
				Vector3(s, s, s), _rng.randf() * TAU)
	for i in int(length / 8.0):
		var s := _rng.randf_range(0.18, 0.32)
		place("rock_a" if _rng.randf() < 0.5 else "rock_b",
				Vector3(_rng.randf_range(a + 0.8, b - 0.8), top - 0.04, _rng.randf_range(1.3, 1.8)),
				Vector3(s, s, s), _rng.randf() * TAU)


func _build_ledges() -> void:
	for l in level.ledges:
		var w: int = l[2]
		var pos := Vector3(l[0], l[1], 0)
		var node := place("ledge_%d" % w, pos)
		if pos.y >= level.snow_line:
			_regrass(node, _snow)
		var body := StaticBody3D.new()
		_slab_shape(body, w)
		body.position = pos + Vector3(0, -0.25, 0)
		body.set_meta("top", pos.y)
		add_child(body)
		ledges.append(body)


func _slab_shape(body: PhysicsBody3D, width: float) -> CollisionShape3D:
	## The half-unit-thick box every one-way platform stands on. The body sits a
	## quarter of a unit under its top.
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 0.5, 2.5)
	shape.shape = box
	body.add_child(shape)
	return shape


func _regrass(node: Node, with: Material) -> void:
	## Above the snow line the grass turns white, and on ice, blue.
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var m: Material = node.mesh.surface_get_material(i)
			if m and m.resource_name.begins_with("grass"):
				node.set_surface_override_material(i, with)
	for c in node.get_children():
		_regrass(c, with)


# ------------------------------------------------------------------ things that move
func _build_movers() -> void:
	for m in level.movers:
		var w: int = m[3]
		var body := AnimatableBody3D.new()
		# the rest of the world never moves and opts out; these must not, or
		# Toots would be drawn sliding about on top of them
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		_slab_shape(body, w)
		var from := Vector3(m[1], m[2], 0)
		var node := place("%s_%d" % [m[0], w], Vector3(0, 0.25, 0), Vector3.ONE, 0.0, body)
		if m[0] == "ledge" and from.y >= level.snow_line:
			_regrass(node, _snow)
		body.set_meta("from", from)
		body.set_meta("to", from + Vector3(m[4], m[5], 0))
		body.set_meta("secs", float(m[6]))
		body.set_meta("offset", float(m[7]) if m.size() > 7 else 0.0)
		body.set_meta("top", from.y)
		body.position = from + Vector3(0, -0.25, 0)
		add_child(body)
		body.reset_physics_interpolation()
		ledges.append(body)
		_movers.append(body)


func mover_top(body: Node3D, at: float) -> Vector3:
	## Where the top of a mover is `at` seconds into the level: it eases out to
	## the far end of its run and back.
	var secs: float = body.get_meta("secs")
	var t := 0.5 - 0.5 * cos(TAU * (at / secs + float(body.get_meta("offset"))))
	return (body.get_meta("from") as Vector3).lerp(body.get_meta("to"), t)


func mover_now(index: int, ahead := 0.0) -> Vector3:
	## Where the top of the level's index-th mover is, or will be `ahead` seconds from now.
	return mover_top(_movers[index], _clock + ahead)


func _build_crumbles() -> void:
	for c in level.crumbles:
		var w: int = c[2]
		var pos := Vector3(c[0], c[1], 0)
		var body := StaticBody3D.new()
		var shape := _slab_shape(body, w)
		body.position = pos + Vector3(0, -0.25, 0)
		var node := place("slab_%d" % w, Vector3(0, 0.25, 0), Vector3.ONE, 0.0, body)
		var chunks: Array[Node3D] = []
		var rest: Array[Transform3D] = []
		for chunk in node.get_children():
			if chunk is Node3D and String(chunk.name).begins_with("chunk"):
				chunks.append(chunk)
				rest.append(chunk.transform)
		body.set_meta("top", pos.y)
		body.set_meta("width", float(w))
		body.set_meta("shape", shape)
		body.set_meta("model", node)
		body.set_meta("chunks", chunks)
		body.set_meta("rest", rest)
		body.set_meta("state", "idle")
		body.set_meta("t", 0.0)
		add_child(body)
		ledges.append(body)
		_crumbles.append(body)


func update_platforms(delta: float, player: CharacterBody3D) -> void:
	## Called on the physics tick, before Toots moves.
	_clock += delta
	for body in _movers:
		var top := mover_top(body, _clock)
		body.position = top + Vector3(0, -0.25, 0)
		body.set_meta("top", top.y)
	var pp := player.global_position
	for body in _crumbles:
		var state: String = body.get_meta("state")
		var t: float = body.get_meta("t") + delta
		var model: Node3D = body.get_meta("model")
		match state:
			"idle":
				var on: bool = player.is_on_floor() and absf(pp.y - float(body.get_meta("top"))) < 0.12 \
						and absf(pp.x - body.position.x) < float(body.get_meta("width")) * 0.5 + 0.3
				if on:
					state = "shake"
					t = 0.0
					Sfx.play("crumble", -6.0, randf_range(0.9, 1.1))
			"shake":
				model.position = Vector3(randf_range(-1, 1) * 0.05, 0.25 + randf_range(-1, 1) * 0.03, 0)
				if t > CRUMBLE_SHAKE:
					state = "gone"
					t = 0.0
					(body.get_meta("shape") as CollisionShape3D).disabled = true
					model.position = Vector3(0, 0.25, 0)
			"gone":
				var chunks: Array[Node3D] = body.get_meta("chunks")
				if chunks.is_empty():
					model.visible = false
				for i in chunks.size():
					# each piece tumbles off on its own way down
					var spin := 1.0 + i * 0.7
					chunks[i].position.y -= (4.0 + 26.0 * t) * delta
					chunks[i].position.x += (i - (chunks.size() - 1) * 0.5) * 0.9 * delta
					chunks[i].rotation += Vector3(2.0, 0.6, 1.5 * (1.0 if i % 2 == 0 else -1.0)) * spin * delta
				# back again, but never under his feet or over his head as he passes
				var clear := absf(pp.x - body.position.x) > float(body.get_meta("width")) * 0.5 + 0.8 \
						or absf(pp.y - float(body.get_meta("top"))) > 2.5
				if t > CRUMBLE_GONE and clear:
					state = "idle"
					model.visible = true
					var rest: Array[Transform3D] = body.get_meta("rest")
					for i in chunks.size():
						chunks[i].transform = rest[i]
					(body.get_meta("shape") as CollisionShape3D).disabled = false
		body.set_meta("state", state)
		body.set_meta("t", t)


# ------------------------------------------------------------------ water and wind
func _build_water() -> void:
	if level.water.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	for w in level.water:
		# a block of it, not a sheet: the front is the cut face of the creek,
		# the way the banks either side show a cut face of the hill
		var block := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(w[1] - w[0], 20.0, 9.2)
		box.material = mat
		block.mesh = box
		block.position = Vector3((w[0] + w[1]) * 0.5, w[2] - 10.0, -2.5)
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.set_instance_shader_parameter("surface", w[2])
		add_child(block)


func _build_wind() -> void:
	for w in level.wind:
		var push := Vector2(w[4], w[5])
		var size := Vector3(w[1] - w[0], w[3] - w[2], 0.0)
		var p := CPUParticles3D.new()
		var speed := maxf(push.length() * 1.3, 2.0)
		var run := size.y if absf(push.y) > absf(push.x) else size.x
		p.lifetime = clampf(run / speed, 0.5, 3.0)
		p.amount = clampi(int(size.x * size.y * 0.6), 10, 110)
		p.preprocess = p.lifetime
		p.local_coords = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(size.x * 0.5, size.y * 0.5, 1.2)
		p.direction = Vector3(push.x, push.y, 0).normalized()
		p.spread = 4.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = speed * 0.8
		p.initial_velocity_max = speed * 1.2
		var streak := QuadMesh.new()
		# long in the direction it blows
		var rising := absf(push.y) > absf(push.x)
		streak.size = Vector2(0.16, 1.7) if rising else Vector2(2.2, 0.11)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		# warm air is a pale gold, so it shows against the snow; a wind is white
		var tint := Color(1.0, 0.93, 0.62) if rising else Color(1, 1, 1)
		mat.albedo_color = Color(tint, 0.85 if rising else 0.7)
		streak.material = mat
		p.mesh = streak
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		p.color_ramp = ramp
		p.position = Vector3((w[0] + w[1]) * 0.5, (w[2] + w[3]) * 0.5, 0.4)
		add_child(p)
		if rising:
			# a faint shaft of it, so the column can be seen from a distance
			var shaft := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(size.x, size.y)
			var haze := StandardMaterial3D.new()
			haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			haze.albedo_color = Color(tint, 0.16)
			quad.material = haze
			shaft.mesh = quad
			shaft.position = Vector3(p.position.x, p.position.y, -0.6)
			shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shaft)
