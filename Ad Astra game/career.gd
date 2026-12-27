extends Node

## Career keeps the wallet, purchases and all reward receipts in one transaction.
## The two save slots alternate so an interrupted write leaves a complete profile.
signal changed

const LIMITS := {"fuel": 50, "engine": 11, "control": 6, "armor": 5, "magnet": 6}
const PRICES := {"fuel": 26, "engine": 65, "control": 35, "armor": 140, "magnet": 90}
const PRICE_STEP := {"fuel": 4, "engine": 35, "control": 28, "armor": 85, "magnet": 60}
# Each branch has its own starter curve. From the first level beyond it,
# charge exactly three times the price of that same upgrade in 1.11.
const STARTER_PRICES := {
	"fuel": [8, 16, 30, 55, 90],
	"engine": [12, 25, 55, 115, 220, 420],
	"control": [10, 25, 65, 170],
	"armor": [20, 55, 255],
	"magnet": [15, 40, 115, 340]
}
const SAVE_FILES := ["career11_a.json", "career11_b.json"]
const COUNTERS := ["flights", "altitude", "combo", "stars", "perfect", "turbo", "rings", "hits", "taps", "score"]

var zones: Array = [
	{"name": "Тропосфера", "height": 0, "reward": 0},
	{"name": "Стратосфера", "height": 1200, "reward": 10},
	{"name": "Мезосфера", "height": 4000, "reward": 25},
	{"name": "Термосфера", "height": 8000, "reward": 50},
	{"name": "Орбита Земли", "height": 15000, "reward": 80},
	{"name": "Луна", "height": 30000, "reward": 120},
	{"name": "Марс", "height": 50000, "reward": 160},
	{"name": "Юпитер", "height": 75000, "reward": 225},
	{"name": "Сатурн", "height": 100000, "reward": 300},
	{"name": "Дальний космос", "height": 150000, "reward": 500}
]

# Ship bonuses are independent of hangar levels. The original rocket is neutral.
var ships: Array = [
	{"name": "Астра", "description": "Базовая ракета", "price": 0, "color": Color("bc3e3b"),
		"fuel": 0, "thrust": 1.0, "turn": 1.0, "armor": 0, "magnet": 1.0},
	{"name": "Чиж", "description": "Поворот быстрее на 20%", "price": 240, "color": Color("0d9fa0"),
		"fuel": 0, "thrust": 1.0, "turn": 1.2, "armor": 0, "magnet": 1.0},
	{"name": "Искра", "description": "Тяга +12%", "price": 375, "color": Color("ed812c"),
		"fuel": 0, "thrust": 1.12, "turn": 1.0, "armor": 0, "magnet": 1.0},
	{"name": "Бриз", "description": "Топливо +3", "price": 510, "color": Color("2676d2"),
		"fuel": 3, "thrust": 1.0, "turn": 1.0, "armor": 0, "magnet": 1.0},
	{"name": "Пульсар", "description": "Радиус магнита +50%", "price": 675, "color": Color("9657bf"),
		"fuel": 0, "thrust": 1.0, "turn": 1.0, "armor": 0, "magnet": 1.5},
	{"name": "Бастион", "description": "Броня +2", "price": 960, "color": Color("667a93"),
		"fuel": 0, "thrust": 1.0, "turn": 1.0, "armor": 2, "magnet": 1.0},
	{"name": "Комета", "description": "Тяга и поворот +18%", "price": 1230, "color": Color("e04a85"),
		"fuel": 0, "thrust": 1.18, "turn": 1.18, "armor": 0, "magnet": 1.0},
	{"name": "Вояджер", "description": "Топливо +6, броня +1", "price": 1650, "color": Color("39ab68"),
		"fuel": 6, "thrust": 1.0, "turn": 1.0, "armor": 1, "magnet": 1.0},
	{"name": "Орион", "description": "Магнит +70%, тяга +15%", "price": 2100, "color": Color("4658bb"),
		"fuel": 0, "thrust": 1.15, "turn": 1.0, "armor": 0, "magnet": 1.7},
	{"name": "Гелиос", "description": "Топливо +5, тяга +25%", "price": 2850, "color": Color("f5ab23"),
		"fuel": 5, "thrust": 1.25, "turn": 1.0, "armor": 0, "magnet": 1.0}
]

