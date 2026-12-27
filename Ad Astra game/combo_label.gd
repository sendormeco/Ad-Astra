extends Label

const INK := Color("102b46")
const MINT := Color("3df6af")
var _pop: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 60)
	add_theme_color_override("font_outline_color", INK)
	add_theme_constant_override("outline_size", 16)
	add_theme_constant_override("shadow_offset_x", 0)
	add_theme_constant_override("shadow_offset_y", 4)
	text = "Нажми для старта"
	position = Vector2(-490, -1040)
	size = Vector2(980, 145)
	pivot_offset = size * 0.5

func show_streak(streak: int) -> void:
	if _pop:
		_pop.kill()
	visible = true
	modulate = Color.WHITE
	if streak == 0:
		text = "Мимо"
		add_theme_color_override("font_color", Color("ffaf68"))
		add_theme_font_size_override("font_size", 68)
	else:
		text = "Точно!" if streak == 1 else "Комбо x%d" % streak
		var warmth := clampf((streak - 2) / 4.0, 0.0, 1.0)
		add_theme_color_override("font_color", MINT.lerp(Color("ffdd61"), warmth))
		add_theme_font_size_override("font_size", 96)
	scale = Vector2.ONE * 0.85
	_pop = create_tween()
	_pop.tween_property(self, "scale", Vector2.ONE * 1.07, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pop.tween_property(self, "scale", Vector2.ONE, 0.13)
	if streak <= 1:
		_pop.tween_interval(0.35)
		_pop.tween_property(self, "modulate:a", 0.0, 0.18)
