extends CanvasLayer

@export var next_scene: PackedScene

func _ready() -> void:
	var sky := preload("res://menu_sky.gd").new()
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.text = "AD ASTRA"
	title.add_theme_font_override("font",preload("res://Bowler.ttf"))
	title.add_theme_font_size_override("font_size",116)
	title.add_theme_constant_override("outline_size",15)
	title.add_theme_color_override("font_outline_color",Color("fffdf5"))
	title.add_theme_color_override("font_color",Color("173456"))
	title.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(title,"modulate:a",1.0,0.28)
	tween.tween_interval(0.30)
	tween.tween_property(title,"modulate:a",0.0,0.22)
	tween.tween_callback(func(): get_tree().change_scene_to_packed(next_scene))
