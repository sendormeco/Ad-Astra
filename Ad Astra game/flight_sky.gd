extends Node2D
## Screen-space scenery. All parallax is derived from altitude, including on descent.
## No physics bodies or timers are created for decorative objects.

const CLOUDS := [preload("res://cloud4.png"), preload("res://cloud5.png"),
	preload("res://cloud6.png"), preload("res://cloud7.png")]
const CLOUD_BANK := preload("res://cloudLayer1.png")
const SATELLITES := preload("res://spaceShooter2_spritesheet.png")
const EARTH := preload("res://planet00.png")
const MOON := preload("res://moonFull.png")
const VIOLET := preload("res://planet09.png")
const HEIGHTS := [0, 1200, 4000, 8000, 15000, 30000, 50000, 75000, 100000, 150000]
const ZENITH := [Color("73ccf1"), Color("397cc9"), Color("292b73"), Color("15194f"),
	Color("0e1a3e"), Color("101332"), Color("331a43"), Color("1e163b"), Color("15183a"), Color("090e2b")]
const HORIZON := [Color("e5faff"), Color("abedff"), Color("ec9b91"), Color("287997"),
	Color("2c4c89"), Color("33426f"), Color("9b514d"), Color("714055"), Color("375076"), Color("4b2d71")]

var _meters := 0.0
var _time := 0.0
var _elapsed := 0.0
var _stars := PackedVector2Array()

func _ready() -> void:
	# Local RNG keeps the sky deterministic without affecting item spawns.
	var rng := RandomNumberGenerator.new()
	rng.seed = 110609
	for i in 156:
		_stars.append(Vector2(rng.randf(), rng.randf()))
	get_viewport().size_changed.connect(queue_redraw)

func set_altitude(meters: float) -> void:
	_meters = maxf(0.0, meters)

func _process(delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed >= 1.0 / 30.0:
		_elapsed = fmod(_elapsed, 1.0 / 30.0)
		queue_redraw()

func _draw() -> void:
	var size := get_viewport_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var current := 0
	while current + 1 < HEIGHTS.size() and _meters >= HEIGHTS[current + 1]:
		current += 1
	var following := mini(current + 1, HEIGHTS.size() - 1)
	var boundary: float = HEIGHTS[following]
	var fade := 0.0 if following == current else smoothstep(boundary - minf(1050.0, boundary * 0.32), boundary, _meters)
	var top: Color = ZENITH[current].lerp(ZENITH[following], fade)
	var bottom: Color = HORIZON[current].lerp(HORIZON[following], fade)
	_strip(Vector2(0, 0), Vector2(size.x, 0), size.y, top, bottom)

	if _meters < 4000:
		_daylight(size, 1.0 - smoothstep(1500.0, 4000.0, _meters))
	if _meters > 1200:
		_starfield(size, smoothstep(1200.0, 5200.0, _meters))
	_landmark(size, current, 1.0 - fade)
	if following != current and fade > 0.001:
		_landmark(size, following, fade)
	if _meters < 5400:
		_clouds(size, 1.0 - smoothstep(900.0, 5400.0, _meters))
	if _meters > 2800:
		_meteors(size, smoothstep(2800.0, 4000.0, _meters) * (1.0 - 0.65 * smoothstep(7000.0, 9000.0, _meters)))

func _strip(left: Vector2, right: Vector2, height: float, start: Color, end: Color) -> void:
	var v := Vector2(0, height)
	draw_primitive(PackedVector2Array([left, right, right + v, left + v]),
		PackedColorArray([start, start, end, end]), PackedVector2Array())

func _texture(tex: Texture2D, center: Vector2, width: float, opacity: float) -> void:
	var size := tex.get_size() * (width / tex.get_width())
	draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, Color(Color.WHITE, opacity))

func _daylight(size: Vector2, alpha: float) -> void:
	var sun := size * Vector2(0.79, 0.25) + Vector2(0, _meters * 0.07)
	for radius in [270, 202, 155]:
		draw_circle(sun, radius, Color(1.0, 0.99, 0.83, alpha * 0.12))
	draw_circle(sun, 111.0, Color(1.0, 0.98, 0.78, alpha))
	var x := fposmod(_time * 92.0 + 0.21 * size.x + 120.0, size.x + 520.0) - 120.0
	var y := 0.27 * size.y + _meters * 0.37 - x * 0.08
	draw_set_transform(Vector2(x, y), -0.08, Vector2.ONE * 0.82)
	# A twin contrail and swept wings, with a much paler silhouette than the rocket.
	_strip(Vector2(-400, -8), Vector2(-60, -8), 6.0, Color.TRANSPARENT, Color(1, 1, 1, 0.66 * alpha))
	_strip(Vector2(-400, 5), Vector2(-60, 5), 6.0, Color.TRANSPARENT, Color(1, 1, 1, 0.55 * alpha))
	var wing := PackedVector2Array([Vector2(-30, -45), Vector2(-12, -45), Vector2(32, 0),
		Vector2(-12, 45), Vector2(-30, 45), Vector2(-8, 0)])
	draw_colored_polygon(wing, Color(0.8, 0.93, 1.0, alpha))
	draw_colored_polygon(PackedVector2Array([Vector2(-70, -26), Vector2(-57, -26), Vector2(-40, -8),
		Vector2(56, -8), Vector2(75, 0), Vector2(56, 8), Vector2(-66, 8)]), Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)

