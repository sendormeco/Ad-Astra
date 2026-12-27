extends SceneTree

# The fixture is always isolated from the player's actual profile.
const PROFILE := preload("res://career.gd")
var checks := 0
var failures := 0
var folder := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		push_error(message)
		failures += 1

func _open():
	var profile = PROFILE.new()
	profile._folder = folder
	profile.load_profile()
	return profile

func _legacy(filename: String, section: String, entries: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for key in entries:
		cfg.set_value(section, key, entries[key])
	_check(cfg.save(folder + filename) == OK, "Could not set up legacy fixture")

func _prices() -> void:
	var catalog := PROFILE.new()
	var old_ships := [0, 80, 125, 170, 225, 320, 410, 550, 700, 950]
	var old_trails := [0, 60, 120, 240]
	var ships_ok := catalog.ships.size() == old_ships.size()
	var trails_ok := catalog.trails.size() == old_trails.size()
	for i in catalog.ships.size():
		ships_ok = ships_ok and catalog.ships[i].price == 3 * old_ships[i]
	for i in catalog.trails.size():
		trails_ok = trails_ok and catalog.trails[i].price == 3 * old_trails[i]
	_check(ships_ok, "Expected triple ship prices")
	_check(trails_ok, "Expected triple trail prices")
	# Original starting price, 1.11 increment, first two 1.12 purchases and first regular step.
	var cases := {
		"fuel": [26, 4, 8, 16, 6], "engine": [65, 35, 12, 25, 7],
		"control": [35, 28, 10, 25, 5], "armor": [140, 85, 20, 55, 4],
		"magnet": [90, 60, 15, 40, 5]
	}
	for key in cases:
		var row: Array = cases[key]
		var previous := 0
		var valid := true
		for level in range(1, PROFILE.LIMITS[key]):
			catalog.levels[key] = level
			var price := catalog.upgrade_price(key)
			var normal: int = 3 * (row[0] + (level - 1) * row[1])
			valid = valid and price > previous and not catalog.upgrade_preview(key).is_empty()
			if level <= 2:
				valid = valid and price == row[level + 1]
			if level < row[4]:
				valid = valid and catalog.has_starter_price(key) and price < normal
			else:
				valid = valid and not catalog.has_starter_price(key) and price == normal
			previous = price
		catalog.levels[key] = PROFILE.LIMITS[key]
		_check(valid and catalog.upgrade_price(key) == -1, "Invalid discount curve for " + key)
	catalog.free()

func _preserve_purchases() -> void:
	# Old prices were lower. Loading a 1.11 profile must not collect the difference.
	var current = _open()
	var state: Dictionary = current._snapshot()
	state.stars = 7
	state.owned = [0, 1, 8]
	state.selected = 8
	state.owned_trails = [0, 3]
	state.selected_trail = 3
	state.levels.engine = 6
	var latest: String = PROFILE.SAVE_FILES[current._revision % 2]
	var file := FileAccess.open(folder + latest, FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.close()
	current.free()
	current = _open()
	_check(current.stars == 7 and current.selected == 8 and current.selected_trail == 3
		and current.levels == state.levels, "Pre-1.12 purchases or wallet changed")
	_check(current.choose_ship(0) and current.choose_ship(8) and current.choose_trail(0)
		and current.choose_trail(3) and current.stars == 7, "Previously bought items were charged again")
	_check(not current.upgrade("engine") and current.stars == 7, "Insufficient balance debited")
	current.free()

func _trails(profile) -> void:
	# Replay a 1.1.0 slot. No trail was selected before the shop existed.
	var old_save: Dictionary = profile._snapshot()
	old_save.erase("selected_trail")
	old_save.erase("owned_trails")
	var latest: String = PROFILE.SAVE_FILES[profile._revision % 2]
	var file := FileAccess.open(folder + latest, FileAccess.WRITE)
	file.store_string(JSON.stringify(old_save))
	file.close()
	profile.free()
	profile = _open()
	_check(profile.stars == old_save.stars and profile.selected == old_save.selected
		and profile.flights == old_save.totals.flights, "Pre-shop save lost progress")
	_check(profile.owned_trails == [0] and profile.selected_trail == 0, "Default trail should be off")
	_check(profile.trails.size() >= 4 and profile.trails[3].name == "Золотой", "Missing trail options")
	_check(not profile.choose_trail(-1) and not profile.choose_trail(profile.trails.size()), "Invalid trail ID")
	var total := 0
	for index in range(1, profile.trails.size()):
		total += int(profile.trails[index].price)
	profile.stars = total
	for index in range(1, profile.trails.size()):
		var before: int = profile.stars
		_check(profile.choose_trail(index) and profile.selected_trail == index
			and profile.stars == before - profile.trails[index].price, "Incorrect trail purchase")
	profile.free()
	profile = _open()
	_check(profile.stars == 0 and profile.selected_trail == 3 and profile.owned_trails == [0,1,2,3],
		"Trail purchases not restored")
	_check(profile.choose_trail(0) and profile.choose_trail(2) and profile.stars == 0,
		"Selecting owned trail should be free")
	var bad: Dictionary = profile._snapshot()
	bad.owned_trails = [0]
	latest = PROFILE.SAVE_FILES[profile._revision % 2]
	file = FileAccess.open(folder + latest, FileAccess.WRITE)
	file.store_string(JSON.stringify(bad))
	file.close()
	profile.free()
	profile = _open()
	_check(profile.selected_trail == 0 and profile.owned_trails == [0,1,2,3], "Unowned trail accepted")
	profile.free()

func _run() -> void:
	_prices()
	folder = "user://career_test_%d_%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	_legacy("stars.cfg", "Stars", {"collected": 80})
	_legacy("high_score.cfg", "HighScore", {"score": 450})
	_legacy("upgrades.cfg", "Upgrades", {"engine": 3, "fuel": 0, "armor": 99})
	var profile = _open()
	_check(profile.stars == 80 and profile.high_score == 450, "Legacy wallet or score lost")
	_check(profile.levels.engine == 3 and profile.levels.fuel == 1 and profile.levels.armor == 5,
		"Legacy migration should clamp levels")
	_check(profile.levels.control == 1 and profile.levels.magnet == 1, "Missing key did not default to 1")
	_check(profile._revision == 1, "New profile missing")
	_check(profile.owned == [0] and profile.selected == 0, "Original ship missing")
	_check(not profile.choose_ship(9) and not profile.choose_ship(-1) and not profile.choose_ship(10),
		"Invalid ship transaction")
	_check(not profile.choose_ship(1) and profile.stars == 80, "Old price accepted for a new purchase")
	profile.stars = 240
	_check(profile.choose_ship(1) and profile.stars == 0, "Purchase did not charge exact price")
	_check(not profile.choose_trail(1) and profile.owned_trails == [0] and profile.selected_trail == 0,
		"Insufficient funds should not unlock trails")
	_check(profile.choose_ship(0) and profile.choose_ship(1) and profile.stars == 0, "Charged twice for ship")
	_check(not profile.upgrade("armor") and not profile.upgrade("fuel") and not profile.upgrade("bad"),
		"Invalid upgrade accepted")
	_check(profile.tasks(false).size() >= 30 and profile.tasks(true).size() == 3, "Quest counts")
	var badge: Dictionary = profile.tasks(false)[0]
	_check(not profile.claim(badge.id), "Unfinished achievement paid")
	_check(profile.zone_index(1199) == 0 and profile.zone_index(1200) == 1 and profile.zone_index(999999) == 9,
		"Zone boundaries")
	_check(profile.finish_flight({"taps": 0, "stars": 50}).earned == 0 and profile.flights == 0,
		"No reward until launch")
	var run := {"id": profile.begin_flight(), "score": 500, "altitude": 4200, "combo": 8, "stars": 60,
		"perfect": 5, "turbo": 2, "rings": 6, "hits": 18, "taps": 22}
	var result: Dictionary = profile.finish_flight(run)
	_check(result.saved and result.record and result.zone_bonus == 35 and result.earned == 128,
		"First-time zone rewards or payout incorrect")
	_check(profile.stars == 128 and profile.flights == 1 and profile.best_combo == 8 and profile.best_altitude == 4200,
		"Run stats not recorded")
	profile.free()
	profile = _open()
	_check(profile.selected == 1 and profile.owned == [0, 1] and profile.high_score == 500,
		"Purchase or record did not persist")
	_check(profile.finish_flight(run).earned == 0 and profile.stars == 128 and profile.flights == 1,
		"Reward duplicated across restart")
	for i in range(4):
		run.id = profile.begin_flight()
		var again: Dictionary = profile.finish_flight(run)
		_check(again.saved and not again.record and again.earned == 93 and again.zone_bonus == 0,
			"Repeated zone paid a second reward")
	_check(profile.claim(badge.id) and not profile.claim(badge.id) and not profile.claim("bad"),
		"One-time badge claim")
	var before: int = profile.stars
	var price: int = profile.upgrade_price("control")
	_check(price > 0 and profile.upgrade("control") and profile.stars == before - price, "Upgrade debit")
	var today: Array = profile.tasks(true)
	for task in today:
		_check(profile.claim(task.id) and not profile.claim(task.id), "Daily reward should pay exactly once")
	before = profile.stars
	profile.free()
	profile = _open()
	_check(profile.flights == 5 and profile.stars == before and profile.levels.control == 2, "Saved progression")
	_check(not profile.claim(today[0].id) and not profile.claim(badge.id), "Repeated reward after restart")
	profile._date = "2001-01-01"
	for task in profile.tasks(true):
		_check(task.progress == 0 and not task.claimed, "Daily rollover")
	_check(profile.tasks(false)[0].claimed, "Rollover cleared achievements")
	_check(profile.upgrade("fuel"), "Failed to write next revision")
	var latest: String = PROFILE.SAVE_FILES[profile._revision % 2]
	profile.free()
	var file := FileAccess.open(folder + latest, FileAccess.WRITE)
	file.store_string('{"version":1,"stars":')
	file.close()
	profile = _open()
	_check(profile.stars == before and profile.selected == 1 and profile.flights == 5 and profile.levels.fuel == 1,
		"Interrupted save did not recover previous slot")
	_check(profile.upgrade("fuel"), "Recovered profile must remain writable")
	_trails(profile)
	_preserve_purchases()
	var original := ConfigFile.new()
	_check(original.load(folder + "stars.cfg") == OK and original.get_value("Stars", "collected") == 80,
		"Legacy save overwritten")
	var dir := DirAccess.open(folder)
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(folder)
	print("Career tests: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)
