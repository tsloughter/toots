extends Node
## Dev helper, only active when the game is launched with user arguments:
##
##   godot --path . -- --shots=/abs/dir [--level=1] [--start-x=60] [--secs=6] [--moves=run,jump,fart] [--every=0.5]
##
## It skips the map, plays the level (the first, or --level) with scripted input and saves a screenshot
## every half second (or every --every seconds), then quits. Handy for checking
## the game without playing it.
##
## Some moves are about the map instead: "map" stays on it rather than skipping
## it, "right" then tries to walk on along the trail and "enter" plays the level
## Toots is standing on. "win" drops him on the summit and goes back to the map.
## "bot" plays the whole level instead, along the route tools/check_levels.gd
## wrote with --plan (see bot.gd), and needs no --shots.

static var _t := 0.0             ## these carry on from the map into a level and back
static var _shot := 0
static var _next_shot := 0.4
static var _poked := false
static var _skipped := false

var _dir := ""
var _secs := 6.0
var _moves := "run,jump,fart"
var _start_x := NAN
var _every := 0.5
var _here := 0.0                 ## seconds in this scene
var _done := {}                  ## one-off steps already taken in this scene
var _main: Node
var _on_map := false
var _drop_on: Node3D


static func skips_map() -> bool:
	## True once, at the start of a run that hasn't asked for the map. Sets
	## Game.level to the level that was asked for.
	var shots := false
	var wants := false
	for a in OS.get_cmdline_user_args():
		shots = shots or a.begins_with("--shots=") or (a.begins_with("--moves=") and a.contains("bot"))
		wants = wants or (a.begins_with("--moves=") and a.contains("map"))
		if a.begins_with("--level="):
			Game.level = int(a.trim_prefix("--level=")) - 1
	if not shots or wants or _skipped:
		return false
	_skipped = true
	return true


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_dir = a.trim_prefix("--shots=")
		elif a.begins_with("--secs="):
			_secs = float(a.trim_prefix("--secs="))
		elif a.begins_with("--start-x="):
			_start_x = float(a.trim_prefix("--start-x="))
		elif a.begins_with("--moves="):
			_moves = a.trim_prefix("--moves=")
		elif a.begins_with("--every="):
			_every = maxf(float(a.trim_prefix("--every=")), 0.02)
	_main = get_parent()
	_on_map = _main.has_method("try_move")
	if _moves.contains("bot") and not _on_map:
		# plays the whole level along the checker's route: see bot.gd
		_secs = 1e9
		_main.add_child.call_deferred(load("res://scripts/bot.gd").new())
	elif _dir == "":
		queue_free()
		return
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	process_priority = -10        # run before the scene's script so it sees our key presses this frame


func _process(delta: float) -> void:
	_t += delta
	_here += delta
	var bot := _moves.contains("bot")
	if _on_map:
		_play_map()
	elif not bot:
		_play_level()
	if _t >= _next_shot and _t <= _secs:
		_next_shot += _every
		if _dir != "":
			get_viewport().get_texture().get_image().save_png("%s/shot_%02d.png" % [_dir, _shot])
		_shot += 1
		if bot:
			pass
		elif _on_map:
			print("AUTOPLAY t=%.1f map level=%d cleared=%s state=%s" % [_t, Game.level, Game.cleared.keys(),
					_main.state])
		else:
			var enemies := 0
			for c in _main.get_children():
				if c.get("kind") != null and c.alive:
					enemies += 1
			print("AUTOPLAY t=%.1f pos=(%.1f, %.1f) hearts=%d gas=%.2f berries=%d enemies=%d state=%s" % [_t,
					_main.player.global_position.x, _main.player.global_position.y, _main.player.hearts,
					_main.player.gas, _main.berries, enemies, _main.state])
	if _t > _secs:
		Sfx.quit_cleanly()


func _play_map() -> void:
	if _moves.contains("right") and _once("right", 1.5):
		_tap("move_right")
	if _moves.contains("enter") and _once("enter", 3.5):
		_tap("confirm")


func _play_level() -> void:
	if _once("start", 0.9) and not is_nan(_start_x):
		var y := 0.0
		for seg in _main.level.ground:
			if _start_x >= seg[0] and _start_x <= seg[1]:
				y = seg[2]
		if _moves.contains("high"):
			y += 6.0
		if _moves.contains("drop"):
			# land on the head of whichever critter is nearest
			var best := 1e9
			for c in _main.get_children():
				if c.get("kind") != null and absf(c.position.x - _start_x) < best:
					best = absf(c.position.x - _start_x)
					y = c.position.y + 3.0
					_drop_on = c
		_put_player(Vector2(_start_x, y))
	if _moves.contains("win"):
		if _once("win", 1.5):
			_put_player(_main.level.goal)
		if _main.state == "win" and _main._state_time > 1.5 and _once("leave", 0.0):
			_tap("confirm")
		return
	if _here > 0.9:
		var pt := _here - 0.9
		_hold("move_right", _moves.contains("run"))
		_hold("move_left", _moves.contains("left"))
		# jump every 1.6s; hold a mid-air fart from 0.45s to 1.3s of each cycle
		var cyc := fmod(pt, 1.6)
		var want_jump := _moves.contains("jump") and cyc < 0.25
		var want_fart := _moves.contains("fart") and cyc > 0.45 and cyc < 1.3
		_hold("jump", want_jump or want_fart)
	if _drop_on and is_instance_valid(_drop_on) and _drop_on.alive and _main.player.velocity.y > -8.0 \
			and _main.player.global_position.y > _drop_on.position.y + 1.5:
		_main.player.global_position.x = _drop_on.position.x
	if _here > 2.0 and not _poked:
		_poked = true
		if _moves.contains("restart"):
			_tap("restart")             # same path as pressing R
		elif _moves.contains("close"):
			get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)


func _put_player(at: Vector2) -> void:
	_main.player.global_position = Vector3(at.x, at.y + 0.1, 0)
	_main.player.reset_physics_interpolation()
	_main.camera.position.x = at.x
	_main.camera.position.y = at.y + 2.6


func _once(step: String, after: float) -> bool:
	## True the first time it is asked once this scene has run for `after` seconds.
	if _here < after or _done.has(step):
		return false
	_done[step] = true
	return true


func _tap(action: String) -> void:
	Input.action_press(action)
	Input.action_release.call_deferred(action)


func _hold(action: String, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)
