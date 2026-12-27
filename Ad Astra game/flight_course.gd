extends Node2D
# One canvas item draws all visible stars. Gates and rocks keep their own behaviours.
const STAR := preload("res://star.png")
const SPARK := preload("res://effect_star (1) (1).png")
const PICKUP := preload("res://laserSmall_003.ogg")
const ROCKS := [preload("res://asteroid1.tscn"), preload("res://asteroid_2.tscn"),
	preload("res://asteroid_3.tscn"), preload("res://asteroid_4.tscn"), preload("res://grey_meteor1.tscn"),
	preload("res://grey_meteor_2.tscn"), preload("res://grey_meteor_3.tscn"), preload("res://grey_meteor_4.tscn")]
const GATE := preload("res://flight_gate.gd")
const FIRST_Y := -750.0
const SPACING := 3800.0
const ROCK_PERIOD := 9 # 1,140 metres between rocks, always clear of the six-row gate cycle.
const MIN_ROCK_X := 580.0 # 140 drift + 304 rotating nose + 110 rock + 26 clearance.
const ROCK_EDGE := 295.0 # Drift, sprite radius and edge clearance.
const ROCK_GAP := 2450.0 # Between the highest star (1,500) and the next line (3,800).
const FLASH_TIME := 0.26
# Layout coordinates in units of 100 world pixels. Positive Y points up the course.
const PATTERNS := [
	[Vector2(0,0), Vector2(0,3), Vector2(0,6), Vector2(0,9), Vector2(0,12)], # vertical
	[Vector2(0,0), Vector2(0,3), Vector2(0,6), Vector2(-4,7), Vector2(-2,9), Vector2(0,11), Vector2(2,9), Vector2(4,7)], # arrow
	[Vector2(0,0), Vector2(-3,3), Vector2(0,6), Vector2(3,9), Vector2(0,12), Vector2(-3,15)], # wave
	[Vector2(0,0), Vector2(-2,3), Vector2(-4,6), Vector2(-2,9), Vector2(0,12), Vector2(2,9), Vector2(4,6), Vector2(2,3)], # diamond
	[Vector2(-4,0), Vector2(-2,3), Vector2(0,6), Vector2(2,9), Vector2(4,12)], # ramp
	[Vector2(-4,0), Vector2(-2,3), Vector2(0,6), Vector2(2,9), Vector2(4,12), Vector2(4,0), Vector2(2,3), Vector2(-2,9), Vector2(-4,12)], # X
	[Vector2(-3,0), Vector2(3,0), Vector2(-3,4), Vector2(3,4), Vector2(-3,8), Vector2(3,8), Vector2(-3,12), Vector2(3,12)], # twin lanes
	[Vector2(-4,0), Vector2(-4,3), Vector2(-4,6), Vector2(0,6), Vector2(4,6), Vector2(4,9), Vector2(4,12)], # step
	[Vector2(-4,0), Vector2(0,0), Vector2(4,0), Vector2(-2,3), Vector2(2,3), Vector2(0,6), Vector2(-2,9), Vector2(2,9), Vector2(-4,12), Vector2(0,12), Vector2(4,12)], # hourglass
	[Vector2(-5,5), Vector2(-4,2), Vector2(0,0), Vector2(4,2), Vector2(5,5), Vector2(4,8), Vector2(0,10), Vector2(-4,8)], # circle
	[Vector2(0,0), Vector2(0,3), Vector2(0,6), Vector2(0,9), Vector2(0,12), Vector2(-3,6), Vector2(-6,6), Vector2(3,6), Vector2(6,6)], # cross
	[Vector2(-5,0), Vector2(-2,3), Vector2(1,6), Vector2(1,9), Vector2(4,10), Vector2(5,13), Vector2(2,14)], # dipper
	[Vector2(3,0), Vector2(-1,1), Vector2(-4,4), Vector2(-5,8), Vector2(-3,12), Vector2(1,14), Vector2(4,13), Vector2(-1,10), Vector2(-2,7), Vector2(0,4)], # crescent
	[Vector2(-5,0), Vector2(-3,4), Vector2(-1,1), Vector2(0,7), Vector2(2,10), Vector2(0,13), Vector2(-2,10), Vector2(4,1)], # comet
	[Vector2(0,0), Vector2(-4,2), Vector2(-5,6), Vector2(-4,10), Vector2(0,12), Vector2(4,10), Vector2(5,6), Vector2(4,3), Vector2(1,4), Vector2(-1,7)], # spiral
	[Vector2(-6,4), Vector2(-3,5), Vector2(0,6), Vector2(3,7), Vector2(6,8), Vector2(-2,2), Vector2(2,3), Vector2(-2,9), Vector2(2,10)] # Saturn
]
# Cycle instead of pure random so players see every shape in the altitude band.
const ZONE_PATTERNS := [
	[0, 1, 2, 3, 4], [2, 5, 6, 1, 7], [8, 2, 5, 9], [10, 4, 7, 8],
	[9, 11, 6, 14], [12, 3, 9, 11], [13, 5, 14, 8], [14, 10, 12, 6],
	[15, 9, 13, 11], [11, 12, 13, 14, 15, 8, 10]
]
var next_y := FIRST_Y
var row := 0
var rng := RandomNumberGenerator.new()
var stars := PackedVector2Array()
var flashes := PackedVector3Array()
var sound := AudioStreamPlayer.new()
var previous := Vector2.ZERO
@onready var game = get_parent()

func _ready() -> void:
	rng.randomize()
	sound.stream = PICKUP
	sound.bus = &"Sounds"
	sound.volume_db = -20.0
	sound.max_polyphony = 4
	add_child(sound)

