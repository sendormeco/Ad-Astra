extends Node2D

@export var speed := 300.0
var direction := 0.5
var consumed := false
@onready var origin := position.x

func _ready() -> void:
	$AudioStreamPlayer.bus = &"Sounds"
	$Area2D.body_entered.connect(_hit)

func _physics_process(dt: float) -> void:
	rotation += dt * direction * 0.75
	position.x += speed * dt * direction
	if absf(position.x - origin) > 225.0:
		direction = -absf(direction) * signf(position.x - origin)

func _hit(body: Node) -> void:
	if consumed or not body.is_in_group("rocket") or body.is_dead:
		return
	consumed = true
	$Area2D.set_deferred("monitoring",false)
	$AudioStreamPlayer.play()
	$Sprite2D.hide()
	body.game.burst(global_position, Color("f89947"))
	body.take_hit()
