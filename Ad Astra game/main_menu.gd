extends CanvasLayer

const MenuSky = preload("res://menu_sky.gd")
const ShipView = preload("res://ship_view.gd")
const TrailView = preload("res://trail_view.gd")
const TITLE = preload("res://Bowler.ttf")
const STAR = preload("res://star.png")
const GEAR = preload("res://gear.png")
const TROPHY = preload("res://trophy.png")
const PLAY = preload("res://icon_play_dark.png")
const INK := Color("173456")
const MUTED := Color("406389")
const PAPER := Color("fffdf5")
const GOLD := Color("ffce50")
const MINT := Color("95ead2")
const CANVAS := Vector2(964, 2200)
const PER_PAGE := 5
const UPGRADES := {
	"fuel": "Бак", "engine": "Двигатель", "control": "Руль",
	"armor": "Броня", "magnet": "Магнит"
}
enum Page { HOME, HANGAR, DAILY, AWARDS, RECORDS, TRAILS }

var sky := MenuSky.new()
var page: Control
var screen := Page.HOME
var ship_index := 0
var task_page := 0
var toast: Panel
var last_day: String
var _quit_on_back := true
var _trails_from_settings := false


func _ready() -> void:
	_quit_on_back = get_tree().quit_on_go_back
	add_child(sky)
	get_viewport().size_changed.connect(_resize)
	var tree := get_tree()
	if tree.get_meta("open_trails", false):
		tree.remove_meta("open_trails")
		_trails_from_settings = true
		_open(Page.TRAILS)
	elif tree.get_meta("open_hangar", false):
		tree.remove_meta("open_hangar")
		_open(Page.HANGAR)
	else:
		_open(Page.HOME)
	# Keep today's goals current if the game stays open overnight.
	var rollover := Timer.new()
	add_child(rollover)
	rollover.timeout.connect(_check_day)
	rollover.start(5.0)


func _check_day() -> void:
	if last_day != Time.get_date_string_from_system() and screen in [Page.HOME, Page.DAILY]:
		_refresh()


func _resize() -> void:
	var visible := get_viewport().get_visible_rect().size
	sky.size = visible
	var factor := minf(visible.x / CANVAS.x, visible.y / CANVAS.y)
	page.scale = Vector2.ONE * factor
	page.position = (visible - CANVAS * factor) / 2.0


func _open(next: Page) -> void:
	screen = next
	get_tree().quit_on_go_back = _quit_on_back and screen == Page.HOME
	ship_index = Career.selected
	task_page = 0
	if screen == Page.AWARDS:
		# Open the page containing the first reward indicated by the home badge.
		var badges: Array = Career.tasks(false)
		for index in badges.size():
			var task: Dictionary = badges[index]
			if not task.claimed and task.progress >= task.target:
				task_page = floori(float(index) / PER_PAGE)
				break
	_refresh()
	page.modulate.a = 0.3
	page.create_tween().tween_property(page, "modulate:a", 1.0, 0.15)


func _refresh() -> void:
	if page:
		page.hide()
		page.queue_free()
	page = Control.new()
	page.name = "Menu"
	page.size = CANVAS
	add_child(page)
	_resize()
	last_day = Time.get_date_string_from_system()
	if screen == Page.HOME:
		_wallet(52)
		_home()
		return
	_button(Rect2(52, 70, 260, 126), "Назад", _back, 40)
	_wallet(602)
	match screen:
		Page.HANGAR:
			_hangar()
		Page.TRAILS:
			_trails()
		Page.DAILY, Page.AWARDS:
			_missions(screen == Page.DAILY)
		Page.RECORDS:
			_records()


func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_on_back


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree() and screen != Page.HOME:
		_back()


func _back() -> void:
	if screen == Page.TRAILS:
		if _trails_from_settings:
			_visit("res://settings.tscn")
		else:
			_open(Page.HANGAR)
	else:
		_open(Page.HOME)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and screen != Page.HOME:
		get_viewport().set_input_as_handled()
		_back()
	elif screen == Page.HANGAR:
		if event.is_action_pressed("ui_left"):
			_rotate_ship(-1)
		elif event.is_action_pressed("ui_right"):
			_rotate_ship(1)


