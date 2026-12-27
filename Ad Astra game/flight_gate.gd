extends Node2D

var passed := false
var previous_y := INF
var pulse := 0.0
@onready var game = get_node("/root/Game")

func _physics_process(delta: float) -> void:
	pulse += delta
	if passed:
		return
	var diff: Vector2 = game.rocket.global_position - global_position
	if previous_y != INF and previous_y > 0.0 and diff.y <= 0.0 and absf(diff.x) < 280.0 and not game.rocket.is_dead:
		passed = true
		game.ring_passed()
		var tween := create_tween().set_parallel()
		tween.tween_property(self, "scale", Vector2(1.7,1.5), 0.24)
		tween.tween_property(self, "modulate:a", 0.0, 0.24)
		tween.chain().tween_callback(queue_free)
	previous_y = diff.y
	queue_redraw()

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
		var y := 36.0 - j * 57.0 - sin(pulse*5.0)*12.0
		var points := PackedVector2Array([Vector2(-55,y), Vector2(0,y-33),Vector2(55,y)])
		draw_polyline(points,Color("14527a"),25,true)
		draw_polyline(points,Color("a7fff5"),14,true)
