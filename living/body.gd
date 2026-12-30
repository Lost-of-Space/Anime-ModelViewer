extends RefCounted

# One simulated body. Everything the hand does enters as a force at the touched
# point and travels through joints to the pelvis and the feet. Balance is the
# only thing that keeps her up: ground pressure moves under the soles, and when
# it cannot hold the weight any more a foot is placed where the weight is going.
#
# Lengths are world units, a character is about two units tall. Total mass is 1.
const G := 12.3
const STEP := 1./240.
const Cloth = preload("res://living/cloth.gd")
const Weave = preload("res://living/weave.gd")
const Finder = preload("res://volume/interaction.gd")
const Zone = preload("res://volume/presence.gd").Zone
const Poses = preload("res://living/poses.gd")
const Gait = preload("res://living/gait.gd")
const Turn = preload("res://living/turn.gd")
const RunGestures = preload("res://living/run_gestures.gd")
var turn_plan := Turn.new()
var gestures := RunGestures.new()
enum {P,C,N,H,SL,SR,EL,ER,WL,WR,TL,TR,COUNT}
const MASS: Array[float] = [.42,.21,.05,.08,.035,.035,.025,.025,.017,.017,.008,.008]
const ROOM := Vector3(1.75,0.,1.2)

class Foot:
	var peel := 0.          # heel raised while the toes still stand
	var peel_speed := 0.
	var reach := .9965      # share of the leg that may be used
	var from_pitch := 0.
	var toe := 0.
	var rest := Vector3.ZERO      # ankle at rest, relative to the pelvis, y in world
	var place := Vector3.ZERO     # planted ankle
	var yaw := 0.
	var from := Vector3.ZERO
	var from_yaw := 0.
	var landing := Vector3.ZERO
	var landing_yaw := 0.
	var lift := 0.
	var pitch := 0.
	var loose := Vector3.ZERO
	var loose_yaw := 0.
	var heading := 0.
	var seen := Vector3.ZERO      # what is drawn, see pose_legs
	var seen_speed := Vector3.ZERO
	var seen_pitch := 0.
	var phase := 0.               # of the stride, 0 when it touches the floor
	var air := false
	var started := 0.             # phase it left the floor at
	var redirect := 0.            # shorter recovery on the first step out of a cut
	var event := -1.
	var ankle := Vector3.ZERO
	var ankle_speed := Vector3.ZERO
	var tracking := false
	var slip := Vector3.ZERO      # what is left of the place it had before the walk
	var slip_speed := Vector3.ZERO
	var slip_pitch := 0.

var rig: Skeleton3D
var model: Node3D
var ready := false
var living := false
var startle := 0.
var rng := RandomNumberGenerator.new()

# Bones
var arms: Array[Vector3i] = []
var legs: Array[Vector3i] = []
var head := -1
var chest := -1
var neck := -1
var pelvis := -1
var spine: Array[int] = []
var clavicles: Array[int] = [-1,-1]
var twists := [[],[]]     # per arm: [upper twist bone, forearm twist bone]
var toes: Array[int] = [-1,-1]
var appends := []
var rest_turn := {}
var rest_pos := {}
var modified := {}
var origin: Array[Quaternion] = []
var angles: Array[Vector3] = []

# Particles
var x := PackedVector3Array()
var v := PackedVector3Array()
var last := PackedVector3Array()
var r := PackedVector3Array() # rest layout relative to the pelvis
var links := []               # [a,b,length,stiffness]
var unit := .1
var home := Vector3.ZERO
var bounds := ROOM            # how far from the middle she may walk
var ground := -1.
var sole := [-.05,.15,.045]   # heel, toe and half width around the ankle
var ball := Vector2(-.15,.1)  # ankle to the ball of the foot, y and z

# Touch
var held := false
var chain := Vector3i(-1,-1,-1)
var grabs := 0
var zone := Zone.NONE
var contact := Vector3.ZERO
var pointer := Vector2.ZERO
var press := Vector2.ZERO
var depth := 0.
var initial_depth := 0.
var moved := false
var grip := {}                # {a,b,t,off,frame,kind,side}
var hand := Vector3.ZERO      # the soft hand that chases the cursor
var pull := Vector3.ZERO      # smoothed force of that hand
var force := Vector3.ZERO
var grab_offset := Vector3.ZERO
var held_foot := -1

# Balance
var omega := 3.4
var com := Vector3.ZERO
var com_speed := Vector3.ZERO
var pressure := Vector3.ZERO
var reference := Vector3.ZERO # where the falling point should be
var anchor := Vector3.ZERO    # where the pressure is when it is there
var rest_com := Vector3.ZERO
var wish := Vector3.ZERO      # walking velocity she agrees to
var agreement := 0.
var walking := false
var returning := false
var homing := false           # sent back: the last steps end on the very spot
var halting := false          # nobody leads her any more, the next step is the last
var feet: Array[Foot] = [Foot.new(),Foot.new()]
var swinging := -1
var shifting := -1
var shift_time := 0.
var progress := 1.
var duration := .42
var last_swing := 1
var steps := 0
var soles: PackedVector2Array
var yaw := 0.
var yaw_speed := 0.
var yaw_goal := 0.
var alone := false # walking by herself, or coming to a stop after it
var standing := 10.
var rest_facing := NAN
var pace_memory := 0.
var head_balance := 0.
var quiet := 0.
var restless := 0.
var next_shift := 3.
var weight := 0.
var weight_goal := 0.
var crouch := 0.
var rise := 0.
var height_drop := 0.
var frame_time := 1./60.
var stride := 0.
var twist := 0.
var head_twist := 0.
var head_spin := 0.
var clock := 0.
var velocity := Vector3.ZERO
var offset := Vector3.ZERO
# Walking: the weight travels along an even track, the feet are placed around it.
var closing := false          # the step that brings the feet together again
var paces := 0
var paces_closed := 0
var track := Vector3.ZERO
var track_speed := Vector3.ZERO
var cycle := 0.               # phase of the stride, the left foot touches the floor at 0
var gait := 0.                # 0 walking, 1 jogging, 2 running
var gait_share := 0.          # how much of the gait is in her body, 0 when she stands
var sink := 0.                # what the legs need to reach the floor at the ends of a step
var carry := Vector3.ZERO     # the hips glide along this line
var carry_last := Vector3.ZERO
var carry_gap := Vector3.ZERO # and give up slowly what they were off it when she set off
var carry_gap_speed := Vector3.ZERO
var glide_time := 0.
# What the recorded stride does to her at this moment, in the frame she faces.
var step_hips := Quaternion.IDENTITY
var step_chest := Quaternion.IDENTITY
var step_head := Quaternion.IDENTITY
var step_shift := Vector3.ZERO # of the hips against the even line they travel on
var step_arms := [[Vector3.DOWN,Vector3.DOWN,Vector3.DOWN],[Vector3.DOWN,Vector3.DOWN,Vector3.DOWN]]
var step_shoulders := [Vector3.ZERO,Vector3.ZERO]
var arm_share: Array[float] = [0.,0.]      # how much an arm swings along, nothing while it is held
var arm_motion := PackedVector3Array()
var shape := PackedVector3Array() # where all of that puts the particles, around the hips
var shape_last := PackedVector3Array()
var upright_now := Basis.IDENTITY
var onward := 1.             # 1 while she walks where she looks, 0 sideways and backwards
var legs_share := 0.          # legs of a walk give in softer and turn their knees less
var leaving := 0.
var arriving := false         # this step ends on her own spot in the middle
var tension := 0.
var yaw_steady := 0.          # what she turns to, without sudden changes of mind
var turning := 0.             # the way around she has chosen
var marching := Vector3.ZERO  # a walk of her own: direction and speed she was asked for
var urge := 0.                # how long and how hard she has been asked to come along
var stretch := 0.             # how far the hand is out of her reach
var track_push := Vector3.ZERO
var intent := Vector3.ZERO
var pivoting := false
var pivot_share := 0.
var turn_sign := 0.
var easing := false           # she is turning to free her arm
const FOOT_RATE := 44.
var fresh_feet := true
var bracing := 0.             # muscles tighten when she is pushed, pulled or shaken
var hand_last := Vector3.ZERO
var hand_way := Vector3.ZERO
var wobble := 0.
var tone := [1.,1.]           # how much an arm works by itself
var bend_way := [Vector3.ZERO,Vector3.ZERO] # where the drawn elbow points, in her own frame
var eased := {}               # bone -> [rotation, turning speed] of what is drawn
var custom := [false,false]
var custom_dir := [[Vector3.DOWN,Vector3.DOWN],[Vector3.DOWN,Vector3.DOWN]]
var roll := [0.,0.]
var arm_rate := [30.,30.]
var active := false
var walls := []
# A pose she was asked to take. Every arm takes it up and gives it up on its own.
var pose_name := ""
var pose := {}
var grips := [{},{}]          # what each arm is about to do, kept while it lets go
var hold := [0.,0.]
var aim := [[Vector3.DOWN,Vector3.DOWN],[Vector3.DOWN,Vector3.DOWN]] # on the way there, in the frame of the chest
var targets := [Vector3.ZERO,Vector3.ZERO] # where a wrist is wanted, from the shoulder
var elbows := [Vector3.BACK,Vector3.BACK] # where they point while an arm is on its way
var palms := [Vector3.DOWN,Vector3.DOWN]
var by_way := [[],[]]         # places an arm passes first, to go around the body
var passing := [0.,0.]
var stance := 0.              # back, head, knees: only while she stands by herself
var bearing := Vector3.ZERO
var nod_pose := Vector3.ZERO
var dip := 0.
var hip_pose := Vector3.ZERO
var tiptoe := 0.
var shrug := [Vector2.ZERO,Vector2.ZERO] # shoulders of a pose: up and to the front
var heel := [0.,0.]
var knees_in := [0.,0.]
var pose_age := 0.
var beats := []               # when each little act of the pose comes next
var acts := []                # and how much of it is there now
var winked := false           # set for one frame, the face takes it from there
var face_turn := 0.           # where she looks, the hand at her chin has to know

func pos(i: int) -> Vector3:
	return rig.get_bone_global_pose(i).origin

func world(p: Vector3) -> Vector3:
	return rig.global_transform*p

func at(i: int) -> Vector3:
	return rig.global_transform*rig.get_bone_global_pose(i).origin

func flat(p: Vector3) -> Vector3:
	return Vector3(p.x,0.,p.z)

func turn_of(i: int) -> Quaternion:
	return (rig.global_basis*rig.get_bone_global_pose(i).basis).orthonormalized().get_rotation_quaternion()

# ------------------------------------------------------------------ binding

func bind(holder: Node3D, skeleton: Skeleton3D) -> bool:
	ready = false
	model = holder
	rig = skeleton
	if not rig: return false
	var finder := Finder.new()
	finder.bind(rig)
	head = finder.head
	chest = finder.chest
	arms = finder.arms
	if arms.size()!=2 or head<0 or chest<0: return false
	if at(arms[0].x).x<at(arms[1].x).x: arms.reverse()
	legs.clear()
	var weights: PackedFloat32Array = rig.get_meta("skin_influence",PackedFloat32Array())
	for i in 2:
		var jp := "左" if i==0 else "右"
		var suffix := " L" if i==0 else " R"
		var side := "Left" if i==0 else "Right"
		var best := Vector3i(-1,-1,-1)
		var score := -1.
		# Some PMX exports retain a control leg and a deformation leg.
		# Follow the chain that actually carries the mesh.
		for names in [[jp+"足D",jp+"ひざD",jp+"足首D"],[jp+"足",jp+"ひざ",jp+"足首"],[jp+"足",jp+"膝",jp+"足首"],["Стегно"+suffix,"Коліно"+suffix,"Стопа"+suffix],[side+"UpperLeg",side+"LowerLeg",side+"Foot"],["mixamorig_"+side+"UpLeg","mixamorig_"+side+"Leg","mixamorig_"+side+"Foot"]]:
			var leg := Vector3i(rig.find_bone(names[0]),rig.find_bone(names[1]),rig.find_bone(names[2]))
			if leg.x>=0 and finder.ancestor(leg.x,leg.y) and finder.ancestor(leg.y,leg.z):
				var value := 0. if weights.is_empty() else weights[leg.x]+weights[leg.y]+weights[leg.z]
				if value>score:
					best = leg
					score = value
		if best.x<0: return false
		legs.append(best)
		toes[i] = rig.find_bone(jp+"足先EX")
		if not finder.ancestor(best.z,toes[i]): toes[i] = rig.find_bone(jp+"つま先")
		if not finder.ancestor(best.z,toes[i]): toes[i] = -1
	if legs.size()!=2: return false
	pelvis = -1
	for key in ["下半身","Таз","Hips","mixamorig_Hips","hips","pelvis","Pelvis"]:
		pelvis = rig.find_bone(key)
		if pelvis>=0: break
	if pelvis<0: return false
	spine.clear()
	var i := rig.get_bone_parent(chest)
	while i>=0 and not finder.ancestor(i,pelvis):
		spine.push_front(i)
		i = rig.get_bone_parent(i)
	neck = rig.get_bone_parent(head)
	if neck==chest or not finder.ancestor(chest,neck): neck = -1
	for k in 2:
		var bone := rig.get_bone_parent(arms[k].x)
		clavicles[k] = -1
		twists[k] = [-1,-1]
		var jp := "左" if k==0 else "右"
		if rig.find_bone(jp+"肩")>=0: clavicles[k] = rig.find_bone(jp+"肩")
		elif bone!=chest and finder.ancestor(chest,bone): clavicles[k] = bone
		if rig.find_bone(jp+"腕捩")>=0: twists[k] = [rig.find_bone(jp+"腕捩"),rig.find_bone(jp+"手捩")]
	appends = rig.get_meta("pmx_appends",[]).filter(func(a):
		var key := rig.get_bone_name(a[0])
		return "捩" in key or "補助" in key)
	home = model.position
	measure()
	held = false
	chain = Vector3i(-1,-1,-1)
	offset = Vector3.ZERO
	active = false
	ready = true
	return true

func measure():
	rest_turn.clear()
	rest_pos.clear()
	var used: Array[int] = [pelvis,chest,head]
	used.append_array(spine)
	for k in 2:
		used.append_array([arms[k].x,arms[k].y,arms[k].z,legs[k].x,legs[k].y,legs[k].z])
		for bone in [clavicles[k],twists[k][0],twists[k][1],toes[k]]:
			if bone>=0: used.append(bone)
	if neck>=0: used.append(neck)
	for bone in used:
		rest_turn[bone] = turn_of(bone)
		rest_pos[bone] = at(bone)
	r.resize(COUNT)
	var base: Vector3 = rest_pos[pelvis]
	r[P] = Vector3.ZERO
	r[C] = rest_pos[chest]-base
	r[N] = (rest_pos[neck] if neck>=0 else rest_pos[head])-base
	unit = r[N].y/4.75
	r[H] = rest_pos[head]-base+Vector3(0.,1.1,.05)*unit
	for k in 2:
		var arm := arms[k]
		r[SL+k] = rest_pos[arm.x]-base
		r[EL+k] = rest_pos[arm.y]-base
		r[WL+k] = rest_pos[arm.z]-base
		r[TL+k] = r[WL+k]+(r[WL+k]-r[EL+k]).normalized()*1.15*unit
		feet[k].rest = rest_pos[legs[k].z]-Vector3(base.x,0.,base.z)
	measure_skirt()
	ground = feet[0].rest.y-2.1*unit
	ball = Vector2(-1.5*unit,.65*unit)
	links = [[P,C,0.,.9],[C,N,0.,1.],[N,SL,0.,.55],[N,SR,0.,.55],[C,SL,0.,.55],[C,SR,0.,.55],[SL,SR,0.,.8],[N,H,0.,1.]]
	for k in 2: links.append_array([[SL+k,EL+k,0.,1.],[EL+k,WL+k,0.,1.],[WL+k,TL+k,0.,1.]])
	for l in links: l[2] = r[l[0]].distance_to(r[l[1]])
	rest_com = Vector3.ZERO
	for i in COUNT: rest_com += r[i]*MASS[i]/.945
	rest_com = Vector3(0.,0.,rest_com.z)
	var hip: float = rest_pos[legs[0].x].y-ground
	omega = sqrt(G/(hip*1.12))

func fit_shoe(points: PackedVector3Array, floor_y: float):
	if points.is_empty() or not ready: return
	var ankle: Vector3 = rest_pos[legs[0].z]
	# The list also holds higher points that were found before the real floor.
	var box := AABB()
	var found := false
	for p in points:
		if p.x<=0. or p.y>floor_y+.35*unit or absf(p.z-ankle.z)>3.5*unit: continue
		box = box.expand(p-ankle) if found else AABB(p-ankle,Vector3.ZERO)
		found = true
	if not found: return
	ground = floor_y
	sole = [box.position.z,box.end.z,.5*minf(box.size.x,1.1*unit)]
	ball = Vector2(floor_y-ankle.y,box.end.z*.48)

