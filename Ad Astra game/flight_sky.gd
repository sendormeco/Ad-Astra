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

# The moving sky uses two static meshes. Vertex displacement preserves the original
# individual parallax, sparkle phases and waving curtains without submitting 340
# separate drawing commands per frame. Coordinates are in the logical viewport.
const STARS_SHADER := """
shader_type canvas_item;
uniform float height;
uniform vec2 motion;
void vertex() {
	float i = UV.y;
	float shift = motion.x * (0.043 + 0.075 * mod(i, 3.0));
	VERTEX.y += mod(UV.x + shift, height) - UV.x;
	COLOR.a *= 0.43 + 0.15 * sin(motion.y * 1.15 + i * 19.0);
}
"""
const AURORA_SHADER := """
shader_type canvas_item;
uniform float height;
uniform vec2 motion;
void vertex() {
	float u = UV.x;
	float phase = motion.y;
	float wave = sin(6.7 * u + phase * 0.34 + UV.y * 1.6) + 0.31 * sin(14.0 * u - phase * 0.6);
	VERTEX.y += height * 0.062 * wave;
	COLOR.a *= 0.14 + 0.07 * sin(32.0 * u + phase);
}
"""

var _meters := 0.0
var _time := 0.0
var _elapsed := 0.0
var _stars := MeshInstance2D.new()
var _aurora := MeshInstance2D.new()
var _features: Array[Node2D] = []
var _earth := Sprite2D.new()
var _distant_earth := Sprite2D.new()
var _sun := Node2D.new()
var _plane := Node2D.new()
var _bank := Sprite2D.new()
var _clouds: Array[Sprite2D] = []
var _cloud_layer := Node2D.new()
var _meteor := Node2D.new()
var _size := Vector2.ZERO
var _zone := -1
var _fade := -1.0

func _ready() -> void:
	add_child(_sun)
	_sun.draw.connect(_draw_sun)
	add_child(_plane)
	_plane.rotation = -0.08
	_plane.scale = Vector2.ONE * 0.82
	_plane.draw.connect(_draw_plane)
	_mesh_layer(_stars, STARS_SHADER)
	_earth.texture = EARTH
	add_child(_earth)
	_distant_earth.texture = EARTH
	add_child(_distant_earth)
	for i in HEIGHTS.size():
		var item := Node2D.new()
		item.hide()
		item.draw.connect(_paint_feature.bind(item, i))
		add_child(item)
		_features.append(item)
	_mesh_layer(_aurora, AURORA_SHADER)
	add_child(_cloud_layer)
	_bank.texture = CLOUD_BANK
	_bank.modulate.a = 0.72
	_cloud_layer.add_child(_bank)
	add_child(_meteor)
	_meteor.draw.connect(_draw_meteor)
	get_viewport().size_changed.connect(_resize)
	_resize()

func _mesh_layer(item: MeshInstance2D, code: String) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	item.material = mat
	add_child(item)

func _resize() -> void:
	var size := get_viewport_rect().size
	if size.x < 1.0 or size.y < 1.0 or size == _size:
		return
	_size = size
	var count := clampi(ceili(size.x / 134.0), 8, 18)
	while _clouds.size() < count:
		var cloud := Sprite2D.new()
		cloud.texture = CLOUDS[_clouds.size() % CLOUDS.size()]
		_cloud_layer.add_child(cloud)
		_clouds.append(cloud)
	for i in _clouds.size():
		var cloud := _clouds[i]
		cloud.visible = i < count
		if not cloud.visible:
			continue
		var u := fposmod(0.073 + 0.617 * i, 1.0)
		if size.x < 1400.0:
			u = u * 0.62 if u < 0.5 else 1.0 - (1.0 - u) * 0.62
		var span := 390.0 if i % 2 == 0 else 270.0
		cloud.scale = Vector2.ONE * span / cloud.texture.get_width()
		cloud.modulate.a = 0.76 if i % 2 == 0 else 0.36
		cloud.offset.x = u * size.x / cloud.scale.x
	_bank.scale = Vector2.ONE * maxf(size.x, 1880.0) / CLOUD_BANK.get_width()
	_rebuild_mesh(_stars, false)
	_rebuild_mesh(_aurora, true)
	_update()
	queue_redraw()

