extends "res://concept/surface.gd"

var finish: int
var pointer := Vector2.ZERO
var initialized := false
var held := 0.
var thumb_x := 0.
var thumb_speed := 0.

func _init(host: Control, kind: int):
	super(host,kind)
	finish = kind
	var padding := 56 if kind == 0 else 24
	mat.shader = preload("res://clear/optics.gdshader")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,-padding)
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("pad",float(padding))
	mat.set_shader_parameter("extent",size)
	if host is BaseButton:
		host.button_down.connect(func(): held = .045)

func _process(delta: float):
	if not is_visible_in_tree():
		initialized = false
		return
	var pos := get_global_mouse_position()
	if not initialized:
		previous = global_position
		pointer = pos
		thumb_x = track.position.x
		thumb_speed = 0.
		initialized = true
	if finish == 3:
		var slider := track.get_parent() as HSlider
		var target_x := slider.ratio*(slider.size.x-track.size.x)
		var dx := thumb_x-target_x
		var slope := thumb_speed+78.*dx
		var k := exp(-78.*delta)
		thumb_x = target_x+(dx+slope*delta)*k
		thumb_speed = (thumb_speed-78.*slope*delta)*k
		track.position.x = thumb_x
	pointer = pointer.lerp(pos,1.-exp(-delta*35.))
	var hover := track.get_global_rect().has_point(pos)
	heat = lerpf(heat,float(hover),1.-exp(-delta*23.))
	var goal := float(down or held>0.)
	held = maxf(0.,held-delta)
	var rate := 65. if goal>0. else 34.
	var error := push-goal
	var b := energy+rate*error
	var decay := exp(-rate*delta)
	push = goal+(error+b*delta)*decay
	energy = (energy-rate*b*delta)*decay
	var speed := (global_position-previous)/maxf(.001,delta)
	previous = global_position
	flow = flow.lerp((speed/1200.).limit_length(),1.-exp(-delta*19.))
	mat.set_shader_parameter("flow",flow)
	mat.set_shader_parameter("pointer",pointer)
	mat.set_shader_parameter("heat",heat)
	mat.set_shader_parameter("push",push)
	# Keep the text and hit box steady. Deform only the optical surface.