func _clouds(size: Vector2, alpha: float) -> void:
	# The cloud bank recedes once, smaller clouds loop at two different depths.
	if _meters < 430.0:
		var w := maxf(size.x, 1880.0)
		_texture(CLOUD_BANK, Vector2(0.5 * size.x, 0.82 * size.y + _meters * 2.6), w, 0.72)
	var count := clampi(ceili(size.x / 134.0), 8, 18)
	for i in count:
		var close := i % 2 == 0
		var span := 390.0 if close else 270.0
		var speed := 1.68 if close else 0.63
		var y := fposmod((i * 0.381966 + 0.43) * size.y + speed * _meters + span, size.y + 2.0 * span) - span
		if y < -span * 0.5 or y > size.y + span * 0.5:
			continue
		var u := fposmod(0.073 + 0.617 * i, 1.0)
		if size.x < 1400.0:
			u = u * 0.62 if u < 0.5 else 1.0 - (1.0 - u) * 0.62
		var x := u * size.x + sin(_time * 0.12 + i * 6.7) * 76.0
		_texture(CLOUDS[i % CLOUDS.size()], Vector2(x, y), span, alpha * (0.76 if close else 0.36))

func _balloon(pos: Vector2, alpha: float) -> void:
	draw_set_transform(pos, 0.055 * sin(_time * 0.72))
	var cord := Color(0.25, 0.39, 0.54, alpha)
	for side in [-1, 1]:
		draw_line(Vector2(24 * side, 55), Vector2(14 * side, 95), cord, 3.0, true)
	draw_rect(Rect2(-16, 92, 32, 20), Color(0.76, 0.49, 0.31, alpha))
	draw_rect(Rect2(-18, 89, 36, 7), Color(1.0, 0.8, 0.43, alpha))
	for i in 3:
		var outline := PackedVector2Array()
		var width: float = [59.0, 39.0, 17.0][i]
		for j in 28:
			var p := Vector2.from_angle(j * TAU / 28.0)
			outline.append(Vector2(p.x * width * (1.0 - 0.27 * p.y), p.y * 70.0))
		var stripe := Color("ffedc8") if i == 1 else Color("ef7f57")
		draw_colored_polygon(outline, Color(stripe, alpha))
	draw_set_transform(Vector2.ZERO)

func _starfield(size: Vector2, alpha: float) -> void:
	for i in _stars.size():
		var p := _stars[i] * size
		var speed := 0.043 + 0.075 * (i % 3)
		p.y = fposmod(p.y + _meters * speed, size.y)
		var d := 2.0 + i % 4
		var a := alpha * (0.43 + 0.15 * sin(_time * 1.15 + i * 19.0))
		draw_rect(Rect2(p, Vector2.ONE * d), Color(0.84, 0.94, 1.0, a))
		if i % 13 == 0:
			draw_line(p - Vector2.UP * 8.0, p + Vector2.UP * 8.0, Color(1, 1, 1, a), 2.0)
			draw_line(p - Vector2.RIGHT * 6.0, p + Vector2.RIGHT * 6.0, Color(1, 1, 1, a), 2.0)

func _meteors(size: Vector2, alpha: float) -> void:
	for i in 3:
		var t := fposmod(_time * 0.28 + i * 0.367, 1.0)
		if t > 0.32:
			continue
		var head := Vector2((0.42 + i * 0.28) * size.x - t * 1190.0, (0.17 + i * 0.13) * size.y + t * 1350.0)
		var glow := alpha * sin(t / 0.32 * PI)
		var tint := Color(1, 0.89, 0.77, glow)
		draw_polygon(PackedVector2Array([head + Vector2(-4, -4), head + Vector2(4, 4), head + Vector2(220, -250)]),
			PackedColorArray([tint, tint, Color.TRANSPARENT]))
		draw_circle(head, 6, tint)

