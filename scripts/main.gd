extends Node3D
## A level: builds the world, spawns Toots and the wildlife, runs the camera,
## pickups, checkpoints, HUD and the win / game-over states. It is entered from
## the map (map.gd) and goes back there when it ends.

const Level := preload("res://scripts/level.gd")
const World := preload("res://scripts/world.gd")
const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const HudScript := preload("res://scripts/hud.gd")
const PineconeScript := preload("res://scripts/pinecone.gd")
const RockfallScript := preload("res://scripts/rockfall.gd")
const BolterScript := preload("res://scripts/bolter.gd")
const MapScript := preload("res://scripts/map.gd")

const CAM_DISTANCE := 17.0

var level: Level
var world: World
var bolter: BolterScript        ## only on the levels that have one
var player: PlayerScript
var camera: Camera3D
var hud: HudScript
var state := "play"             # play | win | over
var berries := 0
var elapsed := 0.0
var checkpoint := Vector3.ZERO

var _berries: Array[Node3D] = []
var _beans: Array[Node3D] = []
var _pies: Array[Node3D] = []
var _peppers: Array[Node3D] = []
var _warning: Label
var _resume_at := -1            ## the signpost this run started from, after running out of hearts
var _reached := -1              ## the furthest signpost reached
var _checkpoints: Array[Node3D] = []
var _flag: Node3D
var _look_ahead := 0.0
var _time := 0.0                ## drives the idle animations; never reset
var _state_time := 0.0          ## seconds since the win / game-over screen came up
var _title: Label
var _subtitle: Label
var _prompt: Label
var _hint: Label
var _shade: ColorRect
var _poof_mat: ShaderMaterial


func _ready() -> void:
	# Physics interpolation is on (project settings) so Toots and the critters,
	# which move on the physics tick, stay smooth on displays faster than 60 Hz.
	# The scenery never moves and the pickups, clouds and camera are animated
	# per frame in _process(), so all of those opt out.
	level = Level.open(Game.level)
	world = World.new()
	world.name = "World"
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(world)
	world.build(level)

	player = PlayerScript.new()
	player.name = "Toots"
	add_child(player)
	checkpoint = Vector3(level.start.x, level.start.y, 0)
	var resume: Dictionary = Game.resume
	Game.resume = {}
	if resume.get("level", -1) == Game.level and resume.checkpoint < level.checkpoints.size():
		_resume_at = resume.checkpoint
		elapsed = resume.secs
		var c: Vector2 = level.checkpoints[_resume_at]
		checkpoint = Vector3(c.x, c.y, 0)
	player.position = checkpoint
	player.get_global_transform_interpolated()     # set up before the first reset, as the docs ask
	player.reset_physics_interpolation()
	player.min_x = world.min_x
	player.hurt_taken.connect(_on_player_hurt)

	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = 38.0
	camera.far = 2500.0
	camera.rotation_degrees.x = -5.0
	camera.position = Vector3(checkpoint.x + 2.0, checkpoint.y + 2.6, CAM_DISTANCE)
	add_child(camera)
	camera.make_current()

	_poof_mat = ShaderMaterial.new()
	_poof_mat.shader = load("res://shaders/puff.gdshader")
	_spawn_things()
	_build_ui()

	_start_play()
	_announce()
	Sfx.start_music()
	if not OS.get_cmdline_user_args().is_empty():
		add_child(load("res://scripts/autoplay.gd").new())


