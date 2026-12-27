extends Node2D

const SKY := preload("res://flight_sky.gd")
const HUD := preload("res://flight_hud.gd")
const START_Y := 1631.0
const UNITS_PER_METER := 30.0
const CURSOR := preload("res://cursor_h.png")
@onready var rocket = $space_ship
@onready var camera = $Camera2D
var sky := SKY.new()
var hud := HUD.new()
var altitude := 0
var peak := 0
var score := 0
var pickups := 0
var hits := 0
var perfect := 0
var turbos := 0
var rings := 0
var shattered := 0
var zone := 0
var flight_id := 0
var finished := false
var paused := false
var receipt: Dictionary = {}
var _shake_left := 0.0
var _hud_tick := 0

func _ready() -> void:
	Input.set_custom_mouse_cursor(CURSOR)
	var backdrop := CanvasLayer.new()
	backdrop.layer = -5
	add_child(backdrop)
	backdrop.add_child(sky)
	for item in [$TextureRect, $TextureRect2]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.bind_game(self)
	rocket.thrust_applied.connect(_on_thrust_applied)
	apply_loadout()
	hud.update_values()

func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)
	if paused:
		get_tree().paused = false

func apply_loadout() -> void:
	if rocket.click_count > 0:
		return
	var profile: Dictionary = Career.ships[Career.selected]
	var levels := Career.levels
	# 1.11 started at 107% of the scene impulse. Reduce that launch by 20%.
	var engine_steps := int(levels.engine) - 1
	var thrust_gain := 0.18 * mini(engine_steps, 1) + 0.10 * clampi(engine_steps-1, 0, 1) + 0.04 * maxi(engine_steps-2, 0)
	var limit_gain := 0.05 * mini(engine_steps, 1) + 0.03 * clampi(engine_steps-1, 0, 1) + 0.01 * maxi(engine_steps-2, 0)
	var engine_factor := 0.856 * (1.0 + thrust_gain) * float(profile.thrust)
	var fuel_steps := int(levels.fuel) - 1
	rocket.max_fuel = 10 + fuel_steps + mini(fuel_steps, 1) * 3 + clampi(fuel_steps-1, 0, 1) + int(profile.fuel)
	rocket.fuel = rocket.max_fuel
	rocket.acceleration = rocket.base_acceleration * engine_factor
	rocket.extra_acceleration = rocket.base_extra_acceleration * engine_factor
	rocket.max_speed = 5950.0 * (1.0 + limit_gain)
	rocket.fuel_regen_amount = floori(int(levels.fuel) / 10.0)
	rocket.control_level = int(levels.control)
	rocket.turn_factor = float(profile.turn)
	rocket.armor = int(levels.armor) + int(profile.armor)
	rocket.is_magnet_active = int(levels.magnet) > 1 or float(profile.magnet) > 1.0
	var radius := (95 + 50 * (int(levels.magnet)-1)) * float(profile.magnet)
	rocket.magnet_area.scale = Vector2.ONE * radius if rocket.is_magnet_active else Vector2.ONE
	enable_turns(true)
	rocket.view.configure(Career.selected, levels)

func _physics_process(dt: float) -> void:
	if finished:
		return
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - dt)
		camera.offset = Vector2(0,-300) + Vector2(sin(_shake_left*94),cos(_shake_left*128))*_shake_left*85.0
	if rocket.click_count == 0 or rocket.is_dead:
		return
	altitude = maxi(0, floori((START_Y - rocket.position.y) / UNITS_PER_METER))
	peak = maxi(peak, altitude)
	_recalculate_score()
	sky.set_altitude(float(altitude))
	var next_zone := Career.zone_index(peak)
	if next_zone > zone:
		zone = next_zone
		hud.popup(Career.zones[zone].name, true)
		if zone == 4:
			_transition_music()
	# Limit text layout and reshaping to 15 Hz. Physics and input stay at 60 Hz.
	_hud_tick += 1
	if _hud_tick >= 4:
		hud.update_values()
		_hud_tick = 0

func _transition_music() -> void:
	var track = $AudioStreamPlayer4 if randf() < 0.01 else $AudioStreamPlayer3
	track.volume_db = -62.0
	track.play()
	var fade := create_tween().set_parallel()
	fade.tween_property($AudioStreamPlayer, "volume_db", -62.0, 1.4)
	fade.tween_property(track, "volume_db", 0.0, 1.4)
	fade.chain().tween_callback($AudioStreamPlayer.stop)

