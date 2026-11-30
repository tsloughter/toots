extends Node
## Dev helper: plays a level through the route tools/check_levels.gd found, in
## the real game, to prove the route is one Toots can actually take.
##
##     godot --headless --path . -s tools/check_levels.gd -- 3 --plan
##     godot --path . -- --level=3 --moves=bot [--shots=/abs/dir]
##
## Add --headless before --path to run it unseen and six times as fast.
##
## It only tests the ground: the critters are sent home first and nothing can
## hurt him. Each hop is played the way the checker flew it (how hard he pushes
## along, when the fart starts, how much gas it gets) until he is over the
## place it was aiming for; then the bot lets him drop onto it. The exceptions
## are hops off a crumbling slab, which it steers, and hops to a can of beans in
## mid-air, which it flies by feel and reports the gas for.

const PlayerScript := preload("res://scripts/player.gd")
const RIDE := -1.0              ## see check_levels.gd

var _main: Node
var _player: PlayerScript
var _plan: Array = []
var _i := 0
var _mode := "walk"             # walk | run | fly | land | finish
var _t := 0.0                   ## seconds in this mode
var _free := 0.0                ## seconds since he last waited in a thermal
var _gas0 := 1.0
var _clock := 0.0
var _hearts := 3
var _over := false
var _trace := false             ## --trace: say where he is five times a second
var _most_gas := 0.0            ## the most any hop to a can of beans took, flown by feel


func _ready() -> void:
	process_physics_priority = -10        # before Toots reads his input
	_main = get_parent()
	_player = _main.player
	_trace = OS.get_cmdline_user_args().has("--trace")
	var path := "res://.shots/plan_%d.json" % (Game.level + 1)
	var plan = JSON.parse_string(FileAccess.get_file_as_string(path))
	if plan == null:
		_end("BOT no plan at %s: run tools/check_levels.gd with --plan first" % path)
		return
	_plan = plan
	for c in _main.get_children():
		if c.get("kind") != null:
			c.queue_free()
	_hearts = _player.hearts
	if DisplayServer.get_name() == "headless":
		# Nobody is watching, so hurry: six times the steps a second, each the
		# usual sixtieth. (Godot's --time-scale alone would stretch the step
		# instead, and that is not the game any more.)
		Engine.physics_ticks_per_second = 360
		Engine.max_physics_steps_per_frame = 12
		Engine.time_scale = 6.0