func recenter():
	if marching!=Vector3.ZERO: return
	rest_facing = NAN
	returning = true
	homing = true

func fence(on: bool):
	bounds = ROOM if on else Vector3(INF,0.,INF)

# Moves her and everything she remembers about places. Nothing she does changes.
func shift(by: Vector3):
	for i in x.size():
		x[i] += by
		last[i] += by
	for foot in feet:
		foot.place += by
		foot.ankle += by
		foot.from += by
		foot.landing += by
		foot.seen += by
	contact += by
	hand += by
	hand_last += by
	com += by
	pressure += by
	reference += by
	anchor += by
	track += by
	carry += by
	carry_last += by
	for i in soles.size(): soles[i] += Vector2(by.x,by.z)
	offset += by
	model.position += by

func begin(origins: Array[Quaternion], offsets: Array[Vector3]):
	rest_facing = NAN
	pace_memory = 0.
	head_balance = 0.
	set_responsive_turns(turn_plan.enabled)
	origin = origins
	angles = offsets
	x.resize(COUNT)
	v.resize(COUNT)
	last.resize(COUNT)
	var base: Vector3 = rest_pos[pelvis]+offset
	for i in COUNT:
		x[i] = base+r[i]
		v[i] = Vector3.ZERO
	# A pose made in the studio becomes the shape her arms return to.
	for k in 2:
		custom[k] = not (offsets[arms[k].x].is_zero_approx() and offsets[arms[k].y].is_zero_approx())
		if custom[k]:
			var a := at(arms[k].x)
			custom_dir[k] = [(at(arms[k].y)-a).normalized(),(at(arms[k].z)-at(arms[k].y)).normalized()]
		var dirs := arm_goal(k,Basis.IDENTITY)
		x[EL+k] = x[SL+k]+dirs[0]*links[8+k*3][2]
		x[WL+k] = x[EL+k]+dirs[1]*links[9+k*3][2]
		x[TL+k] = x[WL+k]+dirs[1]*links[10+k*3][2]
		var foot := feet[k]
		foot.loose = Vector3.ZERO
		foot.loose_yaw = 0.
		foot.place = foot.rest+flat(base)
		foot.tracking = false
		foot.yaw = 0.
		foot.lift = 0.
		foot.pitch = 0.
		foot.peel = 0.
		foot.toe = 0.
	yaw = 0.
	yaw_speed = 0.
	yaw_goal = 0.
	swinging = -1
	shifting = -1
	progress = 1.
	walking = false
	closing = false
	returning = false
	wish = Vector3.ZERO
	pull = Vector3.ZERO
	force = Vector3.ZERO
	weight = 0.
	weight_goal = 0.
	crouch = 0.
	rise = 0.
	twist = 0.
	head_twist = 0.
	head_spin = 0.
	quiet = 0.
	restless = 0.
	urge = 0.
	intent = Vector3.ZERO
	track_speed = Vector3.ZERO
	track_push = Vector3.ZERO
	pivoting = false
	pivot_share = 0.
	turn_sign = 0.
	gait = 0.
	onward = 1.
	eased.clear()
	fresh_feet = true
	marching = Vector3.ZERO
	gait_share = 0.
	legs_share = 0.
	read_stride()
	shape_last = shape.duplicate()
	for foot in feet: foot.air = false
	yaw_steady = 0.
	turning = 0.
	bend_way = [Vector3.ZERO,Vector3.ZERO]
	# Let the arms find free room before time starts, or the first contact throws them.
	for n in 40:
		for i in [P,C,N,H,SL,SR]: x[i] = base+r[i]
		for l in links: join(l[0],l[1],l[2],l[3])
		arm_limits(Basis.IDENTITY)
		collide()
	for i in [P,C,N,H,SL,SR]: x[i] = base+r[i]
	wobble = 0.
	velocity = Vector3.ZERO
	mass_center()
	pressure = poise()
	reference = pressure
	anchor = pressure
	active = true

func mass_center():
	com = Vector3.ZERO
	com_speed = Vector3.ZERO
	var total := 0.
	for i in COUNT:
		com += x[i]*MASS[i]
		com_speed += v[i]*MASS[i]
		total += MASS[i]
	com /= total
	com_speed /= total

# ------------------------------------------------------------------ touch

func trunk_frame() -> Basis:
	return frame_from(x[C],x[N],x[SL],x[SR])*frame_from(r[C],r[N],r[SL],r[SR]).transposed()

func frame_from(low: Vector3, high: Vector3, left: Vector3, right: Vector3) -> Basis:
	var up := (high-low).normalized()
	var side := (left-right).slide(up).normalized()
	return Basis(side,up,side.cross(up))

# Solid parts of the body: [from, to, radius, particle that carries the push].
func solids() -> Array:
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)*unit
	var front := Vector3.BACK.rotated(Vector3.UP,yaw)*unit
	var trunk := trunk_frame()
	var across := trunk.x*unit
	var ahead := trunk.z*unit
	var waist := x[P].lerp(x[C],.5)
	return [
		[x[P]-side*.35-front*.1,x[P]+side*.35-front*.1,1.02*unit,P],
		[waist-across*.2+ahead*.1,waist+across*.2+ahead*.1,.88*unit,P],
		[x[C]-across*.35+ahead*.12,x[C]+across*.35+ahead*.12,.9*unit,C],
		[x[C]-across*.4+trunk.y*unit*.9+ahead*.3,x[C]+across*.4+trunk.y*unit*.9+ahead*.3,.84*unit,C],
		[x[N]-across*.55-trunk.y*unit*.55,x[N]+across*.55-trunk.y*unit*.55,.55*unit,N],
		[x[N],x[H],.46*unit,N],
		[x[H]-Vector3.UP*.1*unit,x[H]+Vector3.UP*.15*unit,1.12*unit,H]
	]

func ray_hit(from: Vector3, dir: Vector3, a: Vector3, b: Vector3, radius: float) -> float:
	var near := Geometry3D.get_closest_points_between_segments(from,from+dir*40.,a,b)
	var gap := near[0].distance_to(near[1])
	if gap>=radius: return INF
	return from.distance_to(near[0])-sqrt(radius*radius-gap*gap)

func find(camera: Camera3D, mouse: Vector2) -> Dictionary:
	if not ready or not active: return {}
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var best := {}
	var nearest := INF
	var parts := []
	for k in 2:
		parts.append([WL+k,TL+k,.5*unit,Zone.HAND,k])
		parts.append([EL+k,WL+k,.52*unit,Zone.ARM,k])
		parts.append([SL+k,EL+k,.52*unit,Zone.ARM,k])
	parts.append([H,H,1.2*unit,Zone.HEAD,-1])
	parts.append([SL,SR,.62*unit,Zone.SHOULDER,-1])
	parts.append([N,C,1.05*unit,Zone.TORSO,-1])
	parts.append([C,P,1.05*unit,Zone.TORSO,-1])
	for part in parts:
		var a: Vector3 = x[part[0]]
		var b: Vector3 = x[part[1]]
		if part[0]==part[1]: b += Vector3.UP*.001
		var hit := ray_hit(from,dir,a,b,part[2])
		# A hand in front of the skirt or chest is meant to be taken first.
		var order := hit-(.05 if part[3]==Zone.HAND else 0.)
		if order<nearest:
			nearest = order
			var point := from+dir*hit
			var t := 0. if part[0]==part[1] else clampf((point-a).dot(b-a)/(b-a).length_squared(),0.,1.)
			best = {"a":part[0],"b":part[1],"t":t,"point":point,"kind":part[3],"side":part[4],"foot":-1}
	for k in 2:
		var knee := at(legs[k].y)
		var ankle := at(legs[k].z)
		var tip := ankle+Vector3(0.,ball.x*.5,sole[1]*.7).rotated(Vector3.UP,feet[k].yaw)
		for segment in [[knee,ankle,.52*unit],[ankle,tip,.6*unit]]:
			var hit := ray_hit(from,dir,segment[0],segment[1],segment[2])
			if hit<nearest:
				nearest = hit
				best = {"a":P,"b":P,"t":0.,"point":from+dir*hit,"kind":Zone.TORSO,"side":k,"foot":k}
	return best

func pick(camera: Camera3D, mouse: Vector2) -> Vector3i:
	var hit := find(camera,mouse)
	return Vector3i(-1,-1,-1) if hit.is_empty() else bones_of(hit)

func bones_of(hit: Dictionary) -> Vector3i:
	if hit.foot>=0: return Vector3i(legs[hit.foot].z,-1,-1)
	if hit.side>=0: return arms[hit.side]
	return Vector3i(head if hit.kind==Zone.HEAD else chest,-1,-1)

func grab(camera: Camera3D, mouse: Vector2) -> bool:
	var hit := find(camera,mouse)
	if hit.is_empty(): return false
	grip = hit
	# Fingertips are too light to carry the whole pull, the palm shares it.
	if hit.kind==Zone.HAND: grip.t = minf(hit.t,.55)
	held_foot = hit.foot
	var frame := grip_frame()
	grip.off = frame.transposed()*(hit.point-grip_axis())
	chain = bones_of(hit)
	zone = hit.kind
	contact = hit.point
	hand = hit.point
	held = true
	hand_last = hand
	hand_way = Vector3.ZERO
	turn_plan.previous = mouse
	moved = false
	grabs += 1
	pointer = mouse
	press = mouse
	depth = (contact-camera.global_position).dot(-camera.global_basis.z)
	initial_depth = depth
	returning = false
	homing = false
	return true

func grip_axis() -> Vector3:
	if grip.foot>=0: return feet[grip.foot].place+Vector3.UP*feet[grip.foot].lift
	return x[grip.a].lerp(x[grip.b],grip.t)

func grip_frame() -> Basis:
	if grip.side>=0: return Basis(Vector3.UP,yaw)
	if grip.kind==Zone.HEAD: return Basis(Vector3.UP,yaw+head_twist)
	return trunk_frame()

func grip_point() -> Vector3:
	return grip_axis()+grip_frame()*grip.off

func move_depth(amount: float):
	depth = clampf(depth+amount*.1,maxf(.15,initial_depth-1.6),initial_depth+1.6)
	moved = true

func release():
	if held and walking and turn_plan.enabled and held_foot<0:
		# Finish over the supporting leg in the direction of travel. During
		# an interrupted turn keep only a little of the angular momentum.
		var course := atan2(track_speed.x,track_speed.z)
		var arc := clampf(angle_difference(yaw,course),-.42,.42)
		rest_facing = yaw+lerpf(yaw_speed*.075,arc,smoothstep(.3,1.8,track_speed.length()))
	pace_memory = 0.
	held = false
	held_foot = -1
	chain = Vector3i(-1,-1,-1)

func cancel():
	release()

func nudge(camera: Camera3D, _touch, amount: float):
	if grip.is_empty() or not active or held_foot>=0: return
	# The touch itself carries a little momentum into the body.
	var push := -camera.global_basis.z*.32*amount
	v[grip.a] += push*(1.-grip.t)
	v[grip.b] += push*grip.t

# Where the visible hand should be. In front of her body the hand slides over the
# surface instead of diving through it on the way to the other side.
func aim_hand(camera: Camera3D, dt: float):
	if not moved and pointer.distance_to(press)>1.5: moved = true
	if not moved: return
	var from := camera.project_ray_origin(pointer)
	var dir := camera.project_ray_normal(pointer)
	var slope := dir.dot(-camera.global_basis.z)
	var reach := depth/slope
	if grip.side>=0 and grip.foot<0:
		for s in solids():
			var hit := ray_hit(from,dir,s[0],s[1],s[2]+.42*unit)
			reach = minf(reach,hit)
		reach = minf(reach,skirt_hit(from,dir,reach))
	var goal := from+dir*reach
	# A hand is quick, but it never teleports.
	var way := (goal-hand)*(1.-exp(-dt*26.))
	hand += way.limit_length(9.*dt)

# ------------------------------------------------------------------ skirt

# How far the skirt reaches from its middle, by direction and height. Measured from
# its own bones, in units relative to the pelvis. Zero where there is no cloth.
const WAYS := 36
const LEVELS := 24
const TOP := 1.4
const DROP := .26
const MIDDLE := -.7
var skirt := PackedFloat32Array()
var bare := false             # no skirt, the table holds the hips alone

func measure_skirt():
	skirt.clear()
	bare = false
	if not rig.has_meta("pmx_bodies"): return
	var weave := Weave.read(rig)
	for sheet in weave.sheets:
		if sheet.kind==Weave.SKIRT and sheet.ring: measure_sheet(sheet)
	measure_hips(weave.outline)

# Hips and thighs of a downloaded character as they are drawn. Arms keep off them the same
# way they keep off a skirt.
func measure_hips(outline: PackedVector3Array):
	bare = not outline.is_empty() and skirt.is_empty()
	if not bare: return
	skirt.resize(WAYS*LEVELS)
	var mine := PackedFloat32Array()
	mine.resize(WAYS*LEVELS)
	for point in outline:
		var p: Vector3 = (rig.global_transform*point-rest_pos[pelvis])/unit
		var way := posmod(roundi(atan2(p.x,p.z-MIDDLE)/TAU*WAYS),WAYS)
		var height: float = (TOP-p.y)/DROP
		for level in [floori(height),ceili(height)]:
			if level>=0 and level<LEVELS: mine[way*LEVELS+level] = maxf(mine[way*LEVELS+level],Vector2(p.x,p.z-MIDDLE).length())
	# Smooth, or a resting hand would shiver on every edge.
	for n in mine.size():
		var sum := 0.
		var share := 0.
		for way in [-1,0,1]:
			for level in [-1,0,1]:
				if n%LEVELS+level<0 or n%LEVELS+level>=LEVELS: continue
				var reach := mine[posmod(n/LEVELS+way,WAYS)*LEVELS+n%LEVELS+level]
				if reach==0.: continue
				var worth := (2.-absi(way))*(2.-absi(level))
				sum += reach*worth
				share += worth
		skirt[n] = sum/share if share>0. else 0.

func measure_sheet(sheet: Dictionary):
	skirt.resize(WAYS*LEVELS)
	var columns: int = sheet.columns.size()
	var last: int = sheet.rows-1
	var chains := []
	for line in sheet.columns:
		var chain := []
		for row in last+1:
			chain.append((at(line[row])-rest_pos[pelvis])/unit if row<line.size() else chain[-1])
		chain.append(chain[last]*2.-chain[last-1])
		chains.append(chain)
	for c in columns:
		for part in 6:
			for row in (last+1)*3:
				var t := row/3.
				var i := mini(int(t),last)
				var u := part/6.
				var beside: Array = chains[(c+1)%columns]
				var p: Vector3 = chains[c][i].lerp(chains[c][i+1],t-i).lerp(beside[i].lerp(beside[i+1],t-i),u)
				# Hands meet the drawn panel, not the bone behind it.
				var thick := lerpf(Cloth.layer(sheet,t,c),Cloth.layer(sheet,t,(c+1)%columns),u)
				p += Vector3(p.x,0.,p.z-MIDDLE).normalized()*thick
				var way := posmod(roundi(atan2(p.x,p.z-MIDDLE)/TAU*WAYS),WAYS)
				var level := roundi((TOP-p.y)/DROP)
				if level<0 or level>=LEVELS: continue
				var n := way*LEVELS+level
				skirt[n] = maxf(skirt[n],Vector2(p.x,p.z-MIDDLE).length())

func skirt_reach(way: int, height: float) -> float:
	var t := (TOP-height)/DROP
	if t<0. or t>LEVELS-1.001: return 0.
	var n := posmod(way,WAYS)*LEVELS+int(t)
	var a := skirt[n]
	var b := skirt[n+1]
	return lerpf(a,b,t-int(t)) if a>0. and b>0. else maxf(a,b)

# Push needed to bring a sphere out of the skirt. Zero when it is outside.
func skirt_push(p: Vector3, radius: float) -> Vector3:
	if skirt.is_empty(): return Vector3.ZERO
	var local := (p-x[P]).rotated(Vector3.UP,-yaw)/unit
	var q := Vector2(local.x,local.z-MIDDLE)
	var d := q.length()
	if d<.001: return Vector3.ZERO
	var way := atan2(q.x,q.y)/TAU*WAYS
	var reach := lerpf(skirt_reach(floori(way),local.y),skirt_reach(floori(way)+1,local.y),way-floorf(way))
	if reach==0. or d>=reach+radius/unit: return Vector3.ZERO
	var out := q/d*(reach+radius/unit-d)
	return Vector3(out.x,0.,out.y).rotated(Vector3.UP,yaw)*unit

