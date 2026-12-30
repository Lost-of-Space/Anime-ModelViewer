extends "res://volume/demo.gd"

func _unhandled_input(event: InputEvent):
	if creator.is_current(model) and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not event.alt_pressed:
		var button_index: int = creator.avatar.wardrobe.shirt.hit(camera,event.position)
		if button_index>=0:
			creator.change(creator.values.fasteners^(1<<button_index),"fasteners")
			get_viewport().set_input_as_handled()
			return
		if creator.avatar.wardrobe.grab(camera,event.position):
			get_viewport().set_input_as_handled()
			return
	super(event)

func _input(event: InputEvent):
	if creator.is_current(model) and creator.avatar.wardrobe.held:
		if event is InputEventMouseMotion:
			creator.avatar.wardrobe.drag(camera,event.position)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			creator.avatar.wardrobe.release()
			get_viewport().set_input_as_handled()
			return
	super(event)

func _notification(what):
	super(what)
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and creator and creator.is_current(model):
		creator.avatar.wardrobe.release()

var creator := preload("res://customizer/editor.gd").new()
var measured_height := 1.0

func setup_customizer(page: ScrollContainer):
	page.add_child(creator)
	creator.setup(self, settings_path + ".avatar.cfg")

func set_adult_options(on: bool):
	adult_options = on
	save_interface()
	creator.save()
	creator.rebuild(self)
	creator.apply_values()

func install_custom() -> bool:
	var scene := creator.make_avatar()
	if not scene: return false
	touch.cancel()
	if not install(scene, "Base Fem   /   Мій персонаж"): return false
	if not rig: status.text = "Редагування форми · Без скелета"
	return true

func switch_figure(id: int):
	if id==0:
		if not install_custom():
			status.text = "Не вдалося відкрити модель"
			return
		creator.apply_values()
		creator.show_model(0)
		creator.save()
		return
	var path := "res://customizer/source/local/figure%d.scn"%id
	if not ResourceLoader.exists(path):
		creator.note.text="Файл моделі відсутній"
		return
	var scene: Node3D = load(path).instantiate()
	scene.set_meta("static_figure",true)
	if id>=2: preload("res://customizer/hair.gd").add_static_style(scene,id)
	var top := preload("res://customizer/knot_top.gd").new()
	top.fit_guest(scene,id)
	scene.add_child(top)
	touch.cancel()
	if not install(scene,creator.MODELS[id]+"   /   Knot Top"): return
	creator.guest=scene
	creator.guest_top=top
	creator.show_model(id)
	creator.guest_style(0)

func route(which: int):
	if which == 6 and not creator.is_current(model) and not (is_instance_valid(creator.guest) and creator.guest.get_parent()==model):
		switch_figure(creator.model_id)
	super(which)

const Body = preload("res://living/body.gd")
const Cloth = preload("res://living/cloth.gd")
const OldTouch = preload("res://volume/interaction.gd")
const OldBalance = preload("res://volume/balance.gd")
var body
var responsive_turns := true

func set_responsive_turns(enabled: bool):
	responsive_turns = enabled
	if body: body.set_responsive_turns(enabled)
	save_interface()
var cloth
var trace := Control.new()
var trace_strength := 0.
const FIST := [1.15,1.35,1.45,1.5,.5]

func _ready():
	super()
	get_window().title = "ModelViewer   /   Glass 05"
	info.get_child(0).text = "MODEL VIEWER     /     05    LIVING"
	add_child(trace)
	move_child(trace,markers.get_index())
	trace.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trace.draw.connect(draw_trace)

func bind_character():
	if creator.is_current(model): measured_height = creator.avatar.scale.y
	body = Body.new()
	if body.bind(model,rig):
		body.set_responsive_turns(responsive_turns)
		touch = body
		balance = body
		return
	# Models without a recognisable human skeleton keep the simple controls.
	body = null
	touch = OldTouch.new()
	balance = OldBalance.new()
	super()

