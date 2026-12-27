extends SceneTree
# This test saves real flight results. Use an isolated profile:
# XDG_DATA_HOME="$(mktemp -d)" godot --headless --script res://tests/navigation_test.gd

const MENU := "res://main_menu.tscn"
const RACE := "res://space_race.tscn"
var checks := 0
var step := "loading screen"


func _initialize() -> void:
	root.size = Vector2i(720, 1280)
	_run.call_deferred()


func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		push_error("%s: %s" % [step, message])
		quit(1)
	return condition


func _at(path: String) -> bool:
	return current_scene != null and current_scene.scene_file_path == path


func _button(caption: String) -> Button:
	for node in current_scene.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree() or button.disabled:
			continue
		if button.text == caption or button.name == caption or button.tooltip_text == caption:
			return button
		for child in button.get_children():
			if child is Label and child.text == caption:
				return button
	return null


func _click(caption: String) -> bool:
	step = caption
	var button := _button(caption)
	if not _check(button != null, "Missing visible button"):
		return false
	var center := button.get_global_transform_with_canvas() * (button.size / 2)
	if not _check(root.get_visible_rect().has_point(center), "Button center outside viewport"):
		return false
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = center
		mouse.global_position = center
		mouse.pressed = down
		root.push_input(mouse, true)
		await process_frame
	# Allow deferred scene changes to finish before looking up new controls.
	await process_frame
	return _check(current_scene != null, "Scene change did not complete")


func _launch() -> bool:
	if not await _click("В полёт"):
		return false
	if not _check(_at(RACE) and not paused and current_scene.rocket.click_count == 0,
			"Expected a fresh flight with no input carried over"):
		return false
	step = "touch launch"
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = root.get_visible_rect().get_center()
		touch.pressed = down
		root.push_input(touch, true)
	await physics_frame
	await physics_frame
	return _check(current_scene.rocket.click_count == 1 and current_scene.flight_id > 0,
			"One tap should start one flight")


func _finish() -> bool:
	step = "results"
	var game = current_scene
	var before: int = root.get_node("Career").flights
	# Cross the loss boundary without waiting for a full ballistic descent.
	game.rocket.position.y = game.camera.max_y_position + 3200.0
	await create_timer(0.75).timeout
	if not _check(game.finished and game.hud.modal.is_visible_in_tree(), "Missing results"):
		return false
	return _check(game.receipt.get("saved", false) and root.get_node("Career").flights == before + 1,
			"Result not saved exactly once")


func _run() -> void:
	create_timer(15.0, true, false, true).timeout.connect(func():
		push_error("Navigation timeout at " + step)
		quit(1)
	)
	var entry: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(entry) == OK, "Could not load project entry scene"):
		return
	await process_frame
	await process_frame
	if not _check(_at("res://loading_screen.tscn"), "Expected the loading screen"):
		return
	while not _at(MENU):
		await process_frame
	var initial: int = root.get_node("Career").flights
	var career = root.get_node("Career")
	var events = root.get_node("Events")
	var music := AudioServer.get_bus_index("Music")
	if not _check(music >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(music),-3.0),
			"Expected a 3 dB music trim"):
		return
	var key := _button("Ангар")
	var origin := key.position
	key.button_down.emit()
	await process_frame
	if not _check(key.scale.x < 1 and key.position.y > origin.y and events._click.stream.get_length() > 0.0,
			"Button did not depress or click"):
		return
	key.button_up.emit()
	await create_timer(0.23).timeout
	if not _check(key.position.is_equal_approx(origin) and key.scale.is_equal_approx(Vector2.ONE),
			"Button did not return to neutral"):
		return
	if career.selected_trail == 0:
		if not await _click("Настройки") or not await _click("TrailShop") or not await _click("Назад"):
			return
		if not _check(_at("res://settings.tscn"), "Settings shop route lost its return path"):
			return
		if not await _click("Готово"):
			return
	for entry_button in ["Задания", "Награды", "Рекорды", "Настройки", "Обучение"]:
		if not await _click(entry_button):
			return
		if entry_button == "Обучение" and not await _click("Practice"):
			return
		if not await _click("Назад"):
			return
		if not _check(_at(MENU) and _button("Ангар") != null, "Did not return from " + entry_button):
			return
	if not await _click("Ангар"):
		return
	if not _check(_button("Назад") != null, "Hangar did not open"):
		return
	if career.levels.fuel == 1:
		career.stars = 8
		if not await _click("Upgrade_fuel"):
			return
		if not _check(career.stars == 0 and career.levels.fuel == 2 and career.upgrade_price("fuel") == 16,
				"Starter fuel upgrade charged incorrectly"):
			return
	if not await _click("Следы"):
		return
	career.stars = 830
	if not career.owned_trails.has(3):
		if not await _click("BuyTrail3"):
			return
		if not _check(career.stars == 110 and career.selected_trail == 3, "Gold trail purchase failed"):
			return
	if not await _click("Назад"):
		return
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	if not _check(_button("Ангар") != null, "Android back did not restore home"):
		return
	if not await _click("Ангар") or not await _launch():
		return
	for i in 15:
		await physics_frame
	var trail = current_scene.rocket.get_node("Trail")
	if not _check(trail.visible and trail._kind == 3 and trail._history.size() in range(2,14),
			"Gold trail not drawn after purchase"):
		return
	if not await _click("Pause"):
		return
	if not _check(paused and current_scene.paused, "Simulation still moving"):
		return
	var position: Vector2 = current_scene.rocket.position
	await create_timer(0.1, true).timeout
	if not _check(current_scene.rocket.position == position, "Rocket moved during pause"):
		return
	if not await _click("Продолжить"):
		return
	if not _check(not paused and not current_scene.paused and current_scene.rocket.click_count == 1,
			"Resume did not restore flight or fired the engine"):
		return
	if not await _finish() or not await _click("В ангар"):
		return
	if not _check(_at(MENU) and not has_meta("open_hangar") and _button("Назад") != null,
			"Expected hangar with consumed navigation flag"):
		return
	if not await _click("Назад") or not await _launch() or not await _finish():
		return
	var previous_id := current_scene.get_instance_id()
	if not await _click("Ещё раз"):
		return
	if not _check(_at(RACE) and current_scene.get_instance_id() != previous_id and
			not paused and current_scene.rocket.click_count == 0, "Retry did not reset flight"):
		return
	var prior_stars: int = root.get_node("Career").stars
	current_scene.rocket._apply_thrust(0.0)
	if not await _click("Pause") or not await _click("В меню"):
		return
	if not _check(_at(MENU) and not paused and _button("Ангар") != null, "Home not restored"):
		return
	if not _check(root.get_node("Career").stars == prior_stars, "Restart after launch gave stars"):
		return
	if not _check(root.get_node("Career").flights == initial + 2, "Navigation counted extra flights"):
		return
	current_scene.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	print("Navigation tests: %d/%d passed" % [checks, checks])
	quit(0)