# ------------------------------------------------------------------ setup
func _spawn_things() -> void:
	for e in level.enemies:
		var enemy := EnemyScript.new()
		add_child(enemy)
		enemy.setup(e[0], Vector3(e[1], e[2], 0), e[3], e[4], player)
		enemy.defeated.connect(_on_enemy_defeated)
		enemy.splashed.connect(_splash)
		enemy.threw.connect(_on_cone_thrown)
	for r in level.rockfalls:
		var rock := RockfallScript.new()
		add_child(rock)
		rock.setup(r, player)
		rock.smashed.connect(_poof.bind(Color(0.72, 0.68, 0.62), 7))
	if not level.bolter.is_empty():
		bolter = BolterScript.new()
		add_child(bolter)
		bolter.setup(level, player)
		bolter.pebbles.connect(_poof.bind(Color(0.8, 0.76, 0.7), 4))
	for b in level.berries():
		var n := world.place("berry", Vector3(b.x, b.y, 0), Vector3.ONE * 1.35)
		n.set_meta("base_y", b.y)
		n.set_meta("phase", b.x * 0.7)
		_berries.append(n)
	for b in level.beans:
		var n := world.place("beans", Vector3(b.x, b.y, 0), Vector3.ONE * 1.25)
		n.set_meta("base_y", b.y)
		n.set_meta("cooldown", 0.0)
		_beans.append(n)
	for b in level.pies:
		var n := world.place("pie", Vector3(b.x, b.y, 0), Vector3.ONE * 1.2)
		n.set_meta("base_y", b.y)
		# tipped up to show the heart in the crust, and turning on its own axis
		n.rotation_order = EULER_ORDER_XYZ
		n.rotation.x = deg_to_rad(55.0)
		_pies.append(n)
	for b in level.peppers:
		var n := world.place("pepper", Vector3(b.x, b.y, 0), Vector3.ONE * 1.3)
		n.set_meta("base_y", b.y)
		_peppers.append(n)
	for i in level.checkpoints.size():
		var c: Vector2 = level.checkpoints[i]
		var n := world.place("signpost", Vector3(c.x, c.y, -1.1), Vector3.ONE * 1.2)
		n.set_meta("reached", i <= _resume_at)
		if i <= _resume_at:
			_light_marker(n)
		_checkpoints.append(n)
	_reached = _resume_at
	var summit := world.place("summit", Vector3(level.goal.x, level.goal.y, -0.9), Vector3.ONE * 1.25)
	_flag = summit.find_child("flag", true, false)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.06, 0.12, 0.45)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shade)
	hud = HudScript.new()
	hud.berries_total = _berries.size()
	layer.add_child(hud)
	_title = Game.label(layer, 120, Color("fff6d8"), 24)
	_title.offset_top = -320
	_title.offset_bottom = -150
	_subtitle = Game.label(layer, 36, Color.WHITE, 10)
	_subtitle.offset_top = -150
	_subtitle.offset_bottom = -95
	_prompt = Game.label(layer, 32, Color("ffe9a8"), 10)
	_prompt.offset_top = 150
	_prompt.offset_bottom = 210
	_hint = Game.label(layer, 27, Color.WHITE, 9)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -92
	_hint.offset_bottom = -44
	_hint.modulate.a = 0.0
	# the bolter is coming, from the right
	_warning = Game.label(layer, 150, Color("ff5a3c"), 26)
	_warning.text = "!"
	_warning.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_warning.offset_left = -150
	_warning.offset_right = -40
	_warning.offset_top = -160
	_warning.offset_bottom = 40
	_warning.visible = false


func _show_message(title: String, subtitle: String, prompt: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_prompt.text = prompt
	_title.visible = true
	_subtitle.visible = true
	_prompt.visible = true
	_shade.visible = true


func _announce() -> void:
	## The level's name, up for a moment as it starts.
	_title.label_settings.font_size = 84
	_title.text = MapScript.LEVELS[Game.level].name
	_subtitle.text = "Trail stop %d of %d" % [Game.level + 1, Level.count()]
	for l: Label in [_title, _subtitle]:
		l.visible = true
		l.modulate.a = 1.0
		var tween := create_tween()
		tween.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.6)
		tween.tween_callback(_put_away.bind(l))


func _put_away(l: Label) -> void:
	if state == "play":
		l.visible = false
	l.modulate.a = 1.0
	_title.label_settings.font_size = 120


func _start_play() -> void:
	state = "play"
	player.control_enabled = true
	_title.visible = false
	_subtitle.visible = false
	_prompt.visible = false
	_shade.visible = false


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	_time += delta
	_state_time += delta
	if Input.is_action_just_pressed("music"):
		Sfx.toggle_music()
	match state:
		"play":
			elapsed += delta
			if Input.is_action_just_pressed("restart"):
				_restart()
		"win", "over":
			if _state_time > 1.2:
				if Input.is_action_just_pressed("restart"):
					if state == "over" and _reached >= 0:
						Game.resume = {"level": Game.level, "checkpoint": _reached, "secs": elapsed}
					_restart()
				elif Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("confirm"):
					Game.go(Game.MAP)

	_update_pickups(delta)
	_update_camera(delta)
	_update_hint(delta)
	if _flag:
		_flag.rotation.y = sin(_time * 3.0) * 0.25
	hud.hearts = player.hearts
	hud.berries = berries
	hud.gas = player.gas
	hud.farting = player.farting
	hud.hot = player.hot / player.HOT_TIME
	_warning.visible = bolter != null and bolter.state == "warn" and fmod(_time, 0.3) < 0.18