func skirt_hit(from: Vector3, dir: Vector3, reach: float) -> float:
	if skirt.is_empty(): return INF
	var near := maxf(0.,reach-1.2)
	for i in 24:
		var d := lerpf(near,reach,i/23.)
		if skirt_push(from+dir*d,.4*unit)!=Vector3.ZERO: return d
	return INF

# ------------------------------------------------------------------ frame

func step(camera: Camera3D, dt: float, origins: Array[Quaternion], offsets: Array[Vector3], editing: bool):
	if not ready or not is_instance_valid(rig): return
	# Never skip a short running contact on a long render frame. Advance
	# the stride and IK together, not only the particle simulation.
	dt = minf(dt,.08)
	var slices := 1 if editing else maxi(1,ceili(dt*60.-.001))
	# Spread pointer travel over the rendered frame, including at 30 Hz.
	var from := turn_plan.previous
	var to := pointer
	for i in slices:
		if held and turn_plan.enabled: pointer = from.lerp(to,float(i+1)/slices)
		advance(camera,dt/slices,origins,offsets,editing)
	pointer = to

func advance(camera: Camera3D, dt: float, origins: Array[Quaternion], offsets: Array[Vector3], editing: bool):
	for i in modified: rig.set_bone_pose_rotation(i,origins[i]*Quaternion.from_euler(offsets[i]*PI/180.))
	modified.clear()
	if editing:
		if active: release()
		active = false
		model.rotation.y = 0.
		model.position = home+offset
		return
	if not active:
		model.rotation.y = 0.
		model.position = home+offset
		begin(origins,offsets)
	if dt<=0.: return
	clock += dt
	frame_time = dt
	if held: aim_hand(camera,dt)
	turn_plan.sample(self,camera,dt)
	decide(dt)
	var steady := turn_plan.enabled and walking and not (held and zone==Zone.HEAD)
	head_balance = lerpf(head_balance,float(steady),1.-exp(-dt*(9. if steady else 5.)))
	take_pose(dt)
	walk(dt)
	var count := clampi(ceili(dt/STEP-.01),1,14)
	glide_time = 0.
	for i in count: simulate(dt/count)
	settle_state(dt)
	apply()
	if held: contact = grip_point()

# ------------------------------------------------------------------ poses

# Walks on by herself until she is told to stop: Vector3.ZERO.
func march(way: Vector3):
	marching = way
	if way!=Vector3.ZERO:
		rest_facing = NAN
		alone = true
		returning = false
		homing = false

# An empty name lets her stand as she likes.
func strike(key: String):
	if not key.is_empty(): rest_facing = NAN
	pose_name = key if Poses.LIST.has(key) else ""
	pose = Poses.LIST.get(pose_name,{})
	pose_age = 0.
	beats = pose.get("beats",[]).map(func(b): return b.at)
	acts = beats.map(func(_b): return 0.)
	for foot in feet:
		foot.loose = Vector3.ZERO
		foot.loose_yaw = 0.
	quiet = 0.

# What the pose asks for now: its own value and what the acts add to it.
func asked(key: String, none):
	var sum = pose.get(key,none)
	for i in acts.size():
		if acts[i]>0. and pose.beats[i].has(key): sum += pose.beats[i][key]*acts[i]
	return sum

func arm_asked(k: int, wanted: Dictionary, key: String, none):
	var sum = wanted.get(key,none)
	for i in acts.size():
		if acts[i]>0.: sum += Poses.arm(pose.beats[i],k).get(key,none)*acts[i]
	return sum

# Nobody freezes in a pose. Now and then she nods, taps her chin, rises on her toes.
func play_acts(dt: float):
	pose_age += dt
	winked = false
	for i in beats.size():
		var beat: Dictionary = pose.beats[i]
		if stance<1.: # not before she has settled, and not on the way
			acts[i] = move_toward(acts[i],0.,dt*3.)
			if pose_age>beats[i]: beats[i] = pose_age+beat.at*.5
			continue
		var t: float = pose_age-beats[i]
		if t<0.: continue
		if beat.get("wink",false) and acts[i]==0. and t<.2: winked = true
		var edge: float = minf(beat.get("edge",.4),beat.last*.5)
		var there := smoothstep(0.,edge,t)*(1.-smoothstep(beat.last-edge,beat.last,t))
		if beat.has("times"): there *= .5-.5*cos(TAU*beat.times*t/beat.last)
		acts[i] = maxf(there,.0001)
		if t>=beat.last:
			acts[i] = 0.
			beats[i] = pose_age+beat.every*rng.randf_range(.75,1.3)

# The face that belongs to the pose. Led away she keeps only a trace of it.
func expression() -> Dictionary:
	if pose.is_empty(): return {}
	var share := lerpf(.3,1.,stance)
	var shapes := {}
	for key in pose.get("face",{}): shapes[key] = pose.face[key]*share
	for i in acts.size():
		if acts[i]<=0.: continue
		var other: Dictionary = pose.beats[i].get("face",{})
		if other.is_empty(): continue
		# An act has a face of its own, the one before makes room for it.
		for key in shapes: shapes[key] *= 1.-acts[i]
		for key in other: shapes[key] = shapes.get(key,0.)+other[key]*acts[i]*share
	return shapes

# Where the pose looks, in her own frame. Nothing: at the viewer.
func glance() -> Vector3:
	if pose.is_empty() or stance<.5: return Vector3.ZERO
	for i in acts.size():
		if acts[i]>.4 and pose.beats[i].has("look"): return pose.beats[i].look
	return pose.get("look",Vector3.ZERO)

func curls(k: int) -> Array:
	var now: Array = grips[k].curl
	for i in acts.size():
		var more: Array = Poses.arm(pose.beats[i],k).get("curl",[]) if acts[i]>0. else []
		if more.is_empty(): continue
		now = now.duplicate()
		for f in now.size(): now[f] += more[f]*acts[i]
	return now

func take_pose(dt: float):
	play_acts(dt)
	for k in 2:
		var busy: bool = held and grip.side==k and held_foot<0
		var wanted := {} if busy else Poses.arm(pose,k)
		# Two hands never set off at the same moment.
		if hold[k]<=0. and pose_age<wanted.get("wait",0.): wanted = {}
		var trunk := trunk_frame().transposed()
		if not wanted.is_empty():
			if grips[k]!=wanted or hold[k]<=0.:
				by_way[k] = way_around(k,wanted)
				passing[k] = 0.
			passing[k] += dt
			if hold[k]<=0.:
				aim[k] = [(trunk*(x[EL+k]-x[SL+k])).normalized(),(trunk*(x[WL+k]-x[EL+k])).normalized()]
				elbows[k] = wanted.elbow.normalized()
				palms[k] = wanted.palm.normalized()
			# A new pose never turns a joint at once.
			elbows[k] = follow_way(elbows[k],wanted.elbow.normalized(),dt)
			var flat_hand: Vector3 = arm_asked(k,wanted,"palm",Vector3.ZERO)
			# The hand follows a wave a moment later than the arm.
			if wanted.has("sway"): flat_hand.x += waving(k,wanted,.9)*.75
			palms[k] = follow_way(palms[k],flat_hand.normalized(),dt)
			grips[k] = wanted
			var goal := reach_for(k,wanted)
			for j in 2: aim[k][j] = follow_way(aim[k][j],goal[j],dt)
		hold[k] = move_toward(hold[k],0. if wanted.is_empty() else 1.,dt/(.2 if busy else .55))
	stance = move_toward(stance,1. if not pose.is_empty() and not walking and not held else 0.,dt/.5)
	var ease_in := 1.-exp(-dt*5.)
	bearing = bearing.lerp(asked("back",Vector3.ZERO)*stance,ease_in)
	nod_pose = nod_pose.lerp(asked("head",Vector3.ZERO)*stance,1.-exp(-dt*6.5))
	hip_pose = hip_pose.lerp(asked("hips",Vector3.ZERO)*stance,1.-exp(-dt*4.))
	dip = lerpf(dip,asked("crouch",0.)*stance,1.-exp(-dt*3.6))
	tiptoe = lerpf(tiptoe,asked("tiptoe",0.)*stance,1.-exp(-dt*11.))
	for k in 2:
		shrug[k] = shrug[k].lerp(arm_asked(k,Poses.arm(pose,k),"shrug",Vector2.ZERO)*stance,ease_in)
		heel[k] = lerpf(heel[k],(pose.heel[k] if pose.has("heel") else 0.)*stance,1.-exp(-dt*5.))
		knees_in[k] = lerpf(knees_in[k],(pose.knee[k] if pose.has("knee") else 0.)*stance,1.-exp(-dt*4.))

# Position of a waving hand, -1..1. She waves a few times, rests and waves again.
func waving(k: int, wanted: Dictionary, late := 0.) -> float:
	return wanted.sway.x*sin(clock*TAU*wanted.sway.y-late)*smoothstep(.6,1.,hold[k])*lerpf(.25,1.,smoothstep(-.6,.1,sin(pose_age*.95)))

# Turns a direction towards another one: a soft start and end, never faster than an arm
# moves by itself.
func follow_way(now: Vector3, goal: Vector3, dt: float) -> Vector3:
	var angle := now.angle_to(goal)
	if angle<.0005: return goal
	var step := minf(angle*(1.-exp(-dt*6.)),dt*3.6)
	var axis := now.cross(goal)
	if axis.length()<.001: axis = now.cross(Vector3.BACK if absf(now.z)<.9 else Vector3.UP)
	return now.rotated(axis.normalized(),step)

# Directions of the upper arm and the forearm that bring the wrist to its place.
func reach_for(k: int, wanted: Dictionary) -> Array:
	var side := 1. if k==0 else -1.
	var mirror := Vector3(side,1.,1.)
	var place: Vector3 = arm_asked(k,wanted,"wrist",Vector3.ZERO)
	var on_way := false
	if by_way[k].size():
		var there: Vector3 = trunk_frame().transposed()*(x[WL+k]-x[SL+k])
		var stop: Vector3 = by_way[k][0]*mirror*unit-r[SL+k]
		if there.distance_to(stop)<.9*unit or passing[k]>1.4:
			by_way[k].pop_front()
			passing[k] = 0.
		if by_way[k].size():
			place = by_way[k][0]
			on_way = true
	if wanted.has("sway"):
		var by := waving(k,wanted)
		place += Vector3(by,-absf(by)*.22,0.)
	var a: float = links[8+k*3][2]
	var b: float = links[9+k*3][2]
	var way: Vector3 = place*mirror*unit-r[SL+k]
	if not on_way and wanted.has("on"):
		# A hand that rests on something stays there, whatever the chest is doing.
		var base := x[P]
		var frame := Basis(Quaternion(Vector3.UP,yaw)*Quaternion.from_euler(hip_pose))
		if wanted.on=="chin":
			base = x[H]
			frame = Basis(Vector3.UP,yaw+face_turn+nod_pose.y)
		way = trunk_frame().transposed()*(base+frame*(place*mirror*unit)-x[SL+k])
	targets[k] = way
	var length := clampf(way.length(),absf(a-b)+.02*unit,(a+b)*.995)
	var axis := way.normalized()
	var along := (length*length+a*a-b*b)/(2.*length)
	var pole: Vector3 = (elbows[k]*mirror).slide(axis).normalized()
	var elbow := axis*along+pole*sqrt(maxf(0.,a*a-along*along))
	return [elbow.normalized(),(axis*length-elbow).normalized()]

# To the back and from the back an arm goes around the body, not across it.
func way_around(k: int, wanted: Dictionary) -> Array:
	var there: Vector3 = (trunk_frame().transposed()*(x[WL+k]-x[C])+r[C])/unit
	var close := there.x*(1. if k==0 else -1.)<2.4
	var beside := Vector3(3.7,.6,.4)
	if wanted.has("via"):
		if close and there.z<-.9: return []
		return [beside,wanted.via] if close and there.z>.4 else [wanted.via]
	return [Vector3(3.3,.6,-2.),beside] if close and there.z<-.9 else []

func holding(k: int) -> float:
	return smoothstep(0.,1.,hold[k])

# ------------------------------------------------------------------ will

func decide(dt: float):
	if held: alone = false
	pull = pull.lerp(force if held else Vector3.ZERO,1.-exp(-dt*9.))
	tension = lerpf(tension,flat(pull).length()*.16,1.-exp(-dt*8.))
	# Follow the hand once the pull lasts. She is led, not dragged.
	var goal := Vector3.ZERO
	stretch = 0.
	if held and moved and held_foot<0:
		var lead := Vector3.ZERO
		if grip.side>=0:
			var span: float = links[8][2]+links[9][2]
			lead = flat(hand-x[SL+grip.side])
			# Her arm stretches out towards whoever leads her.
			# A small reach must not shorten its own threshold over time.
			var overreach := maxf(0.,lead.length()-.94*span)
			var follow := agreement*smoothstep(.06,.35,overreach/span)
			lead = lead-lead.limit_length(span*lerpf(.94,.83,follow))
			lead *= 1.-smoothstep(.72,.95,(hand-x[SL+grip.side]).normalized().y)
		else:
			lead = flat(hand-grip_point())
			# Pressed down she sinks where she stands. That is no reason to walk off.
			lead = lead-lead.limit_length(.05+.7*maxf(0.,grip_point().y-hand.y))
		stretch = lead.length()
		var wanted := stretch>unit*.15
		var response_time := lerpf(.3+.45*startle,.115,turn_plan.flick)
		agreement = move_toward(agreement,float(wanted),dt/(response_time if wanted else .5))
		# Distance limits the stopping speed. Only sustained tension invites a run.
		var pace := lerpf(.32,WALK_SPEED,smoothstep(0.,.46,stretch))
		var hurry := smoothstep(.15,.92,urge)*smoothstep(.25,.88,stretch)*smoothstep(.32,.9,agreement)
		pace += (TOP_SPEED-WALK_SPEED)*hurry
		if turn_plan.enabled and grip.side>=0:
			# Match the guide's pace before the arm straightens again. A
			# short prediction covers a step, never an unbounded chase.
			var ahead := lead.normalized()
			var guide := clampf(flat(hand_way).dot(ahead),0.,TOP_SPEED)
			var same_way := smoothstep(.05,.85,track_speed.dot(ahead))
			var requested := guide*same_way*smoothstep(.02,.36,stretch)*agreement
			pace_memory = lerpf(pace_memory,requested,1.-exp(-dt*(6. if requested>pace_memory else 11.)))
			var match_speed := minf(TOP_SPEED,pace_memory+stretch*1.3)
			pace = maxf(pace,match_speed*same_way*agreement)
			stretch += .16*pace_memory*same_way
		var braking := lerpf(4.,9.,hurry)
		goal = lead.normalized()*minf(pace,minf(stretch*4.6,sqrt(2.*braking*stretch)))*smoothstep(.1,.6,agreement)*(1.-.5*startle)
	else:
		agreement = move_toward(agreement,0.,dt*3.)
		if marching!=Vector3.ZERO and not held: goal = marching
	# Give a steady walking hand time to lead before breaking into a run.
	# Only a long reach accelerates straight through the jog.
	var insist := .13+.17*smoothstep(.25,.75,stretch)+.5*smoothstep(.74,1.12,stretch)
	insist += 1.5*turn_plan.flick*smoothstep(.14,.68,stretch)
	urge = clampf(urge+dt*(insist if stretch>.1 else -.85),0.,1.)
	if returning:
		# She slows down early enough to arrive, not to run past it.
		var there := offset+velocity*.42
		goal = -there.normalized()*clampf(there.length()*2.2,.4,.95)
		if there.length()<.09 and offset.length()<.2:
			returning = false
			goal = Vector3.ZERO
	# The room has walls, the open scene has none.
	for axis in [0,2]:
		var room: float = bounds[axis]-absf(offset[axis])-unit
		if goal[axis]*offset[axis]>0.: goal[axis] = signf(goal[axis])*minf(absf(goal[axis])*clampf(room/.25,0.,1.),sqrt(3.*maxf(0.,room)))
	turn_plan.update(self,goal,dt)
	if not turn_plan.steering(self,goal,dt): steer(goal,dt)
	halting = goal.length()<.055 and turn_plan.phase==Turn.Phase.TRAVEL
	if halting and wish.length()<.02: wish = Vector3.ZERO
	# Knees give way to a downward pull and the heels leave the floor for an upward one.
	var down := maxf(0.,-pull.y-(1.1 if walking else .4)) if held_foot<0 else 0.
	var up := maxf(0.,pull.y) if held_foot<0 else 0.
	crouch = lerpf(crouch,minf(2.6*unit,down*1.25*unit)+.22*unit*startle+dip*unit,1.-exp(-dt*7.))
	rise = lerpf(rise,(minf(.62*unit,maxf(0.,up-.5)*.4*unit)+tiptoe*unit)*(1.-smoothstep(.1,.4,velocity.length())),1.-exp(-dt*8.))
	# Facing
	var speed := intent.length()
	standing = 0. if speed>.2 or walking else standing+dt
	# Once let go she finishes the step the way she was facing.
	# A tug away from the viewer is answered with a step back. If it lasts, she turns
	# around and follows.
	leaving = move_toward(leaving,1. if speed>.2 and intent.z<-.25*speed else 0.,dt*1.8)
	if speed>.2 and not halting and not (returning and offset.length()<.4):
		# Led along she stays a little open to the viewer. On a walk of her own she looks ahead.
		var course := atan2(intent.x,intent.z+(.08*speed if held else 0.))
		var most := lerpf(1.45,2.7,smoothstep(.5,1.,leaving))
		# Turned that way already, there is nothing left to hesitate about.
		if absf(yaw)>most-.2 and absf(angle_difference(yaw,course))<1.: most = PI
		if marching!=Vector3.ZERO and not held: most = PI
		if absf(course)>2.4 and absf(yaw)>.3 and most<PI: course = absf(course)*signf(yaw)
		yaw_goal = clampf(course,-most,most)
	# Coming home she turns to the viewer with her last steps.
	elif returning and offset.length()<.45: yaw_goal = 0.
	elif held:
		yaw_goal = angle_difference(0.,yaw_goal+twist*dt*2.2)
		# She would rather face the viewer, as long as that does not twist her arm.
		if absf(yaw_goal)>1.3 and (grip.side<0 or arm_bearing()<1.):
			yaw_goal = move_toward(yaw_goal,signf(yaw_goal)*1.3,dt*.9)
	elif turn_plan.enabled and is_finite(rest_facing): yaw_goal = rest_facing
	elif standing>.25: yaw_goal = 0.
	if held and moved and held_foot<0 and grip.side>=0 and not (walking and turn_plan.enabled and speed>.2): ease_arm()
	if turn_plan.phase!=Turn.Phase.TRAVEL:
		yaw_goal = turn_plan.target_yaw(self)
	elif pivoting:
		# Keep the loaded knee facing the braking stride until weight transfers.
		var course := atan2(intent.x,intent.z)
		var arc := angle_difference(yaw,course)
		if absf(arc)>2.55 and arc*turn_sign<0.: arc += turn_sign*TAU
		var allowance := lerpf(1.42,.21,smoothstep(.55,2.45,track_speed.length()))
		yaw_goal = yaw+clampf(arc,-allowance,allowance)
	# Facing the other way she keeps to the side she began to turn to.
	var round_to := angle_difference(yaw_steady,yaw_goal)
	if turn_plan.phase==Turn.Phase.CUT: turning = turn_plan.sign_turn
	if absf(round_to)>2.5 and round_to*turning<0.: round_to += TAU*signf(turning)
	if absf(round_to)>.05: turning = signf(round_to)
	var response := 11.+turn_plan.strength*turn_plan.urgency*12.
	yaw_steady += clampf(round_to*(1.-exp(-dt*response)),-.5*response*dt,.5*response*dt)
	yaw_goal = wrapf(yaw_steady,-PI,PI)
	# Being shaken or pushed she tightens up at once and lets go slowly.
	var way := (hand-hand_last)/dt if held and moved else Vector3.ZERO
	hand_last = hand
	var jolt := (way-hand_way).length()
	hand_way = hand_way.lerp(way,1.-exp(-dt*10.))
	var alarm := clampf(maxf(smoothstep(.35,1.6,jolt),smoothstep(.6,2.2,pull.length())),0.,1.) if held and moved else 0.
	bracing = lerpf(bracing,alarm,1.-exp(-dt*(14. if alarm>bracing else 1.6)))
	for k in 2:
		var busy: bool = held and grip.side==k and held_foot<0
		tone[k] = move_toward(tone[k],.3 if busy else 1.,dt*(6. if busy else 1.1))

