extends SceneTree

# Run from the imported Godot project in an isolated profile:
# XDG_DATA_HOME="$(mktemp -d)" godot --headless --script res://tests/flight_test.gd
var checks := 0
var failures := 0

func _initialize() -> void:
	root.size = Vector2i(720, 1600)
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _mouse(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)

func _touch(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.pressed = down
		event.position = point
		root.push_input(event, true)

func _finger(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = down
	event.position = point
	root.push_input(event, true)

func _run() -> void:
	create_timer(10.0, true, false, true).timeout.connect(func():
		push_error("Flight tests timed out")
		quit(1)
	)
	var scene := load("res://space_race.tscn") as PackedScene
	if scene == null:
		quit(1)
		return
	var game = scene.instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var rocket = game.rocket
	var sky := root.get_visible_rect().size * Vector2(0.5, 0.32)

	# Change only the in-memory levels. Reapplying them must not stack bonuses.
	var career = root.get_node("Career")
	career.levels.engine = 3
	career.levels.fuel = 10
	career.levels.control = 2
	career.selected = 0
	game.apply_loadout()
	var stats := [rocket.acceleration, rocket.extra_acceleration, rocket.fuel_regen_amount]
	game.apply_loadout()
	_check(stats == [rocket.acceleration, rocket.extra_acceleration, rocket.fuel_regen_amount],
		"Applying the same upgrades twice changed rocket stats")

	var fuel: int = rocket.fuel
	var button: Button = game.hud.pause_button
	var center := button.get_global_transform_with_canvas() * (button.size / 2.0)
	_check(root.get_visible_rect().has_point(center), "Pause button is outside the viewport")
	_mouse(center)
	await process_frame
	_check(game.paused, "Pause tap did not pause")
	_touch(sky)
	await process_frame
	game.set_paused(false)
	await physics_frame
	_check(rocket.fuel == fuel and rocket.velocity == Vector2.ZERO and rocket.combo == 0,
		"Tapping pause fired the engine")

	_mouse(sky)
	await physics_frame
	_check(rocket.fuel == fuel - 1 and rocket.velocity.y < 0 and rocket.combo == 1,
		"First upward click should launch, consume one fuel and start a combo")
	_check(game.perfect == 0 and not rocket.perfect, "Free precision reward for launch")
	rocket.rotation = 0.0
	_touch(sky)
	await physics_frame
	_check(rocket.fuel == fuel - 1 and rocket.combo == 1, "Duplicate tap on the same pass")

	rocket.rotation = PI / 2.0
	await physics_frame
	rocket.rotation = deg_to_rad(358.0)
	_touch(sky)
	# Physics must evaluate the angle that was on screen at the time of the tap.
	rocket.rotation = PI / 2.0
	await physics_frame
	_check(rocket.fuel == fuel - 2 and rocket.combo == 2 and rocket.best_combo == 2,
		"Touch at 358 degrees should extend the combo")

	_check(game.hud.flash.visible and game.hud.flash.color.a > 0.0, "Missing full-screen flash on a hit")
	_check(game.hud.flash.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Flash blocks input")
	rocket.rotation = PI / 2.0
	rocket.velocity = Vector2.ZERO
	_mouse(sky)
	await physics_frame
	_check(rocket.fuel == fuel - 3 and rocket.combo == 0 and rocket.best_combo == 2,
		"Sideways thrust should end the streak and preserve its best value")

	_check(rocket.velocity.x > 1.40 * rocket.acceleration / 60.0, "Miss should kick sideways")
	rocket.fuel = 0
	rocket.rotation = 0.0
	_touch(sky)
	await physics_frame
	_check(rocket.fuel == 0 and rocket.combo == 0, "Empty tank allowed thrust")
	rocket.fuel = 3
	rocket.is_active = false
	_mouse(sky)
	await physics_frame
	rocket.is_active = true
	await physics_frame
	_check(rocket.fuel == 3 and rocket.combo == 0, "Input during inactivity was applied")
	# TouchScreenButton uses its own input route, independent of the finger firing the engine.
	var left: TouchScreenButton = game.get_node("Camera2D/LeftButton")
	_check(left.is_visible_in_tree() and game.camera.get_node("RightButton").is_visible_in_tree(), "Missing steering buttons")
	var pos := left.get_global_transform_with_canvas() * (left.texture_normal.get_size() / 2.0)
	_check(root.get_visible_rect().has_point(pos), "Steering is outside the viewport")
	rocket.rotation = PI / 2.0
	_finger(0, pos, true)
	await physics_frame
	_check(rocket.fuel == 3 and rocket.rotation < PI / 2.0 and Input.is_action_pressed("left_move"),
		"Steering should turn left without triggering thrust")
	rocket.rotation = 0.0
	_finger(1, sky, true)
	_finger(1, sky, false)
	await physics_frame
	_check(rocket.combo == 1 and rocket.fuel == 2, "Thrust blocked while steering")
	_finger(0, pos, false)
	await physics_frame
	_check(not Input.is_action_pressed("left_move"), "Left action stuck after release")

	# The window straddles the zero-degree boundary and applies equally on both sides.
	rocket.precision_left = 0.0
	rocket.fuel = 15
	for expected in range(2, 9):
		rocket.rotation = PI / 2.0
		await physics_frame
		rocket.rotation = deg_to_rad(-13.0 if expected % 2 == 0 else 13.0)
		_touch(sky)
		await physics_frame
		_check(rocket.combo == expected and is_equal_approx(rocket.speed_limit(), rocket.max_speed * (1.0 + minf(expected - 1, 5) * 0.05 + (0.4 if expected >= 5 else 0.0))),
			"Unexpected speed limit at combo %d" % expected)
	_check(rocket.fuel == 10,"Expected two fuel refunds by x8")
	_check(rocket.turbo_left > 0 and game.turbos == 1, "x5 did not activate turbo")
	rocket.take_hit()
	_check(game.shattered == 1 and not rocket.is_dead,"Turbo did not smash asteroid")
	rocket.rotation = deg_to_rad(-16.0)
	_mouse(sky)
	await physics_frame
	_check(rocket.combo == 0 and rocket.best_combo == 8 and rocket.speed_limit() == rocket.max_speed,
		"Miss did not restore base limit")
	game.ring_passed()
	_check(rocket.fuel == 10 and rocket.ring_left > 0 and game.rings == 1,"Missing ring boost")
	rocket.armor = 2
	rocket.take_hit()
	_check(rocket.armor == 1 and rocket.invulnerable > 0 and not rocket.is_dead,"Armor failed")
	rocket.fuel = 3
	rocket.die()
	_check(game.receipt.get("saved",false) and not game.finished, "Result should persist before animation")
	_touch(sky)
	await physics_frame
	_check(rocket.fuel == 3 and rocket.combo == 0, "Input after death was applied")

	for frame in range(40):
		await physics_frame
	_check(game.finished and game.hud.modal.visible and career.best_combo >= 8,
		"Result panel should report the longest streak")
	var balance: int = career.stars
	game.rocked_died()
	_check(balance == career.stars and game.receipt.saved,"Flight result was not banked exactly once")
	Engine.time_scale = 1.0
	game.queue_free()
	await process_frame
	# Дать аудиопотоку закончить обработку даже при ускоренном --fixed-fps.
	OS.delay_msec(100)
	await process_frame
	await process_frame
	print("Flight tests: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