func _landmark(size: Vector2, zone: int, alpha: float) -> void:
	if alpha < 0.001:
		return
	var drift := 21.0 * sin(_time * 0.22)
	var progress := 0.0
	if zone + 1 < HEIGHTS.size():
		progress = clampf(inverse_lerp(HEIGHTS[zone], HEIGHTS[zone + 1], _meters), 0.0, 1.0)
	var pos := Vector2(size.x * (0.14 if zone % 2 == 0 else 0.86),
		size.y * (0.23 + progress * 0.56) + drift)
	match zone:
		0, 1:
			var x := size.x * (0.82 if zone == 0 else 0.16)
			_balloon(Vector2(x + drift, size.y * (0.41 + 0.47 * progress)), alpha * 0.79)
		2:
			_texture(MOON, pos, 168.0, alpha * 0.62)
		3:
			_aurora(size, alpha)
		4:
			_texture(EARTH, Vector2(0.35 * size.x, size.y * (1.22 + 0.24 * progress)), 2500.0, alpha * 0.79)
			_satellite(pos, alpha * 0.84)
		5:
			_texture(MOON, pos, 442.0, alpha * 0.82)
			_texture(EARTH, size * Vector2(0.15, 0.67), 141.0, alpha * 0.64)
		6, 7, 8:
			_planet(pos, zone, alpha)
		9:
			_texture(VIOLET, size * Vector2(0.92, 0.36) + Vector2(0, drift), 561.0, alpha * 0.84)
			_aurora(size, alpha * 0.45)

func _satellite(pos: Vector2, alpha: float) -> void:
	draw_set_transform(pos, -0.34 + 0.1 * sin(_time * 0.37))
	draw_texture_rect_region(SATELLITES, Rect2(-125, -49, 250, 98), Rect2(277, 258, 163, 64), Color(0.91, 0.94, 1.0, alpha))
	draw_set_transform(Vector2.ZERO)

func _aurora(size: Vector2, alpha: float) -> void:
	for band in 2:
		var tint := Color("63ffd2") if band == 0 else Color("ab92fb")
		var last := Vector2.ZERO
		for i in 41:
			var u := i / 40.0
			var wave := sin(6.7 * u + _time * 0.34 + band * 1.6) + 0.31 * sin(14.0 * u - _time * 0.6)
			var p := Vector2(size.x * u, size.y * (0.28 + 0.27 * band + 0.062 * wave))
			if i > 0:
				var light := Color(tint, alpha * (0.14 + 0.07 * sin(0.8 * i + _time)))
				_strip(last, p, -310.0, light, Color(tint, 0.0))
				_strip(last, p, 66.0, light, Color(tint, 0.0))
			last = p

func _planet(pos: Vector2, zone: int, alpha: float) -> void:
	var radius: float = [169.0, 319.0, 215.0][zone - 6]
	var body: Color = [Color("df7454"), Color("dfa074"), Color("efc77f")][zone - 6]
	var tilt := 0.18 if zone == 6 else -0.29
	draw_set_transform(pos, tilt)
	draw_circle(Vector2.ZERO, radius * 1.06, Color(body, alpha * 0.09))
	if zone == 8:
		_rings(pos, tilt, radius, alpha, false)
	draw_set_transform(pos, tilt)
	draw_circle(Vector2.ZERO, radius, Color(body, alpha * 0.84))
	if zone == 6:
		for mark in [Vector3(-53, -41, 38), Vector3(88, -45, 28), Vector3(27, 55, 24), Vector3(-8, 75, 12)]:
			var center := Vector2(mark.x, mark.y)
			draw_circle(center + Vector2.DOWN * 5, mark.z, Color(1, 0.77, 0.64, alpha * 0.46))
			draw_circle(center, mark.z, Color(0.6, 0.19, 0.16, alpha * 0.74))
		draw_arc(Vector2.ZERO, radius - 8, -2.04, -1.12, 20, Color(1, 0.89, 0.84, alpha * 0.81), 16.0, true)
	else:
		# Belts stay inside the sphere even at high latitude.
		for j in range(-4, 5):
			var y := radius * j * 0.195
			var h := radius * (0.067 if j % 2 == 0 else 0.036)
			var x1 := sqrt(radius * radius - (y - h) * (y - h))
			var x2 := sqrt(radius * radius - (y + h) * (y + h))
			var band := Color(1, 0.92, 0.78, 0.52 * alpha) if j % 2 == 0 else Color(0.68, 0.36, 0.26, 0.47 * alpha)
			draw_colored_polygon(PackedVector2Array([Vector2(-x1, y-h), Vector2(x1, y-h), Vector2(x2, y+h), Vector2(-x2, y+h)]), band)
		if zone == 7:
			draw_set_transform(pos + Vector2(-126, 85).rotated(tilt), tilt, Vector2(1.0, 0.57))
			draw_circle(Vector2.ZERO, 62.0, Color(1, 0.84, 0.65, alpha * 0.92))
			draw_circle(Vector2.ZERO, 48.0, Color(0.83, 0.35, 0.27, alpha * 0.92))
	if zone == 8:
		_rings(pos, tilt, radius, alpha, true)
	draw_set_transform(Vector2.ZERO)

func _rings(pos: Vector2, tilt: float, radius: float, alpha: float, front: bool) -> void:
	draw_set_transform(pos, tilt, Vector2(1, 0.27))
	var start := 0.0 if front else PI
	draw_arc(Vector2.ZERO, radius * 1.59, start, start + PI, 64, Color(1, 0.82, 0.61, alpha * 0.68), 79.0, true)
	draw_arc(Vector2.ZERO, radius * 1.87, start, start + PI, 64, Color(1, 0.92, 0.74, alpha * 0.85), 19.0, true)
