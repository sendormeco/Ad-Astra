extends CharacterBody2D

signal thrust_applied(streak: int)

# Старые параметры сцены задавали ускорение за кадр при 60 FPS.
# Импульс одного нажатия теперь не зависит от времени кадра.
const IMPULSE_SCALE := 1.0 / 60.0
const PERFECT_ANGLE := 14.0 * PI / 180.0
const REARM_ANGLE := 30.0 * PI / 180.0
const SPIN_SPEED := 5.6
const SPEED_BONUS_STEP := 0.05
const MAX_BONUS_STEPS := 5

@export var kvadrat: Sprite2D
@export var acceleration := 220000.0
@export var extra_acceleration := 120000.0
@export var max_speed := 7000.0
@export var friction := 0
@export var x_friction := 400
@export var gravity := Vector2(0, 1300)
@export var max_fuel := 10
@export var fuel: int
@export var fuel_regen_amount := 0
@export var fuel_regen_time := 5.0
@export var armor := 0
@export var is_magnet_active := false
@export var magnet_area: Area2D
@export var magnet_collision: CollisionShape2D
@export var ship_sprite: Sprite2D
@export var ship_sprite2: Sprite2D
@export var ship_sprite3: Sprite2D
@export var ship_sprite4: Sprite2D
@export var ship_sprite5: Sprite2D
@export var white_screen: ColorRect
@export var flash_duration := 0.5

@onready var game = get_parent()
@onready var camera = $"../Camera2D"
@onready var trail_toggle: Button = $"../TrailToggle"
@onready var base_acceleration := acceleration
@onready var base_extra_acceleration := extra_acceleration
@onready var sprite_timer := Timer.new()
@onready var fuel_regen_timer := Timer.new()

var combo := 0
var best_combo := 0
var click_count := 0
var is_active := true
var is_dead := false
var control_level := 1
var screen_width: float
var _turn_sign := 1.0
var _combo_armed := true
var _pending_thrust := false
var _tap_angle := 0.0
var _pulse := 0.0
var _last_hit := false

func _ready() -> void:
	$Eye.visible = randi() % 100 == 0
	add_to_group("rocket")
	update_screen_bounds()
	get_viewport().size_changed.connect(update_screen_bounds)
	fuel = max_fuel
	white_screen.visible = false
	sprite_timer.one_shot = true
	sprite_timer.wait_time = 0.2
	sprite_timer.timeout.connect(hide_sprites)
	add_child(sprite_timer)
	hide_sprites()
	fuel_regen_timer.wait_time = fuel_regen_time
	fuel_regen_timer.timeout.connect(_on_fuel_regen_timeout)
	add_child(fuel_regen_timer)
	fuel_regen_timer.start()
	$Trace.emitting = false
	Events.trail_setting_changed.connect(_update_trail)

func _unhandled_input(event: InputEvent) -> void:
	if not is_active or is_dead or fuel <= 0 or Engine.time_scale <= 0 or _pending_thrust:
		return
	# Событие мыши, созданное из касания, не должно дать второй импульс.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			return
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed or event.canceled:
			return
	else:
		return
	# TouchScreenButton не всегда поглощает исходное событие. Пальцем
	# можно удерживать стрелку и одновременно давать тягу другим пальцем.
	if camera.is_steering_tap(event.position):
		return
	# Угол берём при касании, а не после очередного шага вращения.
	_tap_angle = wrapf(rotation, -PI, PI)
	_pending_thrust = true
	get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not is_active or is_dead or delta <= 0.0:
		_pending_thrust = false
		return
	if position.y > camera.max_y_position + 3000.0:
		die()
		return
	if click_count > 0:
		velocity += gravity * delta
	if _pending_thrust:
		_pending_thrust = false
		if fuel > 0:
			_apply_thrust(_tap_angle)
	if click_count == 0:
		return

	_rotate_ship(delta)
	velocity = velocity.limit_length(speed_limit())
	velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	velocity.x = move_toward(velocity.x, 0.0, x_friction * delta)
	move_and_slide()
	if absf(position.x) > screen_width:
		position.x = wrapf(position.x, -screen_width, screen_width)
	if global_position.y < -kvadrat.max_height:
		$Trace.emitting = false
	_pulse = maxf(0.0, _pulse - delta / 0.25)
	queue_redraw()

func speed_limit() -> float:
	var steps := clampi(combo - 1, 0, MAX_BONUS_STEPS)
	return max_speed * (1.0 + SPEED_BONUS_STEP * steps)