func set_responsive_turns(enabled: bool):
	gestures = RunGestures.new()
	turn_plan = Turn.new()
	turn_plan.enabled = enabled
	turn_plan.previous = pointer

func steer(goal: Vector3, dt: float):
	var speed := track_speed.length() if walking else 0.
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	var strong := goal.length()>.14
	var opposition := strong and speed>.28 and track_speed.normalized().dot(goal.normalized())<-.28
	var across := forward.dot(goal.normalized())
	if not pivoting and strong and (opposition or across<-.42):
		turn_sign = signf(angle_difference(yaw,atan2(goal.x,goal.z)))
		if absf(turn_sign)<.5: turn_sign = 1.
		pivoting = true
		urge = 0.
	if not strong or (across>.83 and not opposition): pivoting = false
	intent = goal
	pivot_share = lerpf(pivot_share,float(pivoting),1.-exp(-dt*10.))
	# A changed destination is known immediately, but momentum only changes
	# under acceleration. Don't accelerate backwards while turning in place.
	if pivoting:
		urge = 0.
		goal = goal.limit_length(.19+.42*smoothstep(.1,.85,across))*smoothstep(-.22,.55,across)
	elif strong:
		goal = goal.limit_length(lerpf(.44,TOP_SPEED,smoothstep(.05,.94,across)))
	var rate := 15. if pivoting or goal.length()<wish.length() else 6.
	wish = wish.lerp(goal,1.-exp(-dt*rate))

# Direction of the leading hand, positive on the side of the arm it holds.
func arm_bearing() -> float:
	var way := flat(hand-(x[SL]+x[SR])*.5)
	if way.length()<1.6*unit: return 0.
	return angle_difference(yaw,atan2(way.x,way.z))*(1. if grip.side==0 else -1.)

func ease_arm():
	var side := 1. if grip.side==0 else -1.
	var way := flat(hand-(x[SL]+x[SR])*.5)
	var span: float = links[8][2]+links[9][2]
	var far := smoothstep(.45,.8,way.length()/span)
	if far<=0.:
		easing = false
		return
	var bearing := angle_difference(yaw,atan2(way.x,way.z))*side
	# Behind the back an arm came around the outside and has to go back the same way.
	var wrist := (x[WL+grip.side]-x[C]).rotated(Vector3.UP,-yaw)
	if bearing<(-1. if wrist.z<0. else -2.9): bearing += TAU
	# Straight to the side is fine. Once it gets uncomfortable she turns properly.
	easing = bearing>(.95 if easing else 1.6)
	var turn := angle_difference(yaw,yaw_goal)*side
	turn = lerpf(turn,clampf(turn,bearing-(.85 if easing else 1.6),bearing+.75),far)
	yaw_goal = yaw+clampf(turn,-1.6,1.6)*side

# ------------------------------------------------------------------ steps

func sole_corners(i: int, pad: float) -> PackedVector2Array:
	var foot := feet[i]
	var result := PackedVector2Array()
	for c in [[-1.,sole[0]-pad*.5],[1.,sole[0]-pad*.5],[1.,sole[1]*.8+pad],[-1.,sole[1]*.8+pad]]:
		var p := Vector3(c[0]*(sole[2]+pad),0.,c[1]).rotated(Vector3.UP,foot.yaw)+foot.place
		result.append(Vector2(p.x,p.z))
	return result

func inside(area: PackedVector2Array, p: Vector3) -> Vector3:
	var q := Vector2(p.x,p.z)
	if Geometry2D.is_point_in_polygon(q,area): return flat(p)
	var best := q
	var near := INF
	for i in area.size():
		var c := Geometry2D.get_closest_point_to_segment(q,area[i],area[(i+1)%area.size()])
		if c.distance_squared_to(q)<near:
			near = c.distance_squared_to(q)
			best = c
	return Vector3(best.x,0.,best.y)

func foot_center(i: int) -> Vector3:
	return flat(feet[i].place)+Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5).rotated(Vector3.UP,feet[i].yaw)

# Center of mass, corrected so that the authored stance is exactly in balance.
func poise() -> Vector3:
	return flat(com)-Vector3(0.,0.,rest_com.z-feet[0].rest.z-(sole[0]+sole[1]*.8)*.5).rotated(Vector3.UP,yaw)

# Weight extrapolated by its own momentum: the point she is about to fall over.
func falling_point() -> Vector3:
	return poise()+flat(com_speed)/omega

func walk(dt: float):
	mass_center()
	var lead := falling_point()
	if held_foot>=0: walking = false
	elif not walking and not halting and (wish.length()>.13 or pivoting): set_off()
	var still := not walking and swinging<0 and shifting<0 and com_speed.length()<.12 and not held
	quiet = quiet+dt if still else 0.
	idle(dt)
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	if walking: stroll(dt)
	elif swinging<0:
		var help := brace()
		soles = sole_corners(0,help)
		soles.append_array(sole_corners(1,help))
		soles = Geometry2D.convex_hull(soles)
		var center := (foot_center(0)+foot_center(1))*.5
		# Let the weight lean into a gentle pull, then answer it.
		var give := flat(pull).limit_length(2.)*.028 if held else Vector3.ZERO
		anchor = Vector3.INF
		reference = center+give+side*(weight*.075+.006*sin(clock*.83)+.004*sin(clock*1.9+1.))+Vector3.BACK.rotated(Vector3.UP,yaw)*.006*sin(clock*.61+2.)
		var ahead := lead+flat(pull)/(omega*omega)*.8+flat(com_speed)*.1
		var outside := ahead.distance_to(inside(soles,ahead))
		var light_touch := held and held_foot<0 and stretch<.4*unit and absf(twist)<.35
		var urgent := outside>(.02 if held and not light_touch else .05)
		var errors := [0.,0.]
		# Feet only care about each other. Where the weight rests is up to balance.
		var gap_now := flat(feet[0].place-feet[1].place)
		var gap_goal := flat(feet[0].rest+feet[0].loose-feet[1].rest-feet[1].loose).rotated(Vector3.UP,yaw_goal)
		for i in 2: errors[i] = gap_now.distance_to(gap_goal)+.16*absf(angle_difference(feet[i].yaw,yaw_goal+feet[i].loose_yaw))+(.01 if feet[i].loose!=Vector3.ZERO else 0.)
		if homing and not walking and offset.length()<.5:
			for i in 2: errors[i] = foot_center(i).distance_to(home_spot(i))+.16*absf(angle_difference(feet[i].yaw,feet[i].loose_yaw))
		var misfit := maxf(errors[0],errors[1])
		restless = restless+dt if misfit>(.1 if held else .055) and not light_touch else 0.
		var lifted := held_foot
		if shifting<0:
			if lifted>=0 and moved: shifting = lifted
			elif urgent:
				# Falling sideways she opens the stance, unless it is open already.
				# Otherwise the foot that is left behind catches up.
				var fall := ahead-center
				var drift := fall.dot(side)
				var open := (feet[0].place-feet[1].place).dot(side)
				if absf(drift)>absf(fall.dot(side.cross(Vector3.UP)))*.8 and open<absf(feet[0].rest.x-feet[1].rest.x)*1.12: shifting = 0 if drift>0. else 1
				else: shifting = 0 if foot_center(0).distance_to(ahead)>foot_center(1).distance_to(ahead) else 1
			elif restless>((.1 if misfit>.2 else .25) if misfit>.08 else .5): shifting = 0 if errors[0]>errors[1] else 1
			# A second step with the same foot cannot unwind the stance:
			# its landing angle is limited by the stationary shoe. Exchange
			# support even if the other shoe is already at its home position.
			if homing and halting and not held and shifting>=0 and shifting==last_swing:
				var other := 1-shifting
				if absf(angle_difference(feet[other].yaw,yaw_goal))>.95:
					shifting = other
			shift_time = 0.
		if shifting>=0:
			shift_time += dt
			var support := 1-shifting
			var base := foot_center(support)
			reference = base.lerp(center,.12)
			var gap := lead.distance_to(inside(sole_corners(support,.035*10.*unit),lead))
			var patience := .1 if urgent else .5
			# A foot taken by the hand leaves the floor only when the other one carries her.
			if lifted>=0:
				# Guide the centre directly over the supporting sole before lift-off.
				reference = base
				patience = .42
			elif not urgent:
				var turn_gap := absf(angle_difference(feet[shifting].yaw,yaw_goal))
				patience = lerpf(.56,.24,smoothstep(.25,.9,turn_gap))
			if gap<(.004 if lifted>=0 else .02) or shift_time>patience: lift_foot(shifting,urgent)
	else: anchor = Vector3.INF
	if swinging>=0 and not walking: swing(dt,lead,side)
	if not anchor.is_finite(): anchor = reference
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	if not walking: gait_share = lerpf(gait_share,0.,1.-exp(-dt*7.))
	stride = lerpf(stride,0. if walking else clampf((feet[0].place-feet[1].place).dot(forward)/.4,-1.,1.)*.4,1.-exp(-dt*8.))
	shape_last = shape.duplicate()
	gestures.update(self,dt)
	read_stride()
	if walking: carry = hips_line()

# ------------------------------------------------------------------ walking

const WALK_SPEED := 1.2
const TOP_SPEED := 4.3

# The recorded person at this moment of the stride, as much of them as there is speed.
func read_stride():
	var share := gait_share*lerpf(.35,1.,onward)
	var lean := Gait.mix(Gait.LEAN,gait)
	var long := leg_length(0)
	step_hips = Quaternion.IDENTITY.slerp(Quaternion(Vector3.RIGHT,lean*.55)*Gait.turn("hips",cycle,gait),share)
	step_chest = Quaternion.IDENTITY.slerp(Quaternion(Vector3.RIGHT,lean)*Gait.turn("chest",cycle,gait),share)
	step_head = Quaternion.IDENTITY.slerp(Quaternion(Vector3.RIGHT,lean*.4)*Gait.turn("head",cycle,gait),share)
	# The gaze goes first. Shoulders counterbalance the loaded leg.
	var launch := turn_plan.drive*(1.-smoothstep(.3,1.3,gait))
	step_hips = Quaternion(Vector3.RIGHT,.18*launch)*step_hips
	step_chest = Quaternion.from_euler(Vector3(.13*turn_plan.load+.49*launch,turn_plan.lead,-.065*turn_plan.support-turn_plan.bank))*step_chest
	step_head = Quaternion(Vector3.UP,turn_plan.lead*1.48)*step_head
	step_chest = Quaternion.from_euler(gestures.chest)*step_chest
	step_head = Quaternion.from_euler(gestures.chest*.42)*step_head
	var tug := turn_plan.torso.rotated(Vector3.UP,-yaw)
	var lean_in := Vector3(tug.z*.32,0.,-tug.x*.32)
	step_chest = Quaternion.from_euler(lean_in)*step_chest
	step_head = Quaternion.from_euler(lean_in*.36)*step_head
	# No two steps of a person are the same: a slow drift keeps the loop from showing.
	step_chest *= Quaternion.from_euler(Vector3(.012*sin(clock*.37),.022*sin(clock*.53+1.),.01*sin(clock*.71+2.))*share)
	step_head *= Quaternion.from_euler(Vector3(.03*sin(clock*.43+.5),.05*sin(clock*.31),.022*sin(clock*.59+1.))*share)
	step_shift = Vector3(Gait.number("hip_x",cycle,gait),Gait.drop(cycle,gait,step_length()),Gait.number("hip_z",cycle,gait))*long*share
	shape.resize(COUNT)
	arm_motion.resize(COUNT)
	shape[P] = step_shift
	shape[C] = step_shift+step_hips.slerp(step_chest,.5)*r[C]
	shape[N] = shape[C]+step_chest*(r[N]-r[C])
	shape[H] = shape[N]+step_head*(r[H]-r[N])
	for k in 2:
		var mirror := Vector3(1. if k==0 else -1.,1.,1.)
		var p := cycle+.5*k
		step_shoulders[k] = Gait.vector("shoulder",p,gait)*mirror*long*share
		if k==turn_plan.pulled_side:
			step_shoulders[k] += turn_plan.shoulder.rotated(Vector3.UP,-yaw)*unit*.46
		var aside := Basis(Vector3.BACK,.03*sin(clock*.47+k*2.1)*mirror.x)*Basis(Vector3.RIGHT,.05*sin(clock*.61+k*1.3))
		for i in 3: step_arms[k][i] = aside*(Gait.vector(["upper","lower","palm"][i],p,gait)*mirror).normalized()
		var previous := arm_share[k]
		arm_share[k] = 0. if custom[k] else share*(1.-holding(k))*smoothstep(.3,1.,tone[k])
		arm_share[k] *= 1.-minf(.9,gestures.arms[k])
		shape[SL+k] = shape[N]+step_chest*(r[SL+k]-r[N])+step_shoulders[k]
		var end := shape[SL+k]
		for i in 3:
			end += step_arms[k][i]*links[8+k*3+i][2]
			var id: int = [EL,WL,TL][i]+k
			shape[id] = end
			# Fade velocity, never the length of the arm. Taking the wrist
			# mid-run must not pull it back towards the shoulder.
			if shape_last.size()==COUNT:
				var base := shape[SL+k]-shape_last[SL+k]
				arm_motion[id] = base+(end-shape_last[id]-base)*(.5*(previous+arm_share[k]))

