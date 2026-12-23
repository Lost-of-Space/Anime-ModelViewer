extends "res://prism/demo.gd"

const Surface = preload("res://clear/surface.gd")
var slab: ColorRect
var slots: Array[Control] = []
var capture := BackBufferCopy.new()
var velocity := Vector2.ZERO
var lamp_goal := 0.
var lamp_speed := 0.
var goal_yaw := 0.
var yaw_speed := 0.
var turning := false
var zoom_goal := 1.
var zoom_speed := 0.
var tracking := false
var use_motion := false
var bend_goal := 1.
var refraction := 1.
var refraction_speed := 0.

func scale_control(row: Control, low: float, high: float, start: float, callback: Callable) -> HSlider:
	var s := super(row,low,high,start,callback)
	s.step = .001
	return s

func change_bend(v: float):
	bend_goal = v
	frost_text.text = "%d%%" % roundi(100*v)

func add_glass(host: Control, kind: int):
	if host is Button:
		match host.text:
			"Збоку": kind = 4
			"Спереду": kind = 2
			"По центру": kind = 1
	var lens := Surface.new(host,kind)
	lenses.append(lens)
	if kind == 0: slab = lens
	elif card.is_ancestor_of(host): slots.append(lens)

func _ready():
	super()
	get_window().title = "ModelViewer   /   Liquid Glass 03"
	info.get_child(0).text = "MODEL VIEWER     /     03"
	# Capture only the panel after its face has been drawn. Each raised
	# control then refracts the finished slab rather than the raw scene.
	capture.copy_mode = BackBufferCopy.COPY_MODE_RECT
	card.add_child(capture)
	card.move_child(capture,1)
	capture.rect = Rect2(Vector2(-40,-40),card.size+Vector2(80,80))
	RenderingServer.frame_pre_draw.connect(project_shadows)
	use_motion = true

func project_shadows():
	if not card.visible: return
	var geometry := PackedVector4Array()
	var states := PackedVector4Array()
	for lens in slots:
		var host: Control = lens.track
		var rect := host.get_global_rect()
		var center := rect.get_center()-card.global_position
		geometry.append(Vector4(center.x,center.y,rect.size.x*.5,rect.size.y*.5))
		var opacity := 1.
		for row in rows:
			if row.is_ancestor_of(host): opacity = row.modulate.a
		var height: float = 13.+lens.heat*3.-lens.push*8.
		states.append(Vector4(height,opacity,lens.finish,0))
	geometry.resize(8)
	states.resize(8)
	slab.material.set_shader_parameter("shapes",geometry)
	slab.material.set_shader_parameter("state",states)

# Exact critically damped solution, keeping velocity when the target changes.
func spring(x: float, v: float, goal: float, rate: float, dt: float) -> Vector2:
	var a := x-goal
	var b := v+rate*a
	var e := exp(-rate*dt)
	return Vector2(goal+(a+b*dt)*e,(v-rate*b*dt)*e)

func toggle_panel():
	moving = false
	tracking = false
	opened = not opened
	if not card.visible:
		card.position.x = get_viewport().get_visible_rect().size.x+58
		velocity = Vector2.ZERO
	card.show()

func drag_panel(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			moving = false
			rest = Vector2(get_viewport().get_visible_rect().size.x-card.size.x-36,roundf((get_viewport().get_visible_rect().size.y-card.size.y)*.5))
			opened = true
			return
		moving = event.pressed
		if moving:
			grip = event.position
			opened = true
			rest = card.position
			tracking = true
	if event is InputEventMouseMotion and moving:
		var limit := get_viewport().get_visible_rect().size-card.size-Vector2(10,10)
		rest = (event.global_position-grip).clamp(Vector2(10,10),limit)

func adjust_light(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		wheel_drag = event.pressed
	if wheel_drag and (event is InputEventMouseMotion or event is InputEventMouseButton):
		var dir: Vector2 = event.position-wheel.size*.5
		if dir.length() > 4.: lamp_goal = dir.angle()+PI*.5

func turn(angle: float):
	goal_yaw = angle
	turning = true

func change_zoom(v: float):
	zoom_goal = v
	zoom_text.text = "%d%%" % roundi(v*100.)
	if not use_motion: distance = 4.05/v

func reset_view():
	if not use_motion:
		super()
		return
	target = Vector3.ZERO
	pitch = .1
	zoom.value = 1.
	turn(.25)

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseMotion and event.button_mask:
		turning = false
		yaw_speed = 0.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed: zoom.value *= 1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1./1.12
		return
	super(event)

func panel_motion() -> Vector2:
	return Vector2(58.,39.)

func row_opacity(index: int, current: float, dt: float) -> float:
	return lerpf(current,float(opened),1.-exp(-dt*(38.-index*5.)))

func _process(dt: float):
	if not use_motion: return
	if absf(refraction-bend_goal)>.0001 or absf(refraction_speed)>.001:
		var strength := spring(refraction,refraction_speed,bend_goal,57.,dt)
		refraction = strength.x
		refraction_speed = strength.y
		for surface in lenses: surface.mat.set_shader_parameter("bend",refraction)
	var light := spring(lamp,lamp_speed,lamp+wrapf(lamp_goal-lamp,-PI,PI),42.,dt)
	if absf(light.x-lamp) > .000001:
		lamp = light.x
		for surface in lenses: surface.mat.set_shader_parameter("lamp",lamp)
		wheel.queue_redraw()
	lamp_speed = light.y
	var changed := false
	if turning:
		var dest := yaw+wrapf(goal_yaw-yaw,-PI,PI)
		var angle := spring(yaw,yaw_speed,dest,25.,dt)
		yaw = angle.x
		yaw_speed = angle.y
		if absf(yaw-dest)<.0001 and absf(yaw_speed)<.01:
			yaw = dest
			yaw_speed = 0.
			turning = false
		changed = true
	if absf(distance-4.05/zoom_goal)>.00001 or absf(zoom_speed)>.001:
		var depth := spring(distance,zoom_speed,4.05/zoom_goal,44.,dt)
		distance = depth.x
		zoom_speed = depth.y
		changed = true
	if changed: update_camera()
	if not card.visible: return
	var motion := panel_motion()
	var dest := rest if opened else Vector2(get_viewport().get_visible_rect().size.x+motion.x,rest.y)
	var rate := 86. if tracking else motion.y
	for i in 2:
		var next := spring(card.position[i],velocity[i],dest[i],rate,dt)
		card.position[i] = next.x
		velocity[i] = next.y
	var remaining := card.position.distance_to(dest)
	if remaining < .18 and velocity.length() < 7.:
		card.position = dest
		velocity = Vector2.ZERO
		if not moving: tracking = false
	if not opened and card.position.x >= dest.x-1.:
		card.position = dest
		velocity = Vector2.ZERO
		card.hide()
	for i in rows.size():
		var row := rows[i]
		row.modulate.a = row_opacity(i,row.modulate.a,dt)
		row.position.x = 20.+(1.-row.modulate.a)*16.

