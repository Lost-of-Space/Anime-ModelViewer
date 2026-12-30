extends Control

const Plate = preload("res://controls/plate.gd")
var value := 0.               # percent
var seen := 0.
var plate: Plate

func _init():
	custom_minimum_size.y = 12
	plate = Plate.new(self,true)

func _process(dt: float):
	if not is_visible_in_tree():
		seen = 0.
		return
	seen = lerpf(seen,value,1.-exp(-dt*9.))
	var half := size.x*.5-1.
	plate.mat.set_shader_parameter("fill",Vector2(-half,-half+maxf(size.y,seen*.02*half)) if seen>.2 else Vector2.ZERO)
