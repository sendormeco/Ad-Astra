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

@onready var game = get_parent()
@onready var camera = $"../Camera2D"
@onready var view := preload("res://ship_view.gd").new()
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
var perfect := false
var turbo_left := 0.0
var ring_left := 0.0
var precision_left := 0.0
var turn_factor := 1.0
var invulnerable := 0.0
var _flame_time := 0.0

const CENTER_ANGLE := 3.0 * PI / 180.0
const TURBO_DURATION := 3.0

func _ready() -> void:
	$Eye.visible = randi() % 100 == 0
	add_to_group("rocket")
	update_screen_bounds()
	get_viewport().size_changed.connect(update_screen_bounds)
	fuel = max_fuel
	$Sprite2D.hide()
	add_child(view)
	view.configure(Career.selected, Career.levels)
	move_child(view, 1)
	$Trace.local_coords = false
	$Trace.color = Color("fff3b7")
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
	$Trace.color_ramp = ramp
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
	turbo_left = maxf(0.0, turbo_left - delta)
	precision_left = maxf(0.0, precision_left - delta)
	ring_left = maxf(0.0, ring_left - delta)
	invulnerable = maxf(0.0, invulnerable - delta)
	if position.y > camera.max_y_position + 3000.0:
		die()
		return
	if click_count > 0:
		velocity += gravity * delta
		_flame_time += delta
		if turbo_left > 0.0 or ring_left > 0.0:
			velocity.y = move_toward(velocity.y, -speed_limit(), delta * 5600.0)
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
	$Trace.emitting = Events.trail and velocity.length_squared() > 90000
	$Trace.color = Color("7bf7ff") if turbo_left > 0.0 else Color("fff5c3")
	view.modulate.a = 0.52 if invulnerable > 0 and sin(invulnerable * 22.0) > 0.0 else 1.0
	_pulse = maxf(0.0, _pulse - delta / 0.25)
	queue_redraw()

func speed_limit() -> float:
	var steps := clampi(combo - 1, 0, MAX_BONUS_STEPS)
	var boost := 0.4 if turbo_left > 0.0 else (0.18 if ring_left > 0.0 else 0.0)
	return max_speed * (1.0 + SPEED_BONUS_STEP * steps + boost + (0.09 if precision_left > 0 else 0.0))

func through_ring() -> void:
	hide_sprites()
	fuel = mini(max_fuel, fuel + 1)
	ring_left = 1.35
	velocity.y = minf(velocity.y, -speed_limit() * 0.92)

func take_hit() -> void:
	if invulnerable > 0.0 or is_dead:
		return
	if turbo_left > 0.0:
		game.smash()
	elif armor > 1:
		armor -= 1
		invulnerable = 1.4
		game.absorb()
	else:
		die()

func _apply_thrust(angle: float) -> void:
	var in_gate := absf(angle) <= PERFECT_ANGLE
	# Двойное касание в одном проходе не тратит топливо и не даёт второе комбо.
	if in_gate and not _combo_armed:
		return
	click_count += 1
	fuel -= 1
	_last_hit = in_gate
	# The stationary launch starts a streak but precision rewards require a moving target.
	perfect = click_count > 1 and absf(angle) <= CENTER_ANGLE
	_pulse = 1.0
	var impulse := acceleration
	if in_gate:
		_combo_armed = false
		combo += 1
		best_combo = maxi(combo, best_combo)
		impulse += extra_acceleration * mini(combo, MAX_BONUS_STEPS + 1)
		if combo % 3 == 0:
			fuel = mini(fuel + 1, max_fuel)
		if combo % 5 == 0:
			turbo_left = TURBO_DURATION
		if perfect:
			precision_left = 0.55
			impulse *= 1.13
		$thurst.play()
	else:
		combo = 0
		turbo_left = 0.0
		precision_left = 0.0
		if absf(angle) > PI / 2.0:
			impulse *= 1.5
		$lil_thurst.play()
	velocity += Vector2.UP.rotated(angle) * impulse * IMPULSE_SCALE
	var flash := turbo_left <= 0.0 and ring_left <= 0.0
	ship_sprite.visible = flash
	ship_sprite2.visible = flash
	ship_sprite3.visible = flash and in_gate
	ship_sprite4.visible = flash
	ship_sprite5.visible = flash
	sprite_timer.start()
	thrust_applied.emit(combo)

func _rotate_ship(delta: float) -> void:
	var angle := wrapf(rotation, -PI, PI)
	var steer := Input.get_axis("left_move", "right_move") if control_level >= 2 else 0.0
	var speed := SPIN_SPEED * turn_factor * lerpf(0.55, 1.0, minf(velocity.length() / max_speed, 1.0))
	if not is_zero_approx(steer):
		_turn_sign = signf(steer)
		speed = absf(steer) * (2.6 + 0.6 * control_level) * turn_factor
	# Пока сектор доступен, возле вертикали вращение плавно замедляется.
	if _combo_armed:
		speed *= lerpf(0.55, 1.0, smoothstep(PERFECT_ANGLE, REARM_ANGLE, absf(angle)))
	rotation = wrapf(angle + _turn_sign * speed * delta, -PI, PI)
	if absf(rotation) >= REARM_ANGLE:
		_combo_armed = true

func _draw() -> void:
	# Контрастная дуга остаётся над ракетой, метка следует за её носом.
	if click_count > 0 and (fuel > 0 or _pulse > 0 or turbo_left > 0):
		var length := 28.0 + 26.0 * velocity.length() / max_speed + _pulse * 54.0 + 7.0 * sin(_flame_time * 39)
		var plasma := turbo_left > 0.0 or ring_left > 0.0
		if plasma:
			length *= 1.6
			_draw_flame(35, length * 1.25, Color("49e6ff", 0.27))
			for side in [-1, 1]:
				var dx := 45.0 * float(side)
				draw_set_transform(Vector2(dx, -48))
				_draw_flame(8, length * 0.32, Color("5af4ff"))
				_draw_flame(4, length * 0.2, Color.WHITE)
			draw_set_transform(Vector2.ZERO)
		_draw_flame(22, length, Color("2ed8f7") if plasma else Color("ff8429"))
		_draw_flame(13, length * 0.7, Color("b0fbff") if plasma else Color("ffea7d"))
		_draw_flame(7, length * 0.41, Color("fffdf5"))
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
	if ready:
		draw_arc(Vector2.ZERO, RADIUS, TOP - CENTER_ANGLE, TOP + CENTER_ANGLE, 10, Color("ffcf39"), 14.0, true)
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

func _draw_flame(radius: float, length: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(-radius,149),Vector2(-radius*0.86,165),
		Vector2(0,158+length),Vector2(radius*0.86,165),Vector2(radius,149)]), color)

func hide_sprites() -> void:
	for flame in [ship_sprite, ship_sprite2, ship_sprite3, ship_sprite4, ship_sprite5]:
		flame.visible = false

func _on_fuel_regen_timeout() -> void:
	if click_count > 0 and is_active and not is_dead and fuel < max_fuel:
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
	game.explode(position)
	await get_tree().create_timer(0.48, false).timeout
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
	$Trace.emitting = enabled and click_count > 0