func _home() -> void:
	var help := _button(Rect2(626, 70, 130, 126), "?", _visit.bind("res://tutorial.tscn"), 68)
	help.tooltip_text = "Обучение"
	var gear := _button(Rect2(782, 70, 130, 126), "", _visit.bind("res://settings.tscn"))
	gear.tooltip_text = "Настройки"
	_icon(gear, GEAR, Vector2(62, 54), 103)
	var logo := _text(page, Rect2(48, 260, 868, 176), "AD ASTRA", 142, INK)
	logo.add_theme_color_override("font_shadow_color", GOLD)
	logo.add_theme_constant_override("shadow_offset_x", 0)
	logo.add_theme_constant_override("shadow_offset_y", 11)
	logo.add_theme_color_override("font_outline_color", PAPER)
	logo.add_theme_constant_override("outline_size", 11)
	_rocket(798, 1.57, 0.0)
	_route(1142)
	_launch(1374, 195)
	_button(Rect2(52, 1624, 414, 148), "Ангар", _open.bind(Page.HANGAR), 54)
	var daily := _button(Rect2(498, 1624, 414, 148), "Задания", _open.bind(Page.DAILY), 48)
	var awards := _button(Rect2(52, 1810, 414, 148), "Награды", _open.bind(Page.AWARDS), 48)
	_badge(daily, true)
	_badge(awards, false)
	_button(Rect2(498, 1810, 414, 148), "Рекорды", _open.bind(Page.RECORDS), 48)
	if not OS.has_feature("web") and not OS.has_feature("ios"):
		_button(Rect2(602, 2010, 310, 112), "Выход", _quit, 36)
	var version: String = ProjectSettings.get_setting("application/config/version", "1.1")
	_text(page, Rect2(52, 2010, 325, 112), "AD ASTRA  " + version, 36, MUTED, HORIZONTAL_ALIGNMENT_LEFT)


func _visit(scene: String) -> void:
	get_tree().change_scene_to_file(scene)


func _quit() -> void:
	get_tree().quit()


func _launch(y: int, height: int) -> void:
	var start := _button(Rect2(52, y, 860, height), "", _visit.bind("res://space_race.tscn"), 64, GOLD)
	if screen == Page.HANGAR and ship_index != Career.selected:
		_icon(start, PLAY, Vector2(108, height / 2.0 - 6), 54)
		var selected: String = Career.ships[Career.selected].name
		_text(start, Rect2(179, -6, 630, height), "Старт • " + selected, 45, INK)
		return
	var size := 78 if height > 170 else 59
	_icon(start, PLAY, Vector2(181, height / 2.0 - 6), size)
	_text(start, Rect2(240, -6, 508, height), "В полёт", size, INK)


func _wallet(x: int) -> void:
	var wallet := _panel(page, Rect2(x, 70, 310, 126), PAPER, 62)
	_icon(wallet, STAR, Vector2(66, 63), 88)
	_text(wallet, Rect2(118, 0, 168, 126), str(Career.stars), 53, INK)


func _rocket(y: int, magnification: float, tilt: float) -> void:
	var rocket := ShipView.new()
	page.add_child(rocket)
	rocket.configure(ship_index, Career.levels)
	if screen == Page.HOME:
		_exhaust(rocket)
	rocket.scale = Vector2.ONE * magnification
	rocket.position = Vector2(482, y)
	rocket.rotation = tilt
	# Swing symmetrically around vertical, also on the first frame.
	var swing := rocket.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	var amplitude := 0.16 if screen == Page.HOME else 0.027
	swing.tween_property(rocket, "rotation", tilt + amplitude, 0.95).set_ease(Tween.EASE_OUT)
	swing.tween_property(rocket, "rotation", tilt - amplitude, 1.9).set_ease(Tween.EASE_IN_OUT)
	swing.tween_property(rocket, "rotation", tilt, 0.95).set_ease(Tween.EASE_IN)
	var bob := rocket.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(rocket, "position:y", y - 22, 1.6)
	bob.tween_property(rocket, "position:y", y, 1.6)


