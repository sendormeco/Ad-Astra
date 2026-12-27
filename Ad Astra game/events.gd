extends Node

signal trail_setting_changed(enabled: bool)
var flashes := true
var _click := AudioStreamPlayer.new()
var trail := true
var vibration := true
var shake := true
var music := 1.0
var sounds := 1.0

func _ready() -> void:
	if OS.get_name() == "Windows" and DisplayServer.get_name() != "headless":
		var screen := DisplayServer.screen_get_usable_rect()
		var height := clampi(screen.size.y - 100, 440, 1040)
		var size := Vector2i(roundi(height * 0.45), height)
		get_window().size = size
		get_window().position = screen.position + (screen.size - size) / 2
	_click.bus = &"Sounds"
	_click.process_mode = Node.PROCESS_MODE_ALWAYS
	_click.max_polyphony = 3
	_click.volume_db = -7.0
	_click.stream = _switch_sound()
	add_child(_click)
	get_tree().node_added.connect(_attach_button)
	if FileAccess.file_exists("user://settings.dat"):
		var f := FileAccess.open("user://settings.dat", FileAccess.READ)
		if f:
			var data = f.get_var()
			if data is Dictionary:
				music = clampf(float(data.get("music_volume", 1.0)),0,1)
				sounds = clampf(float(data.get("sound_volume", 1.0)),0,1)
				trail = bool(data.get("trail_enabled",true))
				flashes = bool(data.get("flashes",true))
				shake = bool(data.get("shake",true))
				vibration = bool(data.get("vibration",true))
	elif FileAccess.file_exists("user://trail.setting"):
		var f := FileAccess.open("user://trail.setting", FileAccess.READ)
		if f:
			trail = bool(f.get_var())
	apply_volume()

func apply_volume() -> void:
	for key in ["Music","Sounds"]:
		var idx := AudioServer.get_bus_index(key)
		var value := music if key == "Music" else sounds
		if idx >= 0:
			AudioServer.set_bus_mute(idx, value <= 0.001)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(value,0.001)) - (3.0 if key == "Music" else 0.0))

func save_settings() -> void:
	var f := FileAccess.open("user://settings.dat", FileAccess.WRITE)
	if f:
		f.store_var({"flashes":flashes, "music_volume":music, "sound_volume":sounds, "trail_enabled":trail,
			"shake":shake, "vibration":vibration})
		f.close()

# A short double transient with a soft mechanical tail. Built once at startup.
func _switch_sound() -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var frames := PackedByteArray()
	frames.resize(2400)
	var rng := RandomNumberGenerator.new()
	rng.seed = 783
	for i in 1200:
		var t := float(i) / sample.mix_rate
		var noise := rng.randf_range(-1,1)
		var v := (0.36 * sin(TAU * 1230 * t) + 0.22 * noise) * exp(-500 * t)
		if t > 0.007:
			var u := t - 0.007
			v += (0.55 * sin(TAU * 475 * u) + 0.12 * noise) * exp(-180 * u)
		frames.encode_s16(i*2, roundi(v * 32767))
	sample.data = frames
	return sample

func _attach_button(node: Node) -> void:
	if not node is Button or node.has_meta("press_attached"):
		return
	node.set_meta("press_attached",true)
	node.button_down.connect(_button_motion.bind(node, true))
	node.button_up.connect(_button_motion.bind(node, false))

func _button_motion(button: Button, down: bool) -> void:
	if not button.is_inside_tree() or button.disabled:
		return
	if down and sounds > 0.0:
		_click.play()
	if not button.has_meta("rest_pos"):
		button.set_meta("rest_pos", button.position)
	var rest: Vector2 = button.get_meta("rest_pos")
	if button.has_meta("press_tween"):
		var old: Tween = button.get_meta("press_tween")
		if is_instance_valid(old):
			old.kill()
	button.pivot_offset = button.size * 0.5
	var motion := button.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	button.set_meta("press_tween",motion)
	if down:
		button.scale = Vector2.ONE * 0.984
		button.position.y = rest.y + 4
		motion.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		motion.tween_property(button,"scale",Vector2.ONE * 0.952,0.060)
		motion.tween_property(button,"position:y",rest.y + 9.0,0.060)
	else:
		motion.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		motion.tween_property(button,"scale",Vector2.ONE,0.15)
		motion.tween_property(button,"position:y",rest.y,0.15)
