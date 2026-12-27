extends Node2D

var passed := false
var previous := Vector2.INF
var pulse: Tween
@onready var game = get_parent().game

func _ready() -> void:
	# Pulse the retained geometry rather than rebuilding every arc on every tick.
	pulse = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(self, "scale:y", 1.12, 0.55)
	pulse.tween_property(self, "scale:y", 1.0, 0.55)

func _physics_process(_dt: float) -> void:
	if game.rocket.is_dead:
		return
	var diff: Vector2 = game.rocket.global_position - global_position
	if previous.y != INF and previous.y > 0.0 and diff.y <= 0.0:
		var x := diff.x
		if absf(diff.x - previous.x) < 450.0:
			x = lerpf(previous.x, diff.x, previous.y / (previous.y - diff.y))
		if absf(x) < 280.0:
			passed = true
			set_physics_process(false)
			game.ring_passed()
			pulse.kill()
			var tween := create_tween().set_parallel()
			tween.tween_property(self, "scale", Vector2(1.7,1.5), 0.24)
			tween.tween_property(self, "modulate:a", 0.0, 0.24)
			tween.chain().tween_callback(queue_free)
	previous = diff

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,Vector2(1,0.36))
	for i in 2:
		var tint := Color("24405a") if i == 0 else Color("4fffe5")
		draw_arc(Vector2.ZERO, 276, 0, TAU, 56, tint, 36 if i == 0 else 20, true)
	draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		var x := 275.0 * float(side)
		draw_circle(Vector2(x,0),27,Color("173456"))
		draw_circle(Vector2(x,0),18,Color("ffcc45"))
	for j in 2:
		var y := 36.0 - j * 57.0
		var points := PackedVector2Array([Vector2(-55,y), Vector2(0,y-33),Vector2(55,y)])
		draw_polyline(points,Color("14527a"),25,true)
		draw_polyline(points,Color("a7fff5"),14,true)
