extends "res://menu_page.gd"

var _debounce := Timer.new()

func _ready() -> void:
	setup("Настройки")
	_debounce.one_shot = true
	_debounce.wait_time = 0.28
	_debounce.timeout.connect(Events.save_settings)
	add_child(_debounce)
	var audio := panel(page, Rect2(52, 422, 860, 502))
	_slider(audio, 34, "Музыка", "music", "MusicSlider")
	_slider(audio, 268, "Звуки", "sounds", "SoundSlider")
	if Career.selected_trail != 0:
		_toggle(973, "След ракеты", "trail", "TrailToggle")
	else:
		var shop := button(Rect2(52,973,860,174), "Следы в ангаре", MINT, 44)
		shop.name = "TrailShop"
		shop.pressed.connect(func():
			get_tree().set_meta("open_trails",true)
			get_tree().change_scene_to_file("res://main_menu.tscn")
		)
	_toggle(1185, "Вибрация", "vibration", "VibrationToggle")
	_toggle(1397, "Тряска камеры", "shake", "ShakeToggle")
	_toggle(1609, "Вспышки", "flashes", "FlashToggle")
	var done := button(Rect2(52, 1890, 860, 184), "Готово", GOLD, 60)
	done.name = "DoneButton"
	done.pressed.connect(_back)

func _slider(parent: Control, y: int, title: String, key: String, node_name: String) -> void:
	label(parent, Rect2(48, y, 560, 80), title, 46, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var counter := label(parent, Rect2(592, y, 220, 80), "", 43, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = Events.get(key)
	counter.text = "%d%%" % roundi(slider.value * 100.0)
	var bar := style(Color("cedeed"), 22)
	bar.content_margin_top = 18
	bar.content_margin_bottom = 18
	slider.add_theme_stylebox_override("slider", bar)
	var filled := bar.duplicate() as StyleBoxFlat
	filled.bg_color = GOLD
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	var knob := GradientTexture2D.new()
	knob.gradient = Gradient.new()
	knob.gradient.offsets = PackedFloat32Array([0.0, 0.72, 0.75, 0.95, 0.98])
	knob.gradient.colors = PackedColorArray([PAPER, PAPER, INK, INK, Color(INK, 0.0)])
	knob.width = 74
	knob.height = 74
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5, 0.5)
	knob.fill_to = Vector2(1.0, 0.5)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	slider.position = Vector2(38, y + 71)
	slider.size = Vector2(784, 132)
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(slider)
	slider.value_changed.connect(func(value: float):
		counter.text = "%d%%" % roundi(value * 100.0)
		Events.set(key, value)
		Events.apply_volume()
		_debounce.start()
	)
	if key == "sounds":
		slider.drag_ended.connect(func(changed: bool):
			if changed:
				$Preview.play()
		)

func _toggle(y: int, title: String, key: String, node_name: String) -> void:
	var row := button(Rect2(52, y, 860, 174), "", PAPER, 45)
	row.name = node_name
	row.toggle_mode = true
	row.button_pressed = Events.get(key)
	row.add_theme_stylebox_override("pressed", style(PAPER, 43, 10))
	row.add_theme_stylebox_override("hover_pressed", style(PAPER, 43, 10))
	label(row, Rect2(45, 18, 552, 138), title, 44, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var track := panel(row, Rect2(622, 37, 190, 100), MINT, 50, 0)
	var knob := panel(track, Rect2(10, 10, 80, 80), INK, 40, 0)
	_render_switch(track, knob, row.button_pressed)
	row.toggled.connect(func(enabled: bool):
		Events.set(key, enabled)
		Events.save_settings()
		if key == "trail":
			Events.trail_setting_changed.emit(enabled)
		if key == "vibration" and enabled and OS.has_feature("mobile"):
			Input.vibrate_handheld(20)
		_render_switch(track, knob, enabled)
	)

func _render_switch(track: Panel, knob: Panel, enabled: bool) -> void:
	track.add_theme_stylebox_override("panel", style(MINT if enabled else Color("cedeed"), 50))
	knob.position.x = 100.0 if enabled else 10.0

func _exit_tree() -> void:
	if not _debounce.is_stopped():
		Events.save_settings()
	super._exit_tree()