func _physics_process(delta: float) -> void:
	world.update_platforms(delta, player)
	player.wind = world.wind_at(player.global_position + Vector3(0, 0.6, 0))
	player.slippery = world.is_ice(player.global_position.x)
	# ledges are one-way: you pass up through them and land on top
	for l in world.ledges:
		var below: bool = player.global_position.y < float(l.get_meta("top")) - 0.12
		var excepted: bool = l.get_meta("excepted", false)
		if below != excepted:
			l.set_meta("excepted", below)
			if below:
				player.add_collision_exception_with(l)
			else:
				player.remove_collision_exception_with(l)
	if state != "play":
		return
	if player.global_position.y < world.water_at(player.global_position.x) - 0.45:
		_splash(Vector3(player.global_position.x, world.water_at(player.global_position.x), 0.3))
		Sfx.play("splash", -2.0)
		_on_fell()
	elif player.global_position.y < world.floor_near(player.global_position.x) - 9.0:
		_on_fell()
	elif player.global_position.x > level.goal.x - 1.6 and player.global_position.y > level.goal.y - 0.5 \
			and player.is_on_floor():
		# at or past the flag: flying over it and landing beyond still counts
		_win()


func _update_pickups(delta: float) -> void:
	var p := player.global_position + Vector3(0, 0.6, 0)
	for n in _berries:
		if not n.visible:
			continue
		n.rotation.y += delta * 2.5
		n.position.y = n.get_meta("base_y") + sin(_time * 3.0 + n.get_meta("phase")) * 0.12
		if state == "play" and p.distance_to(n.position) < 0.95:
			n.visible = false
			berries += 1
			Sfx.play("berry", -6.0, 1.0 + (berries % 8) * 0.03)
	for n in _beans:
		var cd: float = n.get_meta("cooldown")
		if cd > 0.0:
			cd -= delta
			n.set_meta("cooldown", cd)
			n.visible = cd <= 0.0
			continue
		n.rotation.y += delta * 1.6
		n.rotation.z = sin(_time * 2.0) * 0.15
		n.position.y = n.get_meta("base_y") + sin(_time * 2.4) * 0.15
		if state == "play" and p.distance_to(n.position) < 1.05:
			n.visible = false
			n.set_meta("cooldown", 5.0)
			player.refill()
			Sfx.play("beans", -2.0)
			_poof(n.position, Color(0.85, 0.9, 0.4), 8)
	for n in _pies:
		if not n.visible:
			continue
		n.rotation.y = sin(_time * 1.7) * 0.5
		n.position.y = n.get_meta("base_y") + sin(_time * 2.4 + 1.0) * 0.14
		# a pie he has no room for stays where it is, for later
		if state == "play" and p.distance_to(n.position) < 1.05 and player.heal():
			n.visible = false
			Sfx.play("pie", -3.0)
			_poof(n.position, Color(0.95, 0.5, 0.6), 8)
	for n in _peppers:
		if not n.visible:
			continue
		n.rotation.y += delta * 3.0
		n.position.y = n.get_meta("base_y") + sin(_time * 4.0) * 0.16
		if state == "play" and p.distance_to(n.position) < 1.05:
			n.visible = false
			player.ignite()
			Sfx.play("pepper", -2.0)
			_poof(n.position, Color(1.0, 0.5, 0.15), 10)
	for n in _checkpoints:
		if not n.get_meta("reached") and state == "play" and player.global_position.x > n.position.x \
				and absf(player.global_position.y - n.position.y) < 4.0:
			n.set_meta("reached", true)
			_reached = maxi(_reached, _checkpoints.find(n))
			checkpoint = Vector3(n.position.x, n.position.y, 0)
			Sfx.play("checkpoint", -5.0)
			_light_marker(n)