func _physics_process(dt: float) -> void:
	var rocket = game.rocket
	if rocket.is_dead:
		if not flashes.is_empty():
			flashes.clear()
			queue_redraw()
		return
	_stream(game.camera.position.y)
	if rocket.click_count > 0:
		_collect(rocket, dt)
	previous = rocket.position

func _stream(y: float) -> void:
	if next_y < y - 9500.0:
		return
	if next_y > y + 4500.0:
		row = maxi(0, floori((FIRST_Y - y) / SPACING))
		next_y = FIRST_Y - row * SPACING
	for i in range(stars.size() - 1, -1, -1):
		if stars[i].y > y + 5300.0:
			stars.remove_at(i)
	for child in get_children():
		if child is Node2D and child.position.y > y + 5300.0:
			child.queue_free()
	while next_y >= y - 9500.0:
		_spawn_row()
	queue_redraw()

func pattern_for(index: int) -> int:
	var meters := floori((game.START_Y - FIRST_Y + index * SPACING) / game.UNITS_PER_METER)
	var choices: Array = ZONE_PATTERNS[Career.zone_index(meters)]
	# Every sixth row contains a gate instead of a pattern.
	var rank := index - floori((index + 3) / 6.0)
	return choices[rank % choices.size()]

func _spawn_row() -> void:
	var half_screen: float = get_viewport_rect().size.x * 0.5 / game.camera.zoom.x
	var margin := minf(1.0, half_screen / 1100.0)
	var lane := rng.randf_range(-500, 500) * margin
	var mirror := -1.0 if rng.randi_range(0, 1) == 1 else 1.0
	if row == 0:
		lane = 0.0
	if row % 6 == 2:
		lane = 0.0 if row == 2 else rng.randf_range(-590,590) * margin
		var gate := GATE.new()
		gate.position = Vector2(lane, next_y - 1350)
		add_child(gate)
		for i in 3:
			stars.append(Vector2(lane, next_y - i * 320))
	else:
		var scale_x := margin * mirror * 100.0
		for point in PATTERNS[pattern_for(row)]:
			stars.append(Vector2(lane + point.x * scale_x, next_y - point.y * 100.0))
		if row % ROCK_PERIOD == 0 and _can_place_rock(next_y - ROCK_GAP):
			var variant := rng.randi_range(0,3) + (4 if next_y < -900000 else 0)
			var rock = ROCKS[variant].instantiate()
			# Keep the middle open even at the closest point of the lateral drift.
			var side := 1.0 if lane < 0.0 else -1.0
			var x := rng.randf_range(MIN_ROCK_X, minf(755.0, half_screen - ROCK_EDGE))
			rock.position = Vector2(side * x, next_y - ROCK_GAP)
			rock.direction = rng.randf_range(-1,1)
			add_child(rock)
	row += 1
	next_y -= SPACING

func _can_place_rock(y: float) -> bool:
	# The camera streams ahead. Neither the record nor a preloaded row unlocks hazards.
	var orbit: int = Career.zones[4].height
	if game.altitude <= orbit or get_viewport_rect().size.x * 0.5 / game.camera.zoom.x < MIN_ROCK_X + ROCK_EDGE:
		return false
	var limit: float = game.START_Y - (orbit + 1) * game.UNITS_PER_METER
	if game.rocket.position.y > limit or y > limit:
		return false
	# On a camera jump skip late spawns instead of materialising a rock in view.
	var top: float = game.camera.position.y + game.camera.offset.y - get_viewport_rect().size.y * 0.5 / game.camera.zoom.y
	return y < top - 240.0

func _collect(rocket, dt: float) -> void:
	var center: Vector2 = rocket.position
	var magnet := float(rocket.magnet_area.scale.x) * 8.0 + 56.0 if rocket.is_magnet_active else 0.0
	var reach := maxf(420.0, magnet)
	var step: float = (rocket.velocity.length() + 2500.0) * dt
	var axis := Vector2.DOWN.rotated(rocket.rotation)
	var travel := previous.distance_squared_to(center)
	var dirty := not flashes.is_empty()
	for i in range(flashes.size() - 1, -1, -1):
		var flash := flashes[i]
		flash.z -= dt
		if flash.z > 0.0:
			flashes[i] = flash
		else:
			flashes.remove_at(i)
	var collected := false
	for i in range(stars.size() - 1, -1, -1):
		var point := stars[i]
		if absf(point.y - center.y) > reach or absf(point.x - center.x) > reach:
			continue
		if magnet > 0.0 and point.distance_squared_to(center) <= magnet * magnet:
			point = point.move_toward(center, step)
			stars[i] = point
			dirty = true
		# Shaft and fins match the two original capsule shapes, inflated by star radius.
		var offset := point - center
		var shaft := axis * clampf(offset.dot(axis), -238, 238)
		if offset.distance_squared_to(shaft) > 122 * 122 and offset.distance_squared_to(axis * 180.0) > 184 * 184:
			# At high speed, sweep the centre, but never bridge a screen wrap.
			if travel < 120 * 120 or travel > 450 * 450 or point.distance_squared_to(
					Geometry2D.get_closest_point_to_segment(point, previous, center)) > 122 * 122:
				continue
		flashes.append(Vector3(point.x, point.y, FLASH_TIME))
		stars.remove_at(i)
		game.picked_up_star()
		collected = true
	if collected:
		sound.play()
	if dirty or collected:
		queue_redraw()

func _draw() -> void:
	for point in stars:
		draw_texture_rect(STAR, Rect2(point - Vector2(52,49), Vector2(104,98)), false)
	for flash in flashes:
		var opacity := flash.z / FLASH_TIME
		var size := Vector2(106,79) * (2.1 - opacity)
		draw_texture_rect(SPARK, Rect2(Vector2(flash.x,flash.y) - size * 0.5, size), false, Color(1,1,1,opacity))