# Index zero is always available, including on profiles created before 1.11.
var trails: Array = [
	{"name": "Без следа", "price": 0},
	{"name": "Иней", "price": 180},
	{"name": "Сияние", "price": 360},
	{"name": "Золотой", "price": 720}
]
var selected_trail := 0
var owned_trails: Array = [0]

# Each daily set draws one task from each column. No random seed or network needed.
const DAILY := [
	[["flights", "Полёты", 3, 20], ["stars", "Собери звёзды", 25, 20],
		["hits", "Попади в дугу", 12, 20], ["rings", "Пролети сквозь кольца", 3, 20]],
	[["perfect", "Идеальные попадания", 5, 25], ["altitude", "Высота за полёт, м", 1500, 25],
		["combo", "Серия за полёт", 4, 25], ["hits", "Попади в дугу", 18, 25]],
	[["turbo", "Включи турбо", 2, 35], ["rings", "Пролети сквозь кольца", 6, 35],
		["stars", "Собери звёзды", 60, 35], ["flights", "Полёты", 5, 35]]
]

# The metric and target form a stable ID even if the display order changes.
const BADGES := [
	["flights", "Первый полёт", 1, 10], ["combo", "Серия попаданий", 3, 10],
	["perfect", "Идеальные попадания", 3, 10], ["stars", "Звёзды за все полёты", 25, 10],
	["rings", "Сквозь кольца", 3, 15], ["turbo", "Первое турбо", 1, 15],
	["upgrades", "Первое улучшение", 1, 10], ["ships", "Ракеты в ангаре", 2, 15],
	["flights", "Полёты", 10, 25], ["combo", "Серия попаданий", 8, 30],
	["hits", "Попадания в дугу", 100, 25], ["perfect", "Идеальные попадания", 30, 30],
	["rings", "Сквозь кольца", 20, 35], ["stars", "Звёзды за все полёты", 250, 35],
	["turbo", "Включения турбо", 10, 30], ["upgrades", "Улучшения", 10, 40],
	["ships", "Ракеты в ангаре", 5, 60], ["flights", "Полёты", 50, 60],
	["combo", "Серия попаданий", 15, 70], ["stars", "Звёзды за все полёты", 1000, 70],
	["hits", "Попадания в дугу", 500, 60], ["rings", "Сквозь кольца", 100, 70],
	["turbo", "Включения турбо", 50, 70], ["perfect", "Идеальные попадания", 150, 70],
	["upgrades", "Улучшения", 35, 100], ["ships", "Вся коллекция ракет", 10, 150],
	["flights", "Полёты", 150, 150], ["combo", "Серия попаданий", 30, 100],
	["stars", "Звёзды за все полёты", 5000, 150], ["hits", "Попадания в дугу", 2000, 120],
	["rings", "Сквозь кольца", 500, 180], ["turbo", "Включения турбо", 200, 150],
	["perfect", "Идеальные попадания", 500, 150], ["upgrades", "Все улучшения", 73, 250]
]

var stars := 0
var levels := {"fuel": 1, "engine": 1, "control": 1, "armor": 1, "magnet": 1}
var selected := 0
var owned: Array = [0]
var high_score: int:
	get: return int(_totals.get("score", 0))
var best_altitude: int:
	get: return int(_totals.get("altitude", 0))
var best_combo: int:
	get: return int(_totals.get("combo", 0))
var flights: int:
	get: return int(_totals.get("flights", 0))

var _totals := {}
var _today := {}
var _claimed := {}
var _date := ""
var _revision := 0
var _last_flight := 0
var _issued_id := 0
var _folder := "user://"

func _ready() -> void:
	load_profile()

func load_profile() -> void:
	var latest := {}
	for filename in SAVE_FILES:
		var candidate := _read_slot(_folder + filename)
		if int(candidate.get("revision", 0)) > int(latest.get("revision", 0)):
			latest = candidate
	if not latest.is_empty():
		_restore(latest)
	else:
		_import_legacy()
	_issued_id = _last_flight
	if _roll_day() or _revision == 0:
		_save()

func _legacy(filename: String, section: String, key: String, fallback: int) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(_folder + filename) == OK:
		var value = cfg.get_value(section, key, fallback)
		if value is int:
			return value
	return fallback