func _exhaust(rocket: Node2D) -> void:
	var flame := Polygon2D.new()
	flame.color = Color("ff9857")
	flame.polygon = PackedVector2Array([
		Vector2(-21, 0), Vector2(-19, 28), Vector2(0, 62),
		Vector2(19, 28), Vector2(21, 0)
	])
	flame.position = Vector2(0, 149)
	flame.show_behind_parent = true
	rocket.add_child(flame)
	var core := Polygon2D.new()
	core.color = GOLD
	core.polygon = PackedVector2Array([Vector2(-14, 0), Vector2(0, 46), Vector2(14, 0)])
	flame.add_child(core)
	var pulse := flame.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	pulse.tween_property(flame, "scale:y", 0.62, 0.14)
	pulse.tween_property(flame, "scale:y", 1.0, 0.17)


func _route(y: int) -> void:
	var current: int = Career.zone_index(Career.best_altitude)
	var goal: Dictionary = Career.zones[mini(current + 1, Career.zones.size() - 1)]
	var altitude: int = goal.height
	var route := _panel(page, Rect2(52, y, 860, 178), INK, 47)
	var name_text: String = goal.name
	var distance := "%d / %d м" % [Career.best_altitude, altitude]
	if current == Career.zones.size() - 1:
		name_text = "Все зоны открыты"
		distance = "%d м" % Career.best_altitude
	_text(route, Rect2(40, 14, 414, 86), name_text, 40, PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	_text(route, Rect2(462, 14, 358, 86), distance, 36, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_progress(route, Rect2(40, 112, 780, 26), Career.best_altitude, altitude, Color("486386"))


func _hangar() -> void:
	_button(Rect2(335, 70, 244, 126), "Следы", _open.bind(Page.TRAILS), 39, MINT)
	var model: Dictionary = Career.ships[ship_index]
	_text(page, Rect2(50, 223, 864, 98), model.name, 66, INK)
	_text(page, Rect2(62, 326, 840, 68), model.description, 38, INK)
	_rocket(594, 1.00, 0.045)
	_arrow(85, 530, -1, _rotate_ship)
	_arrow(729, 530, 1, _rotate_ship)
	_text(page, Rect2(286, 760, 392, 64), "%d / %d" % [ship_index + 1, Career.ships.size()], 38, MUTED)
	var action_box := Rect2(139, 841, 686, 122)
	if ship_index == Career.selected:
		var active := _panel(page, action_box, MINT, 44)
		_text(active, Rect2(0, 0, 686, 122), "Выбрано", 45, INK)
	elif ship_index in Career.owned:
		_button(action_box, "Выбрать", _choose_ship, 46, GOLD)
	else:
		var buy := _button(action_box, "", _choose_ship, 44, GOLD)
		_text(buy, Rect2(38, 0, 277, 110), "Купить", 43, INK)
		_icon(buy, STAR, Vector2(376, 55), 70)
		_text(buy, Rect2(429, 0, 210, 110), str(model.price), 43, INK)
	var discounts := false
	for key in UPGRADES:
		if Career.has_starter_price(key):
			discounts = true
			break
	if discounts:
		_text(page, Rect2(52, 971, 860, 66), "Улучшения всех ракет", 42, INK)
		_text(page, Rect2(52, 1031, 860, 47), "Первые уровни со скидкой отмечены зелёным", 34, INK,
			HORIZONTAL_ALIGNMENT_CENTER, false)
	else:
		_text(page, Rect2(52, 987, 860, 79), "Улучшения всех ракет", 42, INK)
	var y := 1088
	for key in UPGRADES:
		_upgrade_row(key, y)
		y += 169
	_launch(1967, 152)


func _trails() -> void:
	_text(page, Rect2(52, 244, 860, 110), "След ракеты", 74, INK)
	_text(page, Rect2(52, 354, 860, 76), "Одна покупка для всех ракет", 42, MUTED, HORIZONTAL_ALIGNMENT_CENTER, false)
	for index in Career.trails.size():
		_trail_card(index, 493 + index * 342)
	_launch(1910, 170)


func _trail_card(index: int, y: int) -> void:
	var item: Dictionary = Career.trails[index]
	var card := _panel(page, Rect2(52, y, 860, 302), PAPER, 45)
	_text(card, Rect2(32, 24, 440, 68), item.name, 45, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var night := _panel(card, Rect2(30, 106, 465, 165), INK, 37)
	if index != 0:
		var trail := TrailView.new()
		night.add_child(trail)
		trail.position = Vector2(314, 82)
		trail.scale = Vector2.ONE * 0.30
		trail.preview(index)
	var model := ShipView.new()
	night.add_child(model)
	model.configure(Career.selected, Career.levels)
	model.position = Vector2(378, 82)
	model.scale = Vector2.ONE * 0.44
	model.rotation = PI / 2.0
	var active: int = Career.selected_trail if Events.trail else 0
	if active == index:
		var equipped := _panel(card, Rect2(523, 106, 309, 165), MINT, 44)
		_text(equipped, Rect2(0, 0, 309, 165), "Выбрано", 39, INK)
	elif index in Career.owned_trails:
		_button(Rect2(575, y + 106, 309, 165), "Выбрать", _choose_trail.bind(index), 39, MINT)
	else:
		var buy := _button(Rect2(575, y + 106, 309, 165), "", _choose_trail.bind(index), 38, GOLD)
		buy.name = "BuyTrail%d" % index
		_text(buy, Rect2(0, 8, 309, 67), "Купить", 39, INK)
		_icon(buy, STAR, Vector2(95, 109), 60)
		_text(buy, Rect2(125, 75, 120, 67), str(item.price), 41, INK)


func _choose_trail(index: int) -> void:
	if not Career.choose_trail(index):
		_shortfall(0 if index in Career.owned_trails else Career.trails[index].price)
		return
	if index > 0 and not Events.trail:
		Events.trail = true
		Events.save_settings()
	_refresh()


func _upgrade_row(key: String, y: int) -> void:
	var card := _panel(page, Rect2(52, y, 860, 148), PAPER, 36)
	var title := "%s  %d/%d" % [UPGRADES[key], Career.levels[key], Career.LIMITS[key]]
	_text(card, Rect2(32, 7, 494, 68), title, 38, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_text(card, Rect2(32, 73, 494, 58), Career.upgrade_preview(key), 33, MUTED, HORIZONTAL_ALIGNMENT_LEFT, false)
	var cost: int = Career.upgrade_price(key)
	if cost < 0:
		_text(card, Rect2(552, 11, 288, 119), "Макс.", 39, MUTED)
	else:
		var starter := Career.has_starter_price(key)
		var buy := _button(Rect2(604, y + 13, 288, 118), "", _upgrade.bind(key), 32, MINT if starter else GOLD)
		buy.name = "Upgrade_" + key
		if starter:
			buy.tooltip_text = "Скидка на первые уровни"
		_icon(buy, STAR, Vector2(61, 54), 68)
		_text(buy, Rect2(111, 0, 154, 108), str(cost), 44, INK)


func _rotate_ship(step: int) -> void:
	ship_index = posmod(ship_index + step, Career.ships.size())
	_refresh()


func _choose_ship() -> void:
	if Career.choose_ship(ship_index):
		_refresh()
	else:
		_shortfall(0 if ship_index in Career.owned else Career.ships[ship_index].price)


func _upgrade(key: String) -> void:
	if Career.upgrade(key):
		_refresh()
		_notice("%s   %d/%d" % [UPGRADES[key], Career.levels[key], Career.LIMITS[key]])
	else:
		_shortfall(Career.upgrade_price(key))


func _shortfall(price: int) -> void:
	if price > Career.stars:
		_notice("Не хватает звёзд  •  %d" % (price - Career.stars))
	else:
		_notice("Не удалось сохранить")


func _notice(message: String) -> void:
	if is_instance_valid(toast):
		toast.queue_free()
	toast = _panel(page, Rect2(82, 230, 800, 126), INK, 42)
	_text(toast, Rect2(22, 0, 756, 126), message, 40, PAPER)
	var fade := toast.create_tween()
	fade.tween_interval(1.25)
	fade.tween_property(toast, "modulate:a", 0.0, 0.25)
	fade.tween_callback(toast.queue_free)


func _badge(button: Button, daily: bool) -> void:
	var count := 0
	for task in Career.tasks(daily):
		if not task.claimed and task.progress >= task.target:
			count += 1
	if count:
		var dot := _panel(button, Rect2(349, -24, 76, 76), Color("c73948"), 38)
		_text(dot, Rect2(0, 0, 76, 76), str(count), 34, Color.WHITE)


func _missions(daily: bool) -> void:
	var tasks: Array = Career.tasks(daily)
	var completed := 0
	for task in tasks:
		if task.claimed:
			completed += 1
	var title := "Задания дня" if daily else "Достижения"
	_text(page, Rect2(44, 262, 876, 122), title, 77, INK)
	_text(page, Rect2(52, 388, 860, 70), "Получено наград  %d / %d" % [completed, tasks.size()], 38, MUTED)
	var first := task_page * PER_PAGE
	for i in range(first, mini(first + PER_PAGE, tasks.size())):
		_task_card(tasks[i], 523 + (i - first) * 275)
	if daily:
		_text(page, Rect2(55, 1440, 854, 78), "Новые задания каждый день", 40, INK)
		_launch(1634, 192)
	else:
		var pages := ceili(float(tasks.size()) / PER_PAGE)
		_arrow(82, 1940, -1, _turn_page.bind(pages))
		_arrow(732, 1940, 1, _turn_page.bind(pages))
		_text(page, Rect2(232, 1940, 500, 140), "%d / %d" % [task_page + 1, pages], 46, INK)


func _turn_page(step: int, pages: int) -> void:
	task_page = posmod(task_page + step, pages)
	_refresh()


func _task_card(task: Dictionary, y: int) -> void:
	var card := _panel(page, Rect2(52, y, 860, 238), PAPER, 41)
	_text(card, Rect2(37, 16, 786, 68), task.name, 43, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var count := "%d / %d" % [task.progress, task.target]
	_text(card, Rect2(37, 93, 436, 56), count, 35, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	_progress(card, Rect2(37, 167, 437, 22), task.progress, task.target)
	if task.claimed:
		_text(card, Rect2(514, 98, 314, 105), "Получено", 38, Color("167662"))
	elif task.progress >= task.target:
		var claim := _button(Rect2(560, y + 85, 324, 127), "", _claim.bind(task.id, task.reward), 34, GOLD)
		_text(claim, Rect2(0, 2, 324, 56), "Забрать", 34, INK)
		_icon(claim, STAR, Vector2(102, 83), 47)
		_text(claim, Rect2(136, 54, 130, 58), "+%d" % task.reward, 34, INK)
	else:
		_icon(card, STAR, Vector2(595, 152), 69)
		_text(card, Rect2(638, 100, 177, 105), "+%d" % task.reward, 41, INK)


func _claim(id: String, reward: int) -> void:
	var success: bool = Career.claim(id)
	_refresh()
	if success:
		_notice("Звёзды   +%d" % reward)
	else:
		_notice("Награда недоступна")


func _records() -> void:
	_text(page, Rect2(52, 260, 860, 123), "Рекорды", 83, INK)
	var facts := [
		["Очки", str(Career.high_score)], ["Высота", "%d м" % Career.best_altitude],
		["Комбо", "x%d" % Career.best_combo], ["Полёты", str(Career.flights)]
	]
	for i in facts.size():
		var card := _panel(page, Rect2(52 + (i % 2) * 446, 454 + floori(i / 2.0) * 240, 414, 207), PAPER, 44)
		_text(card, Rect2(10, 20, 394, 65), facts[i][0], 38, MUTED)
		_text(card, Rect2(12, 88, 390, 95), facts[i][1], 57, INK)
	_route(958)
	var leaderboard := _panel(page, Rect2(52, 1196, 860, 685), PAPER, 49)
	_icon(leaderboard, TROPHY, Vector2(100, 73), 121)
	_text(leaderboard, Rect2(176, 12, 635, 122), "Лучшие полёты", 54, INK)
	for i in 5:
		var result: int = RecordsManager.top_scores[i]
		var y := 149 + i * 102
		if i == 0:
			_panel(leaderboard, Rect2(28, y, 804, 92), GOLD, 30)
		_text(leaderboard, Rect2(38, y, 120, 92), str(i + 1), 44, INK)
		var score := str(result) if result > 0 else "—"
		_text(leaderboard, Rect2(168, y, 613, 92), score, 44, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_launch(1950, 160)


func _progress(parent: Control, rect: Rect2, value: int, target: int, bg := Color("dceaf2")) -> void:
	var radius := roundi(rect.size.y / 2)
	_panel(parent, rect, bg, radius)
	if value > 0:
		rect.size.x = clampf(rect.size.x * value / maxi(target, 1), rect.size.y, rect.size.x)
		_panel(parent, rect, Color("21bc9b"), radius)


func _style(tint: Color, radius: int, depth := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(radius)
	style.border_width_bottom = depth
	style.border_color = Color("e49c29") if tint == GOLD else Color("b4d2e0")
	if depth > 0:
		style.shadow_color = Color(0.06, 0.21, 0.36, 0.12)
		style.shadow_offset = Vector2(0, 6)
		style.shadow_size = 5
	return style


func _panel(parent: Control, box: Rect2, tint: Color, radius: int) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = box.position
	panel.size = box.size
	panel.add_theme_stylebox_override("panel", _style(tint, radius))
	parent.add_child(panel)
	return panel


func _icon(parent: Control, image: Texture2D, center: Vector2, width: float) -> void:
	var icon := Sprite2D.new()
	icon.texture = image
	icon.position = center
	icon.scale = Vector2.ONE * (width / image.get_width())
	parent.add_child(icon)


func _text(parent: Control, box: Rect2, caption: String, point: int, tint: Color,
		align := HORIZONTAL_ALIGNMENT_CENTER, display := true) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if display:
		label.add_theme_font_override("font", TITLE)
	label.add_theme_color_override("font_color", tint)
	var font := label.get_theme_font("font")
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, point).x
	if width > box.size.x:
		point = floori(point * box.size.x / width)
	label.add_theme_font_size_override("font_size", point)
	label.text = caption
	label.position = box.position
	label.size = box.size
	parent.add_child(label)
	return label


func _button(box: Rect2, caption: String, action: Callable, point := 40, tint := PAPER) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.position = box.position
	button.size = box.size
	button.pivot_offset = box.size / 2
	var radius := mini(53, roundi(box.size.y / 3.0))
	var normal := _style(tint, radius, 12)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = tint.lightened(0.18)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", _style(tint.darkened(0.04), radius, 5))
	button.pressed.connect(action)
	page.add_child(button)
	if not caption.is_empty():
		_text(button, Rect2(22, -5, box.size.x - 44, box.size.y), caption, point, INK)
	return button


func _arrow(x: int, y: int, step: int, action: Callable) -> void:
	var arrow := _button(Rect2(x, y, 150, 140), "", action.bind(step))
	var tip := Line2D.new()
	tip.default_color = INK
	tip.width = 16
	tip.joint_mode = Line2D.LINE_JOINT_ROUND
	tip.begin_cap_mode = Line2D.LINE_CAP_ROUND
	tip.end_cap_mode = Line2D.LINE_CAP_ROUND
	tip.antialiased = true
	tip.points = PackedVector2Array([Vector2(-13, -28), Vector2(17, 0), Vector2(-13, 28)])
	tip.position = Vector2(75, 65)
	tip.scale.x = step
	arrow.add_child(tip)