# 0 for a walk, 1 for a run.
func step_length() -> float: # compared with the recorded one
	return track_speed.length()*2.*step_time()/(leg_length(0)*Gait.natural(gait))

func running() -> float:
	return smoothstep(0.,1.6,gait)

# Share of the stride a foot stays on the floor.
func stand_share() -> float:
	var normal := Gait.value("stand",gait)+.05*(1.-smoothstep(.3,1.1,track_speed.length()))
	# Lengthen contact as speed falls. Extending it to a walking contact
	# at sprint speed would force the hips down onto the recovering knee.
	var contact := lerpf(.46,.235,smoothstep(1.8,4.3,track_speed.length()))
	return lerpf(normal,maxf(normal,contact),turn_plan.strength*turn_plan.momentum)

func set_off():
	walking = true
	closing = false
	paces = 0
	shift_time = 0.
	track = poise()
	track_speed = flat(com_speed)
	track_push = Vector3.ZERO
	gait = 0.
	sink = maxf(0.,rest_pos[pelvis].y-crouch+rise-x[P].y)
	# The foot on the side she turns to opens the way.
	var turn := angle_difference(yaw,atan2(intent.x,intent.z))
	var first := (0 if turn>0. else 1) if absf(turn)>.3 else 1-last_swing
	if swinging>=0: first = swinging
	cycle = fposmod(stand_share()-.04-.5*first,1.)
	for k in 2:
		var foot := feet[k]
		foot.phase = fposmod(cycle+.5*k,1.)
		foot.air = swinging==k
		if foot.air:
			cycle = fposmod(lerpf(stand_share(),1.,progress)-.5*k,1.)
			foot.from = foot.place
			foot.from_yaw = foot.yaw
			foot.landing = foot.place
			foot.landing_yaw = foot.yaw
			foot.started = stand_share()
			foot.redirect = 0.
		foot.slip = Vector3(INF,0.,0.)
	shifting = -1
	carry = hips_line()
	carry_last = carry
	carry_gap = x[P]-carry
	carry_gap_speed = v[P]-track_speed

# The way of the hips is a smooth line. The phase of the stride runs along with it and
# tells every foot when to leave the floor and when to come down.
func stroll(dt: float):
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	if not halting: closing = false
	if closing:
		# The end of the walk: come to rest between the feet.
		var rest := Vector3.ZERO
		for foot in feet:
			var at_yaw: float = foot.landing_yaw if foot.air else foot.yaw
			rest += (flat(foot.landing if foot.air else foot.place)+sole_middle().rotated(Vector3.UP,at_yaw))*.5
		# The foot behind has one more step to make, so she stops over the other one.
		if paces_closed==0 and not feet[0].air and not feet[1].air:
			var stays := 0 if feet[0].phase<feet[1].phase else 1
			rest = flat(feet[stays].place)+sole_middle().rotated(Vector3.UP,feet[stays].yaw)-side*(1. if stays==0 else -1.)*absf(feet[0].rest.x-feet[1].rest.x)*.5
		track_push = track_push.lerp(((rest-track)*24.-track_speed*9.5).limit_length(5.),1.-exp(-dt*16.))
		track_speed += track_push*dt
	else:
		var want := wish if not halting else Vector3.ZERO
		# Speed comes and goes softly, hurried steps grow out of slow ones.
		# The same acceleration envelope for fast travel, with or without a guide.
		var free := maxf(float(alone),smoothstep(1.3,3.4,maxf(want.length(),track_speed.length())))
		var braking := pivoting or halting or want.length()<track_speed.length()-.2
		var limit := lerpf(3.8,8.6,free) if braking else lerpf(2.6,6.,free)
		if not braking: limit += 4.*turn_plan.flick
		if turn_plan.phase==Turn.Phase.PUSH:
			limit += 3.*turn_plan.drive
		var change := ((want-track_speed)*(9. if braking else 5.)).limit_length(limit)
		var cutting := turn_plan.phase==Turn.Phase.CUT
		if cutting:
			change = turn_plan.acceleration(self,want)
			if feet[0].air and feet[1].air: track_push = Vector3.ZERO
		track_push = track_push.lerp(change,1.-exp(-dt*(22. if cutting else (17. if braking else 9.))))
		var next := track_speed+track_push*dt
		if braking and not cutting and next.dot(track_speed)<0.:
			track_push = Vector3.ZERO
			next = Vector3.ZERO
		track_speed = next
	track += track_speed*dt
	var pace := track_speed.length()
	var forward_speed := maxf(0.,track_speed.dot(side.cross(Vector3.UP)))
	onward = lerpf(onward,forward_speed/maxf(.15,pace),1.-exp(-dt*10.))
	var target_gait := Gait.style(forward_speed)
	gait = lerpf(gait,target_gait,1.-exp(-dt*(11. if target_gait<gait else 7.)))
	gait_share = lerpf(gait_share,smoothstep(.1,.9,pace),1.-exp(-dt*7.))
	var stand := stand_share()
	var stride_time := 2.*step_time()
	# After the last step the stride stands still and only fades.
	if not (closing and paces_closed>0 and swinging<0): cycle = fposmod(cycle+dt/stride_time,1.)
	swinging = -1
	for k in 2:
		var foot := feet[k]
		foot.phase = fposmod(cycle+.5*k,1.)
		if not foot.air and foot.phase>=stand and foot.phase<stand+.25 and not (closing and paces_closed>0): leave_floor(k)
		if foot.air: fly(k,dt,stand,stride_time)
		if not foot.air: foot.event = clampf(foot.phase/stand-1.,-1.,0.)
		if foot.air: swinging = k
	progress = clampf((feet[swinging].phase-stand)/(1.-stand),0.,1.) if swinging>=0 else 1.
	if halting and not closing and pace<.55 and swinging<0:
		closing = true
		paces_closed = 0
	if closing and paces_closed>0 and swinging<0 and pace<.12: end_walk()
	sink = lerpf(sink,leg_room(stand,stride_time)*smoothstep(0.,.6,pace),1.-exp(-dt*9.))
	carry_last = carry

func end_walk():
	walking = false
	track_speed = Vector3.ZERO
	track_push = Vector3.ZERO
	swinging = -1
	shifting = -1
	shift_time = 0.
	progress = 1.
	for foot in feet:
		foot.air = false
		foot.tracking = false
		foot.lift = 0.
		foot.peel_speed = 0.
		foot.peel = foot.seen_pitch
		foot.pitch = 0.
	height_drop = maxf(0.,rest_pos[pelvis].y-crouch+rise-x[P].y)
	# From here on she balances on the feet as they stand now.
	soles = sole_corners(0,brace())
	soles.append_array(sole_corners(1,brace()))
	soles = Geometry2D.convex_hull(soles)
	reference = (foot_center(0)+foot_center(1))*.5
	pressure = reference
	anchor = Vector3.INF

func sole_middle() -> Vector3:
	return Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5)

# Pelvis of a body that is in balance above a point of the floor.
func hips_above(p: Vector3) -> Vector3:
	return flat(p)-Vector3(0.,0.,feet[0].rest.z+sole_middle().z).rotated(Vector3.UP,yaw)

# Where the hips want to be right now, with everything a step does to them.
func hips_line() -> Vector3:
	var place := hips_above(track)+flat(step_shift).rotated(Vector3.UP,yaw)
	place += flat(pull).limit_length(2.)*.016
	place += Vector3.RIGHT.rotated(Vector3.UP,yaw)*turn_plan.support*unit*.34
	place.y = rest_pos[pelvis].y-crouch+rise-sink+step_shift.y-turn_plan.load*unit
	return place

# Height the hips have to give away on top, so that both ends of a step stay within reach.
func leg_room(stand: float, stride_time: float) -> float:
	var pace := track_speed.length()
	var long: float = rest_pos[legs[0].x].y-rest_pos[legs[0].z].y
	var reach := leg_length(0)*.994
	var most := 0.
	var whole := leg_length(0)*gait_share
	for i in 9:
		var p := stand*i/8.
		var moment := gait_moment(p)
		var tilt := Gait.foot_sample("pitch",p/stand-1.,gait)*gait_share
		var ankle := pace*stride_time*(stand*Gait.value("ahead",gait)-p)-Gait.number("hip_z",moment,gait)*whole
		var rolled := ankle_for(Vector3.ZERO,tilt,Quaternion.IDENTITY,p/stand-1.,0.)
		var gap := ankle+rolled.z
		most = maxf(most,long+Gait.drop(moment,gait,step_length())*whole-rolled.y-sqrt(maxf(.01,reach*reach-gap*gap)))
	return most

func leg_length(k: int) -> float:
	return rest_pos[legs[k].x].distance_to(rest_pos[legs[k].y])+rest_pos[legs[k].y].distance_to(rest_pos[legs[k].z])

func leave_floor(k: int):
	var foot := feet[k]
	foot.air = true
	foot.from = foot.place
	foot.from_yaw = foot.yaw
	foot.started = foot.phase
	foot.redirect = maxf(turn_plan.strength,turn_plan.drive)
	foot.landing = Vector3.INF
	last_swing = k
	steps += 1
	paces += 1

func fly(k: int, dt: float, stand: float, stride_time: float):
	var foot := feet[k]
	# A pull may arrive after toe-off. Flatten the remaining swing
	# gradually rather than completing a high heel recovery into the hips.
	var redirect := turn_plan.momentum*turn_plan.strength
	if foot.redirect<redirect:
		foot.redirect = lerpf(foot.redirect,redirect,1.-exp(-dt*10.))
	var other := feet[1-k]
	var sign_side := 1. if k==0 else -1.
	# Landed: the phase has come around.
	var t := clampf((foot.phase-foot.started)/(1.-foot.started),0.,1.) if foot.phase>=foot.started-.02 else 1.
	foot.event = t
	var left := (1.-t)*(1.-foot.started)*stride_time
	var from: float = other.yaw-other.loose_yaw
	var goal_yaw := from+clampf(angle_difference(from,yaw+clampf(angle_difference(yaw,yaw_goal),-.5,.5)),-1.1,1.1)
	if turn_plan.phase==Turn.Phase.CUT:
		# Aim the free toe where the hips will be at touchdown.
		var ahead := yaw_goal+clampf(yaw_speed*left,-.65,.65)
		var arc := angle_difference(from,ahead)
		if absf(arc)>2.5 and arc*turn_sign<0.: arc += turn_sign*TAU
		var step_angle := lerpf(1.15,1.55,turn_plan.urgency)
		goal_yaw = from+clampf(arc,-step_angle,step_angle)
	var begins: bool = not foot.landing.is_finite()
	if begins:
		foot.heading = goal_yaw
		foot.landing_yaw = foot.yaw+clampf(angle_difference(foot.yaw,goal_yaw),-1.3,1.3)
		arriving = homing and not held and (offset+velocity*.4).length()<.34
	foot.heading = lerp_angle(foot.heading,goal_yaw,1.-exp(-dt*12.))
	var across := Vector3.RIGHT.rotated(Vector3.UP,foot.heading)
	var middle := sole_middle()
	var base := flat(other.landing if other.air and other.landing.is_finite() else other.place)+middle.rotated(Vector3.UP,other.yaw)
	var spot: Vector3
	if arriving: spot = base+(home_spot(k)-base).limit_length(6.4*unit)
	elif closing:
		var stance := across
		if turn_plan.enabled and not held and not homing:
			stance = Vector3.RIGHT.rotated(Vector3.UP,lerp_angle(other.yaw,foot.heading,.5))
		spot = base+stance*sign_side*absf(feet[0].rest.x-feet[1].rest.x)
	else:
		# Down in front of where the hips will be, close to the line she walks on.
		var horizon := left+stride_time*stand*Gait.value("ahead",gait)
		var prediction := track_speed*horizon
		if track_push.dot(track_speed)<0.:
			var brake := -track_push.dot(track_speed.normalized())
			var duration := minf(horizon,track_speed.length()/maxf(.01,brake))
			prediction = track_speed.normalized()*(track_speed.length()*duration-.5*brake*duration*duration)
		elif held and not pivoting:
			# Anticipate the hips gathering speed under a sustained pull, but
			# never reach farther than the requested pace warrants.
			var gain := clampf((wish-track_speed).dot(track_speed.normalized()),0.,track_push.length()*horizon)
			prediction += track_speed.normalized()*minf(.75*unit,.5*gain*horizon)
		spot = track+prediction+across*sign_side*gait_width()*.5
		if turn_plan.phase==Turn.Phase.CUT:
			var release := smoothstep(-2.,.3,track_speed.dot(turn_plan.destination))
			spot += turn_plan.entry_direction*unit*turn_plan.momentum*.65*(1.-release)
			spot += (across*sign_side*.55*unit+wish*minf(.16,horizon))*release
		if not other.air:
			var way := spot-base
			var along := across.cross(Vector3.UP)
			var spacing := lerpf(.55,1.95,turn_plan.strength)
			spot = base+across*sign_side*clampf(way.dot(across)*sign_side,spacing*unit,5.2*unit)+along*clampf(way.dot(along),-5.*unit,16.*unit)
	spot -= middle.rotated(Vector3.UP,goal_yaw)
	spot = Vector3(spot.x,foot.rest.y,spot.z)
	if begins: foot.landing = spot
	else:
		var commit := (1.-smoothstep(.5,.95,t))*(1.-exp(-dt*14.))
		foot.landing = foot.landing.lerp(spot,commit)
		foot.landing_yaw = lerp_angle(foot.landing_yaw,goal_yaw,commit)
	# On its way it hurries and slows down like the recorded one. In a turn it takes its time.
	var brisk := 1.-smoothstep(.4,1.2,absf(angle_difference(foot.from_yaw,foot.landing_yaw)))
	var curve := Gait.flight("travel",t,gait)
	# Ease out of the last few recorded samples so contact has zero slide.
	curve = lerpf(curve,1.,smoothstep(.90,1.,t))
	var travel := lerpf(t*t*t*(10.+t*(-15.+6.*t)),curve,brisk)
	foot.place = foot.from.lerp(foot.landing,travel)
	# Her feet come down almost on one line, so each passes around the other.
	foot.place += Vector3.RIGHT.rotated(Vector3.UP,yaw)*sign_side*(.16*unit*sin(PI*t)*sin(PI*t)+Gait.flight("side_way",t,gait)*leg_length(k)*gait_share)
	foot.yaw = lerp_angle(foot.from_yaw,foot.landing_yaw,travel)
	if t>=1.:
		foot.air = false
		foot.place = foot.landing
		foot.yaw = foot.landing_yaw
		if closing: paces_closed += 1

# Feet stand at the width of the authored stance and walk closer together.
func gait_width() -> float:
	return absf(feet[0].rest.x-feet[1].rest.x)*lerpf(1.,.24,smoothstep(.15,.8,track_speed.length())*(1.-smoothstep(.5*unit,1.6*unit,crouch)))


# Hips, knees and arms balance as well as ankles do. This is their share, given as
# extra ground around the sole. It is largest when she only has to stand still.
func brace() -> float:
	return (.5 if held else .85)*unit

# Center of a foot in the middle of the stage.
func home_spot(i: int) -> Vector3:
	return flat(rest_pos[pelvis]+feet[i].rest)+(feet[i].loose+Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5))*Vector3(1.,0.,1.)

func towards(from: Vector3, to: Vector3) -> Vector3:
	return from+(to-from).limit_length(.3)

func step_time() -> float:
	var normal := Gait.mix(Gait.STEP,gait)+.13*(1.-smoothstep(.2,1.1,track_speed.length()))
	var pivot_time := lerpf(.31,lerpf(.39,.205,turn_plan.urgency),turn_plan.strength)
	var pivot := 1.-smoothstep(.35,1.45,track_speed.length())
	pivot = maxf(pivot,.87*turn_plan.strength*(1.-smoothstep(1.4,4.1,track_speed.length())))
	# Keep the first recovery step short. Returning immediately to a
	# walking cadence leaves both shoes behind the accelerating pelvis.
	var recovery := turn_plan.drive*(1.-smoothstep(1.4,3.6,track_speed.length()))
	var stride := lerpf(normal,pivot_time,pivot_share*pivot)
	return lerpf(stride,minf(stride,.29),recovery)

func lift_foot(i: int, urgent: bool):
	swinging = i
	shifting = -1
	restless = 0.
	progress = 0.
	steps += 1
	last_swing = i
	duration = .3 if urgent else .46
	var foot := feet[i]
	foot.from = foot.place
	foot.from_yaw = foot.yaw
	foot.from_pitch = foot.peel
	foot.peel = 0.
	foot.peel_speed = 0.
	foot.pitch = foot.from_pitch
	foot.landing = foot.place
	foot.landing_yaw = foot.yaw
	# Without hurry the hips and arms help the standing foot to keep the balance.
	soles = Geometry2D.convex_hull(sole_corners(1-i,brace()))

