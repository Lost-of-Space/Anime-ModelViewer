extends Control

# The name of a button of the 3D panel while the button has no glass.
const UI = preload("res://style.gd")
const Engraving = preload("res://controls/engraving.gd")
var host: Button
var heat := 0.
var drawn := []

func _init(button: Button):
	host = button
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)

func _process(dt: float):
	if not is_visible_in_tree(): return
	heat = lerpf(heat,float(host.is_hovered()),1.-exp(-dt*18.))
	var now := [snappedf(heat,.02),snappedf(Engraving.Plate.lamp,.02),Engraving.Palette.values.carve]
	if now==drawn: return
	drawn = now
	queue_redraw()

func _draw():
	var font := get_theme_default_font()
	var fs := 15
	var wide := font.get_string_size(host.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	Engraving.words(self,Vector2((size.x-wide)*.5,size.y*.5+(font.get_ascent(fs)-font.get_descent(fs))*.5),host.text,fs,heat)
