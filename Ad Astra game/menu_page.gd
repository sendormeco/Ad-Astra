extends CanvasLayer
## Common sky, layout and navigation for the two companion menu screens.
const MenuSky = preload("res://menu_sky.gd")
const TITLE = preload("res://Bowler.ttf")
const INK := Color("173456")
const MUTED := Color("406389")
const PAPER := Color("fffdf5")
const GOLD := Color("ffce50")
const MINT := Color("95ead2")
const CANVAS := Vector2(964, 2200)

var page := Control.new()
var sky := MenuSky.new()
var _leaving := false
var _quit_on_back := true

func setup(title: String) -> void:
	_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	add_child(sky)
	page.name = "Page"
	page.size = CANVAS
	add_child(page)
	_resize()
	get_viewport().size_changed.connect(_resize)
	var back := button(Rect2(52, 70, 260, 126), "Назад", PAPER, 40)
	back.name = "BackButton"
	back.pressed.connect(_back)
	label(page, Rect2(52, 227, 860, 110), title, 69, INK)
	page.modulate.a = 0.3
	create_tween().tween_property(page, "modulate:a", 1.0, 0.15)

func _resize() -> void:
	var visible := get_viewport().get_visible_rect().size
	sky.size = visible
	var factor := minf(visible.x / CANVAS.x, visible.y / CANVAS.y)
	page.scale = Vector2.ONE * factor
	page.position = (visible - CANVAS * factor) / 2.0

func _back() -> void:
	if not _leaving:
		_leaving = true
		get_tree().change_scene_to_file("res://main_menu.tscn")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		_back()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_on_back

func style(tint: Color, radius: int, depth := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.set_corner_radius_all(radius)
	if depth > 0:
		box.border_color = INK
		box.set_border_width_all(5)
		box.shadow_offset = Vector2(0, depth)
		box.shadow_size = 1
		box.shadow_color = INK
	return box

func panel(parent: Control, rect: Rect2, tint := PAPER, radius := 44, depth := 8) -> Panel:
	var card := Panel.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", style(tint, radius, depth))
	card.position = rect.position
	card.size = rect.size
	parent.add_child(card)
	return card

func label(parent: Control, rect: Rect2, text: String, height: int, tint: Color,
		align := HORIZONTAL_ALIGNMENT_CENTER, title := true) -> Label:
	var item := Label.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if title:
		item.add_theme_font_override("font", TITLE)
	item.add_theme_color_override("font_color", tint)
	item.add_theme_font_size_override("font_size", height)
	item.horizontal_alignment = align
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.text = text
	item.position = rect.position
	item.size = rect.size
	parent.add_child(item)
	return item

func button(rect: Rect2, text: String, tint: Color, height: int) -> Button:
	var control := Button.new()
	control.text = text
	control.add_theme_font_override("font", TITLE)
	control.add_theme_font_size_override("font_size", height)
	for key in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		control.add_theme_color_override(key, INK)
	control.add_theme_stylebox_override("normal", style(tint, 43, 10))
	control.add_theme_stylebox_override("hover", style(tint.lightened(0.08), 43, 10))
	control.add_theme_stylebox_override("pressed", style(tint.darkened(0.06), 43, 3))
	control.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	control.position = rect.position
	control.size = rect.size
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	page.add_child(control)
	return control
