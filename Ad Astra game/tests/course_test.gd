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
	var max_nodes := 0
	var max_stars := 0
	for i in range(1, 1501):
		course._stream(-course.SPACING * i)
		max_nodes = maxi(max_nodes, course.get_child_count())
		max_stars = maxi(max_stars, course.stars.size())
		if i % 12 == 0:
			await process_frame
	_check(max_stars < 60 and max_nodes < 14, "Streaming pool grew without bound")
	_check(course.find_children("*", "GPUParticles2D", true, false).is_empty(), "Unexpected per-star emitter")
	print("Patterns: ", seen.size(), ", initial zone: ", early.size(), ", max stars: ", max_stars, ", max course children including queued deletions: ", max_nodes)
	game.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	await process_frame
	print("Course tests: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)
