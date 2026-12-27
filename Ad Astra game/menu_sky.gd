extends Control
## Animated sky spans the viewport independently of the centered menu.

const CLOUDS = [
	preload("res://cloud4.png"), preload("res://cloud5.png"),
	preload("res://cloud6.png"), preload("res://cloud7.png"),
	preload("res://cloud8.png")
]
const HORIZON = preload("res://cloudLayer1.png")
const MOON = preload("res://moonFull.png")

var sky := GradientTexture2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.gradient = Gradient.new()
	sky.gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	sky.gradient.colors = PackedColorArray([Color("78bdee"), Color("cfeffc"), Color("fff1d2")])
	sky.fill_to = Vector2.DOWN
	sky.width = 4
	sky.height = 512
	resized.connect(queue_redraw)
	# Position each cloud relative to the center so tablets keep both banks.
	var places := [Vector2(-546, 564), Vector2(525, 890), Vector2(-554, 1180),
			Vector2(531, 1460), Vector2(-540, 1730)]
	for i in CLOUDS.size():
		var cloud := Sprite2D.new()
		cloud.texture = CLOUDS[i]
		var anchor := Control.new()
		add_child(anchor)
		anchor.set_anchors_preset(Control.PRESET_CENTER_TOP)
		anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor.add_child(cloud)
		cloud.position = places[i]
		var drift := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		drift.tween_property(cloud, "position:x", places[i].x * 0.85, 8.0 + i)
		drift.tween_property(cloud, "position:x", places[i].x, 8.0 + i)


func _draw() -> void:
	draw_texture_rect(sky, Rect2(Vector2.ZERO, size), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1321
	for i in range(int(size.x * 0.08)):
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y * 0.74)
		var r := rng.randf_range(2, 6)
		var tint := Color(1, 1, 1, rng.randf_range(0.35, 0.95))
		if i % 6 == 0:
			draw_colored_polygon(PackedVector2Array([
				p + Vector2.UP * r * 3, p + Vector2(0.65, -0.65) * r,
				p + Vector2.RIGHT * r * 2, p + Vector2(0.65, 0.65) * r,
				p + Vector2.DOWN * r * 3, p + Vector2(-0.65, 0.65) * r,
				p + Vector2.LEFT * r * 2, p + Vector2(-0.65, -0.65) * r
			]), tint)
		else:
			draw_circle(p, r, tint)
	draw_texture(MOON, Vector2(size.x / 2 + 196, 478), Color(1, 1, 1, 0.9))
	var tile_width := float(HORIZON.get_width())
	for i in ceili(size.x / tile_width):
		draw_texture(HORIZON, Vector2(tile_width * i, size.y - HORIZON.get_height()))
