extends Node3D
## The Slide-Rock Bolter, on its own mountain. On the stretches the level marks
## out it comes down the slope with its mouth open, again and again, for as
## long as Toots is on one of them. The ground shakes before it arrives; the
## only way past is over the top of it.

signal pebbles(at: Vector3)

const PlayerScript := preload("res://scripts/player.gd")
const World := preload("res://scripts/world.gd")
const Level := preload("res://scripts/level.gd")

const WARN := 1.5               ## seconds of rumbling before it shows up
const SPEED := 15.0
const LEAD := 17.0              ## how far ahead of Toots it appears: just off the screen
const SIZE := 0.9
## The part of it that hurts, measured from the middle of the model: it is
## longer behind than in front, and a little lower than it looks.
const FRONT := 2.3 * SIZE
const BACK := 3.2 * SIZE
const HEIGHT := 1.9 * SIZE

var player: PlayerScript
var level: Level
var shake := 0.0                ## how hard the ground is shaking, 0 to 1: the camera reads this
var state := "lurk"             # lurk | warn | slide

var _t := 0.0
var _lane := -1
var _wait := 0.0
var _model: Node3D
var _head: Node3D
var _end_x := 0.0


func setup(p_level: Level, p_player: PlayerScript) -> void:
	level = p_level
	player = p_player
	_model = World.model("bolter")
	_model.scale = Vector3.ONE * SIZE
	_model.rotation.y = -PI * 0.5          # nose first down the hill, which is to the left
	add_child(_model)
	_head = _model.find_child("head", true, false)
	visible = false


func _lane_at(x: float) -> int:
	for i in level.bolter.size():
		if x > level.bolter[i][1] and x < level.bolter[i][0]:
			return i
	return -1


func _physics_process(delta: float) -> void:
	_t += delta
	var px := player.global_position.x
	match state:
		"lurk":
			shake = move_toward(shake, 0.0, delta * 2.0)
			var lane := _lane_at(px)
			if lane != _lane:
				# a new stretch: the first one comes sooner than the rest
				_lane = lane
				_wait = float(level.bolter[lane][2]) * 0.45 if lane >= 0 else 0.0
			if lane < 0 or not player.control_enabled:
				return
			_wait -= delta
			if _wait <= 0.0:
				state = "warn"
				_t = 0.0
				Sfx.play("rumble", -2.0)
		"warn":
			shake = move_toward(shake, 0.7, delta * 1.5)
			if _t > WARN:
				state = "slide"
				var lane: Array = level.bolter[_lane] if _lane >= 0 else [px + LEAD, px - LEAD, 6.0]
				position.x = minf(px + LEAD, float(lane[0]) + 4.0)
				position.y = level.surface(position.x)
				_end_x = float(lane[1]) - 3.0
				visible = true
				reset_physics_interpolation()
				Sfx.play("roar", -3.0)
		"slide":
			shake = 1.0 if absf(px - position.x) < 12.0 else 0.6
			position.x -= SPEED * delta
			# it rides over steps and gaps rather than dropping into them
			var ground := level.surface(position.x - FRONT)
			position.y = move_toward(position.y, ground, (22.0 if ground < position.y else 40.0) * delta)
			# nose down over a drop (it faces left, so that is anticlockwise from the camera)
			rotation.z = lerpf(rotation.z, clampf((position.y - ground) * 0.25, -0.4, 0.4), 0.2)
			if _head:
				_head.rotation.x = -0.75 + 0.12 * sin(_t * 20.0)
			if fmod(_t, 0.12) < delta:
				pebbles.emit(position + Vector3(-FRONT, 0.3, 0.6))
			_bite()
			if position.x < maxf(_end_x, px - 22.0):
				state = "lurk"
				visible = false
				_wait = float(level.bolter[_lane][2]) if _lane >= 0 else 0.0


func _bite() -> void:
	# it swallows the wildlife too
	for c in get_parent().get_children():
		if c.get("kind") != null and c.alive and c.position.x > position.x - FRONT and c.position.x < position.x + BACK \
				and c.position.y < position.y + HEIGHT and c.position.y > position.y - 1.0:
			c._die()
	if not player.control_enabled:
		return
	var pp := player.global_position
	if pp.x > position.x - FRONT - player.HALF_WIDTH and pp.x < position.x + BACK + player.HALF_WIDTH \
			and pp.y < position.y + HEIGHT and pp.y + player.HEIGHT > position.y:
		# not even a chili pepper helps against this
		if player.hurt(position.x + BACK, true):
			player.velocity.y = 11.0
