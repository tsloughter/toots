extends Node3D
## The trail map, where the game starts and where every level ends up: a model
## of the range with a circle for each level and the trail that joins them.
## Toots stands on a circle and ENTER plays that level. The trail ends high on
## the biggest mountain, under the Slide-Rock Bolter.

const World := preload("res://scripts/world.gd")
const Terrain := preload("res://scripts/map_terrain.gd")
const PlayerScript := preload("res://scripts/player.gd")
const Autoplay := preload("res://scripts/autoplay.gd")

## The levels, in trail order. pos is (x, z) on the map: x runs right and z
## towards the camera. via are bends in the trail on the way from the circle
## before; two close together make a hairpin. Every level is the same scene,
## laid out from the file scripts/level.gd lists for its place in the order. A
## level with no scene isn't built yet: its circle is on the map, but the trail
## to it stays closed whatever Toots has cleared.
const LEVELS := [
	{"name": "Huckleberry Meadow", "pos": Vector2(-21, 10), "via": [], "scene": "res://scenes/main.tscn"},
	{"name": "Beaver Creek", "pos": Vector2(-19, -4), "via": [Vector2(-17, 4)], "scene": "res://scenes/main.tscn"},
	{"name": "Bighorn Ledges", "pos": Vector2(-4, 1), "via": [Vector2(-11, -7)], "scene": "res://scenes/main.tscn"},
	{"name": "Porcupine Flats", "pos": Vector2(10, 7), "via": [Vector2(2, 7)], "scene": "res://scenes/main.tscn"},
	{"name": "Eagle Pass", "pos": Vector2(15, -5), "via": [Vector2(17, 4)], "scene": "res://scenes/main.tscn"},
	{"name": "The Bolter's Slide", "pos": Vector2(0.5, -15.5),
			"via": [Vector2(13, -9.5), Vector2(2.5, -10.8), Vector2(2.6, -12.6), Vector2(10.5, -14.0),
			Vector2(10.5, -16.0)], "scene": "res://scenes/main.tscn"},
]

## Mountains: [x, z, height, radius]. The first is the bolter's, and the last
## circle should sit on the side of it that faces the camera. Keep the others
## clear of the trail, or it will cut a road through them.
const PEAKS := [
	[4, -21, 19, 17],
	[-29, 0, 5, 6.5], [-10, 10, 3.2, 4.5], [2, -2, 2.2, 3.4], [3, 18, 2.8, 4.5],
	[-17, -16, 6, 7], [-28, -12, 7, 8], [-24, -27, 8, 9], [-38, -22, 8.5, 10],
	[-40, -5, 7, 8], [-41, 9, 5, 7], [-33, 17, 4, 6], [-10, -36, 6, 8], [20, -38, 6, 8],
	[27, -3, 6, 7.5], [33, -18, 7.5, 9], [42, -8, 7, 8], [40, -30, 8, 10], [35, 9, 4.5, 6],
	[44, 14, 5, 7], [-50, -34, 8, 10], [50, -38, 8, 9],
]
const LAKE := Vector3(21, 12, 5)        ## x, z, radius

const CAM_POS := Vector3(0, 37, 48)
const CAM_LOOK := Vector3(0, 4, -8)
const CAM_FOV := 42.0
const CAM_ASPECT := 1.6                 ## a narrower window widens the view rather than lose the sides
const WALK_SPEED := 9.0
const TOOTS_SCALE := 2.0
const BOLTER_SCALE := 1.15
const TRAIL_HALF_WIDTH := 0.36

var state := "idle"                     # idle | walk | balk | leave
var terrain: Terrain
var camera: Camera3D

var _time := 0.0
var _at := 0.0                          ## where Toots is: an index into terrain.trail, with a fraction
var _goal := 0.0
var _walk_to := 0
var _heading := 1.0
var _walk_phase := 0.0
var _cheer := 0.0
var _hint_time := 0.0
var _toots: Node3D
var _tilt: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _discs: Array[Node3D] = []
var _flags: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _bolter: Node3D
var _bolter_rest: Transform3D
var _bolter_head: Node3D
var _name: Label
var _prompt: Label
var _best: Label
var _hint: Label
var _fade: ColorRect
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		if Autoplay.skips_map():
			set_process(false)
			Game.go(LEVELS[Game.level].scene)
			return
		add_child(Autoplay.new())
	# everything here is still or moved per frame in _process()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.seed = 20261111
	var first_visit := Game.map_terrain == null
	if first_visit:
		var made := Terrain.new()
		made.build(LEVELS, PEAKS, LAKE)
		Game.map_terrain = made
	terrain = Game.map_terrain as Terrain
	Game.level = clampi(Game.level, 0, LEVELS.size() - 1)

	_build_sky()
	_build_land()
	_build_trees()
	_build_trail()
	_build_stops()
	_build_bolter()
	_build_toots()
	camera = Camera3D.new()
	camera.near = 1.0
	camera.far = 3000.0
	add_child(camera)
	camera.look_at_from_position(CAM_POS, CAM_LOOK)
	camera.make_current()
	get_window().size_changed.connect(_fit_camera)
	_fit_camera()
	_build_ui()

	_at = terrain.stops[Game.level]
	_goal = _at
	_toots.position = _trail_point(_at)
	_show_level()
	if first_visit and not Game.cleared.is_empty():
		_hint.text = "Progress loaded    ·    %d of %d summits reached" % [Game.cleared.size(), LEVELS.size()]
		_hint_time = 2.6
	if Game.fresh_win:
		Game.fresh_win = false
		_cheer = 1.8
	Sfx.start_music()


