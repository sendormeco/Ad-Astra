extends CPUParticles2D

# Use the particle system's built-in lifetime gradient.
func _ready() -> void:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	color_ramp = fade