func _apply_thrust(angle: float) -> void:
	var perfect := absf(angle) <= PERFECT_ANGLE
	# Двойное касание в одном проходе не тратит топливо и не даёт второе комбо.
	if perfect and not _combo_armed:
		return
	click_count += 1
	fuel -= 1
	_last_hit = perfect
	_pulse = 1.0
	$Trace.emitting = trail_toggle.button_pressed and global_position.y >= -kvadrat.max_height
	var impulse := acceleration
	if perfect:
		_combo_armed = false
		combo += 1
		best_combo = maxi(combo, best_combo)
		impulse += extra_acceleration * mini(combo, MAX_BONUS_STEPS + 1)
		$thurst.play()
	else:
		combo = 0
		if absf(angle) > PI / 2.0:
			impulse *= 1.5
		$lil_thurst.play()
	velocity += Vector2.UP.rotated(angle) * impulse * IMPULSE_SCALE
	ship_sprite.visible = true
	ship_sprite2.visible = true
	ship_sprite3.visible = perfect
	ship_sprite4.visible = true
	ship_sprite5.visible = true
	sprite_timer.start()
	thrust_applied.emit(combo)

func _rotate_ship(delta: float) -> void:
	var angle := wrapf(rotation, -PI, PI)
	var steer := Input.get_axis("left_move", "right_move")
	var speed := SPIN_SPEED * lerpf(0.55, 1.0, minf(velocity.length() / max_speed, 1.0))
	if not is_zero_approx(steer):
		_turn_sign = signf(steer)
		speed = absf(steer) * (2.6 + 0.6 * control_level)
	# Пока сектор доступен, возле вертикали вращение плавно замедляется.
	if _combo_armed:
		speed *= lerpf(0.55, 1.0, smoothstep(PERFECT_ANGLE, REARM_ANGLE, absf(angle)))
	rotation = wrapf(angle + _turn_sign * speed * delta, -PI, PI)
	if absf(rotation) >= REARM_ANGLE:
		_combo_armed = true

func _draw() -> void:
	# Контрастная дуга остаётся над ракетой, метка следует за её носом.
	var ready := _combo_armed and fuel > 0
	var aligned := ready and absf(wrapf(rotation, -PI, PI)) <= PERFECT_ANGLE
	var ink := Color("102b46")
	var mint := Color("3df6af")
	var color := mint if ready else Color("92a6b8")
	draw_set_transform(Vector2.ZERO, -rotation)
	const TOP := -PI / 2.0
	const RADIUS := 196.0
	draw_arc(Vector2.ZERO, RADIUS, TOP - PERFECT_ANGLE, TOP + PERFECT_ANGLE, 24, ink, 21.0, true)
	draw_arc(Vector2.ZERO, RADIUS, TOP - PERFECT_ANGLE, TOP + PERFECT_ANGLE, 24, color, 12.0, true)
	for edge in [-PERFECT_ANGLE, PERFECT_ANGLE]:
		var axis := Vector2.UP.rotated(edge)
		draw_line(axis * 179.0, axis * 213.0, ink, 10.0, true)
		draw_line(axis * 181.0, axis * 211.0, color, 5.0, true)
	if _pulse > 0.0:
		var tint := mint if _last_hit else Color("ff9c54")
		draw_arc(Vector2.ZERO, RADIUS + (1.0 - _pulse) * 90.0, 0, TAU, 64, Color(tint, _pulse), 6.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_colored_polygon(PackedVector2Array([Vector2(-16,-162), Vector2(0,-191), Vector2(16,-162)]), ink)
	draw_colored_polygon(PackedVector2Array([Vector2(-9,-166), Vector2(0,-183), Vector2(9,-166)]), mint if aligned else Color.WHITE)

func hide_sprites() -> void:
	for flame in [ship_sprite, ship_sprite2, ship_sprite3, ship_sprite4, ship_sprite5]:
		flame.visible = false

func _on_fuel_regen_timeout() -> void:
	if is_active and not is_dead and fuel < max_fuel:
		fuel = mini(max_fuel, fuel + fuel_regen_amount)
		queue_redraw()

func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_active = false
	_pending_thrust = false
	set_physics_process(false)
	set_process_unhandled_input(false)
	fuel_regen_timer.stop()
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
	hide()
	white_screen.color = Color(1, 0, 0)
	white_screen.modulate.a = 0.65
	white_screen.visible = true
	var tween := create_tween()
	tween.tween_property(white_screen, "modulate:a", 0.0, flash_duration)
	await tween.finished
	white_screen.color = Color.BLACK
	white_screen.modulate.a = 0.7
	game.rocked_died()

func _on_area_2d_area_entered(area: Area2D) -> void:
	if is_magnet_active and area.get_parent().is_in_group("stars"):
		area.get_parent().magneted = true

func _on_area_2d_area_exited(area: Area2D) -> void:
	if area.get_parent().is_in_group("stars"):
		area.get_parent().magneted = false

func update_screen_bounds() -> void:
	screen_width = get_viewport_rect().size.x * 0.5 / camera.zoom.x + 150.0

func _update_trail(enabled: bool) -> void:
	$Trace.emitting = enabled and click_count > 0 and global_position.y >= -kvadrat.max_height