func swing(dt: float, lead: Vector3, side: Vector3):
	var foot := feet[swinging]
	var support := 1-swinging
	var sign_side := 1. if swinging==0 else -1.
	var base := foot_center(support)
	var free := held_foot==swinging
	if free:
		# The foot is in the user's hand. She balances on the other one, and her
		# hips and arms add a little to what a single sole can do.
		soles = sole_corners(support,.05*10.*unit)
		reference = base
		var hip := at(legs[swinging].x)
		var span: float = rest_pos[legs[swinging].x].distance_to(rest_pos[legs[swinging].y])+rest_pos[legs[swinging].y].distance_to(rest_pos[legs[swinging].z])
		var goal: Vector3 = hand-grip_frame()*grip.off
		goal = hip+(goal-hip).limit_length(span*.96)
		goal.y = clampf(goal.y,foot.rest.y,hip.y-span*.8)
		var near := (goal-base).dot(side)*sign_side
		if near<1.7*unit: goal += side*sign_side*(1.7*unit-near)
		var current := foot.place+Vector3.UP*foot.lift
		current = current.lerp(goal,1.-exp(-dt*9.))
		foot.place = Vector3(current.x,foot.rest.y,current.z)
		foot.lift = current.y-foot.rest.y
		foot.pitch = lerpf(foot.pitch,clampf(foot.lift*1.4,0.,.6),1.-exp(-dt*8.))
		foot.yaw = lerp_angle(foot.yaw,yaw,1.-exp(-dt*5.))
		foot.from = foot.place
		foot.from_yaw = foot.yaw
		foot.from_pitch = foot.pitch
		progress = 0.
		return
	# Stopping, the whole body works to catch the last bit of speed over one foot.
	if halting: soles = sole_corners(support,brace())
	progress = minf(1.,progress+dt/duration)
	var t := progress
	var left := duration*(1.-t)
	var grow := exp(omega*duration)
	# Where will the weight be at touchdown? Put the foot there, a little short
	# of it to keep moving and beside it to stay upright.
	# A lasting pull shifts the point where her weight is in balance.
	var tug := flat(pull)/(omega*omega)
	var future := base+(lead+tug-base)*exp(omega*left)
	var speed := wish.length()
	var width := absf(foot.rest.x-feet[support].rest.x)
	# Any wider than this and every step would have to be wider than the last.
	var spot := future-wish*duration/(grow-1.)+side*sign_side*width*.5
	# Coming to rest, the foot simply returns to its place beside the other one.
	var turned: float = feet[support].yaw-feet[support].loose_yaw+clampf(angle_difference(feet[support].yaw-feet[support].loose_yaw,yaw_goal),-.95,.95)*.6
	var neat := base+(Vector3.RIGHT*sign_side*width+foot.loose-feet[support].loose).rotated(Vector3.UP,turned)
	if homing and offset.length()<.5: neat = towards(neat,home_spot(swinging))
	# That is enough only if the weight will end up between the two feet. Otherwise
	# the foot goes where the weight goes.
	var between_feet := Geometry3D.get_closest_point_to_segment(future,base,neat)
	var calm := (1.-smoothstep(.12,.45,speed))*(1.-smoothstep(.05,.13,future.distance_to(between_feet)))
	# Finish a turn beside the support foot. Extrapolating the weight
	# transfer as travel makes the last step trigger another correction.
	if not held and halting and not homing and absf(angle_difference(turned,yaw_goal))<.2:
		var stable := 1.-smoothstep(1.6*unit,3.*unit,lead.distance_to(between_feet))
		calm = maxf(calm,stable)
	spot = spot.lerp(neat,calm)
	# One good step does most of a turn.
	var from: float = feet[support].yaw-feet[support].loose_yaw
	var goal_yaw: float = from+clampf(angle_difference(from,yaw_goal),-.95,.95)+foot.loose_yaw
	spot -= Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5).rotated(Vector3.UP,goal_yaw)
	# Legs do not cross and do not stretch further than they can.
	var other := flat(feet[support].place)
	var step_vector := spot-other
	# Only a pose may put one foot behind the other.
	var beside := foot.loose-feet[support].loose
	var nearest := 1.75*unit if absf(beside.z)<1.4*unit else clampf(width+beside.x*sign_side,.9*unit,1.75*unit)
	var lateral := clampf(step_vector.dot(side)*sign_side,nearest,5.8*unit)*sign_side
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	var along := clampf(step_vector.dot(forward),-4.6*unit,6.2*unit)
	spot = other+side*lateral+forward*along
	# The plan may change on the way, but the foot never jumps to a new one.
	var commit := 1. if progress<=dt/duration*1.01 else (1.-smoothstep(.45,.95,t))*(1.-exp(-dt*24.))
	foot.landing = foot.landing.lerp(Vector3(spot.x,foot.rest.y,spot.z),commit)
	foot.landing_yaw = lerp_angle(foot.landing_yaw,goal_yaw,commit)
	var travel := t*t*t*(10.+t*(-15.+6.*t))
	foot.place = foot.from.lerp(foot.landing,travel)
	foot.yaw = lerp_angle(foot.from_yaw,foot.landing_yaw,travel)
	var length := foot.from.distance_to(foot.landing)
	var height := lerpf(.22,.62,smoothstep(.04,.4,length))*unit
	foot.lift = maxf(foot.lift*(1.-travel),height*pow(sin(PI*pow(t,.85)),2.))
	# Toe leaves last, heel arrives first.
	var toe_off := .5*pow(sin(PI*minf(1.,t*1.5)),2.)*(1.-t)*clampf(1.-foot.from_pitch/.5,0.,1.)
	foot.pitch = foot.from_pitch*(1.-smoothstep(0.,.75,t))+smoothstep(.05,.4,length)*(toe_off-.17*smoothstep(.45,.95,t))
	reference = base
	if t>=1.:
		# The heel arrives first, the rest of the sole follows.
		foot.lift = 0.
		foot.peel = minf(0.,foot.pitch)
		foot.peel_speed = 0.
		foot.pitch = 0.
		foot.place = foot.landing
		swinging = -1
		shift_time = 0.

# Nobody stands evenly for long.
func idle(dt: float):
	if pose.has("feet") and not walking and not held:
		weight_goal = pose.get("weight",0.)
		for i in 2:
			feet[i].loose = pose.feet[i]*unit
			feet[i].loose_yaw = pose.turn[i]
	elif not living or walking or held:
		weight_goal = 0.
		if walking or held:
			for foot in feet:
				foot.loose = Vector3.ZERO
				foot.loose_yaw = 0.
	elif quiet>next_shift:
		quiet = 0.
		next_shift = rng.randf_range(4.5,9.)
		weight_goal = (-1. if weight_goal>0. else 1.)*rng.randf_range(.6,1.)
		var i := 1 if weight_goal>0. else 0
		var side := 1. if i==0 else -1.
		feet[1-i].loose = Vector3.ZERO
		feet[1-i].loose_yaw = 0.
		feet[i].loose = Vector3(side*rng.randf_range(0.,.3),0.,rng.randf_range(.3,.8))*unit
		feet[i].loose_yaw = side*rng.randf_range(.1,.3)
	weight = lerpf(weight,weight_goal,1.-exp(-dt*2.2))

# ------------------------------------------------------------------ dynamics

# Directions an arm hangs in when nobody holds it.
func arm_goal(k: int, trunk: Basis) -> Array:
	var held_up := holding(k)
	if held_up>=1.: return [trunk*aim[k][0],trunk*aim[k][1]]
	var free := loose_goal(k,trunk)
	gestures.blend(k,trunk,free)
	if held_up<=0.: return free
	return [free[0].slerp(trunk*aim[k][0],held_up),free[1].slerp(trunk*aim[k][1],held_up)]

func loose_goal(k: int, trunk: Basis) -> Array:
	var side := 1. if k==0 else -1.
	if custom[k]: return [trunk*custom_dir[k][0],trunk*custom_dir[k][1]]
	var sway := .3*stride*side*smoothstep(.05,.7,velocity.length())
	var alarm := .35*startle+.9*wobble
	var drift := .025*sin(clock*.67+side*1.7)
	var upper := Vector3(side*(.31+.5*alarm+drift),-.95,-.02-sway-.1*alarm)
	var lower := Vector3(side*(.22+.3*alarm),-.93,.27-sway*1.1+.5*alarm+drift)
	var clearance := float(rig.get_meta("sleeve_clearance",0.))
	upper.x += side*clearance
	lower.x += side*clearance
	# The free elbow opens for balance and sweeps back on push-off.
	upper += Vector3(side*absf(turn_plan.bank)*1.6,0.,-.58*turn_plan.drive)
	lower += Vector3(0.,.36*turn_plan.drive,.42*turn_plan.drive)
	var out := [trunk*upper.normalized(),trunk*lower.normalized()]
	var along: float = arm_share[k]
	if along<=0.: return out
	# On the way they swing like the recorded ones. What pushes the chest moves them too.
	var given := trunk*upright_now.transposed()*Basis(Vector3.UP,yaw)
	for i in 2: out[i] = (out[i] as Vector3).slerp(given*step_arms[k][i],along)
	return out

# A straight pull through the ribs can pin a wrist behind the waist.
# Route the spring around the outside of the shoulder until it clears.
func guide_grip(trunk: Basis, point: Vector3) -> Vector3:
	var k: int = grip.side
	var side := 1. if k==0 else -1.
	var shoulder := x[SL+k]
	var relative := trunk.transposed()*(point-shoulder)
	var goal := trunk.transposed()*(hand-shoulder)
	var span: float = links[8+k*3][2]+links[9+k*3][2]
	var far := smoothstep(.52,1.05,goal.length()/span)
	if far<=0.: return hand
	var behind := 1.-smoothstep(-.32,.08,relative.z/span)
	var inside := 1.-smoothstep(.08,.56,side*relative.x/span)
	var sweep := maxf(behind*inside,1.-smoothstep(-.56,-.03,goal.z/span))
	var caught := smoothstep(.8,3.5,pace_memory)*(1.-turn_plan.strength)
	var guided := goal.limit_length(span*lerpf(1.54,1.09,caught))
	guided.y -= span*.10*caught
	guided.x = side*maxf(guided.x*side,span*lerpf(-.55,1.26,sweep))
	guided.z = maxf(guided.z,span*lerpf(-.25,.42,behind))
	return hand.lerp(shoulder+trunk*guided,far)

func simulate(h: float):
	for i in COUNT: last[i] = x[i]
	mass_center()
	var facing := Basis(Vector3.UP,yaw)
	var trunk := trunk_frame()
	var acc := PackedVector3Array()
	acc.resize(COUNT)
	# Trunk: the back holds itself upright and hands every reaction to the pelvis.
	var held_back := facing*Basis.from_euler(bearing)*Basis(Vector3.RIGHT,crouch/unit*.11)
	var tilted := Basis(Vector3.BACK,-.035*weight)
	var upright := held_back*Basis(step_chest)*tilted
	upright_now = upright
	var firm := 1.+.45*bracing
	muscle(acc,C,P,x[P]+held_back*Basis(step_hips.slerp(step_chest,.5))*tilted*r[C],23.*firm,.95)
	var bend := Basis(trunk.get_rotation_quaternion().slerp(upright.get_rotation_quaternion(),.55))
	muscle(acc,N,C,x[C]+bend*(r[N]-r[C]),34.*firm,.9)
	muscle(acc,H,N,x[N]+bend*Basis(step_chest.inverse()*step_head)*(r[H]-r[N]),23.*firm,.9)
	for k in 2: muscle(acc,SL+k,N,x[N]+bend*(r[SL+k]-r[N])+facing*step_shoulders[k],32.*firm,.9)
	# Arms: loose pendulums with a little will of their own.
	for k in 2:
		var dirs := arm_goal(k,Basis(trunk.get_rotation_quaternion().slerp(upright.get_rotation_quaternion(),.35)))
		var will: float = tone[k]
		var held_up := holding(k)
		var strength := lerpf(14. if custom[k] else (6.6+7.*arm_share[k])*firm,16.,held_up)*will
		strength += 7.*gestures.arms[k]*(1.-held_up)
		if not custom[k]:
			for i in [EL+k,WL+k,TL+k]: acc[i] += Vector3.DOWN*G*lerpf(.55,.4,will)*(1.-held_up)*(1.-arm_share[k])
		if not custom[k] and held_up<=0. and arm_share[k]<.5:
			dirs[0] = lower_arm(x[EL+k]-x[SL+k],dirs[0],trunk,1. if k==0 else -1.)
			dirs[1] = lower_arm(x[WL+k]-x[EL+k],dirs[1],trunk,1. if k==0 else -1.)
		muscle(acc,EL+k,SL+k,x[SL+k]+dirs[0]*links[8+k*3][2],strength,.85)
		muscle(acc,WL+k,EL+k,x[EL+k]+dirs[1]*links[9+k*3][2],strength,.85)
		var forearm := (x[WL+k]-x[EL+k]).normalized()
		# On the way the free hand opens a little to the side, like a small wing.
		var palm := (forearm+Vector3.DOWN*.22+facing.x*(.3 if k==0 else -.3)*smoothstep(.2,.9,velocity.length())).normalized()
		if arm_share[k]>0.: palm = palm.slerp(between(facing*step_arms[k][1],forearm)*(facing*step_arms[k][2]),arm_share[k])
		if held_up>0.: palm = palm.slerp((trunk*(palms[k]*Vector3(1. if k==0 else -1.,1.,1.))).normalized(),held_up)
		muscle(acc,TL+k,WL+k,x[WL+k]+palm*links[10+k*3][2],21.,.9)
	# The user's hand: a spring with limited strength, never a constraint.
	force = Vector3.ZERO
	if held and held_foot<0:
		var arm: bool = grip.side>=0
		var point := grip_point()
		var speed := v[grip.a].lerp(v[grip.b],grip.t)
		var stiff := 9. if arm else 13.
		var damp := .85 if arm else 2.1
		var target := hand
		if walking and arm and turn_plan.enabled:
			target = guide_grip(trunk,point)
			speed -= track_speed
		force = (target-point)*stiff-speed*damp
		force = force.limit_length((2.1 if arm else 2.7)+1.6*turn_plan.flick)
		acc[grip.a] += force*(1.-grip.t)/MASS[grip.a]
		acc[grip.b] += force*grip.t/MASS[grip.b]
		var lever: Vector3 = grip_frame()*grip.off
		if grip.kind==Zone.HEAD: head_spin += lever.cross(force).y*h*160.
		elif not arm:
			var torque := lever.cross(force).y*26.
			acc[SL] -= trunk.z*torque
			acc[SR] += trunk.z*torque
	head_spin += (-head_twist*95.-head_spin*13.)*h
	head_twist = clampf(head_twist+head_spin*h,-1.,1.)
	# Ground: pressure may only act under the soles that stand.
	# She leans against the pull. How fast she follows it is her own decision.
	if not walking:
		var lead := falling_point()+flat(force)/(omega*omega)
		pressure = inside(soles,anchor+(lead-reference)*2.1)
		acc[P] += omega*omega*(poise()-pressure)/MASS[P]*.945
	# Legs carry the pelvis at the height the feet allow.
	var level: float = rest_pos[pelvis].y-crouch+rise-height_drop
	acc[P].y += (level-x[P].y)*420.-v[P].y*34.-force.y*.8/MASS[P]
	# Pelvis and shoulders wind up against each other.
	twist = angle_difference(yaw,atan2(trunk.z.x,trunk.z.z))
	var ankle_yaw := lerp_angle(feet[0].yaw-feet[0].loose_yaw,feet[1].yaw-feet[1].loose_yaw,.5)
	# Hips cannot turn further than the planted feet allow. On the way the feet follow them.
	var turn_left := angle_difference(ankle_yaw,yaw_goal)
	if walking and absf(turn_left)>2.5 and turn_left*turning<0.: turn_left += TAU*signf(turning)
	var far_turn := 1.15 if walking else .65
	var aim := ankle_yaw+clampf(turn_left,-far_turn,far_turn)
	var limit := clampf(angle_difference(yaw,aim),-.9,.9)
	if walking and turn_plan.phase!=Turn.Phase.TRAVEL:
		yaw_speed = turn_plan.rotate(yaw_speed,limit,h)
	elif walking: yaw_speed += (limit*42.-yaw_speed*13.)*h
	else: yaw_speed += (limit*24.+twist*26.-yaw_speed*12.5+clampf(angle_difference(yaw,ankle_yaw),-1.,1.)*9.)*h
	var turn_limit := 3.4+4.5*turn_plan.urgency*turn_plan.strength
	yaw_speed = clampf(yaw_speed,-turn_limit,turn_limit)
	yaw += yaw_speed*h
	var momentum := Vector3.ZERO
	for i in COUNT:
		v[i] = (v[i]+acc[i]*h)*(1.-.35*h)
		x[i] += v[i]*h
		momentum += v[i]*MASS[i]
	var before := Vector3.ZERO
	for i in COUNT: before += x[i]*MASS[i]
	for n in 5:
		for l in links: join(l[0],l[1],l[2],l[3])
		if n%2==0: arm_limits(trunk)
		if n==1 or n==4: collide()
	back_limits()
	# Nobody lifts herself by her own hair: joints and contacts inside the body
	# may change its shape, never the motion of its center of mass.
	var after := Vector3.ZERO
	for i in COUNT: after += x[i]*MASS[i]
	var slip := (after-before)/.945
	for i in COUNT: x[i] -= slip
	for i in COUNT:
		v[i] = ((x[i]-last[i])/h).limit_length(9.)
		momentum -= v[i]*MASS[i]
	for i in COUNT: v[i] += momentum/.945
	if walking: glide(h)

