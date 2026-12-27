extends Node2D
# Общее изображение в ангаре и в полёте. Базовый корпус сохраняет исходные пропорции.
const BODY := preload("res://spaceRockets_002.png")
const INK := Color("24405a")
const WHITE := Color("fffdfa")
# Shift only the original red paint. Retain the highlights on the nose and the wing edges.
const LIVERY := """shader_type canvas_item;
uniform vec4 paint : source_color;
void fragment() {
	vec3 c = COLOR.rgb;
	float mask = smoothstep(0.12, 0.28, c.r - max(c.b, c.g)) * (1.0 - smoothstep(0.28, 0.34, c.g));
	COLOR.rgb = mix(c, paint.rgb * (c.r / 0.67), mask);
}
"""
var model := 0
var accent := Color("b23b37")
var upgrades: Dictionary = {}

func configure(index: int, levels: Dictionary) -> void:
	model = index
	accent = Career.ships[index].color
	upgrades = levels.duplicate()
	if model == 0:
		material = null
	else:
		var livery := ShaderMaterial.new()
		livery.shader = Shader.new()
		livery.shader.code = LIVERY
		livery.set_shader_parameter("paint", accent)
		material = livery
	queue_redraw()

func _plate(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)

func _pod(sign_x: int, offset: float, y: float, extent: float, tint: Color) -> void:
	var x := offset * sign_x
	draw_rect(Rect2(x - 10, y, 20, extent), Color("a3afb9"))
	draw_rect(Rect2(x - 8, y, 12, extent - 4), WHITE)
	_plate([Vector2(x-10,y), Vector2(x,y-25), Vector2(x+10,y)], tint)
	draw_rect(Rect2(x-10,y+extent-12,20,12), tint)

func _draw() -> void:
	var trim := accent.darkened(0.28)
	var pale := accent.lightened(0.28)
	if model != 0:
		for side in [-1,1]:
			var s := float(side)
			if model in [1,4,7,9]:
				_plate([Vector2(23*s,-60),Vector2(76*s,75),Vector2(29*s,58)], trim)
				_plate([Vector2(27*s,-42),Vector2(68*s,67),Vector2(27*s,47)], accent)
			if model in [2,3,6,8,9]:
				_pod(side,46.0, -13.0 if model in [3,8] else 22.0, 115.0 if model in [3,8] else 90.0,accent)
			if model in [5,7,8]:
				_plate([Vector2(26*s,-80),Vector2(64*s,3),Vector2(61*s,47),Vector2(30*s,32)],trim)
				_plate([Vector2(31*s,-58),Vector2(56*s,4),Vector2(54*s,28),Vector2(31*s,16)],pale)
	draw_texture(BODY,Vector2(-78.5,-154.5))
	if model != 0:
		# Новые обтекатели и кили поверх оригинального белого корпуса.
		_plate([Vector2(-29,-98),Vector2(-17,-133),Vector2(0,-155),Vector2(17,-133),Vector2(29,-98)],trim)
		_plate([Vector2(-25,-99),Vector2(-14,-128),Vector2(0,-147),Vector2(14,-128),Vector2(25,-99)],accent)
		for side in [-1,1]:
			var s := float(side)
			_plate([Vector2(s*33,32),Vector2(s*79,107),Vector2(s*32,117)],trim)
			_plate([Vector2(s*35,44),Vector2(s*72,102),Vector2(s*35,111)],accent)
		draw_rect(Rect2(-33,-70,66,8),accent)
		draw_rect(Rect2(-33,54,66,11),accent)
		draw_arc(Vector2(0,15),20.0,0,TAU,32,trim,3.8,true)
		if model in [2,5,8,9]:
			draw_circle(Vector2(0,-29),13,INK)
			draw_circle(Vector2(0,-29),10,Color("98e7fb"))
		else:
			_plate([Vector2(-13,-23),Vector2(0,-44),Vector2(13,-23),Vector2(0,-29)],accent)
		_plate([Vector2(-33,132),Vector2(33,132),Vector2(22,155),Vector2(-22,155)],trim)
	if int(upgrades.get("armor",1)) > 1:
		for side in [-1,1]:
			draw_rect(Rect2(27*side-5,-63,10,109), INK)
			draw_rect(Rect2(27*side-3,-61,6,103), Color("849cae"))
	if int(upgrades.get("fuel",1)) >= 5:
		for side in [-1,1]:
			_pod(side,39,58,65,accent)
	if int(upgrades.get("engine",1)) > 1:
		draw_rect(Rect2(-29,140,58,12),INK)
		draw_rect(Rect2(-22,143,44,5),Color("ffcd53"))
	if int(upgrades.get("magnet",1)) > 1:
		draw_arc(Vector2(0,15),25,0,TAU,32,Color("ffbd39"),3.0,true)
