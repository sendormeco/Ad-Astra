extends "res://menu_page.gd"

const STAR = preload("res://star.png")
var game
var pause_button: Button
var route: Label
var distance: Label
var speed: Label
var count: Label
var fuel: Label
var combo: Label
var status: Label
var message: Label
var score: Label
var armor: Label
var fuel_bar: Panel
var path_bar: Panel
var shade := ColorRect.new()
var flash := ColorRect.new()
const FLASH_DURATION := 2.0 / 3.0
var _flash_time := 0.0
var _flash_peak := 0.0
var modal: Control
var tip: Panel
var pop: Tween
var duration := 0.0
var zone_notice := 0.0
var _navigating := false

func bind_game(race: Node) -> void:
	game = race
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	# The flight has its own moving sky. Free the menu helper's unused backdrop.
	sky.free()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size = CANVAS
	flash.name = "HitFlash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.hide()
	add_child(page)
	_layout()
	get_viewport().size_changed.connect(_layout)
	var top := panel(page,Rect2(40,70,724,206),INK,46,5)
	route = label(top,Rect2(34,12,655,62),"",41,PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	distance = label(top,Rect2(34,74,650,55),"",36,MINT,HORIZONTAL_ALIGNMENT_LEFT,false)
	panel(top,Rect2(32,148,660,23),Color("375a7a"),11,0)
	path_bar = panel(top,Rect2(32,148,8,23),GOLD,11,0)
	pause_button = button(Rect2(795,70,129,130),"",PAPER,44)
	pause_button.name = "Pause"
	pause_button.focus_mode = Control.FOCUS_NONE
	for x in [39,73]:
		panel(pause_button,Rect2(x,39,17,50),INK,6,0)
	pause_button.pressed.connect(_pause)
	var token := panel(page,Rect2(40,310,258,96))
	var icon := Sprite2D.new()
	icon.texture = STAR
	icon.scale = Vector2.ONE * 0.51
	icon.position = Vector2(57,48)
	token.add_child(icon)
	count = label(token,Rect2(94,0,145,96),"0",39,INK)
	speed = label(page,Rect2(321,310,280,96),"",37,PAPER)
	score = label(page,Rect2(614,310,306,96),"",40,PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
	for item in [speed,score]:
		_outline(item)
	combo = label(page,Rect2(50,478,864,101),"",74,GOLD)
	combo.pivot_offset = combo.size * 0.5
	status = label(page,Rect2(35,580,894,86),"",53,MINT)
	message = label(page,Rect2(42,703,880,81),"",44,PAPER)
	for item in [combo,status,message]:
		_outline(item)
	tip = panel(page,Rect2(75,754,814,173),PAPER,42)
	label(tip,Rect2(15,9,784,83),"Нажми для старта",53,INK)
	label(tip,Rect2(15,88,784,60),"Жми, когда нос ракеты смотрит вверх",38,MUTED,HORIZONTAL_ALIGNMENT_CENTER,false)
	var bottom := panel(page,Rect2(218,1942,528,185),INK,45,5)
	fuel = label(bottom,Rect2(10,9,508,66),"",36,PAPER)
	panel(bottom,Rect2(35,86,458,28),Color("375a7a"),14,0)
	fuel_bar = panel(bottom,Rect2(35,86,458,28),GOLD,14,0)
	armor = label(bottom,Rect2(5,119,518,60),"",34,MINT,HORIZONTAL_ALIGNMENT_CENTER,false)
	shade.color = Color("102b46",0.66)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()

func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	var k := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	page.scale = Vector2.ONE * k
	page.position = (size - CANVAS * k) * 0.5
	if is_instance_valid(modal):
		modal.scale = page.scale
		modal.position = page.position

func _outline(item: Label) -> void:
	item.add_theme_color_override("font_outline_color",INK)
	item.add_theme_constant_override("outline_size",12)

func launch() -> void:
	tip.hide()

func _pause() -> void:
	game.set_paused(not game.paused)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_inside_tree() and is_instance_valid(game) and not game.paused:
		game.set_paused(true)

func _back() -> void:
	if not is_instance_valid(game):
		return
	if game.finished:
		_go("home")
	elif game.rocket.click_count == 0 and not game.paused:
		_go("home")
	else:
		_pause()

func update_values() -> void:
	var r = game.rocket
	var i: int = game.zone
	route.text = "%s   %d м" % [Career.zones[i].name,game.altitude]
	var route_size := 33 if route.text.length() > 19 else 40
	if route.get_theme_font_size("font_size") != route_size:
		route.add_theme_font_size_override("font_size", route_size)
	var ratio := 1.0
	if i + 1 < Career.zones.size():
		var target: Dictionary = Career.zones[i+1]
		var first: int = Career.zones[i].height
		distance.text = "%s  •  ещё %d м" % [target.name, maxi(0,target.height-game.altitude)]
		ratio = clampf(float(game.altitude-first)/float(target.height-first),0.0,1.0)
	else:
		distance.text = "Все зоны открыты"
	path_bar.size.x = maxf(8.0,660.0*ratio)
	count.text = str(game.pickups)
	speed.text = "%d м/с" % roundi(r.velocity.length()/30.0)
	score.text = "%d очк." % game.score
	var score_size := 32 if score.text.length() > 10 else 40
	if score.get_theme_font_size("font_size") != score_size:
		score.add_theme_font_size_override("font_size", score_size)
	fuel.text = "Топливо  %d/%d" % [r.fuel, r.max_fuel]
	fuel_bar.visible = r.fuel > 0
	fuel_bar.size.x = maxf(12.0,458.0 * r.fuel / r.max_fuel)
	fuel_bar.self_modulate = Color("ff8264") if r.fuel <= 2 else Color.WHITE
	if r.turbo_left > 0.0:
		armor.text = "Турбо   %.1f с" % r.turbo_left
	elif r.ring_left > 0.0:
		armor.text = "Ускорение"
	elif r.fuel == 0:
		armor.text = "Бак пуст"
	else:
		armor.text = "Броня   %d" % maxi(r.armor-1,0)

func thrust(streak: int, ideal: bool) -> void:
	if pop:
		pop.kill()
	combo.text = "Комбо x%d" % streak if streak >= 2 else ""
	status.text = "Идеально!" if ideal else ("Точно!" if streak > 0 else "Мимо")
	status.add_theme_color_override("font_color", GOLD if ideal else (MINT if streak > 0 else Color("ffb284")))
	if streak > 0 and streak % 5 == 0:
		status.text = "Турбо!"
	elif streak > 0 and streak % 3 == 0:
		status.text += "  +1"
	status.modulate.a = 1.0
	pop = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	combo.scale = Vector2.ONE * 0.83
	pop.tween_property(combo,"scale",Vector2.ONE*1.1,0.10)
	pop.tween_property(combo,"scale",Vector2.ONE,0.12)
	pop.tween_interval(0.39)
	pop.tween_property(status,"modulate:a",0.0,0.25)

func popup(text: String, zone := false) -> void:
	if zone_notice > 0.0 and not zone:
		return
	duration = 1.7 if zone else 1.1
	zone_notice = duration if zone else 0.0
	set_process(true)
	message.text = text
	message.modulate.a = 1.0

func flash_screen(strength: float) -> void:
	if not Events.flashes:
		return
	_flash_peak = strength
	_flash_time = FLASH_DURATION
	flash.color = Color(1,1,1,strength)
	flash.show()
	set_process(true)

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _flash_time > 0:
		_flash_time = maxf(0, _flash_time - delta)
		flash.color.a = _flash_peak * (_flash_time / FLASH_DURATION)
		if _flash_time <= 0.0:
			flash.hide()
	if duration > 0.0:
		duration = maxf(0.0,duration-delta)
		zone_notice = maxf(0.0,zone_notice-delta)
		message.modulate.a = minf(1.0,duration*3.0)
	if duration <= 0.0 and _flash_time <= 0.0:
		set_process(false)

func _show_modal() -> void:
	shade.show()
	page.hide()
	modal = Control.new()
	modal.size = CANVAS
	add_child(modal)
	_layout()

func _action(y: int, text: String, action: Callable, tint := PAPER) -> Button:
	var btn := button(Rect2(126,y,712,144), text,tint,47)
	btn.reparent(modal,false)
	btn.pressed.connect(action)
	return btn

func pause_overlay(value: bool) -> void:
	if not value:
		if is_instance_valid(modal):
			modal.hide()
			modal.queue_free()
		page.show()
		shade.hide()
		return
	_show_modal()
	panel(modal,Rect2(68,596,828,1008))
	label(modal,Rect2(100,668,764,116),"Пауза",78,INK)
	label(modal,Rect2(80,821,804,80),"%d м   •   %d очков" % [game.peak,game.score],43,MUTED)
	_action(965,"Продолжить",_pause,GOLD)
	_action(1161,"Заново",_go.bind("restart"))
	_action(1357,"В меню",_go.bind("home"))

func results() -> void:
	_show_modal()
	panel(modal,Rect2(61,391,842,1418))
	var summary: Dictionary = game.receipt
	label(modal,Rect2(82,442,800,102),"Новый рекорд!" if summary.get("record",false) else "Итоги полёта",65,INK)
	label(modal,Rect2(82,572,800,90),"%d очков" % game.score,65,MUTED)
	var earned := int(summary.get("earned",0))
	var rows := [["Высота","%d м" % game.peak],["Лучшая серия","x%d" % game.rocket.best_combo],
		["Идеально",str(game.perfect)],["Бонус за зоны","+%d" % int(summary.get("zone_bonus",0))]]
	for n in rows.size():
		label(modal,Rect2(134,696+n*75,480,65),rows[n][0],44,MUTED,HORIZONTAL_ALIGNMENT_LEFT,false)
		label(modal,Rect2(502,696+n*75,318,65),rows[n][1],43,INK,HORIZONTAL_ALIGNMENT_RIGHT)
	var wallet := panel(modal,Rect2(130,1025,704,105),MINT,35,0)
	var total := label(wallet,Rect2(0,0,704,105),"",43,INK)
	if summary.get("saved",false):
		var tally := create_tween()
		tally.tween_method(func(val: float): total.text = "Звёзды  +%d" % roundi(val),0.0,float(earned),0.55)
	else:
		total.text = "Ошибка сохранения"
	_action(1180,"Ещё раз",_go.bind("restart"),GOLD)
	_action(1360,"В ангар",_go.bind("hangar"))
	_action(1540,"В меню",_go.bind("home"))
	var share := _action(1847,"Копировать результат",_share)
	share.add_theme_font_size_override("font_size",40)

func _share() -> void:
	var text := "Ad Astra — %d м, %d очков, комбо x%d! https://www.rustore.ru/catalog/app/com.example.adastra" % [game.peak,game.score,game.rocket.best_combo]
	DisplayServer.clipboard_set(text)
	for control in modal.get_children():
		if control is Button and control.position.y == 1847:
			control.text = "Скопировано" if DisplayServer.clipboard_get() == text else "Копирование недоступно"

func save_failed() -> void:
	if not is_instance_valid(modal):
		popup("Не удалось сохранить")
		return
	if not modal.has_node("SaveError"):
		var error := label(modal,Rect2(34,253,896,105),"Ошибка записи. Повтори попытку",35,PAPER)
		error.name = "SaveError"
		_outline(error)

func _go(target: String) -> void:
	if _navigating:
		return
	_navigating = true
	game.navigate(target)
	if is_inside_tree():
		_navigating = false