# ------------------------------------------------------------------ scenery
func _build_sky() -> void:
	var env := World.sky_environment()
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 340.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -34, 0)
	sun.light_color = Color("fff2da")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)


func _build_land() -> void:
	var land := MeshInstance3D.new()
	land.mesh = terrain.mesh
	add_child(land)

	var lake := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = LAKE.z * 1.3
	disc.bottom_radius = disc.top_radius
	disc.height = 0.02
	disc.radial_segments = 32
	disc.material = _flat(Color("3a7fc4"), 0.3)
	lake.mesh = disc
	lake.position = Vector3(LAKE.x, Terrain.WATER, LAKE.y)
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)

	# the flat far country the model sinks into at its edges
	var far := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 2400)
	plane.material = _flat(Terrain.WOODS[0], 0.95)
	far.mesh = plane
	far.position = Vector3(0, -0.03, -400)
	add_child(far)

	# more of the Rockies beyond it, row behind row into the haze
	var peaks := ["mountain_a", "mountain_b", "mountain_c"]
	for row in [[-60.0, 115.0, 9.0, 14.0], [-98.0, 175.0, 15.0, 23.0], [-155.0, 270.0, 24.0, 36.0]]:
		var x: float = -row[1]
		while x < row[1]:
			var s := _rng.randf_range(row[2], row[3])
			_place(peaks[_rng.randi() % 3], Vector3(x, -0.2, row[0] + _rng.randf_range(-10, 4)),
					Vector3(s * 1.2, s, s), _rng.randf_range(-0.5, 0.5) + (PI if _rng.randf() < 0.5 else 0.0))
			x += s * _rng.randf_range(1.3, 1.9)
	for side in [-1.0, 1.0]:
		for i in 4:
			var s := _rng.randf_range(8.0, 12.0)
			_place(peaks[_rng.randi() % 3], Vector3(side * _rng.randf_range(68, 92), -0.2, -38.0 + i * 15.0),
					Vector3(s * 1.2, s, s), _rng.randf() * TAU)
	for i in 6:
		var s := _rng.randf_range(4.0, 7.0)
		var c := _place("cloud_a" if i % 2 == 0 else "cloud_b",
				Vector3(_rng.randf_range(-90, 90), _rng.randf_range(15, 21), _rng.randf_range(-62, -34)),
				Vector3(s, s * 0.7, s))
		c.set_meta("drift", _rng.randf_range(0.5, 1.2))
		for part in c.find_children("*", "GeometryInstance3D", true, false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_clouds.append(c)


func _place(model_name: String, pos: Vector3, size := Vector3.ONE, yaw := 0.0) -> Node3D:
	var m := World.model(model_name)
	add_child(m)
	m.position = pos
	m.scale = size
	m.rotation.y = yaw
	return m


func _flat(colour: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	return m


func _paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	return m


func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, out: Vector3, colour: Color) -> void:
	## One flat triangle, wound so that it faces `out`.
	var n := (p2 - p0).cross(p1 - p0).normalized()
	if n.dot(out) < 0.0:
		var swap := p1
		p1 = p2
		p2 = swap
		n = -n
	for p in [p0, p1, p2]:
		st.set_color(colour)
		st.set_normal(n)
		st.add_vertex(p)


func _build_trees() -> void:
	# One little pine, drawn several hundred times over. The real pine models
	# are far too fine for something this small on screen.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in [[0.0, 0.1, 0.35, Color("5b4030")], [0.2, 0.46, 0.62, Color("2f6b3c")],
			[0.56, 0.34, 0.56, Color("357542")], [0.9, 0.22, 0.46, Color("3d8049")]]:
		var sides := 6
		var top := Vector3(0, tier[0] + tier[2], 0)
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var p1 := Vector3(cos(a) * tier[1], tier[0], sin(a) * tier[1])
			var p2 := Vector3(cos(b) * tier[1], tier[0], sin(b) * tier[1])
			_tri(st, top, p1, p2, p1 + p2 + Vector3(0, 0.2, 0), tier[3])
	var pine := st.commit()
	pine.surface_set_material(0, _paint())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pine
	mm.instance_count = terrain.trees.size()
	for i in terrain.trees.size():
		mm.set_instance_transform(i, terrain.trees[i])
		var shade := _rng.randf_range(0.78, 1.12)
		mm.set_instance_color(i, Color(shade, shade, shade * _rng.randf_range(0.9, 1.0)))
	var forest := MultiMeshInstance3D.new()
	forest.multimesh = mm
	add_child(forest)