func _physics_process(delta: float) -> void:
	if _over:
		return
	_clock += delta
	_t += delta
	_free += delta
	_player.invuln = 5.0
	if _main.state == "win":
		var note := ""
		if _most_gas > 0.0:
			note = " (hops to bean cans flown by feel: the hungriest took %d%% of a tank)" % int(_most_gas * 100.0)
		_end("BOT level %d: reached the summit in %.1f s, %d hops%s" % [Game.level + 1, _clock, _plan.size(), note])
		return
	if _player.hearts < _hearts:
		_fail("fell")
		return
	if _clock > 400.0:
		_fail("ran out of time")
		return
	if _i >= _plan.size():
		_mode = "finish"
	if _trace and Engine.get_physics_frames() % 12 == 0:
		print("BOT   hop %d %s (%.1f, %.1f) v=(%.1f, %.1f) gas=%.2f wind=%s" % [_i + 1, _mode, _player.global_position.x,
				_player.global_position.y, _player.velocity.x, _player.velocity.y, _player.gas, _player.wind])
	var pos := _player.global_position
	# Standing, that is: going up through a ledge he is "on the floor" for a
	# tick as it lets him past, and that doesn't count.
	var floor_ := _player.is_on_floor() and _player.velocity.y < 0.5
	match _mode:
		"finish":
			_press(1.0, false, false)
		"walk":
			var link: Dictionary = _plan[_i]
			if not link.jump:
				_take_off(link)        # from a can of beans: already in the air
				return
			if link.from_crumble:
				# no time to get set on a slab that is about to drop: straight on
				_gas0 = _player.gas
				_set_mode("run")
				return
			var shift := _shift(link.from_mover, link.from_pose)
			var at: float = link.x + shift.x
			var fast: bool = link.along > 0.99 or link.along == RIDE
			if fast:
				# back off for a run-up, as far as the platform allows
				var run := 3.4 if _main.world.is_ice(pos.x) else 1.3
				at -= link.dir * run
				at = clampf(at, link.from_left + shift.x + 0.2, link.from_right + shift.x - 0.2)
			var dx := at - pos.x
			# ease up to the spot: on ice, anything cruder slides back and forth for ever
			var icy: bool = _main.world.is_ice(pos.x)
			var want := clampf(dx * (1.5 if icy else 6.0), -7.5, 7.5)
			var lean := 0.0
			if absf(_player.velocity.x - want) > 0.4 and (absf(dx) > 0.08 or absf(_player.velocity.x) > 0.4):
				lean = signf(want - _player.velocity.x)
			_press(lean, false, false)
			var ready: bool = floor_ and absf(dx) <= (0.3 if icy else 0.1) and absf(_player.velocity.x) < 0.6 \
					and _player.gas >= minf(1.0, link.gas + 0.12) and _lined_up(link)
			if ready:
				_gas0 = _player.gas
				if fast:
					_set_mode("run")
				else:
					_take_off(link)
			elif _t > 40.0:
				_fail("could not get set for the hop")
		"run":
			var link: Dictionary = _plan[_i]
			var at: float = link.x + _shift(link.from_mover, link.from_pose).x
			_press(link.dir, false, false)
			if (pos.x - at) * link.dir >= -0.06:
				_take_off(link)
			elif _t > 3.0:
				_fail("run-up went nowhere")
		"fly":
			var link: Dictionary = _plan[_i]
			var push: float = link.along
			if link.along == RIDE:
				push = 1.0
				for w in _main.level.wind:
					if pos.x > w[0] and pos.x < w[1] and pos.y + 0.6 > w[2] and pos.y + 0.6 < w[3] and w[5] > 0.0 \
							and pos.y + 0.6 < w[3] - 1.5 and (pos.x - (w[0] + 0.8 if link.dir > 0.0 else w[1] - 0.8)) * link.dir > 0.0:
						push = 0.0
						_free = 0.0
			var used: float = _gas0 - _player.gas
			var fart: bool = _free >= link.start and used < link.gas - 0.0001
			var along := 0.0
			if push > 0.99 or _player.velocity.x * link.dir < push * 7.5 - 0.3:
				along = link.dir if push > 0.0 else 0.0
			if link.from_crumble and link.kind != "beans" and link.along != RIDE:
				# he left the slab from wherever he happened to be on it, so steer
				# for the landing rather than fly the plan blind
				var to := _target(link)
				var dx: float = (to[0] + to[1]) * 0.5 - pos.x
				along = signf(dx) if absf(dx) > 0.3 else 0.0
			if push == 0.0 and absf(_player.velocity.x) > 0.5:
				along = -signf(_player.velocity.x)        # stop dead, to wait in the thermal
			if link.kind == "beans":
				# A can in mid-air is a small thing to hit blind, and he never
				# leaves the last one quite where the plan supposed. So for these
				# he does what a player does: heads for it, and toots whenever
				# he would otherwise drop short of it.
				var gap: float = link.to_x - pos.x
				along = signf(gap) if absf(gap) > 0.2 else 0.0
				var secs: float = absf(gap) / maxf(absf(_player.velocity.x), 3.0)
				var coming := pos.y + _player.velocity.y * secs - 16.0 * secs * secs
				fart = coming < link.to_y - 0.7 and _free >= 0.05
				_most_gas = maxf(_most_gas, used)
			# Jump stays down until the fart starts (letting go early would cut the
			# jump short). After that it goes up and down with the fart button:
			# held, it would keep the fart going through a pause.
			_press(along, fart or used <= 0.0001, fart)
			if _arrived(link, pos):
				return
			if _over_target(link, pos):
				_set_mode("land")
			elif (floor_ and _t > 0.25) or _t > 14.0:
				_fail("missed")
		"land":
			var link: Dictionary = _plan[_i]
			var to := _target(link)
			# straight down from here, or as near to that as keeps him over it
			var inset := minf(0.5, (to[1] - to[0]) * 0.3)
			var dx: float = clampf(pos.x, to[0] + inset, to[1] - inset) - pos.x
			var want := 0.0
			if absf(dx) > 0.25:
				want = signf(dx)
			elif absf(_player.velocity.x) > 1.0:
				want = -signf(_player.velocity.x)
			_press(want, false, false)
			if _arrived(link, pos):
				return
			if floor_ and _t > 0.1 and pos.y > to[2] + 0.3 and pos.x > to[0] and pos.x < to[1]:
				_set_mode("stray")     # on something else that is in the way above it
			elif (floor_ and _t > 0.1) or _t > 14.0:
				_fail("missed the landing")
		"stray":
			# walk off whatever it was, and carry on down
			var link: Dictionary = _plan[_i]
			_press(link.dir, false, false)
			if not floor_:
				_set_mode("land")
			elif _t > 4.0:
				_fail("stuck on something above the landing")


