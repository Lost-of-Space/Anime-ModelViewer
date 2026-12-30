extends RefCounted

# What the character notices and how she feels about it. This module never
# touches a bone. Balance, touch and liveliness read the state and act on it.
enum Zone {NONE,HAND,ARM,HEAD,SHOULDER,TORSO}
var zone := Zone.NONE
var hold_time := 0.
var free_time := 10.
# All feelings are 0..1.
var startle := 0.
var comfort := 0.
var petting := 0.
var strain := 0.
var hand_speed := 0.
var gaze := Vector3.ZERO
var focus := "viewer"
var shifted := false # set for one frame when the eyes jump to something new
var rng := RandomNumberGenerator.new()
var pending := ""
var latency := 0.
var wander := Vector3.BACK
var idle_focus := "viewer"
var idle_left := 2.5
var posing := false          # in a pose her eyes belong to the pose
var hurried := false # running she keeps her eyes on the way
var on_way := false          # walking by herself she watches where she goes
var asked := Vector3.ZERO    # where it looks, in her own frame, or nothing for the viewer
var last_point := Vector3.ZERO
var last_contact := Vector3.ZERO
var last_pointer := Vector2.INF
var caress := 0.
var near := false
var pointer_rest := 10.
var was_held := false
var last_grab := 0

func _init():
	rng.randomize()

func reset():
	zone = Zone.NONE
	hold_time = 0.
	free_time = 10.
	startle = 0.
	comfort = 0.
	petting = 0.
	caress = 0.
	strain = 0.
	hand_speed = 0.
	focus = "viewer"
	pending = ""
	was_held = false

func shift(by: Vector3):
	last_point += by
	last_contact += by

func relax(value: float, goal: float, up: float, down: float, dt: float) -> float:
	var next := lerpf(value,goal,1.-exp(-dt*(up if goal>value else down)))
	return goal if absf(next-goal)<.012 else next

func step(dt: float, camera: Camera3D, touch, balance, pointer: Vector2, over_scene: bool):
	dt = minf(dt,.08)
	if dt<=0. or not is_instance_valid(touch.rig): return
	feel(dt,camera,touch,balance)
	if last_pointer.is_finite() and pointer.distance_to(last_pointer)>2.: pointer_rest = 0.
	else: pointer_rest += dt
	last_pointer = pointer
	# She only follows a pointer that moves close by.
	near = false
	if touch.head>=0:
		var face: Vector3 = touch.world(touch.pos(touch.head))
		var depth := (face-camera.global_position).dot(-camera.global_basis.z)
		near = depth>.2 and camera.project_position(pointer,depth).distance_to(face)<.8
	attend(dt,touch,balance,over_scene)
	gaze = place(camera,touch,balance,pointer)

func feel(dt: float, camera: Camera3D, touch, balance):
	if touch.held:
		var point := camera.project_position(touch.pointer,touch.depth)
		if not was_held or touch.grabs!=last_grab:
			last_grab = touch.grabs
			zone = touch.zone
			hold_time = 0.
			hand_speed = 0.
			# Measure from the press itself, so a pull within the same frame counts.
			last_point = camera.project_position(touch.press,touch.depth)
			# An unexpected touch gets a small start. A familiar one does not.
			startle = maxf(startle,.3*(1.-comfort))
			balance.nudge(camera,touch,.6+.6*(1.-comfort))
		hold_time += dt
		hand_speed = lerpf(hand_speed,point.distance_to(last_point)/dt,1.-exp(-dt*20.))
		last_point = point
		last_contact = touch.contact
		startle = maxf(startle,smoothstep(4.,12.,hand_speed))
	else:
		if was_held: free_time = 0.
		free_time += dt
		hand_speed = 0.
		if free_time>1.2: zone = Zone.NONE
	was_held = touch.held
	startle = relax(startle,0.,9.,2.6,dt)
	var gentle: bool = touch.held and hand_speed<2.6 and startle<.35
	if gentle: comfort = minf(1.,comfort+dt*.2)
	else: comfort = maxf(0.,comfort-dt*(.03+.9*startle))
	# Remember the stroke through the turning points, where the palm stands still.
	caress = maxf(hand_speed if touch.held else 0.,caress*exp(-dt*1.1))
	var stroke := 0.
	if touch.held and zone==Zone.HEAD and hold_time>.25:
		stroke = lerpf(.35,1.,smoothstep(.03,.16,caress))*(1.-startle)
	petting = relax(petting,stroke,3.2,1.5,dt)
	strain = relax(strain,smoothstep(.3,.7,balance.tension) if touch.held else 0.,1.6,2.4,dt)