func _light_marker(post: Node3D) -> void:
	var marker := post.find_child("marker", true, false) as MeshInstance3D
	if marker:
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color("ffd23f")
		gold.emission_enabled = true
		gold.emission = Color("ffb400")
		gold.emission_energy_multiplier = 1.5
		marker.material_override = gold
	_poof(post.position + Vector3(0, 1.6, 0.4), Color(1.0, 0.9, 0.5), 8)


func _update_camera(delta: float) -> void:
	# follow where Toots is drawn this frame, not where the last physics tick left him
	var pp := player.get_global_transform_interpolated().origin
	_look_ahead = lerpf(_look_ahead, player.facing * 2.2, 1.0 - exp(-2.0 * delta))
	var tx := maxf(pp.x + _look_ahead, world.min_x + 9.0)
	var ty := maxf(pp.y, world.floor_near(pp.x) - 3.0) + 2.6
	camera.position.x = lerpf(camera.position.x, tx, 1.0 - exp(-7.0 * delta))
	camera.position.y = lerpf(camera.position.y, ty, 1.0 - exp(-5.0 * delta))
	if bolter and bolter.shake > 0.01:
		# the ground shaking: a jolt that is gone again by the next frame's follow
		camera.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.09 * bolter.shake


func _update_hint(delta: float) -> void:
	var text := ""
	if state == "play":
		for h in level.hints:
			if player.global_position.x >= h[0] and player.global_position.x <= h[1]:
				text = h[2]
	if text != "":
		_hint.text = text
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if text != "" else 0.0, delta * 3.0)


# ------------------------------------------------------------------ events
func _on_enemy_defeated(enemy: Node3D) -> void:
	_poof(enemy.position + Vector3(0, 0.4, 0.3), Color(1, 1, 1), 9)


func _splash(at: Vector3) -> void:
	_poof(at, Color(0.85, 0.94, 1.0), 7)


func _on_cone_thrown(from: Vector3, velocity: Vector3) -> void:
	var cone := PineconeScript.new()
	cone.position = from
	cone.velocity = velocity
	cone.player = player
	cone.level = level
	cone.burst.connect(_poof.bind(Color(0.62, 0.45, 0.3), 5))
	add_child(cone)


func _on_player_hurt() -> void:
	if player.hearts <= 0:
		_game_over()


func _on_fell() -> void:
	player.hearts -= 1
	if player.hearts <= 0:
		_game_over()
		return
	Sfx.play("hurt", -3.0, 0.8)
	player.respawn(checkpoint + Vector3(0, 0.1, 0))
	camera.position.x = checkpoint.x
	camera.position.y = checkpoint.y + 2.6


func _game_over() -> void:
	state = "over"
	_state_time = 0.0
	player.control_enabled = false
	Sfx.play("lose", -3.0)
	_show_message("PFFFT.", "Toots ran out of puff.", "Press R to try again from the last signpost, or SPACE for the map"
			if _reached >= 0 else "Press R to try again, or SPACE for the map")


func _win() -> void:
	state = "win"
	_state_time = 0.0
	player.victory_toot()
	Sfx.play("win", -3.0)
	var secs := int(elapsed)
	var saved := Game.record_win(berries, _berries.size(), secs)
	var prompt := "Press SPACE for the map"
	if saved == OK:
		prompt = "Progress saved    ·    " + prompt
	elif saved != ERR_SKIP:
		push_warning("Could not save trail progress: " + error_string(saved))
		prompt = "Couldn't save progress    ·    " + prompt
	var last := Game.level == Level.count() - 1
	_show_message("TOP OF THE ROCKIES!" if last else "SUMMIT!", "Huckleberries: %d / %d      Time: %d:%02d" % [berries, _berries.size(), secs / 60, secs % 60],
			prompt)
	_shade.visible = false


func _restart() -> void:
	Game.go(scene_file_path)


func _poof(at: Vector3, color: Color, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.55
	var mesh := SphereMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.6
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.material = _poof_mat
	p.mesh = mesh
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, 1.0, 0)
	p.damping_min = 3.0
	p.damping_max = 4.0
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0.9), Color(color, 0.0)])
	p.color_ramp = ramp
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