func _on_thrust_applied(streak: int) -> void:
	if rocket.click_count == 1:
		flight_id = Career.begin_flight()
		rocket.fuel_regen_timer.start()
		hud.launch()
	if streak > 0:
		hits += 1
		if rocket.click_count > 1:
			hud.flash_screen(0.44 if rocket.perfect else 0.32)
	if rocket.perfect:
		perfect += 1
	if streak > 0 and streak % 5 == 0:
		turbos += 1
		_feedback(0.23, 55)
	elif rocket.perfect:
		_feedback(0.1, 16)
	hud.thrust(streak, rocket.perfect)
	hud.update_values()

func enable_turns(active: bool) -> void:
	camera.show_steering(active and rocket.control_level > 1 and not rocket.is_dead)

func _feedback(strength: float, msec: int) -> void:
	if Events.shake:
		_shake_left = strength
	if Events.vibration and OS.has_feature("mobile"):
		Input.vibrate_handheld(msec)

func picked_up_star() -> void:
	pickups += 1
	hud.count.text = str(pickups)

func ring_passed() -> void:
	rings += 1
	rocket.through_ring()
	hud.popup("Кольцо  +1 к топливу")
	_feedback(0.1,20)

func smash() -> void:
	shattered += 1
	hud.popup("Астероид  +100")
	_feedback(0.14,25)

func absorb() -> void:
	hud.popup("Удар в броню")
	_feedback(0.18,30)

func burst(where: Vector2, tint: Color) -> void:
	var particles := CPUParticles2D.new()
	add_child(particles)
	particles.global_position = where
	particles.z_index = 4
	particles.texture = preload("res://spark_01.png")
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.lifetime = 0.42
	particles.amount = 18
	particles.spread = 180.0
	particles.gravity = Vector2(0,220)
	particles.initial_velocity_min = 280
	particles.initial_velocity_max = 1210
	particles.scale_amount_min = 0.05
	particles.scale_amount_max = 0.15
	particles.color = tint
	particles.finished.connect(particles.queue_free)
	particles.restart()

func _recalculate_score() -> void:
	score = floori(peak * 0.9) + pickups * 10 + rings * 50 + perfect * 12 + shattered * 100

func explode(where: Vector2) -> void:
	# Persist before the animation, even if Android suspends the game mid-explosion.
	_bank()
	hud.flash_screen(0.45)
	burst(where, Color("ffd361"))
	_feedback(0.24,75)
	enable_turns(false)
	hud.pause_button.hide()
	var boom := AudioStreamPlayer.new()
	boom.stream = preload("res://explosionCrunch_000.ogg")
	boom.bus = "Sounds"
	boom.volume_db = -14
	add_child(boom)
	boom.play()

func _bank() -> void:
	if receipt.get("saved",false) or flight_id == 0:
		return
	_recalculate_score()
	receipt = Career.finish_flight({"id": flight_id,"score":score,"altitude":peak,
		"combo":rocket.best_combo,"stars":pickups,"perfect":perfect,"turbo":turbos,
		"rings":rings,"hits":hits,"taps":rocket.click_count})
	if receipt.saved and RecordsManager.is_new_record(score):
		RecordsManager.add_record(score)

func rocked_died() -> void:
	if finished:
		return
	finished = true
	_bank()
	hud.results()

func set_paused(value: bool) -> void:
	if finished or rocket.is_dead or paused == value:
		return
	paused = value
	rocket.is_active = not value
	rocket._pending_thrust = false
	enable_turns(not value)
	get_tree().paused = value
	hud.pause_overlay(value)

func navigate(target: String) -> void:
	# A restart just after launch is a cancelled attempt, not a completed mission.
	if flight_id != 0 and (rocket.is_dead or peak >= 100 or rocket.click_count > 1):
		_bank()
		if not receipt.get("saved",false):
			hud.save_failed()
			return
	get_tree().paused = false
	paused = false
	if target == "restart":
		get_tree().reload_current_scene()
	else:
		if target == "hangar":
			get_tree().set_meta("open_hangar",true)
		get_tree().change_scene_to_file("res://main_menu.tscn")