# The dress and the hair get real weight. What the old solver knew about soft tissue
# stays with it.
func dress():
	if not is_instance_valid(dynamics) or dynamics.get_parent()!=rig: return
	dynamics.links = dynamics.links.filter(func(l): return l.kind=="soft")
	dynamics.strands.clear()
	cloth = Cloth.new()
	rig.add_child(cloth)

func move_world(by: Vector3):
	if is_instance_valid(cloth): cloth.shift(Vector3(by.x,0.,by.z))
	super(by)

func update_character(dt: float, editing: bool):
	if body==null:
		super(dt,editing)
		return
	var alive := is_instance_valid(life)
	body.living = idle_enabled and not editing
	body.startle = presence.startle if not editing else 0.
	var changed := false
	if creator.is_current(model):
		changed = creator.avatar.resized
		creator.avatar.resized = false
	if creator.is_current(model) and (changed or measured_height != creator.avatar.scale.y):
		# Measure in the rest pose so the current lean cannot shift the feet.
		body.step(camera,0.,origin,angles,true)
		body.measure()
		if lighting.rig: body.fit_shoe(lighting.sole,lighting.floor_plane.position.y+.001)
		measured_height = creator.avatar.scale.y
	body.step(camera,dt,origin,angles,editing)
	if not editing:
		presence.asked = body.glance()
		presence.on_way = body.marching!=Vector3.ZERO and not body.held
		presence.hurried = presence.on_way and body.velocity.length()>2.
		presence.posing = not body.pose.is_empty() and body.stance>.5
		presence.step(dt,camera,body,body,get_viewport().get_mouse_position(),get_viewport().gui_get_hovered_control()==null)
	move_camera(dt)
	stage.position.x = body.offset.x
	stage.position.z = body.offset.z
	if alive:
		if not is_instance_valid(cloth): dress()
		life.paused = editing
		if is_instance_valid(dynamics): dynamics.paused = editing
		if is_instance_valid(cloth):
			cloth.paused = editing
			cloth.compression = smoothstep(.6,1.8,body.crouch/body.unit)
			cloth.draught = lerpf(cloth.draught,smoothstep(1.4,4.8,body.velocity.length()),1.-exp(-dt*3.))
			for k in 2: cloth.brush[k] = 1.-body.arm_share[k]
		life.interacting = body.held
		life.held_bone = -1
		if body.held and body.grip.foot<0: life.held_bone = body.chain.z if body.zone==body.Zone.HAND else body.chain.x
		for k in 2:
			life.grasping[k] = body.holding(k)
			if body.hold[k]>0.:
				life.grasp[k] = body.curls(k)
				life.spread[k] = body.grips[k].get("spread",0.)
			elif body.walking:
				# Running she closes her hands.
				life.grasp[k] = FIST
				life.spread[k] = 0.
				life.grasping[k] = body.arm_share[k]*body.running()
		life.given = body.expression()
		if body.winked: life.wink_once()
		body.face_turn = life.look.x
		life.travel = clampf(body.velocity.length(),0.,1.)
		life.head_balance = body.head_balance
		life.weight = body.weight
		life.rise = 0.
	trace_strength = lerpf(trace_strength,1. if body.held else 0.,1.-exp(-dt*14.))
	trace.queue_redraw()

# A quiet mark under the fingers. The line shows how hard the hand is pulling.
func draw_trace():
	if body==null or trace_strength<.02 or not body.held: return
	if camera.is_position_behind(body.contact): return
	var point := camera.unproject_position(body.contact)
	var tint := Color(1.,1.,1.,.8*trace_strength)
	var away: Vector2 = body.pointer-point
	if away.length()>14.: trace.draw_line(point+away.normalized()*8.,body.pointer,Color(1.,1.,1.,.28*trace_strength),2.,true)
	trace.draw_circle(point,7.,Color(.2,.23,.32,.22*trace_strength),false,3.,true)
	trace.draw_circle(point,7.,tint,false,1.5,true)