func _build_trail() -> void:
	# solid as far as Toots may walk, dashed beyond
	var open_to := 0
	for i in LEVELS.size():
		if _is_open(i):
			open_to = terrain.stops[i]
	_ribbon(0, open_to, false)
	_ribbon(open_to, terrain.trail.size() - 1, true)


func _ribbon(from: int, to: int, dashed: bool) -> void:
	if to <= from:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# pale on a dark edge, so it shows against meadow and snow alike
	var colour := Color("f6ecd0") if dashed else Color("efd596")
	for i in range(from, to):
		if dashed and (i - from) % 6 < 3:
			continue
		for layer in [[TRAIL_HALF_WIDTH + 0.13, 0.08, Color("4a3524")], [TRAIL_HALF_WIDTH, 0.13, colour]]:
			var a := _trail_edges(i, layer[0], layer[1])
			var b := _trail_edges(i + 1, layer[0], layer[1])
			_tri(st, a[0], a[1], b[1], Vector3.UP, layer[2])
			_tri(st, a[0], b[1], b[0], Vector3.UP, layer[2])
	var strip := MeshInstance3D.new()
	strip.mesh = st.commit()
	strip.mesh.surface_set_material(0, _paint())
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


func _trail_edges(i: int, half_width: float, lift: float) -> Array[Vector3]:
	## The left and right edge of the trail at point i, lying on the ground.
	var trail := terrain.trail
	var along := trail[mini(i + 1, trail.size() - 1)] - trail[maxi(i - 1, 0)]
	var side := Vector3(-along.z, 0, along.x).normalized() * half_width
	var out: Array[Vector3] = []
	for p in [trail[i] - side, trail[i] + side]:
		out.append(Vector3(p.x, terrain.height_at(p.x, p.z) + lift, p.z))
	return out


func _build_stops() -> void:
	for i in LEVELS.size():
		var open := _is_open(i)
		var done := Game.is_cleared(i)
		var stop := Node3D.new()
		stop.position = terrain.trail[terrain.stops[i]] + Vector3(0, 0.04, 0)
		add_child(stop)
		stop.add_child(_disc(1.5, 0.12, Color("fff6d8") if open else Color("b9bec6")))
		var colour := Color("8b9099")
		if done:
			colour = Color("ffc928")
		elif open:
			colour = Color("e8413c")
		var middle := _disc(1.12, 0.22, colour)
		stop.add_child(middle)
		_discs.append(middle)
		if done:
			var cairn := World.model("summit")
			stop.add_child(cairn)
			cairn.position = Vector3(1.3, 0, -1.1)
			cairn.scale = Vector3.ONE * 0.75
			_flags.append(cairn.find_child("flag", true, false))


