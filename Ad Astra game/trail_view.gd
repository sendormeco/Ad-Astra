extends Node2D
# A fixed number of nozzle samples, shared by the two ribbons. The shop
# renders the same geometry once, without starting a flight or spawning particles.
const LIMIT := 13
const NOZZLE := Vector2(0, 149)
var _spark := PackedVector2Array([Vector2(0, -1.6), Vector2(0.28, -0.3), Vector2(1, 0), Vector2(0.28, 0.3),
	Vector2(0, 1.6), Vector2(-0.28, 0.3), Vector2(-1, 0), Vector2(-0.28, -0.3)])
var _rocket: CharacterBody2D
var _history := PackedVector2Array()
var _kind := 0
var _outer: Line2D
var _inner: Line2D

func _ready() -> void:
	set_physics_process(false)

func follow(rocket: CharacterBody2D) -> void:
	if not Events.trail or Career.selected_trail <= 0 or Career.selected_trail not in Career.owned_trails:
		return
	_rocket = rocket
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_index = -1
	_configure(Career.selected_trail)
	set_physics_process(true)

func preview(index: int) -> void:
	_configure(index)
	for i in LIMIT:
		var ratio := float(i) / (LIMIT - 1)
		_history.append(Vector2(-ratio * 960, sin(TAU * ratio) * 55.0))
	_render()

func _ribbon(thickness: float, start: Color, middle: Color) -> Line2D:
	var line := Line2D.new()
	line.width = thickness
	line.joint_mode = Line2D.LINE_JOINT_BEVEL
	line.gradient = Gradient.new()
	line.gradient.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	line.gradient.colors = PackedColorArray([start, middle, Color(middle, 0)])
	line.width_curve = Curve.new()
	line.width_curve.add_point(Vector2(0, 1))
	line.width_curve.add_point(Vector2(1, 0.05))
	line.show_behind_parent = true
	add_child(line)
	return line

func _configure(index: int) -> void:
	_kind = index
	match index:
		1:
			_outer = _ribbon(92, Color("49eaff"), Color("2284ee"))
			_inner = _ribbon(43, Color.WHITE, Color("84f4ff"))
		2:
			_outer = _ribbon(80, Color("ffd2ff"), Color("b74aea"))
			_inner = _ribbon(55, Color("49fbff"), Color("27ecae"))
		3:
			_outer = _ribbon(101, Color("ffda35"), Color("ff892a"))
			_inner = _ribbon(48, Color.WHITE, Color("fff278"))

func _physics_process(_dt: float) -> void:
	if not _rocket.visible or _rocket.velocity.length_squared() < 90000 or not Events.trail:
		if visible:
			hide()
		if not _history.is_empty():
			_history.clear()
		return
	var point := _rocket.global_transform * NOZZLE
	# Never connect the edges of the screen when a ship wraps horizontally.
	if not _history.is_empty() and _history[0].distance_squared_to(point) > 810000:
		_history.clear()
	_history.insert(0, point)
	if _history.size() > LIMIT:
		_history.resize(LIMIT)
	if _history.size() > 1:
		show()
		_render()
	else:
		hide()

func _render() -> void:
	if _kind == 2:
		var a := _history.duplicate()
		var b := _history.duplicate()
		for i in range(1, _history.size()):
			var offset := (_history[i] - _history[i-1]).orthogonal().normalized() * (42.0 * sin(i * 0.85))
			a[i] += offset
			b[i] -= offset
		_outer.points = a
		_inner.points = b
	else:
		_outer.points = _history
		_inner.points = _history
	if _kind == 3:
		queue_redraw()

func _draw() -> void:
	if _kind != 3:
		return
	for i in range(2, _history.size(), 3):
		var side := 1.0 if i % 2 == 0 else -1.0
		var axis := (_history[i] - _history[i-1]).orthogonal().normalized()
		var center := _history[i] + axis * (side * 72)
		var radius := 25.0 - i
		draw_set_transform(center, 0, Vector2.ONE * radius)
		draw_colored_polygon(_spark, Color("fff4a8"))
