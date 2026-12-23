extends ColorRect

var mat := ShaderMaterial.new()
var heat := 0.
var push := 0.
var down := false
var energy := 0.
var previous := Vector2.ZERO
var flow := Vector2.ZERO
var track: Control

func _init(host: Control, kind: int):
	track = host
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	host.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,-22)
	mat.shader = preload("res://concept/lens.gdshader")
	mat.set_shader_parameter("kind",kind)
	material = mat
	resized.connect(func(): mat.set_shader_parameter("extent",size))
	mat.set_shader_parameter("extent",size)
	if host is BaseButton:
		host.button_down.connect(func(): down = true)
		host.button_up.connect(func(): down = false)

func _process(delta: float):
	var dt := minf(delta,.033)
	var pos := get_global_mouse_position()
	var hover := track.get_global_rect().has_point(pos)
	heat = lerpf(heat,float(hover),1.-exp(-dt*15.))
	# Damped spring keeps the rebound continuous when clicked repeatedly.
	energy += ((float(down)-push)*390.-energy*23.)*dt
	push += energy*dt
	var speed := (global_position-previous)/maxf(.001,delta)
	previous = global_position
	flow = flow.lerp((speed/900.).limit_length(),1.-exp(-dt*13.))
	mat.set_shader_parameter("flow",flow)
	mat.set_shader_parameter("pointer",pos)
	mat.set_shader_parameter("heat",heat)
	mat.set_shader_parameter("push",push)
	if track is BaseButton:
		track.pivot_offset = track.size*.5
		track.scale = Vector2.ONE*(1.+heat*.022-push*.055)
