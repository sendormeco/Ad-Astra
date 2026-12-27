extends SceneTree
# New profile, a single launch, real flight settlement and first upgrades.
var checks := 0
var errors := 0

func _initialize() -> void:
	root.size = Vector2i(360,800)
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)

func _mouse(point: Vector2, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.pressed = down
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.global_position = point
	root.push_input(mouse,true)

func _run() -> void:
	var scene = load("res://space_race.tscn")
	var game = scene.instantiate()
	root.add_child(game)
	current_scene = game
	var career = root.get_node("Career")
	var r = game.rocket
	var before: int = career.stars
	var left = game.camera.get_node("LeftButton")
	_check(not left.visible and r.max_fuel == 10,"Unexpected new player loadout")
	_check(is_equal_approx(r.acceleration,214000.0) and r.max_speed == 5950,"Incorrect base engine")
	game.get_node("Course").rng.seed = 168
	await physics_frame
	_mouse(root.get_visible_rect().get_center(),true)
	_mouse(root.get_visible_rect().get_center(),false)
	for i in 950:
		await physics_frame
		if game.finished:
			break
	_check(game.finished and r.click_count == 1, "The first flight did not settle")
	var earned: int = career.stars - before
	var reward := 0
	for task in career.tasks(false):
		if task.id == "badge/flights/1" and career.claim(task.id):
			reward = task.reward
	print("First launch: altitude=",game.peak," pickups=",game.pickups," earned=",earned," first badge=",reward)
	_check(earned >= 8 and earned + reward >= 18, "Tank and controls not accessible after collecting first reward")
	_check(career.upgrade("fuel") and career.upgrade("control"),"Initial purchases failed")
	game.queue_free()
	await process_frame
	await process_frame
	game = scene.instantiate()
	root.add_child(game)
	current_scene = game
	r = game.rocket
	left = game.camera.get_node("LeftButton")
	var right = game.camera.get_node("RightButton")
	await physics_frame
	_check(r.max_fuel == 14 and left.visible and right.visible,"Missing first upgrade effects")
	for size in [Vector2i(360,800),Vector2i(1280,720),Vector2i(720,1600)]:
		root.size = size
		await process_frame
		for arrow in [left,right]:
			var center: Vector2 = arrow.get_global_transform_with_canvas() * Vector2(32,32)
			_check(root.get_visible_rect().has_point(center) and game.camera.is_steering_tap(center),"Arrow outside viewport")
	var point: Vector2 = right.get_global_transform_with_canvas() * Vector2(32,32)
	_mouse(point,true)
	await physics_frame
	await physics_frame
	_check(r.rotation > 0 and r.fuel == 14 and r.click_count == 0,"Mouse steering used thrust")
	_mouse(point,false)
	_check(game.camera.steering() == 0.0, "Mouse remained pressed")
	game.set_paused(true)
	_check(not left.visible and not right.visible, "Pause did not hide arrows")
	game.set_paused(false)
	_check(left.visible and right.visible, "Resume did not restore arrows")
	var basic: float = r.acceleration
	career.levels.engine = 2
	career.levels.fuel = 3
	game.apply_loadout()
	_check(is_equal_approx(r.acceleration / basic,1.18) and r.max_fuel == 16,"Second tank or first engine upgrade mismatch")
	_check(is_equal_approx(r.max_speed,6247.5),"First speed boost mismatch")
	game.hud.flash_screen(0.44)
	await create_timer(0.35).timeout
	_check(game.hud.flash.visible and game.hud.flash.color.a > 0.1,"Flash still too short")
	await create_timer(0.45).timeout
	_check(not game.hud.flash.visible,"Flash did not finish")
	game.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame
	print("Balance tests: %d/%d passed" % [checks-errors,checks])
	quit(1 if errors else 0)