# A spine bends, it does not fold.
# On the way the hips are not pushed around by springs: they are led along their line.
# Whatever hangs on them follows, and nothing that hangs on them can shake them.
func glide(h: float):
	var part := minf(1.,glide_time+h/frame_time)-glide_time
	glide_time += part
	# The recorded motion moves everything directly. The springs only have to answer for
	# what a hand or a bump adds to it, so nothing of it is lost or arrives late.
	var facing := Basis(Vector3.UP,yaw)
	for i in range(C,COUNT):
		var motion := arm_motion[i] if i>=EL else shape[i]-shape_last[i]
		x[i] += facing*motion*part
	var goal := carry_last.lerp(carry,glide_time)
	var e := exp(-9.*h)
	var b := carry_gap_speed+carry_gap*9.
	carry_gap = (carry_gap+b*h)*e
	carry_gap_speed = (carry_gap_speed-b*9.*h)*e
	x[P] = goal+carry_gap
	v[P] = ((x[P]-last[P]-facing*(shape[P]-shape_last[P])*part)/h).limit_length(9.)

func back_limits():
	# Shoulders turn about forty degrees against the hips, then the feet must help.
	var across := flat(x[SL]-x[SR])
	var turned := angle_difference(yaw,atan2(-across.z,across.x))
	var spare := turned-clampf(turned,-.7,.7)
	if spare!=0.:
		var middle := (x[SL]+x[SR])*.5
		for i in [SL,SR]: x[i] = middle+(x[i]-middle).rotated(Vector3.UP,-spare)
		yaw_speed += clampf(spare,-.05,.05)*2.
	for segment in [[P,C,Vector3.UP,.62],[C,N,(x[C]-x[P]).normalized(),.5],[N,H,(x[N]-x[C]).normalized(),.62]]:
		var way := x[segment[1]]-x[segment[0]]
		var rest_way: Vector3 = Basis(Vector3.UP,yaw)*(r[segment[1]]-r[segment[0]])
		var middle: Vector3 = between(Vector3.UP,segment[2])*rest_way
		var angle := middle.angle_to(way)
		if angle<=segment[3]: continue
		var fixed: Vector3 = middle.normalized().slerp(way.normalized(),segment[3]/angle)*way.length()
		var shift := (fixed-way)*.5
		x[segment[1]] += shift
		if segment[1]==N:
			x[SL] += shift
			x[SR] += shift
		if segment[1]!=H: x[H] += shift

# An arm that was let go high up is lowered, it does not drop: the muscles aim only a
# little ahead of where it is, and from above the way down leads past the front.
func lower_arm(now: Vector3, goal: Vector3, trunk: Basis, side: float) -> Vector3:
	now = now.normalized()
	var angle := now.angle_to(goal)
	if angle<.6: return goal
	goal = goal.lerp(trunk*Vector3(side*.45,0.,.9),smoothstep(1.4,2.4,angle)).normalized()
	angle = now.angle_to(goal)
	if angle<.6: return goal
	return now.slerp(goal,.6/angle)

func muscle(acc: PackedVector3Array, i: int, parent: int, goal: Vector3, rate: float, damping: float):
	var a := (goal-x[i])*rate*rate-(v[i]-v[parent])*2.*damping*rate
	acc[i] += a
	acc[parent] -= a*MASS[i]/MASS[parent]

func join(a: int, b: int, length: float, stiffness: float):
	var d := x[b]-x[a]
	var l := d.length()
	if l<.00001: return
	var wa := 1./MASS[a]
	var wb := 1./MASS[b]
	d *= (l-length)/l*stiffness/(wa+wb)
	x[a] += d*wa
	x[b] -= d*wb

# Where an elbow likes to be. Behind a hanging or reaching arm, but in front and
# below when the hand comes up to the face.
func elbow_way(facing: Basis, side: float, axis: Vector3, reach: float) -> Vector3:
	var folded := smoothstep(-.25,.45,axis.y)*(1.-smoothstep(.62,.92,reach))
	var way := (facing*Vector3(side*.55,-.62,lerpf(-.75,.55,folded))).slide(axis).normalized()
	var k := 0 if side>0. else 1
	if arm_share[k]>0.:
		# A swinging elbow points where the recorded one does.
		var bent: Vector3 = step_arms[k][0]*links[8+k*3][2]
		var there := (Basis(Vector3.UP,yaw)*bent.slide((bent+step_arms[k][1]*links[9+k*3][2]).normalized())).slide(axis)
		if there.length()>.01 and there.normalized().dot(way)>-.99: way = way.slerp(there.normalized(),arm_share[k]).normalized()
	var held_up := holding(k)
	if held_up<=0.: return way
	var asked: Vector3 = (facing*(elbows[k]*Vector3(side,1.,1.))).slide(axis).normalized()
	if asked.is_zero_approx() or asked.dot(way)<-.99: return asked if held_up>.5 else way
	return way.slerp(asked,held_up)

func arm_limits(facing: Basis):
	for k in 2:
		var s := x[SL+k]
		var w := x[WL+k]
		var a: float = links[8+k*3][2]
		var b: float = links[9+k*3][2]
		var span := w-s
		var length := span.length()
		if length<.0001: continue
		var axis := span/length
		var side := 1. if k==0 else -1.
		# The elbow folds at most by 145 degrees and always leaves room to the back or outside.
		var least := sqrt(a*a+b*b-2.*a*b*cos(deg_to_rad(35.)))
		if length<least:
			x[WL+k] += axis*(least-length)*.7
			x[SL+k] -= axis*(least-length)*.1
		var along := clampf((length*length+a*a-b*b)/(2.*length),-a,a)
		var high := sqrt(maxf(0.,a*a-along*along))
		var pole := elbow_way(facing,side,axis,length/(a+b))
		var out := (x[EL+k]-s).slide(axis)
		var ideal := s+axis*along+pole*high
		var wrong := clampf(.5-.5*out.normalized().dot(pole),0.,1.)
		# This guides the elbow without throwing it: moving the memory of its last
		# place as well keeps the correction out of its velocity.
		var guide := ((ideal-x[EL+k])*(.05+.6*wrong)).limit_length(.05*unit)
		x[EL+k] += guide
		last[EL+k] += guide*.9
		# Shoulder range: an upper arm cannot fold far behind the back.
		var upper: Vector3 = facing.transposed()*(x[EL+k]-s)/a
		var back: float = -.62-.3*arm_share[k]-upper.z
		var most := .05*unit
		if back>0.:
			# The joint is at its end: elbow and hand go no further, the body turns instead.
			var stop := facing.z*minf(.12*unit,back*a*.6)
			x[EL+k] += stop
			x[WL+k] += stop*.7
			x[TL+k] += stop*.7
			yaw_speed += side*minf(back,.2)*.12
		# Across the chest there is room, beside the head there is not.
		var inward := -upper.x*side-(.1+.55*maxf(0.,upper.z))
		if inward>0.: x[EL+k] += facing.x*side*minf(most,inward*a*.6)
		# A wrist bends by fifty degrees or so.
		var forearm := (x[WL+k]-x[EL+k]).normalized()
		var palm := x[TL+k]-x[WL+k]
		var bent := forearm.angle_to(palm)
		var most_bent := lerpf(.9,1.25,holding(k))
		if bent>most_bent:
			var straight := forearm.slerp(palm.normalized(),most_bent/bent)*palm.length()
			x[TL+k] += (straight-palm)*.5

func collide():
	walls = solids()
	for k in 2:
		var own := .4*unit
		press_out(SL+k,EL+k,.45,own)
		press_out(EL+k,WL+k,0.,.36*unit)
		press_out(WL+k,TL+k,0.,(.42 if bare else .34)*unit)
	# Arms are solid for each other as well.
	for pair in [[EL,WL],[WL,TL]]:
		for other in [[ER,WR],[WR,TR]]:
			var near := Geometry3D.get_closest_points_between_segments(x[pair[0]],x[pair[1]],x[other[0]],x[other[1]])
			var d := near[0]-near[1]
			var gap := .68*unit-d.length()
			if gap<=0. or d.length()<.0001: continue
			var push := d.normalized()*gap*.25
			for i in pair: x[i] += push
			for i in other: x[i] -= push

func press_out(a: int, b: int, first: float, radius: float):
	for s in walls:
		var root := x[a].lerp(x[b],first)
		var near := Geometry3D.get_closest_points_between_segments(root,x[b],s[0],s[1])
		var d := near[0]-near[1]
		var gap: float = s[2]+radius-d.length()
		if gap<=0. or d.length()<.0001: continue
		var out := d.normalized()*gap
		var t := clampf(x[a].distance_to(near[0])/maxf(.0001,x[a].distance_to(x[b])),0.,1.)
		shove(a,b,t,out)
		# What the arm presses against gives way a little.
		x[s[3]] -= out*lerpf(MASS[a],MASS[b],t)/MASS[s[3]]
	# Fingers reach further than the palm that is simulated.
	var free_swing: float = arm_share[(b-SL)%2] if b>=SL else 0.
	for t in ([.5,1.,1.5] if b>=TL else [.5,1.]):
		var cloth := skirt_push(x[a].lerp(x[b],t),radius)*.6
		# A swinging arm brushes a skirt aside. It passes beside a leg, never through it.
		var beside := cloth.project(Vector3.RIGHT.rotated(Vector3.UP,yaw)) if bare else Vector3.ZERO
		cloth = cloth.lerp(beside,free_swing)
		if cloth==Vector3.ZERO: continue
		x[P] -= cloth*lerpf(MASS[a],MASS[b],t)/MASS[P]
		shove(a,b,t,cloth)

func shove(a: int, b: int, t: float, push: Vector3):
	var scale := 1./((1.-t)*(1.-t)+t*t)
	x[a] += push*(1.-t)*scale
	x[b] += push*t*scale

func settle_state(dt: float):
	mass_center()
	velocity = velocity.lerp(flat(com_speed),1.-exp(-dt*12.))
	if velocity.length()<.004: velocity = Vector3.ZERO
	offset = flat(x[P]-rest_pos[pelvis])
	var lead := falling_point()
	wobble = lerpf(wobble,0. if walking else smoothstep(.03,.2,lead.distance_to(inside(soles,lead))),1.-exp(-dt*7.))
	if walking: return
	# Hips and arms swing against a fall and use up the speed she did not ask for.
	if held_foot<0 and halting:
		var excess := flat(com_speed)
		for i in COUNT: v[i] -= excess*(1.-exp(-dt*(1.4 if held else 2.8)))
	# Last line of defence: she may stumble, but she does not fall.
	var base := foot_center(0).lerp(foot_center(1),.5) if swinging<0 else foot_center(1-swinging)
	var far := poise()-base
	var most := 4.6*unit
	if far.length()>most*.6:
		# The further out, the less she may still move outwards. No sudden stops.
		var out := far.normalized()
		var fast := com_speed.dot(out)-(most*1.2-far.length())*5.
		if fast>0.:
			for i in COUNT: v[i] -= out*fast*(1.-exp(-dt*14.))

# ------------------------------------------------------------------ skeleton

func orient(i: int, turn: Quaternion):
	var parent := rig.get_bone_parent(i)
	var above := turn_of(parent) if parent>=0 else rig.global_basis.orthonormalized().get_rotation_quaternion()
	var pose: Quaternion = above.inverse()*turn*rest_turn[i]
	if i<angles.size() and not angles[i].is_zero_approx() and not is_arm(i): pose *= Quaternion.from_euler(angles[i]*PI/180.)
	rig.set_bone_pose_rotation(i,pose.normalized())
	modified[i] = true

func is_arm(i: int) -> bool:
	return i==arms[0].x or i==arms[0].y or i==arms[1].x or i==arms[1].y

func between(a: Vector3, b: Vector3) -> Quaternion:
	a = a.normalized()
	b = b.normalized()
	if a.dot(b)<-.9999: return Quaternion(a.cross(Vector3.RIGHT).normalized(),PI)
	return Quaternion(a,b)

func apply():
	var facing := Quaternion(Vector3.UP,yaw)
	model.rotation.y = yaw
	var hips := facing*Quaternion.from_euler(hip_pose)*step_hips*Quaternion(Vector3.BACK,.05*weight)*Quaternion(Vector3.RIGHT,crouch/unit*.05)
	# A stride is even by itself, there is little to smooth. Standing there is more.
	var quick := lerpf(1.,2.4,gait_share)
	orient(pelvis,hips)
	model.position += x[P]-at(pelvis)
	# Spread the bend over the whole back.
	var trunk := trunk_frame().get_rotation_quaternion()
	var lean := between(facing*(r[C]-r[P]),x[C]-x[P])*facing
	for i in spine.size():
		var t := float(i)/spine.size()
		settle(spine[i],hips.slerp(lean,.8).slerp(trunk,t*.75),40.*quick)
	settle(chest,trunk,40.*quick)
	# Neck and head carry only what the touch did to them. Attention is added later.
	var above := trunk*step_chest.inverse()*step_head
	var nod := between(above*(r[H]-r[N]),x[H]-x[N])
	var turn := Quaternion(Vector3.UP,head_twist)*facing*Quaternion.from_euler(nod_pose)*facing.inverse()
	# Keep the gaze above the next footfall. The torso can bank much more
	# than the head, even on rigs without a facial animation modifier.
	var gaze := facing*Quaternion.from_euler(Vector3(.07,turn_plan.lead,.12*turn_plan.bank))
	var balanced := (turn*nod*above).slerp(gaze,.82*head_balance)
	if neck>=0:
		var neck_goal := Quaternion.IDENTITY.slerp(turn,.4)*Quaternion.IDENTITY.slerp(nod,.55)*trunk.slerp(above,.5)
		settle(neck,neck_goal.slerp(trunk.slerp(balanced,.55),head_balance),34.*quick)
	settle(head,balanced,34.*quick)
	for k in 2: pose_arm(k,trunk)
	pose_legs(hips)
	for a in appends:
		var source: Quaternion = rig.get_bone_rest(a[1]).basis.get_rotation_quaternion().inverse()*rig.get_bone_pose_rotation(a[1])
		if source.w<0.: source = -source
		var angle := source.get_angle()
		if angle<.0001: continue
		rig.set_bone_pose_rotation(a[0],rig.get_bone_rest(a[0]).basis.get_rotation_quaternion()*Quaternion(Vector3(source.x,source.y,source.z).normalized(),angle*a[2]))
		modified[a[0]] = true

# The elbow keeps its direction and turns towards a new one, slowly while the arm is
# straight. Without a memory the forearm would spin whenever the arm stretches out.
func steady_bend(k: int, facing: Basis, axis: Vector3, goal: Vector3, pole: Vector3, clear: float) -> Vector3:
	if bend_way[k]==Vector3.ZERO: bend_way[k] = facing.transposed()*goal
	var now: Vector3 = (facing*bend_way[k]).slide(axis)
	now = goal if now.length()<.05 else now.normalized()
	var angle := now.signed_angle_to(goal,axis)
	# The long way around may lead through the direction an elbow never points to.
	if absf(angle)>2.4 and now.dot(pole)<0.: angle = now.signed_angle_to(pole,axis)
	var rate := lerpf(lerpf(4.,20.,clear),70.,arm_share[k])
	now = now.rotated(axis,clampf(angle*(1.-exp(-frame_time*rate)),-lerpf(7.,20.,arm_share[k])*frame_time,lerpf(7.,20.,arm_share[k])*frame_time))
	bend_way[k] = facing.transposed()*now
	return now

# Draws a joint through a soft spring in her own frame: it follows closely and can
# neither jump nor shake.
func settle(i: int, turn: Quaternion, rate: float):
	var facing := Quaternion(Vector3.UP,yaw)
	var goal := (facing.inverse()*turn).normalized()
	if not eased.has(i): eased[i] = [goal,Vector3.ZERO]
	var state: Array = eased[i]
	var gap: Quaternion = state[0]*goal.inverse()
	if gap.w<0.: gap = -gap
	var angle := gap.get_angle()
	var off := gap.get_axis()*angle if angle>.00001 else Vector3.ZERO
	var b: Vector3 = state[1]+off*rate
	var e := exp(-rate*frame_time)
	off = (off+b*frame_time)*e
	state[1] = (state[1]-b*rate*frame_time)*e
	angle = off.length()
	state[0] = ((Quaternion(off/angle,angle) if angle>.00001 else Quaternion.IDENTITY)*goal).normalized()
	orient(i,(facing*state[0]).normalized())

