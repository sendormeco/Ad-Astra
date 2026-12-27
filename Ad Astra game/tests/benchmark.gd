extends SceneTree

# Repeat a deterministic stretch of gameplay with a fresh profile and no frame limiter.
# With --fixed-fps this measures elapsed processing time, not the device's displayed FPS.
func _initialize() -> void:
	Engine.max_fps = 0
	_run.call_deferred()

func _run() -> void:
	seed(8531)
	var game = load("res://space_race.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.get_node("Course").rng.seed = 141
	var rocket = game.rocket
	var previous := 0.0
	var headless := DisplayServer.get_name() == "headless"
	var frames := 600 if headless else 150
	var samples := PackedInt64Array()
	var max_nodes := 0
	var calls := 0
	var start := 0
	for tick in range(frames + 45):
		var angle: float = rocket.rotation
		if tick == 0 or (previous < 0 and angle >= 0):
			rocket._apply_thrust(angle)
		previous = angle
		await process_frame
		var clock := Time.get_ticks_usec()
		if tick >= 45:
			samples.append(clock - start)
			if not headless:
				calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			max_nodes = maxi(max_nodes, get_node_count())
		start = clock
	samples.sort()
	print("BENCH ", ProjectSettings.get_setting("application/config/version"), " frames=", frames,
		" median_us=", samples[frames / 2], " p95_us=", samples[floori(frames * 0.95)],
		" peak_nodes=", max_nodes, " draws=", roundi(float(calls) / frames), " combo=", rocket.best_combo)
	var failed: bool = rocket.is_dead or rocket.best_combo < 3
	game.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	quit(1 if failed else 0)
