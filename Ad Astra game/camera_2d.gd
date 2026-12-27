extends Camera2D

@export var rocket: CharacterBody2D
@export var otstup := 1100.0
@export var max_y_position: float

const TARGET_SIZE := 86.0
var _mouse_held := 0
var _shown := false
@onready var _buttons: Array[TouchScreenButton] = [$LeftButton, $RightButton]

func _ready() -> void:
	position.y = rocket.position.y + 100.0
	max_y_position = position.y
	get_viewport().size_changed.connect(_layout_buttons)
	for button in _buttons:
		var box := RectangleShape2D.new()
		box.size = Vector2.ONE * TARGET_SIZE
		button.shape = box
		button.shape_centered = true
		button.z_index = 8
		var disc := Panel.new()
		disc.name = "Disc"
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		disc.show_behind_parent = true
		disc.size = Vector2.ONE * TARGET_SIZE
		disc.position = (button.texture_normal.get_size() - disc.size) / 2.0
		var style := StyleBoxFlat.new()
		style.bg_color = Color("173456", 0.94)
		style.set_corner_radius_all(43)
		style.set_border_width_all(2)
		style.border_color = Color("fffdf5",0.9)
		style.shadow_color = Color("102b46", 0.75)
		style.shadow_size = 1
		style.shadow_offset = Vector2(0, 4)
		disc.add_theme_stylebox_override("panel",style)
		button.add_child(disc)
		button.pressed.connect(_paint.bind(button, true))
		button.released.connect(_paint.bind(button, false))
	_layout_buttons()
	_layout_buttons.call_deferred()
	show_steering(false)

func show_steering(active: bool) -> void:
	_shown = active
	_mouse_held = 0
	for button in _buttons:
		button.visible = active
		_paint(button, false)
	set_process_input(active)

func _paint(button: TouchScreenButton, held: bool) -> void:
	button.self_modulate = Color("ffe67a") if held else Color.WHITE
	button.get_node("Disc").self_modulate = Color("9ce6ff") if held else Color.WHITE

func _layout_buttons() -> void:
	if is_current():
		force_update_scroll()
	# Keep the original white arrows beside the tank, independent of camera zoom.
	var view := get_viewport_rect().size
	var k := minf(1.0,view.x / 964.0)
	var span := minf(view.x * 0.5 - 110.0 * k, 570.0)
	for i in _buttons.size():
		var button := _buttons[i]
		var center := Vector2(-span if i == 0 else span, 934.0 * k)
		button.scale = Vector2.ONE * (120.0 / 64.0 * k) / zoom / scale
		button.position = (Vector2(0,-300) + center / zoom) / scale - button.texture_normal.get_size() * button.scale * 0.5

func _arrow_at(point: Vector2) -> int:
	if not _shown:
		return 0
	for i in _buttons.size():
		var button := _buttons[i]
		var local := button.get_global_transform_with_canvas().affine_inverse() * point
		var centered := local - button.texture_normal.get_size() * 0.5
		if absf(centered.x) <= TARGET_SIZE * 0.5 and absf(centered.y) <= TARGET_SIZE * 0.5:
			return -1 if i == 0 else 1
	return 0

func is_steering_tap(point: Vector2) -> bool:
	return _arrow_at(point) != 0

func _input(event: InputEvent) -> void:
	# TouchScreenButton owns each finger. A physical mouse needs its own hold state.
	if event.device == InputEvent.DEVICE_ID_EMULATION or not event is InputEventMouseButton:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed and not event.canceled:
		_mouse_held = _arrow_at(event.position)
		if _mouse_held != 0:
			_paint(_buttons[0 if _mouse_held < 0 else 1],true)
			get_viewport().set_input_as_handled()
	elif _mouse_held != 0:
		_paint(_buttons[0 if _mouse_held < 0 else 1],false)
		_mouse_held = 0
		get_viewport().set_input_as_handled()

func steering() -> float:
	if not _shown:
		return 0.0
	return float(_mouse_held) if _mouse_held != 0 else Input.get_axis("left_move", "right_move")

func _physics_process(delta: float) -> void:
	if rocket.click_count == 0 or rocket.is_dead or rocket.velocity.y >= 0.0:
		return
	var speed := absf(rocket.velocity.y / 200.0 - 2.0) + 1.0
	var target := rocket.position.y - otstup
	max_y_position = minf(max_y_position, lerpf(position.y, target, 1.0 - exp(-0.26 * speed * delta)))
	position.y = max_y_position
