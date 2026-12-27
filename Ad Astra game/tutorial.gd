extends "res://menu_page.gd"

const Ship = preload("res://ship_view.gd")
const ARC := 14.0 * PI / 180.0
const CENTER := 3.0 * PI / 180.0

var _rocket := Ship.new()
var _feedback: Label
var _angle := -1.3
var _pause := 0.0

func _ready() -> void:
	setup("Как лететь")
	var pad := button(Rect2(52, 380, 860, 688), "", INK, 40)
	pad.name = "Practice"
	pad.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	pad.pressed.connect(_try_thrust)
	pad.draw.connect(_draw_target.bind(pad))
	pad.add_child(_rocket)
	_rocket.position = Vector2(430, 268)
	_rocket.configure(Career.selected, Career.levels)
	_feedback = label(pad, Rect2(22, 455, 816, 78), "Нос в дуге? Нажми!", 44, MINT)
	label(pad, Rect2(18, 535, 824, 120), "Мятная дуга ±14° — точное попадание.\nЗолотая середина ±3° — идеальное.", 39, PAPER,
		HORIZONTAL_ALIGNMENT_CENTER, false)
	_tip(1110, "Поймай ритм", "За 3 попадания подряд +1 к топливу.\nПромах сбрасывает серию и турбо.")
	_tip(1375, "Турбо", "Серия x5, x10, x15… даёт 3 с турбо.\nВ турбо можно разбивать астероиды.")
	_tip(1640, "Кольца и повороты", "Кольцо ускоряет и даёт +1 к топливу.\nУлучши руль, чтобы поворачивать.")
	var play := button(Rect2(52, 1932, 860, 166), "В полёт", GOLD, 60)
	play.name = "PlayButton"
	play.pressed.connect(func(): get_tree().change_scene_to_file("res://space_race.tscn"))

func _tip(y: int, title: String, detail: String) -> void:
	var card := panel(page, Rect2(52, y, 860, 236))
	label(card, Rect2(34, 20, 792, 66), title, 40, INK, HORIZONTAL_ALIGNMENT_LEFT)
	label(card, Rect2(34, 85, 792, 124), detail, 38, MUTED, HORIZONTAL_ALIGNMENT_LEFT, false)

func _draw_target(pad: Button) -> void:
	var center := _rocket.position
	var up := -PI / 2.0
	pad.draw_arc(center, 203, up - ARC, up + ARC, 32, MINT, 23, true)
	pad.draw_arc(center, 203, up - CENTER, up + CENTER, 12, GOLD, 29, true)
	for edge in [-ARC, ARC]:
		var axis := Vector2.UP.rotated(edge)
		pad.draw_line(center + axis * 180, center + axis * 225, MINT, 8, true)

func _process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_feedback.text = "Попробуй ещё"
			_feedback.add_theme_color_override("font_color", MINT)
		return
	_angle = wrapf(_angle + delta * lerpf(1.1, 3.5, smoothstep(ARC, ARC * 2.4, absf(_angle))), -PI, PI)
	_rocket.rotation = _angle

func _try_thrust() -> void:
	if _pause > 0.0:
		return
	_pause = 0.7
	if absf(_angle) <= CENTER:
		_feedback.text = "Идеально!"
		_feedback.add_theme_color_override("font_color", GOLD)
	elif absf(_angle) <= ARC:
		_feedback.text = "Точно!"
		_feedback.add_theme_color_override("font_color", MINT)
	else:
		_feedback.text = "Мимо"
		_feedback.add_theme_color_override("font_color", Color("ffae89"))
