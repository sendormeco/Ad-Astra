extends Node2D
# The course is streamed a few seconds ahead. Removing a row removes all its objects.
const STAR := preload("res://star.tscn")
const ROCKS := [preload("res://asteroid1.tscn"), preload("res://asteroid_2.tscn"),
	preload("res://asteroid_3.tscn"), preload("res://asteroid_4.tscn"), preload("res://grey_meteor1.tscn"),
	preload("res://grey_meteor_2.tscn"), preload("res://grey_meteor_3.tscn"), preload("res://grey_meteor_4.tscn")]
const GATE := preload("res://flight_gate.gd")
var next_y := -750.0
var row := 0
var rng := RandomNumberGenerator.new()
@onready var game = get_parent()

func _ready() -> void:
	rng.randomize()

func _physics_process(_dt: float) -> void:
	var y: float = game.camera.position.y
	if game.rocket.is_dead:
		return
	if next_y > y + 4500.0:
		row = floori(-y / 3800.0)
		next_y = y
	while next_y >= y - 9500.0:
		_spawn_row()
	for child in get_children():
		if child.position.y > y + 5300.0:
			child.queue_free()

func _spawn_row() -> void:
	var line := Node2D.new()
	line.position = Vector2(0, next_y)
	add_child(line)
	var lane := rng.randf_range(-770.0, 770.0)
	if row == 0:
		lane = 0.0
	# Coin patterns leave gaps and point toward the acceleration rings.
	var is_gate := row % 6 == 2
	var pattern := rng.randi_range(0,3)
	if is_gate:
		lane = 0.0 if row == 2 else rng.randf_range(-590.0,590.0)
		var gate := GATE.new()
		gate.position = Vector2(lane, -1350)
		line.add_child(gate)
	for i in range(3 if is_gate else 5):
		var star := STAR.instantiate()
		var x := lane
		if not is_gate and row > 0:
			match pattern:
				1: x += (i - 2) * 112
				2: x += sin(i * 1.57) * 180
				3: x += (-1 if i % 2 == 0 else 1) * 215
		star.position = Vector2(clampf(x, -995,995), -i * 300)
		line.add_child(star)
	if not is_gate and next_y < -120000.0 and row % 3 == 0:
		var variant := rng.randi_range(0,3) + (4 if next_y < -900000 else 0)
		var rock = ROCKS[variant].instantiate()
		rock.position = Vector2(-signf(lane) * rng.randf_range(250,770), -790)
		rock.direction = rng.randf_range(-1,1)
		line.add_child(rock)
	row += 1
	next_y -= 3800.0
