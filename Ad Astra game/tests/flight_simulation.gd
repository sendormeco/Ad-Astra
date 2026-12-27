extends SceneTree

# Flight with the unmodified starting rocket, no forced angles or velocities.
func _initialize() -> void:
	root.size = Vector2i(720, 1600)
	_simulate.call_deferred()

func _simulate() -> void:
	seed(8531)
	var game = load("res://space_race.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var rocket = game.rocket
	var career = root.get_node("Career")
	career.selected = 0
	for key in career.levels:
		career.levels[key] = 1
	game.apply_loadout()
	game.get_node("Course").rng.seed = 141
	var prev_angle := 0.0
	var last_tick := -1
	var events: Array[int] = []
	var hit_windows: Array[int] = []
	var ticks_inside := 0
	var max_speed := 0.0
	var found_error := false
	var sky := root.get_visible_rect().size * Vector2(0.5, 0.32)
	for tick in range(1200):
		var angle: float = rocket.rotation
		if rocket.is_dead:
			break
		if absf(angle) <= rocket.PERFECT_ANGLE:
			ticks_inside += 1
		elif ticks_inside:
			if events.size() > 1:
				hit_windows.append(ticks_inside)
			ticks_inside = 0
		if rocket.fuel > 0 and (tick == 0 or (prev_angle < 0 and angle >= 0)):
			var event := InputEventScreenTouch.new()
			event.pressed = true
			event.position = sky
			root.push_input(event, true)
			event = event.duplicate()
			event.pressed = false
			root.push_input(event, true)
			events.append(tick)
			last_tick = tick
		prev_angle = angle
		await physics_frame
		max_speed = maxf(max_speed, rocket.velocity.length())
		if last_tick == tick and rocket.combo != events.size():
			push_error("Tap not counted at tick %d" % tick)
			found_error = true
			break
		if rocket.velocity.length() > rocket.speed_limit() + 0.1:
			push_error("Exceeded speed cap")
			found_error = true
			break
		if events.size() == 10 and tick - last_tick >= 15:
			break
	print("Trajectory: ticks=", events, " combo=", rocket.best_combo, " fuel=", rocket.fuel,
		" y=", rocket.position.y, " speed=", max_speed, " ticks_inside=", hit_windows)
	if rocket.best_combo != 10 or rocket.fuel < 3 or game.turbos != 2 or absf(max_speed - 10353.0) > 0.1 or not (rocket.position.y < -80000 and rocket.position.y > -85000):
		found_error = true
		push_error("Unexpected flight trajectory")
	game.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	await process_frame
	quit(1 if found_error else 0)