func _disc(radius: float, height: float, colour: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 28
	c.material = _flat(colour, 0.7)
	m.mesh = c
	m.position.y = height * 0.5
	return m


func _build_bolter() -> void:
	# Tail hooked over the summit, the rest of it lying down the slide.
	_bolter = World.model("bolter")
	add_child(_bolter)
	_bolter_head = _bolter.find_child("head", true, false)
	var s := BOLTER_SCALE
	var down := (_along(terrain.slide, 5.6 * s) - _along(terrain.slide, 0.6 * s)).normalized()
	var up := (Vector3.UP - down * down.y).normalized()
	var lie := Basis(up.cross(down), up, down).scaled(Vector3.ONE * s)
	# in the model the tail hooks are 3.6 behind the middle and the snout 2.6 ahead
	var at := _along(terrain.slide, 0.2) + down * (3.6 * s)
	# rest it on the highest ground under it, so no part of its belly is buried
	var lift := 0.0
	for i in 13:
		var under := at + down * (lerpf(-3.2, 2.6, i / 12.0) * s)
		lift = maxf(lift, terrain.height_at(under.x, under.z) - under.y)
	_bolter_rest = Transform3D(lie, at + Vector3.UP * (lift + 0.05))
	_bolter.transform = _bolter_rest


func _along(points: PackedVector3Array, distance: float) -> Vector3:
	## The point `distance` along a line of points, measured over the ground.
	for i in range(1, points.size()):
		var seg := points[i - 1].distance_to(points[i])
		if distance <= seg:
			return points[i - 1].lerp(points[i], distance / seg)
		distance -= seg
	return points[-1]


func _build_toots() -> void:
	_toots = Node3D.new()
	add_child(_toots)
	_tilt = Node3D.new()
	_toots.add_child(_tilt)
	var model := World.model("hero")
	model.scale = Vector3.ONE * TOOTS_SCALE
	_tilt.add_child(model)
	PlayerScript.add_fur_rim(model)
	_arm_l = model.find_child("arm_L", true, false)
	_arm_r = model.find_child("arm_R", true, false)
	_leg_l = model.find_child("leg_L", true, false)
	_leg_r = model.find_child("leg_R", true, false)
	_toots.rotation.y = 0.3


func _fit_camera() -> void:
	var size := Vector2(get_window().size)
	var narrow := maxf(1.0, CAM_ASPECT / (size.x / maxf(size.y, 1.0)))
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(CAM_FOV * 0.5)) * narrow))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Game.label(layer, 104, Color("fff6d8"), 22)
	title.text = "TOOTS"
	_pin_top_left(title, Vector2(46, 14))
	var subtitle := Game.label(layer, 30, Color.WHITE, 9)
	subtitle.text = "Monster of the Rockies"
	_pin_top_left(subtitle, Vector2(52, 140))

	_hint = _bottom_label(layer, 27, Color.WHITE, 9, -196, -158)
	_hint.modulate.a = 0.0
	_name = _bottom_label(layer, 42, Color("fff6d8"), 12, -128, -74)
	_prompt = _bottom_label(layer, 28, Color.WHITE, 9, -74, -36)
	_best = _bottom_label(layer, 22, Color("ffe9a8"), 8, -158, -128)

	_fade = ColorRect.new()
	_fade.color = Color(0.03, 0.06, 0.12, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.45)


func _pin_top_left(l: Label, at: Vector2) -> void:
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.position = at


func _bottom_label(parent: Node, size: int, colour: Color, outline: int, top: float, bottom: float) -> Label:
	var l := Game.label(parent, size, colour, outline)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = top
	l.offset_bottom = bottom
	return l


func _show_level() -> void:
	var l: Dictionary = LEVELS[Game.level]
	_name.text = "%d  ·  %s" % [Game.level + 1, l.name]
	_prompt.text = "Press ENTER to play"
	_best.text = ""
	if Game.is_cleared(Game.level):
		var best: Dictionary = Game.cleared[Game.level]
		_best.text = "Cleared!    Huckleberries %d / %d    Time %d:%02d" % [best.berries, best.total,
				best.secs / 60, best.secs % 60]


# ------------------------------------------------------------------ the trail
func _is_open(index: int) -> bool:
	## Toots may stand on the first circle, and on any other once the one
	## before it is cleared - provided there is a level there to play.
	if index == 0:
		return true
	return LEVELS[index].scene != "" and Game.is_cleared(index - 1) and _is_open(index - 1)


func _trail_point(at: float) -> Vector3:
	var trail := terrain.trail
	var i := clampi(int(at), 0, trail.size() - 2)
	return trail[i].lerp(trail[i + 1], clampf(at - i, 0.0, 1.0))


func try_move(dir: Vector2) -> void:
	## dir is on the map: (1, 0) is right, (0, -1) is up the screen.
	var here := terrain.stops[Game.level]
	var pick := -1
	var best := 0.35
	for step in [-1, 1]:
		var next: int = Game.level + step
		if next < 0 or next >= LEVELS.size():
			continue
		# go by which way the trail sets off, not where it ends up
		var ahead := terrain.trail[clampi(here + step * 12, 0, terrain.trail.size() - 1)] - terrain.trail[here]
		var match_ := Vector2(ahead.x, ahead.z).normalized().dot(dir)
		if match_ > best:
			best = match_
			pick = next
	if pick < 0:
		return
	if _is_open(pick):
		state = "walk"
		_walk_to = pick
		_goal = terrain.stops[pick]
	else:
		# a few steps along it, then back
		state = "balk"
		_goal = here + signf(pick - Game.level) * 7.0
		_hint.text = "The trail to %s isn't open yet." % LEVELS[pick].name
		_hint_time = 2.6
		Sfx.play("toot", -4.0, 0.8)