func attend(dt: float, touch, balance, over_scene: bool):
	var goal := "viewer"
	if touch.held:
		match zone:
			Zone.HEAD: goal = "viewer"
			Zone.HAND,Zone.ARM:
				if balance.velocity.length()>1.85: goal = "path"
				elif hold_time<1.: goal = "contact"
				elif balance.velocity.length()>.2: goal = "path" if fmod(hold_time,2.8)<1.5 else "viewer"
				else: goal = "contact" if fmod(hold_time,4.6)<.9 else "viewer"
			_: goal = "contact" if hold_time<.9 else "viewer"
	elif free_time<.7 and zone in [Zone.HAND,Zone.ARM]: goal = "contact"
	elif hurried: goal = "path"
	elif over_scene and near and pointer_rest<1.8: goal = "pointer"
	elif posing: goal = "viewer" if asked==Vector3.ZERO else "asked"
	else:
		idle_left -= dt
		if on_way:
			if idle_focus=="wander": idle_left = 0.
			if idle_left<=0.:
				idle_focus = "path" if idle_focus!="path" else "viewer"
				idle_left = rng.randf_range(4.,8.) if idle_focus=="path" else rng.randf_range(1.,1.8)
		elif idle_left<=0. or idle_focus=="path":
			idle_left = rng.randf_range(1.6,4.2)
			idle_focus = "wander" if idle_focus=="viewer" and rng.randf()<.7 else "viewer"
			wander = Vector3(rng.randf_range(-.75,.75),rng.randf_range(-.2,.12),1.)
			if idle_focus=="wander" and focus=="wander": shifted = true
		goal = idle_focus
	# Noticing takes a moment, so the eyes never react on the same frame.
	if goal==focus:
		pending = ""
		return
	if goal!=pending:
		pending = goal
		latency = rng.randf_range(.1,.19)
	latency -= dt
	if latency<=0.:
		focus = goal
		pending = ""
		shifted = true

# How much of a glance the head takes over from the eyes, sideways and up or down.
func head_share() -> Vector2:
	match focus:
		"contact": return Vector2(.52,.38)
		"path": return Vector2(.62,.5)
		"pointer": return Vector2(.6,.55)
		"wander": return Vector2(.55,.5)
		"asked": return Vector2(.6,.5)
	return Vector2(.86,.8)

func place(camera: Camera3D, touch, balance, pointer: Vector2) -> Vector3:
	var viewer := camera.global_position
	if touch.head<0: return viewer
	var eyes: Vector3 = touch.world(touch.pos(touch.head))+Vector3.UP*.07
	match focus:
		"contact": return last_contact
		"path":
			var way: Vector3 = balance.velocity.slide(Vector3.UP)
			return eyes+(way.normalized() if way.length()>.05 else Vector3.BACK)*2.+Vector3.DOWN*.22
		"pointer":
			var depth := (eyes-viewer).dot(-camera.global_basis.z)
			return camera.project_position(pointer,maxf(.2,depth-.9))
		"asked": return eyes+asked.rotated(Vector3.UP,balance.yaw)*2.
		"wander": return eyes+wander.rotated(Vector3.UP,balance.yaw)*2.
	return viewer
