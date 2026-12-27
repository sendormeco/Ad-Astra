extends Node2D

const DRIFT := 140.0
@export var speed := 195.0
var phase := 0.0
var direction := 0.5
var consumed := false
@onready var origin := position.x

func _ready() -> void:
	$AudioStreamPlayer.bus = &"Sounds"
	$Area2D.monitorable = false
	$Area2D.body_entered.connect(_hit)

func _physics_process(dt: float) -> void:
	rotation += dt * direction * 0.75
	phase += speed * dt * direction / DRIFT
	position.x = origin + DRIFT * sin(phase)

func _hit(body: Node) -> void:
	if consumed or not body.is_in_group("rocket") or body.is_dead:
		return
	consumed = true
	set_physics_process(false)
	$Area2D.set_deferred("monitoring",false)
	$AudioStreamPlayer.play()
	$Sprite2D.hide()
	body.game.burst(global_position, Color("f89947"))
	body.take_hit()
