extends Camera2D

@export var rocket: CharacterBody2D
@export var otstup := 1100.0
@export var max_y_position: float

func _ready() -> void:
	position.y = rocket.position.y + 100.0
	max_y_position = position.y
	get_viewport().size_changed.connect(_layout_buttons)
	_layout_buttons()

func _layout_buttons() -> void:
	# Учитываем смещение камеры и масштаб родителя при любом соотношении сторон.
	var half_view := get_viewport_rect().size * 0.5 / zoom / scale
	var center := offset / scale
	var bottom := center.y + half_view.y - 245.0
	$LeftButton.position = Vector2(center.x - half_view.x + 45.0, bottom)
	$RightButton.position = Vector2(center.x + half_view.x - 205.0, bottom)

func is_steering_tap(point: Vector2) -> bool:
	for button in [$LeftButton, $RightButton]:
		if button.is_visible_in_tree():
			var local: Vector2 = button.get_global_transform_with_canvas().affine_inverse() * point
			if Rect2(Vector2.ZERO, button.texture_normal.get_size()).has_point(local):
				return true
	return false

func _physics_process(delta: float) -> void:
	if rocket.click_count == 0 or rocket.is_dead or rocket.velocity.y >= 0.0:
		return
	var speed := absf(rocket.velocity.y / 200.0 - 2.0) + 1.0
	var target := rocket.position.y - otstup
	max_y_position = minf(max_y_position, lerpf(position.y, target, 1.0 - exp(-0.26 * speed * delta)))
	position.y = max_y_position