func _rebuild_mesh(layer: MeshInstance2D, curtain: bool) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var texcoords := PackedVector2Array()
	var triangles := PackedInt32Array()
	if curtain:
		for band in 2:
			var tint := Color("63ffd2") if band == 0 else Color("ab92fb")
			for i in 41:
				var u := float(i) / 40.0
				var p := _size * Vector2(u, 0.28 + 0.27 * band)
				var first := points.size()
				for dy in [-310, 0, 66]:
					points.append(p + Vector2(0, dy))
					colors.append(tint if dy == 0 else Color(tint, 0.0))
					texcoords.append(Vector2(u, band))
				if i < 40:
					for k in [0,3,1,1,3,4,1,4,2,2,4,5]:
						triangles.append(first + k)
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = 110609
		for i in 156:
			var p := Vector2(rng.randf(), rng.randf()) * _size
			var d := 2.0 + i % 4
			for shape in (3 if i % 13 == 0 else 1):
				var center := p + Vector2.ONE * d * 0.5 if shape == 0 else p
				var extent := Vector2.ONE * d * 0.5
				if shape == 1:
					extent = Vector2(1,8)
				elif shape == 2:
					extent = Vector2(6,1)
				var first := points.size()
				for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
					points.append(center + extent * corner)
					colors.append(Color(0.84,0.94,1) if shape == 0 else Color.WHITE)
					texcoords.append(Vector2(p.y, i))
				for k in [0,1,2,0,2,3]:
					triangles.append(first + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = texcoords
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	layer.mesh = mesh
	layer.material.set_shader_parameter("height", _size.y)

func set_altitude(meters: float) -> void:
	_meters = maxf(0.0, meters)

func _process(delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed >= 1.0 / 30.0:
		_elapsed = fmod(_elapsed, 1.0 / 30.0)
		_update()

func _move_layer(layer: MeshInstance2D, alpha: float) -> void:
	layer.visible = alpha > 0.001
	if layer.visible:
		layer.modulate.a = alpha
		layer.material.set_shader_parameter("motion", Vector2(_meters, _time))

func _update() -> void:
	var current := 0
	while current + 1 < HEIGHTS.size() and _meters >= HEIGHTS[current + 1]:
		current += 1
	var following := mini(current + 1, HEIGHTS.size() - 1)
	var boundary: float = HEIGHTS[following]
	var fade := 0.0 if following == current else smoothstep(boundary - minf(1050.0, boundary * 0.32), boundary, _meters)
	if current != _zone:
		for item in _features:
			item.hide()
	if current != _zone or fade != _fade:
		_zone = current
		_fade = fade
		queue_redraw()
	_move_layer(_stars, smoothstep(1200.0, 5200.0, _meters))
	var aurora := 0.0
	if current == 3 or current == 9:
		aurora = 1.0 - fade
	elif following == 3 or following == 9:
		aurora = fade
	_move_layer(_aurora, aurora * (0.45 if following == 9 else 1.0))
	_earth.visible = (current == 4 and fade < 1.0) or (following == 4 and fade > 0.001)
	_distant_earth.visible = (current == 5 and fade < 1.0) or (following == 5 and fade > 0.001)
	_move_daylight()
	_move_feature(current, 1.0 - fade)
	if current != following:
		_move_feature(following, fade)
	_cloud_layer.visible = _meters < 5400.0
	if _cloud_layer.visible:
		_move_clouds()
	_move_meteor()

func _draw() -> void:
	if _zone < 0:
		return
	var next := mini(_zone + 1, HEIGHTS.size() - 1)
	var top: Color = ZENITH[_zone].lerp(ZENITH[next], _fade)
	var bottom: Color = HORIZON[_zone].lerp(HORIZON[next], _fade)
	_strip(self, Vector2.ZERO, Vector2(_size.x,0), _size.y, top, bottom)

func _strip(item: Node2D, left: Vector2, right: Vector2, height: float, start: Color, end: Color) -> void:
	var v := Vector2(0, height)
	item.draw_primitive(PackedVector2Array([left, right, right + v, left + v]),
		PackedColorArray([start, start, end, end]), PackedVector2Array())

func _texture(item: Node2D, tex: Texture2D, center: Vector2, width: float, opacity: float) -> void:
	var size := tex.get_size() * (width / tex.get_width())
	item.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, Color(Color.WHITE, opacity))

func _move_daylight() -> void:
	_sun.visible = _meters < 4000.0
	_plane.visible = _sun.visible
	if not _sun.visible:
		return
	_sun.modulate.a = 1.0 - smoothstep(1500.0, 4000.0, _meters)
	_plane.modulate.a = _sun.modulate.a
	_sun.position = _size * Vector2(0.79, 0.25) + Vector2(0, _meters * 0.07)
	var x := fposmod(_time * 92.0 + 0.21 * _size.x + 120.0, _size.x + 520.0) - 120.0
	_plane.position = Vector2(x, 0.27 * _size.y + _meters * 0.37 - x * 0.08)

func _draw_sun() -> void:
	for radius in [270, 202, 155]:
		_sun.draw_circle(Vector2.ZERO, radius, Color(1.0, 0.99, 0.83, 0.12))
	_sun.draw_circle(Vector2.ZERO, 111.0, Color(1.0, 0.98, 0.78))

func _draw_plane() -> void:
	# A twin contrail and swept wings, with a much paler silhouette than the rocket.
	_strip(_plane, Vector2(-400, -8), Vector2(-60, -8), 6.0, Color.TRANSPARENT, Color(1, 1, 1, 0.66))
	_strip(_plane, Vector2(-400, 5), Vector2(-60, 5), 6.0, Color.TRANSPARENT, Color(1, 1, 1, 0.55))
	var wing := PackedVector2Array([Vector2(-30, -45), Vector2(-12, -45), Vector2(32, 0),
		Vector2(-12, 45), Vector2(-30, 45), Vector2(-8, 0)])
	_plane.draw_colored_polygon(wing, Color(0.8, 0.93, 1.0))
	_plane.draw_colored_polygon(PackedVector2Array([Vector2(-70, -26), Vector2(-57, -26), Vector2(-40, -8),
		Vector2(56, -8), Vector2(75, 0), Vector2(56, 8), Vector2(-66, 8)]), Color(1, 1, 1))

func _move_clouds() -> void:
	_bank.visible = _meters < 430.0
	if _bank.visible:
		_bank.position = Vector2(0.5 * _size.x, 0.82 * _size.y + _meters * 2.6)
	var alpha := 1.0 - smoothstep(900.0, 5400.0, _meters)
	for i in _clouds.size():
		var cloud := _clouds[i]
		if not cloud.visible:
			continue
		var near := i % 2 == 0
		var span := 390.0 if near else 270.0
		var speed := 1.68 if near else 0.63
		var y := fposmod((i * 0.381966 + 0.43) * _size.y + speed * _meters + span, _size.y + 2.0 * span) - span
		cloud.position = Vector2(sin(_time * 0.12 + i * 6.7) * 76.0, y)
		cloud.self_modulate.a = alpha

func _move_meteor() -> void:
	if _meters <= 2800.0:
		_meteor.hide()
		return
	var alpha := smoothstep(2800.0,4000.0,_meters) * (1.0 - 0.65 * smoothstep(7000.0,9000.0,_meters))
	for i in 3:
		var t := fposmod(_time * 0.28 + i * 0.367, 1.0)
		if t < 0.32:
			_meteor.position = Vector2((0.42 + i * 0.28) * _size.x - t * 1190.0, (0.17 + i * 0.13) * _size.y + t * 1350.0)
			_meteor.modulate.a = alpha * sin(t / 0.32 * PI)
			_meteor.show()
			return
	_meteor.hide()

func _draw_meteor() -> void:
	var tint := Color(1,0.89,0.77)
	_meteor.draw_polygon(PackedVector2Array([Vector2(-4,-4),Vector2(4,4),Vector2(220,-250)]),
		PackedColorArray([tint,tint,Color.TRANSPARENT]))
	_meteor.draw_circle(Vector2.ZERO,6,tint)

func _move_feature(zone: int, alpha: float) -> void:
	var item := _features[zone]
	item.visible = alpha > 0.001 and zone != 3
	if not item.visible:
		return
	item.modulate.a = alpha
	var size := _size
	var drift := 21.0 * sin(_time * 0.22)
	var progress := 0.0
	if zone + 1 < HEIGHTS.size():
		progress = clampf(inverse_lerp(HEIGHTS[zone], HEIGHTS[zone + 1], _meters), 0.0, 1.0)
	var pos := Vector2(size.x * (0.14 if zone % 2 == 0 else 0.86),
		size.y * (0.23 + progress * 0.56) + drift)
	item.position = pos
	match zone:
		0, 1:
			var x := size.x * (0.82 if zone == 0 else 0.16)
			item.position = Vector2(x + drift, size.y * (0.41 + 0.47 * progress))
			item.rotation = 0.055 * sin(_time * 0.72)
		4:
			_show_earth(_earth, Vector2(0.35 * size.x, size.y * (1.22 + 0.24 * progress)), 2500.0, alpha * 0.79)
			item.rotation = -0.34 + 0.1 * sin(_time * 0.37)
		5:
			_show_earth(_distant_earth, size * Vector2(0.15,0.67), 141.0, alpha * 0.64)
		9:
			item.position = size * Vector2(0.92, 0.36) + Vector2(0, drift)

func _show_earth(item: Sprite2D, pos: Vector2, width: float, opacity: float) -> void:
	item.position = pos
	item.scale = Vector2.ONE * width / EARTH.get_width()
	item.modulate.a = opacity
	item.show()

func _paint_feature(item: Node2D, zone: int) -> void:
	match zone:
		0, 1:
			_balloon(item, 0.79)
		2:
			_texture(item, MOON, Vector2.ZERO, 168.0, 0.62)
		4:
			item.draw_texture_rect_region(SATELLITES, Rect2(-125,-49,250,98), Rect2(277,258,163,64), Color(0.91,0.94,1,0.84))
		5:
			_texture(item, MOON, Vector2.ZERO, 442.0, 0.82)
		6, 7, 8:
			_planet(item, Vector2.ZERO, zone, 1.0)
		9:
			_texture(item, VIOLET, Vector2.ZERO, 561.0, 0.84)

func _balloon(item: Node2D, alpha: float) -> void:
	var cord := Color(0.25, 0.39, 0.54, alpha)
	for side in [-1, 1]:
		item.draw_line(Vector2(24 * side, 55), Vector2(14 * side, 95), cord, 3.0, true)
	item.draw_rect(Rect2(-16, 92, 32, 20), Color(0.76, 0.49, 0.31, alpha))
	item.draw_rect(Rect2(-18, 89, 36, 7), Color(1.0, 0.8, 0.43, alpha))
	for i in 3:
		var outline := PackedVector2Array()
		var width: float = [59.0, 39.0, 17.0][i]
		for j in 28:
			var p := Vector2.from_angle(j * TAU / 28.0)
			outline.append(Vector2(p.x * width * (1.0 - 0.27 * p.y), p.y * 70.0))
		var stripe := Color("ffedc8") if i == 1 else Color("ef7f57")
		item.draw_colored_polygon(outline, Color(stripe, alpha))
	item.draw_set_transform(Vector2.ZERO)

func _planet(item: Node2D, pos: Vector2, zone: int, alpha: float) -> void:
	var radius: float = [169.0, 319.0, 215.0][zone - 6]
	var body: Color = [Color("df7454"), Color("dfa074"), Color("efc77f")][zone - 6]
	var tilt := 0.18 if zone == 6 else -0.29
	item.draw_set_transform(pos, tilt)
	item.draw_circle(Vector2.ZERO, radius * 1.06, Color(body, alpha * 0.09))
	if zone == 8:
		_rings(item, pos, tilt, radius, alpha, false)
	item.draw_set_transform(pos, tilt)
	item.draw_circle(Vector2.ZERO, radius, Color(body, alpha * 0.84))
	if zone == 6:
		for mark in [Vector3(-53, -41, 38), Vector3(88, -45, 28), Vector3(27, 55, 24), Vector3(-8, 75, 12)]:
			var center := Vector2(mark.x, mark.y)
			item.draw_circle(center + Vector2.DOWN * 5, mark.z, Color(1, 0.77, 0.64, alpha * 0.46))
			item.draw_circle(center, mark.z, Color(0.6, 0.19, 0.16, alpha * 0.74))
		item.draw_arc(Vector2.ZERO, radius - 8, -2.04, -1.12, 20, Color(1, 0.89, 0.84, alpha * 0.81), 16.0, true)
	else:
		# Belts stay inside the sphere even at high latitude.
		for j in range(-4, 5):
			var y := radius * j * 0.195
			var h := radius * (0.067 if j % 2 == 0 else 0.036)
			var x1 := sqrt(radius * radius - (y - h) * (y - h))
			var x2 := sqrt(radius * radius - (y + h) * (y + h))
			var band := Color(1, 0.92, 0.78, 0.52 * alpha) if j % 2 == 0 else Color(0.68, 0.36, 0.26, 0.47 * alpha)
			item.draw_colored_polygon(PackedVector2Array([Vector2(-x1, y-h), Vector2(x1, y-h), Vector2(x2, y+h), Vector2(-x2, y+h)]), band)
		if zone == 7:
			item.draw_set_transform(pos + Vector2(-126, 85).rotated(tilt), tilt, Vector2(1.0, 0.57))
			item.draw_circle(Vector2.ZERO, 62.0, Color(1, 0.84, 0.65, alpha * 0.92))
			item.draw_circle(Vector2.ZERO, 48.0, Color(0.83, 0.35, 0.27, alpha * 0.92))
	if zone == 8:
		_rings(item, pos, tilt, radius, alpha, true)
	item.draw_set_transform(Vector2.ZERO)

func _rings(item: Node2D, pos: Vector2, tilt: float, radius: float, alpha: float, front: bool) -> void:
	item.draw_set_transform(pos, tilt, Vector2(1, 0.27))
	var start := 0.0 if front else PI
	item.draw_arc(Vector2.ZERO, radius * 1.59, start, start + PI, 64, Color(1, 0.82, 0.61, alpha * 0.68), 79.0, true)
	item.draw_arc(Vector2.ZERO, radius * 1.87, start, start + PI, 64, Color(1, 0.92, 0.74, alpha * 0.85), 19.0, true)
