extends "res://volume/demo.gd"

const Body = preload("res://living/body.gd")
const Cloth = preload("res://living/cloth.gd")
const OldTouch = preload("res://volume/interaction.gd")
const OldBalance = preload("res://volume/balance.gd")
var body
var cloth
var trace := Control.new()
var trace_strength := 0.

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
	body = Body.new()
	if body.bind(model,rig):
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

func update_character(dt: float, editing: bool):
	if body==null:
		super(dt,editing)
		return
	var alive := is_instance_valid(life)
	body.living = alive and idle_enabled and not editing
	body.startle = presence.startle if alive else 0.
	body.step(camera,dt,origin,angles,editing)
	if not editing:
		presence.step(dt,camera,body,body,get_viewport().get_mouse_position(),get_viewport().gui_get_hovered_control()==null)
	var trail: Vector3 = body.offset*.55
	if drift.distance_to(trail)>.0004:
		drift = drift.lerp(trail,1.-exp(-minf(dt,.08)*2.2))
		update_camera()
	stage.position.x = body.offset.x
	stage.position.z = body.offset.z
	if alive:
		if not is_instance_valid(cloth): dress()
		life.paused = editing
		if is_instance_valid(dynamics): dynamics.paused = editing
		if is_instance_valid(cloth): cloth.paused = editing
		life.interacting = body.held
		life.held_bone = -1
		if body.held and body.grip.foot<0: life.held_bone = body.chain.z if body.zone==body.Zone.HAND else body.chain.x
		life.travel = clampf(body.velocity.length(),0.,1.)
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