func _enter() -> void:
	var scene: String = LEVELS[Game.level].scene
	if scene == "":
		return
	state = "leave"
	_cheer = 0.6
	Sfx.play("checkpoint", -5.0)
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.4).set_delay(0.15)
	tween.tween_callback(Game.go.bind(scene))


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	_time += delta
	if Input.is_action_just_pressed("music"):
		Sfx.toggle_music()
	match state:
		"idle":
			if _time > 0.4:
				_read_input()
		"walk", "balk":
			_walk(delta)
	_pose_toots(delta)

	var beat := 1.0 + 0.05 * sin(_time * 4.0)
	for i in _discs.size():
		var on := i == Game.level and state != "walk"
		_discs[i].scale = Vector3(beat, 1.0, beat) if on else Vector3.ONE
	for f in _flags:
		if f:
			f.rotation.y = sin(_time * 3.0) * 0.25
	for c in _clouds:
		c.position.x += delta * c.get_meta("drift")
		if c.position.x > 100.0:
			c.position.x = -100.0

	# The bolter waits with its mouth open, swaying a little on its hooks, and
	# every so often snaps it shut.
	var gape := 0.66 + 0.1 * sin(_time * 1.7)
	var cycle := fmod(_time, 6.0)
	if cycle > 5.3:
		gape *= absf(cos((cycle - 5.3) / 0.7 * PI))
	if _bolter_head:
		_bolter_head.rotation.x = -gape
	var tail := Vector3(0, 0, -3.6)
	_bolter.transform = _bolter_rest * Transform3D(Basis.IDENTITY, tail) \
			* Transform3D(Basis(Vector3.UP, sin(_time * 0.9) * 0.05), -tail)

	_prompt.modulate.a = (0.92 + 0.08 * sin(_time * 4.0)) if state == "idle" else 0.4
	_hint_time -= delta
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if _hint_time > 0.0 else 0.0, delta * 3.0)


func _read_input() -> void:
	if Input.is_action_just_pressed("confirm"):
		_enter()
	elif Input.is_action_just_pressed("move_right"):
		try_move(Vector2.RIGHT)
	elif Input.is_action_just_pressed("move_left"):
		try_move(Vector2.LEFT)
	elif Input.is_action_just_pressed("map_up"):
		try_move(Vector2.UP)
	elif Input.is_action_just_pressed("map_down"):
		try_move(Vector2.DOWN)


func _walk(delta: float) -> void:
	var before := _at
	_at = move_toward(_at, _goal, WALK_SPEED / Terrain.STEP * delta)
	if _at != before:
		_heading = signf(_at - before)
	if not is_equal_approx(_at, _goal):
		return
	var home := float(terrain.stops[Game.level])
	if state == "balk" and not is_equal_approx(_goal, home):
		_goal = home
		return
	if state == "walk":
		Game.level = _walk_to
		_show_level()
		Sfx.play("land", -6.0)
	state = "idle"


func _pose_toots(delta: float) -> void:
	_toots.position = _trail_point(_at)
	var moving := state == "walk" or state == "balk"
	var yaw := 0.3
	var swing := 0.0
	var raise := 0.0
	var bob := sin(_time * 2.4) * 0.02
	if moving:
		var i := clampi(int(_at), 1, terrain.trail.size() - 2)
		var along := (terrain.trail[i + 1] - terrain.trail[i - 1]) * _heading
		yaw = atan2(along.x, along.z)
		_walk_phase += delta * 15.0
		swing = sin(_walk_phase) * 0.9
		bob = absf(sin(_walk_phase)) * 0.14
	_cheer = maxf(_cheer - delta, 0.0)
	if _cheer > 0.0:
		raise = 0.8
		bob = absf(sin(_cheer * 9.0)) * 0.55
	var k := 1.0 - exp(-14.0 * delta)
	_toots.rotation.y = lerp_angle(_toots.rotation.y, yaw, k)
	_tilt.position.y = bob
	_tilt.rotation.x = lerpf(_tilt.rotation.x, 0.14 if moving else 0.0, k)
	if _arm_l and _arm_r:
		_arm_l.rotation.z = lerpf(_arm_l.rotation.z, raise, k)
		_arm_r.rotation.z = lerpf(_arm_r.rotation.z, -raise, k)
		_arm_l.rotation.y = lerpf(_arm_l.rotation.y, -swing * 0.6, k)
		_arm_r.rotation.y = lerpf(_arm_r.rotation.y, -swing * 0.6, k)
	if _leg_l and _leg_r:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, k)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, k)
