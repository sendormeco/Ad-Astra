extends Node

signal trail_setting_changed(enabled: bool)
var trail := true
var vibration := true
var shake := true
var music := 1.0
var sounds := 1.0

func _ready() -> void:
	if FileAccess.file_exists("user://settings.dat"):
		var f := FileAccess.open("user://settings.dat", FileAccess.READ)
		if f:
			var data = f.get_var()
			if data is Dictionary:
				music = clampf(float(data.get("music_volume", 1.0)),0,1)
				sounds = clampf(float(data.get("sound_volume", 1.0)),0,1)
				trail = bool(data.get("trail_enabled",true))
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
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(value,0.001)))

func save_settings() -> void:
	var f := FileAccess.open("user://settings.dat", FileAccess.WRITE)
	if f:
		f.store_var({"music_volume":music, "sound_volume":sounds, "trail_enabled":trail,
			"shake":shake, "vibration":vibration})
		f.close()