func _import_legacy() -> void:
	stars = maxi(0, _legacy("stars.cfg", "Stars", "collected", 0))
	for key in LIMITS:
		levels[key] = clampi(_legacy("upgrades.cfg", "Upgrades", key, 1), 1, LIMITS[key])
	_totals = {"score": maxi(0, _legacy("high_score.cfg", "HighScore", "score", 0))}
	_today = {}
	_date = ""
	_claimed = {}
	_revision = 0
	_last_flight = 0
	owned = [0]
	selected = 0
	owned_trails = [0]
	selected_trail = 0

func _snapshot() -> Dictionary:
	return {
		"version": 1, "revision": _revision, "last": _last_flight, "stars": stars,
		"levels": levels.duplicate(), "selected": selected, "owned": owned.duplicate(),
		"selected_trail": selected_trail, "owned_trails": owned_trails.duplicate(),
		"date": _date, "claimed": _claimed.duplicate(),
		"totals": _totals.duplicate(), "today": _today.duplicate()
	}

func _read_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var state: Dictionary = json.data
	if state.get("version") != 1 or not state.get("owned") is Array or not state.get("date") is String:
		return {}
	for key in ["revision", "last", "stars", "selected"]:
		if not _valid_count(state.get(key)):
			return {}
	for key in ["levels", "totals", "today", "claimed"]:
		if not state.get(key) is Dictionary:
			return {}
		for value in state[key].values():
			if key == "claimed":
				if not value is bool:
					return {}
			elif not _valid_count(value):
				return {}
	for key in LIMITS:
		if not state.levels.has(key) or state.levels[key] < 1 or state.levels[key] > LIMITS[key]:
			return {}
	for index in state.owned:
		if not _valid_count(index) or index >= ships.size():
			return {}
	if not state.owned.has(0.0) or not state.owned.has(state.selected):
		return {}
	if not state.has("owned_trails") and not state.has("selected_trail"):
		state.owned_trails = [0.0]
		state.selected_trail = 0.0
	if not state.get("owned_trails") is Array or not _valid_count(state.get("selected_trail")):
		return {}
	for index in state.owned_trails:
		if not _valid_count(index) or index >= trails.size():
			return {}
	if not state.owned_trails.has(0.0) or not state.owned_trails.has(state.selected_trail):
		return {}
	return state

func _valid_count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 9007199254740991 and int(value) == value

func _restore(state: Dictionary) -> void:
	_revision = int(state.revision)
	_last_flight = int(state.last)
	stars = int(state.stars)
	selected = int(state.selected)
	owned = []
	for index in state.owned:
		owned.append(int(index))
	selected_trail = int(state.selected_trail)
	owned_trails = []
	for index in state.owned_trails:
		owned_trails.append(int(index))
	for key in LIMITS:
		levels[key] = int(state.levels[key])
	_date = state.date
	_claimed = state.claimed.duplicate()
	_totals = state.totals.duplicate()
	_today = state.today.duplicate()
	for stats in [_totals, _today]:
		for key in stats:
			stats[key] = int(stats[key])

func _save() -> bool:
	var state := _snapshot()
	state.revision = _revision + 1
	var path: String = _folder + SAVE_FILES[(_revision + 1) % 2]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(state))
	file.close()
	if _read_slot(path).get("revision", 0) != _revision + 1:
		return false
	_revision += 1
	return true

func _commit(previous: Dictionary) -> bool:
	if not _save():
		_restore(previous)
		push_error("Не удалось сохранить прогресс Ad Astra")
		return false
	changed.emit()
	return true

func _roll_day() -> bool:
	var date := Time.get_date_string_from_system()
	if date <= _date:
		return false
	_date = date
	_today.clear()
	for key in _claimed.keys():
		if key.begins_with("day/"):
			_claimed.erase(key)
	return true

func zone_index(meters: int) -> int:
	for index in range(zones.size() - 1, 0, -1):
		if meters >= zones[index].height:
			return index
	return 0

func choose_ship(index: int) -> bool:
	if index < 0 or index >= ships.size():
		return false
	if selected == index:
		return true
	var previous := _snapshot()
	if not owned.has(index):
		if stars < ships[index].price:
			return false
		stars -= ships[index].price
		owned.append(index)
	selected = index
	return _commit(previous)

func choose_trail(index: int) -> bool:
	if index < 0 or index >= trails.size():
		return false
	if selected_trail == index:
		return true
	var previous := _snapshot()
	if not owned_trails.has(index):
		var price: int = trails[index].price
		if stars < price:
			return false
		stars -= price
		owned_trails.append(index)
	selected_trail = index
	return _commit(previous)