func _take_off(link: Dictionary) -> void:
	_gas0 = _player.gas
	_free = 0.0
	_set_mode("fly")
	_press(link.dir if (link.along > 0.99 or link.along == RIDE) else 0.0, bool(link.jump), false)
	if link.jump:
		# a fresh press, even if the button was still down from the last hop
		Input.action_release("jump")
		Input.action_press("jump")


func _arrived(link: Dictionary, pos: Vector3) -> bool:
	var there := false
	if link.kind == "beans":
		there = Vector2(pos.x, pos.y + 0.6).distance_to(Vector2(link.to_x, link.to_y)) < 1.0 and _player.gas > 0.98
	else:
		var to := _target(link)
		there = _player.is_on_floor() and _player.velocity.y < 0.5 and _t > 0.1 and pos.x > to[0] - 0.3 \
				and pos.x < to[1] + 0.3 \
				and absf(pos.y - to[2]) < 0.25
	if there:
		_i += 1
		_set_mode("walk")
	return there


func _over_target(link: Dictionary, pos: Vector3) -> bool:
	if link.kind == "beans":
		return false
	var to := _target(link)
	var inset := minf(0.3, (to[1] - to[0]) * 0.25)
	return pos.x > to[0] + inset and pos.x < to[1] - inset and pos.y > to[2] + 0.08


func _target(link: Dictionary) -> Array:
	## Where the platform this hop is going to is right now: [left, right, top].
	var half: float = link.width * 0.5
	var shift := _shift(link.to_mover, link.to_pose)
	return [link.to_x - half + shift.x, link.to_x + half + shift.x, link.to_y + shift.y]


func _shift(mover: float, pose: float, ahead := 0.0) -> Vector3:
	## How far a mover is from where the plan had it, or will be in `ahead` seconds.
	if mover < 0:
		return Vector3.ZERO
	var row: Array = _main.level.movers[int(mover)]
	var planned := Vector3(row[1] + row[4] * pose, row[2] + row[5] * pose, 0)
	return _main.world.mover_now(int(mover), ahead) - planned


func _lined_up(link: Dictionary) -> bool:
	## A hop from or to a mover waits until it is about where the plan had it.
	## Judged by where each will be when he leaves the ground, after the run-up.
	var ahead := 0.35
	if _shift(link.from_mover, link.from_pose, ahead).length() > 0.6:
		return false
	if link.kind == "beans":
		return true
	# and where the landing will be when he gets there: it must not have risen past him
	var to := _shift(link.to_mover, link.to_pose, ahead + 0.6)
	return absf(to.x) < 0.8 and to.y < 0.25 and to.y > -1.0


func _press(along: float, jump: bool, fart: bool) -> void:
	_hold("move_right", along > 0.0)
	_hold("move_left", along < 0.0)
	_hold("jump", jump)
	_hold("fart", fart)


func _hold(action: String, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)


func _set_mode(mode: String) -> void:
	_mode = mode
	_t = 0.0


func _fail(why: String) -> void:
	var at := _player.global_position
	var hop := "after the last hop"
	if _i < _plan.size():
		var l: Dictionary = _plan[_i]
		hop = "on hop %d of %d, from (%.1f, %.1f) to %s at (%.1f, %.1f), %d%% gas" % [_i + 1, _plan.size(), l.x, l.y, l.kind,
				l.to_x, l.to_y, int(l.gas * 100)]
	_end("BOT level %d: FAILED, %s at (%.1f, %.1f) in mode %s, %s" % [Game.level + 1, why, at.x, at.y, _mode, hop])


func _end(message: String) -> void:
	_over = true
	print(message)
	_press(0.0, false, false)
	Sfx.quit_cleanly()
