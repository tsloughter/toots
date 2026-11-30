extends Node3D
## A boulder that keeps coming off the cliff at the same spot. It teeters at
## the top for a moment, which is the warning, drops, and smashes where it lands.

signal smashed(at: Vector3)

const PlayerScript := preload("res://scripts/player.gd")
const World := preload("res://scripts/world.gd")
const TEETER := 0.8
const GRAVITY := 20.0
const MAX_FALL := 13.0
const RADIUS := 0.62

var player: PlayerScript

var _from := 0.0
var _to := 0.0
var _secs := 4.0
var _t := 0.0
var _speed := 0.0
var _falling := false
var _rock: Node3D


func setup(row: Array, p_player: PlayerScript) -> void:
	position = Vector3(row[0], row[1], 0.0)
	_from = row[1]
	_to = row[2]
	_secs = row[3]
	_t = row[4] if row.size() > 4 else 0.0
	player = p_player
	_rock = World.model("rock_a")
	_rock.scale = Vector3.ONE * 0.7
	_rock.position.y = -RADIUS * 0.5
	add_child(_rock)
	visible = false
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_t += delta
	if not _falling:
		var until := _secs - _t
		position.y = _from
		if until < TEETER:
			# only bother anyone who is near enough to see it
			if not visible and absf(player.global_position.x - position.x) < 22.0:
				visible = true
				reset_physics_interpolation()
			_rock.rotation.z = sin(_t * 38.0) * 0.16
		if until <= 0.0:
			_falling = visible
			_speed = 0.0
			_t = 0.0
		return
	_speed = minf(_speed + GRAVITY * delta, MAX_FALL)
	position.y -= _speed * delta
	_rock.rotation.z -= 4.0 * delta
	var pp := player.global_position + Vector3(0.0, player.HEIGHT * 0.5, 0.0)
	if player.control_enabled and absf(pp.x - position.x) < RADIUS + player.HALF_WIDTH \
			and absf(pp.y - position.y) < RADIUS + player.HEIGHT * 0.5:
		player.hurt(position.x)
	if position.y - RADIUS <= _to:
		smashed.emit(Vector3(position.x, _to + 0.3, 0.3))
		if absf(player.global_position.x - position.x) < 16.0:
			Sfx.play("smash", -8.0, randf_range(0.9, 1.15))
		_falling = false
		visible = false