func has_starter_price(key: String) -> bool:
	return STARTER_PRICES.has(key) and levels[key] <= STARTER_PRICES[key].size()

func upgrade_price(key: String) -> int:
	if not LIMITS.has(key) or levels[key] >= LIMITS[key]:
		return -1
	var step := int(levels[key]) - 1
	if has_starter_price(key):
		return STARTER_PRICES[key][step]
	return 3 * (PRICES[key] + step * PRICE_STEP[key])

func upgrade(key: String) -> bool:
	var price := upgrade_price(key)
	if price < 0 or stars < price:
		return false
	var previous := _snapshot()
	levels[key] += 1
	stars -= price
	return _commit(previous)

func upgrade_preview(key: String) -> String:
	if upgrade_price(key) < 0:
		return "Максимум"
	match key:
		"fuel":
			if levels.fuel == 1:
				return "+4 к запасу топлива"
			if levels.fuel == 2:
				return "+2 к запасу топлива"
			return "+1 к баку и регенерации" if (levels.fuel + 1) % 10 == 0 else "+1 к запасу топлива"
		"engine":
			if levels.engine == 1:
				return "+18% тяги, +5% скорости"
			if levels.engine == 2:
				return "+10% тяги, +3% скорости"
			return "+4% тяги, +1% скорости"
		"control":
			return "Открыть кнопки поворота" if levels.control == 1 else "Поворот +0,6 рад/с"
		"armor":
			return "+1 к броне"
		"magnet":
			return "Притягивать звёзды" if levels.magnet == 1 else "+200 к радиусу"
	return ""

func _progress(metric: String, daily: bool) -> int:
	if metric == "ships":
		return owned.size()
	if metric == "upgrades":
		var count := 0
		for value in levels.values():
			count += int(value) - 1
		return count
	return int((_today if daily else _totals).get(metric, 0))

func tasks(daily: bool) -> Array:
	if _roll_day():
		_save()
	var list: Array = BADGES
	if daily:
		var day := floori(Time.get_unix_time_from_datetime_string(_date) / 86400.0)
		list = []
		for group in DAILY:
			list.append(group[day % group.size()])
	var result := []
	for row in list:
		var id := ("day/" + _date if daily else "badge") + "/%s/%d" % [row[0], row[2]]
		result.append({"id": id, "name": row[1], "progress": mini(_progress(row[0], daily), row[2]),
			"target": row[2], "reward": row[3], "claimed": _claimed.has(id)})
	return result

func claim(id: String) -> bool:
	for task in tasks(id.begins_with("day/")):
		if task.id != id:
			continue
		if task.claimed or task.progress < task.target:
			return false
		var previous := _snapshot()
		_claimed[id] = true
		stars += task.reward
		return _commit(previous)
	return false

func begin_flight() -> int:
	_issued_id += 1
	return _issued_id

func finish_flight(data: Dictionary) -> Dictionary:
	var empty := {"earned": 0, "zone_bonus": 0, "record": false, "saved": false}
	if int(data.get("taps", 0)) <= 0:
		return empty
	if not data.has("id"):
		data.id = begin_flight()
	var id := int(data.id)
	if id <= _last_flight:
		empty.saved = true
		return empty
	_issued_id = maxi(_issued_id, id)
	var previous := _snapshot()
	_roll_day()
	_last_flight = id
	var old_zone := zone_index(best_altitude)
	var record := int(data.get("score", 0)) > high_score
	for key in COUNTERS:
		var value := 1 if key == "flights" else maxi(0, int(data.get(key, 0)))
		for stats in [_today, _totals]:
			var old := int(stats.get(key, 0))
			stats[key] = maxi(old, value) if key in ["score", "altitude", "combo"] else old + value
	var zone_bonus := 0
	for index in range(old_zone + 1, zone_index(best_altitude) + 1):
		zone_bonus += int(zones[index].reward)
	# Reward pickups in full, plus altitude, precision and the first passage of each zone.
	var earned := maxi(0, int(data.get("stars", 0))) + zone_bonus
	earned += clampi(floori(float(data.get("altitude", 0)) / 250.0), 0, 50)
	earned += clampi(int(data.get("perfect", 0)), 0, 12) + clampi(int(data.get("rings", 0)), 0, 10) * 2
	stars += earned
	if not _commit(previous):
		return empty
	return {"earned": earned, "zone_bonus": zone_bonus, "record": record, "saved": true}
