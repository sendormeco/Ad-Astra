extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	root.size = Vector2i(720, 1600)
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _run() -> void:
	var game = load("res://space_race.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var course = game.get_node("Course")
	var rocket = game.rocket
	var career = root.get_node("Career")
	game.process_mode = Node.PROCESS_MODE_DISABLED
	course.rng.seed = 141
	course._stream(game.camera.position.y)
	var seen := {}
	var early := {}
	var unique := {}
	var valid := true
	for points in course.PATTERNS:
		unique[str(points)] = true
		for i in points.size():
			for j in i:
				if points[i].distance_to(points[j]) < 1.8:
					valid = false
	_check(valid, "Overlapping stars in a pattern")
	_check(unique.size() == course.PATTERNS.size(), "Duplicate pattern")
	for index in 1300:
		if index % 6 == 2:
			continue
		var pattern: int = course.pattern_for(index)
		var altitude := floori((game.START_Y - course.FIRST_Y + index * course.SPACING) / game.UNITS_PER_METER)
		seen[pattern] = true
		if altitude < career.zones[1].height:
			early[pattern] = true
	_check(seen.size() >= 10 and seen.size() == course.PATTERNS.size(), "Unreachable star patterns")
	_check(early.size() >= 5, "Not enough early variety")
	_check(course.stars.size() > 5 and course.get_child_count() < 5, "Per-star scene nodes leaked in")
	var start: Vector2 = rocket.position
	var before: int = game.pickups
	course.stars = PackedVector2Array([start, start + Vector2(600,0)])
	course.previous = start
	rocket.is_magnet_active = false
	course._collect(rocket, 1.0/60)
	course._collect(rocket, 1.0/60)
	_check(game.pickups == before + 1 and course.stars.size() == 1, "Star was missed or collected twice")
	_check(course.flashes.size() == 1 and course.sound.bus == &"Sounds", "Missing pickup feedback")
	rocket.is_magnet_active = true
	rocket.magnet_area.scale = Vector2(125,125)
	for i in 22:
		course._collect(rocket, 1.0/60)
	_check(course.stars.is_empty() and game.pickups == before + 2, "Magnet failed")
	rocket.is_magnet_active = false
	rocket.position.x = -1000.0
	course.previous = start + Vector2(1000,0)
	course.stars = PackedVector2Array([start])
	course._collect(rocket, 1.0/60)
	_check(course.stars.size() == 1, "Wrapping collected distant stars")
	var gate = course.GATE.new()
	course.add_child(gate)
	gate.position = Vector2(0,0)
	rocket.position = Vector2(25,145)
	gate._physics_process(1.0/60)
	rocket.position = Vector2(30,-105)
	gate._physics_process(1.0/60)
	_check(game.rings == 1 and gate.passed and not gate.is_physics_processing(), "Gate did not trigger exactly once")
	print("Patterns: ", seen.size(), ", initial zone: ", early.size())
	_test_boundary(game, course, rocket)
	await _test_density(game, course, rocket)
	await _test_collision(game, course, rocket)
	game.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	await process_frame
	print("Course tests: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func _test_boundary(game, course, rocket) -> void:
	# A streamed row may lie above the orbital boundary while the ship is still below.
	var orbit_y: float = game.START_Y - 15000.0 * game.UNITS_PER_METER
	var future := orbit_y - 10500.0
	game.peak = 50000
	game.camera.position.y = orbit_y - 600.0
	for meters in [14999, 15000]:
		game.altitude = meters
		rocket.position.y = game.START_Y - meters * game.UNITS_PER_METER
		_check(not course._can_place_rock(future), "Lookahead spawned a rock too early")
		game.sky._time = 0.5
		game.sky.set_altitude(meters)
		game.sky._update()
		_check(not game.sky._meteor.visible, "Meteor visible at or below orbit")
	game.altitude = 15001
	_check(not course._can_place_rock(future), "A stale altitude allowed a pre-orbit hazard")
	rocket.position.y = orbit_y - game.UNITS_PER_METER
	_check(course._can_place_rock(future), "Hazards did not unlock after orbit")
	game.camera.position.y = orbit_y + 10500.0
	_check(not course._can_place_rock(orbit_y), "A rock was placed at the exact boundary")
	game.camera.position.y = orbit_y - 600.0
	_check(not course._can_place_rock(orbit_y - 900.0), "Spawned a rock on screen")
	game.sky.set_altitude(16000)
	game.sky._update()
	_check(game.sky._meteor.visible, "Missing post-orbital sky effect")
	game.sky.set_altitude(15000)
	game.sky._update()
	_check(not game.sky._meteor.visible, "Meteor retained after descent")

func _test_density(game, course, rocket) -> void:
	var orbit_y: float = game.START_Y - 15000.0 * game.UNITS_PER_METER
	var max_nodes := 0
	var max_stars := 0
	var rocks := {}
	var orbital_only := true
	var next_rock_y := INF
	var evenly_spaced := true
	var offscreen := true
	var drift_ok := true
	var sampled_hit := false
	var rock_type = load("res://asteroid_1.gd")
	for i in range(1, 1501):
		game.camera.position.y = -course.SPACING * i
		rocket.position.y = game.camera.position.y + 600.0
		game.altitude = floori((game.START_Y - rocket.position.y) / game.UNITS_PER_METER)
		course._stream(game.camera.position.y)
		for child in course.get_children():
			if child.get_script() != rock_type or rocks.has(child.get_instance_id()):
				continue
			rocks[child.get_instance_id()] = true
			if game.altitude <= 15000 or child.position.y >= orbit_y:
				orbital_only = false
			if next_rock_y != INF and absf(child.position.y - next_rock_y) > 1.0:
				evenly_spaced = false
			next_rock_y = child.position.y - 9 * course.SPACING
			var screen_top: float = game.camera.position.y + game.camera.offset.y - root.get_visible_rect().size.y * 0.5 / game.camera.zoom.y
			if child.position.y + 240.0 >= screen_top:
				offscreen = false
			if not sampled_hit:
				sampled_hit = true
				for frame in 300:
					child._physics_process(1.0 / 60.0)
					if absf(child.position.x) < 439.0:
						drift_ok = false
				rocket.turbo_left = 1.0
				child._hit(rocket)
				child._hit(rocket)
				_check(game.shattered == 1 and not child.is_physics_processing(), "Rock gave duplicate hits or kept moving after impact")
		max_nodes = maxi(max_nodes, course.get_child_count())
		max_stars = maxi(max_stars, course.stars.size())
		if i % 12 == 0:
			await process_frame
	_check(orbital_only, "Rock appeared before orbit")
	_check(rocks.size() == 153 and evenly_spaced, "Expected one asteroid every 1,140 metres past orbit")
	_check(offscreen, "An asteroid popped into the visible viewport")
	_check(drift_ok, "Asteroid drift covered the central corridor")
	_check(max_stars < 60 and max_nodes < 14, "Streaming pool grew without bound")
	print("Asteroids in 1500 rows: ", rocks.size())
	_check(course.find_children("*", "GPUParticles2D", true, false).is_empty(), "Unexpected per-star emitter")
	print("Max stars: ", max_stars, ", max course children including queued deletions: ", max_nodes)

func _test_collision(game, course, rocket) -> void:
	# Use the live physics server to verify a near miss, an impact and a spent rock.
	game.process_mode = Node.PROCESS_MODE_INHERIT
	rocket.set_physics_process(false)
	course.set_physics_process(false)
	var hazard = course.ROCKS[0].instantiate()
	hazard.position = Vector2(525, game.START_Y - 18000.0 * game.UNITS_PER_METER)
	hazard.direction = 0.0
	course.add_child(hazard)
	rocket.rotation = PI * 0.5
	rocket.position = hazard.position + Vector2.LEFT * 440
	rocket.turbo_left = 0.0
	rocket.armor = 3
	for tick in 4:
		await physics_frame
	_check(rocket.armor == 3 and not hazard.consumed, "Passing a clear lane caused damage")
	rocket.position = hazard.position
	for tick in 4:
		await physics_frame
	_check(rocket.armor == 2 and hazard.consumed and not hazard.get_node("Area2D").monitoring, "Contact failed to consume exactly one armour charge")
	rocket.invulnerable = 0.0
	rocket.position.x += 400
	await physics_frame
	rocket.position = hazard.position
	for tick in 4:
		await physics_frame
	_check(rocket.armor == 2, "A spent asteroid damaged the ship again")
