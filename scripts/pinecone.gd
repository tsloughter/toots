extends Node3D
## A pine cone a squirrel has thrown. It flies in an arc, hurts Toots if it
## hits him, and breaks up on the ground.

signal burst(at: Vector3)

const PlayerScript := preload("res://scripts/player.gd")
const World := preload("res://scripts/world.gd")
const Level := preload("res://scripts/level.gd")
const GRAVITY := 20.0           ## the same as the squirrel aims with, see enemy.gd
const RADIUS := 0.3

var velocity := Vector3.ZERO
var player: PlayerScript
var level: Level

var _age := 0.0


func _ready() -> void:
	add_child(World.model("pinecone"))
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_age += delta
	velocity.y -= GRAVITY * delta
	position += velocity * delta
	rotation.z -= signf(velocity.x) * 9.0 * delta
	var pp := player.global_position + Vector3(0.0, player.HEIGHT * 0.5, 0.0)
	var hit := player.control_enabled and absf(pp.x - position.x) < RADIUS + player.HALF_WIDTH \
			and absf(pp.y - position.y) < RADIUS + player.HEIGHT * 0.5
	if hit and player.hot <= 0.0:
		player.hurt(position.x)
	if hit or position.y - RADIUS < level.ground_at(position.x) or _age > 5.0:
		burst.emit(position)
		queue_free()