func pose_arm(k: int, trunk: Quaternion):
	var mine: bool = held and grip.side==k and held_foot<0
	arm_rate[k] = lerpf(arm_rate[k],42. if mine else 30.,1.-exp(-frame_time*6.))
	var rate: float = lerpf(arm_rate[k],96.,arm_share[k])
	var arm := arms[k]
	var side := 1. if k==0 else -1.
	var collar: int = clavicles[k]
	if collar>=0:
		var root: Vector3 = rest_pos[collar]-rest_pos[pelvis]
		var joint := at(collar)
		var lift := between(trunk*(r[SL+k]-root),x[SL+k]-joint)
		# A raised arm takes the shoulder with it.
		var up := smoothstep(-.1,.95,(x[EL+k]-x[SL+k]).normalized().y)*.3
		settle(collar,(trunk*Quaternion(Vector3.UP,-side*shrug[k].y)*Quaternion(Vector3.BACK,side*(up+shrug[k].x))*trunk.inverse())*Quaternion.IDENTITY.slerp(lift,.8)*trunk,rate)
	# The drawn joints follow the simulated wrist exactly.
	var s := at(arm.x)
	var a: float = links[8+k*3][2]
	var b: float = links[9+k*3][2]
	var span := x[WL+k]-s
	var length := clampf(span.length(),absf(a-b)+.002,a+b-.0002)
	var axis := span.normalized()
	var along := (length*length+a*a-b*b)/(2.*length)
	var bend := (x[EL+k]-s).slide(axis)
	var facing := Basis(Vector3.UP,yaw)
	var pole := elbow_way(facing,side,axis,length/(a+b))
	# How much the elbow says about its direction. A straight arm says nothing.
	var clear := clampf(bend.length()/(.9*unit),0.,1.)
	bend = (bend+pole*.12*unit).normalized()
	# The hinge of an elbow has one direction. Whatever happens, it never folds backwards.
	var off := bend.angle_to(pole)
	if off>.8: bend = pole.slerp(bend,(.8+.25*(1.-exp(-(off-.8)*2.)))/off).slide(axis).normalized()
	bend = steady_bend(k,facing,axis,bend,pole,clear)
	var elbow := axis*along+bend*sqrt(maxf(0.,a*a-along*along))
	var upper := elbow.normalized()
	var lower := (axis*length-elbow).normalized()
	# Orient the hinge: forearms fold towards the front of a hanging arm.
	var rest_upper: Vector3 = (r[EL+k]-r[SL+k]).normalized()
	var rest_front := Vector3.BACK.slide(rest_upper).normalized()
	var front := (-bend).slide(upper).normalized()
	var swing_turn := between(trunk*rest_upper,upper)*trunk
	var current := swing_turn*rest_front
	var spin := current.signed_angle_to(front,upper)
	var bone: int = twists[k][0]
	var fold := between(upper,lower)
	if bone>=0:
		# The shoulder takes a quarter of it. Half a turn to the left and to the right are the
		# same place, so there it takes nothing.
		settle(arm.x,Quaternion(upper,spin*.25*(1.-smoothstep(1.4,PI,absf(spin))))*swing_turn,rate)
		settle(bone,Quaternion(upper,spin)*swing_turn,rate)
	else: settle(arm.x,Quaternion(upper,spin)*swing_turn,rate)
	var full := fold*Quaternion(upper,spin)*swing_turn
	# Straight from the rest pose the forearm is not exactly in line with the upper arm.
	full = between(full*(r[WL+k]-r[EL+k]).normalized(),lower)*full
	settle(arm.y,full,rate)
	# The palm turns towards the body when the arm hangs.
	var raised := smoothstep(-.8,.2,lower.y)
	var turned := side*-.35*(1.-raised)
	if hold[k]>0.: turned = lerpf(turned,side*float(grips[k].roll),holding(k))
	roll[k] = lerpf(roll[k],turned,1.-exp(-frame_time*7.5))
	var wrist_turn := Quaternion(lower,roll[k])*full
	if twists[k][1]>=0: settle(twists[k][1],wrist_turn,rate)
	var tip := (x[TL+k]-x[WL+k]).normalized()
	var drop := between(lower,tip)
	settle(arm.z,Quaternion.IDENTITY.slerp(drop,.85)*wrist_turn,rate*.8)

# Slow feet stay down longer. The curves are stretched so that they still leave the floor
# when the foot does.
func gait_moment(p: float) -> float:
	var stand := stand_share()
	var near := sin(PI*.5*p/stand) if p<stand else cos(PI*.5*(p-stand)/(1.-stand))
	return p-(stand-Gait.value("stand",gait))*near*near

# In the air her ankle takes the recorded way. The shoe only has to clear the floor.
func ankle_for(goal: Vector3, pitch: float, heading: Quaternion, event: float, level: float) -> Vector3:
	var ankle := goal_for(goal,pitch,heading)
	var free_way := smoothstep(-.22,.12,event)*(1.-smoothstep(.85,1.,event))*gait_share*onward
	if free_way<=0.: return ankle
	var flown := goal+heading*Vector3(0.,Gait.foot_sample("roll_y",event,gait),Gait.foot_sample("roll_z",event,gait))*leg_length(0)
	var low := flown.y+Vector3(0.,ball.x,ball.y).rotated(Vector3.RIGHT,pitch).y-(level+ball.x)
	return ankle.lerp(flown+Vector3.UP*.5*(sqrt(low*low+.0016)-low),free_way)

# Legs of a walk. Phase and speed say everything, so a knee has no reason to tremble.
func pose_gait(hips: Quaternion):
	var facing := Quaternion(Vector3.UP,yaw)
	for k in 2:
		var leg := legs[k]
		var foot := feet[k]
		var heading := Quaternion(Vector3.UP,foot.yaw)
		# Steps to the side or backwards do not roll over the toes.
		var event := foot.event
		var pitch := Gait.foot_sample("pitch",event,gait)*gait_share*onward
		var lift := maxf(0.,Gait.foot_sample("lift",event,gait)) if foot.air else 0.
		# Keep the toe low as the stride changes from a lateral step into
		# a run. A running heel recovery this early pulls the knee up twice.
		lift *= 1.-.48*foot.redirect
		var goal := foot.place+Vector3.UP*lift*leg_length(k)*lerpf(.6,1.,gait_share)
		if foot.slip.x==INF:
			foot.slip = foot.seen-goal
			foot.slip_speed = foot.seen_speed
			foot.slip_pitch = foot.seen_pitch-pitch
		var fade := exp(-14.*frame_time)
		var pace := foot.slip_speed+foot.slip*14.
		foot.slip = (foot.slip+pace*frame_time)*fade
		foot.slip_speed = (foot.slip_speed-pace*14.*frame_time)*fade
		foot.slip_pitch *= fade
		goal += foot.slip
		pitch += foot.slip_pitch
		foot.seen_speed = (goal-foot.seen)/maxf(.001,frame_time)
		foot.seen = goal
		foot.seen_pitch = pitch
		foot.lift = goal.y-foot.rest.y
		orient(leg.x,hips)
		var hip := at(leg.x)
		var a: float = rest_pos[leg.x].distance_to(rest_pos[leg.y])
		var b: float = rest_pos[leg.y].distance_to(rest_pos[leg.z])
		var target := ankle_for(goal,pitch,heading,event,foot.rest.y)
		# Apply one continuous filter to the shoe after rolling over heel/toe.
		# This also covers a reversal midway through an airborne step.
		if not foot.tracking:
			foot.ankle = target
			foot.ankle_speed = foot.seen_speed
			foot.tracking = true
		var rate := lerpf(65.,92.,running())
		# The body moves almost ten centimetres in one filter interval at
		# sprint speed. Carry the airborne shoe along, never a planted one.
		var transport := smoothstep(-.24,.18,event)*(1.-smoothstep(.70,1.,event))
		var drift_distance := maxf(0.,2./rate-frame_time*.5)
		target += track_speed*transport*drift_distance
		var gap := foot.ankle-target
		var drift := foot.ankle_speed+gap*rate
		var decay := exp(-rate*frame_time)
		foot.ankle = target+(gap+drift*frame_time)*decay
		foot.ankle_speed = (foot.ankle_speed-drift*rate*frame_time)*decay
		var span := foot.ankle-hip
		# Close to its full length a leg gives in softly instead of snapping straight.
		var length := clampf(span.length(),absf(a-b)+.01,(a+b)*foot.reach)
		# During acceleration the trailing leg can reach full extension just
		# as the heel comes up. Start flexing before the IK singularity.
		var recovery := smoothstep(-.06,.16,event)*(1.-smoothstep(.38,.68,event))
		var onset := .982-.024*running()-.058*recovery
		length = lerpf(length,give_in(span.length(),a,b,onset),legs_share)
		var axis := span.normalized()
		var along := (length*length+a*a-b*b)/(2.*length)
		var out := Vector3(knee_turn(k),0.,1.)
		var knee_yaw := yaw+clampf(angle_difference(yaw,foot.yaw),-1.2,1.2)*lerpf(.6,.4,legs_share)
		var pole := (Quaternion(Vector3.UP,knee_yaw)*out).slide(axis).normalized()
		# The knee points where the recorded one did.
		var bent := Gait.knee(event,gait)
		var aside := clampf(bent.x/(Vector2(bent.y,bent.z).length()+.03),-.5,.5)*gait_share*onward*(1.-smoothstep(.4*unit,2.2*unit,crouch))
		pole = (pole+facing*Vector3.RIGHT*(aside if k==0 else -aside)).slide(axis).normalized()
		var knee := axis*along+pole*sqrt(maxf(0.,a*a-along*along))
		var thigh := between(hips*(rest_pos[leg.y]-rest_pos[leg.x]),knee)*hips
		orient(leg.x,thigh)
		var shin := between(thigh*(rest_pos[leg.z]-rest_pos[leg.y]),axis*length-knee)*thigh
		orient(leg.y,shin)
		orient(leg.z,heading*Quaternion(Vector3.RIGHT,pitch))
		# The toes stay flat until the foot leaves, then they follow it.
		var free := smoothstep(-.12,.15,event)*(1.-smoothstep(.86,1.,event))
		foot.toe = lerpf(minf(0.,pitch),pitch*.8,free)
		if toes[k]>=0: orient(toes[k],heading*Quaternion(Vector3.RIGHT,foot.toe))
	fresh_feet = false

func give_in(span: float, a: float, b: float, onset := .982) -> float:
	var soft := (a+b)*onset
	var reserve := (a+b)*(.9975-onset)
	var length := maxf(span,absf(a-b)+.01)
	return length if length<soft else soft+reserve*(1.-exp(-(length-soft)/reserve))

# Knees that bend deeply come together.
func knee_turn(k: int) -> float:
	var deep := smoothstep(.4*unit,2.2*unit,crouch)
	return lerpf(.05-.2*deep-knees_in[k],-.01-.14*deep,legs_share)*(1. if k==0 else -1.)

func pose_legs(hips: Quaternion):
	legs_share = lerpf(legs_share,float(walking),1.-exp(-frame_time*7.))
	if walking:
		pose_gait(hips)
		return
	var facing := Quaternion(Vector3.UP,yaw)
	var needed := 0.
	# How far the pelvis is from the height it would have without any drop.
	var spare: float = rest_pos[pelvis].y-crouch+rise-x[P].y
	for k in 2:
		var leg := legs[k]
		var foot := feet[k]
		orient(leg.x,hips)
		var hip := at(leg.x)
		var a: float = rest_pos[leg.x].distance_to(rest_pos[leg.y])
		var b: float = rest_pos[leg.y].distance_to(rest_pos[leg.z])
		var full := (a+b)*.9955
		var heading := Quaternion(Vector3.UP,foot.yaw)
		var goal := foot.place+Vector3.UP*foot.lift
		var pitch := foot.pitch
		# What is drawn follows the plan through a soft spring. Whatever changes in the
		# middle of a step, the foot goes there and does not jump.
		if fresh_feet: foot.seen = goal
		var gap := foot.seen-goal
		var pace := foot.seen_speed+gap*FOOT_RATE
		var fade := exp(-FOOT_RATE*frame_time)
		foot.seen = goal+(gap+pace*frame_time)*fade
		foot.seen_speed = (foot.seen_speed-pace*FOOT_RATE*frame_time)*fade
		goal = foot.seen
		# The heel peels off when the leg gets too long, the toes stay down.
		var planted: bool = swinging!=k and held_foot!=k
		if planted:
			# Only a leg that trails behind rolls far over its toes.
			var trail := (hip-goal).dot(heading*Vector3.BACK)
			var most := lerpf(.22,1.,smoothstep(-.02,.16,trail))
			var want := 0.
			if hip.distance_to(goal)>full:
				var high := most
				for n in 12:
					var middle := (want+high)*.5
					if hip.distance_to(goal_for(goal,middle,heading))>full: want = middle
					else: high = middle
			# In a walk the heel starts to rise early, long before the leg runs out.
			var early := .9*smoothstep(.1,.4,trail)*smoothstep(.08,.4,velocity.length())
			want = maxf(maxf(want,early),maxf(heel[k],minf(1.,tiptoe*2.)))
			foot.peel_speed += ((want-foot.peel)*900.-foot.peel_speed*56.)*frame_time
			foot.peel_speed = clampf(foot.peel_speed,-7.,7.)
			foot.peel = clampf(foot.peel+foot.peel_speed*frame_time,-.3,1.)
			pitch = foot.peel
		if fresh_feet: foot.seen_pitch = pitch
		foot.seen_pitch = lerpf(foot.seen_pitch,pitch,1.-exp(-frame_time*34.))
		pitch = foot.seen_pitch
		# Pelvis height at which this leg reaches the floor without tiptoeing.
		var care := 1. if planted else (smoothstep(.25,.95,progress) if held_foot!=k else 0.)
		if care>0.:
			var stand := foot.place if planted else foot.landing
			var ankle := goal_for(stand,minf(pitch,.9) if planted else 0.,heading)
			var reach := flat(hip-ankle).length()
			var top := ankle.y+sqrt(maxf(0.,full*full-reach*reach))
			needed = maxf(needed,(hip.y+spare-top)*care)
		goal = goal_for(goal,pitch,heading)
		var span := goal-hip
		# A leg never locks completely, a straight knee would snap back and forth.
		foot.reach = lerpf(foot.reach,.998 if planted else .984,1.-exp(-frame_time*9.))
		var length := clampf(span.length(),absf(a-b)+.01,(a+b)*foot.reach)
		if not planted and held_foot!=k:
			# A stretched leg starts to bend softly, or the knee would snap forward.
			var soft := (a+b)*.955
			if length>soft: length = lerpf(length,soft+(a+b)*.036*(1.-exp(-(length-soft)/((a+b)*.036))),smoothstep(0.,.2,progress)*(1.-smoothstep(.75,1.,progress)))
		length = lerpf(length,give_in(span.length(),a,b),legs_share)
		var axis := span.normalized()
		var along := (length*length+a*a-b*b)/(2.*length)
		var out := Vector3(knee_turn(k),0.,1.)
		var pole := (facing.slerp(heading,lerpf(.6,.4,legs_share))*out).slide(axis).normalized()
		var knee := axis*along+pole*sqrt(maxf(0.,a*a-along*along))
		var thigh := between(hips*(rest_pos[leg.y]-rest_pos[leg.x]),knee)*hips
		orient(leg.x,thigh)
		var shin := between(thigh*(rest_pos[leg.z]-rest_pos[leg.y]),axis*length-knee)*thigh
		orient(leg.y,shin)
		var tilt := heading*Quaternion(Vector3.RIGHT,pitch)
		orient(leg.z,tilt)
		if toes[k]>=0:
			foot.toe = lerpf(foot.toe,minf(0.,pitch) if planted else pitch*.6,1.-exp(-frame_time*16.))
			orient(toes[k],heading*Quaternion(Vector3.RIGHT,foot.toe))
	fresh_feet = false
	# Only what the heels cannot cover lowers the pelvis.
	height_drop = lerpf(height_drop,clampf(needed,0.,1.15*unit),1.-exp(-frame_time*16.))

# Ankle of a foot that rolls over its ball or, landing, over its heel.
func goal_for(goal: Vector3, pitch: float, heading: Quaternion) -> Vector3:
	var pivot := Vector3(0.,ball.x,lerpf(sole[0],ball.y,smoothstep(-.12,.12,pitch)))
	return goal+heading*(pivot-pivot.rotated(Vector3.RIGHT,pitch))
