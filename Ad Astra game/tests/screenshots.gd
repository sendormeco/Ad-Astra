extends SceneTree
# QA captures run only in a graphical test session with their own user profile.
var output := OS.get_environment("AD_ASTRA_SCREENSHOTS")

func _initialize() -> void:
	_run.call_deferred()

func _shot(key: String, frames := 7) -> void:
	for n in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(output.path_join(key + ".png")) != OK:
		quit(1)

func _run() -> void:
	if output == "" or DisplayServer.get_name() == "headless":
		quit(1)
		return
	seed(428)
	change_scene_to_file("res://main_menu.tscn")
	await process_frame
	await process_frame
	await _shot("01_Menu")
	current_scene._open(1)
	current_scene._rotate_ship(-1)
	await _shot("02_Hangar")
	var career = root.get_node("Career")
	career.stars = 800
	career.upgrade("control")
	career.upgrade("fuel")
	current_scene._open(5)
	await _shot("02_Trails")
	current_scene._choose_trail(3)
	await _shot("02_Owned")
	current_scene._open(2)
	await _shot("03_Daily")
	current_scene._open(3)
	await _shot("03_Rewards")
	current_scene._open(4)
	await _shot("03_Records")
	change_scene_to_file("res://settings.tscn")
	await _shot("04_Settings", 9)
	change_scene_to_file("res://tutorial.tscn")
	await _shot("04_Practice", 12)
	change_scene_to_file("res://space_race.tscn")
	await _shot("05_Launch")
	var game = current_scene
	var rocket = game.rocket
	game.get_node("Course").rng.seed = 141
	var previous := 0.0
	for tick in 410:
		var angle: float = rocket.rotation
		if tick == 0 or (previous < 0 and angle >= 0):
			rocket._apply_thrust(angle)
		previous = angle
		if rocket.combo >= 5:
			break
		await physics_frame
	await _shot("06_Turbo", 10)
	await _shot("06_Trail", 21)
	# Exercise high-altitude art and text alignment without a several-minute flight.
	for meters in [5350, 9600, 16500, 33000, 102000, 153000]:
		var y: float = game.START_Y - float(meters) * game.UNITS_PER_METER
		rocket.position.y = y
		game.camera.position.y = y - 700
		game.camera.max_y_position = game.camera.position.y
		await _shot("07_Sky_%d" % meters, 8)
	game.set_paused(true)
	await _shot("08_Pause")
	game.set_paused(false)
	rocket.die()
	await _shot("09_Result", 39)
	current_scene.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	quit(0)
