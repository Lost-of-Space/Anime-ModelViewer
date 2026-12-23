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
const Finder = preload("res://volume/interaction.gd")
const Zone = preload("res://volume/presence.gd").Zone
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
var standing := 10.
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
var track := Vector3.ZERO
var track_speed := Vector3.ZERO
var sway := 0.
var sway_speed := 0.
var leaving := 0.
var outrun := 0.              # the hips are too far ahead of the standing foot
var arriving := false         # this step ends on her own spot in the middle
var tension := 0.
var easing := false           # she is turning to free her arm
var bracing := 0.             # muscles tighten when she is pushed, pulled or shaken
var hand_last := Vector3.ZERO
var hand_way := Vector3.ZERO
var wobble := 0.
var tone := [1.,1.]           # how much an arm works by itself
var custom := [false,false]
var custom_dir := [[Vector3.DOWN,Vector3.DOWN],[Vector3.DOWN,Vector3.DOWN]]
var roll := [0.,0.]
var active := false
var walls := []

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
	for i in 2:
		var jp := "左" if i==0 else "右"
		var suffix := " L" if i==0 else " R"
		var side := "Left" if i==0 else "Right"
		for names in [[jp+"足D",jp+"ひざD",jp+"足首D"],[jp+"足",jp+"ひざ",jp+"足首"],["Стегно"+suffix,"Коліно"+suffix,"Стопа"+suffix],[side+"UpperLeg",side+"LowerLeg",side+"Foot"]]:
			var leg := Vector3i(rig.find_bone(names[0]),rig.find_bone(names[1]),rig.find_bone(names[2]))
			if leg.x>=0 and finder.ancestor(leg.x,leg.y) and finder.ancestor(leg.y,leg.z):
				legs.append(leg)
				break
		toes[i] = rig.find_bone(jp+"足先EX")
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
	returning = true
	homing = true

func begin(origins: Array[Quaternion], offsets: Array[Vector3]):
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

func measure_skirt():
	skirt.clear()
	if rig.find_bone("裙_9_14")<0: return
	skirt.resize(WAYS*LEVELS)
	var chains := []
	for c in 15:
		var chain := []
		for row in 10: chain.append((at(rig.find_bone("裙_%d_%d"%[row,c]))-rest_pos[pelvis])/unit)
		chain.append(chain[9]*2.-chain[8])
		chains.append(chain)
	for c in 15:
		for part in 6:
			for row in 30:
				var t := row/3.
				var i := mini(int(t),9)
				var u := part/6.
				var p: Vector3 = chains[c][i].lerp(chains[c][i+1],t-i).lerp(chains[(c+1)%15][i].lerp(chains[(c+1)%15][i+1],t-i),u)
				# Hands meet the drawn panel, not the bone behind it.
				var thick := lerpf(Cloth.layer(t,c),Cloth.layer(t,(c+1)%15),u)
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
	dt = minf(dt,.05)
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
	decide(dt)
	walk(dt)
	var count := clampi(ceili(dt/STEP-.01),1,14)
	for i in count: simulate(dt/count)
	settle_state(dt)
	apply()
	if held: contact = grip_point()

func decide(dt: float):
	pull = pull.lerp(force if held else Vector3.ZERO,1.-exp(-dt*9.))
	tension = lerpf(tension,flat(pull).length()*.16,1.-exp(-dt*8.))
	# Follow the hand once the pull lasts. She is led, not dragged.
	var goal := Vector3.ZERO
	if held and moved and held_foot<0:
		var lead := Vector3.ZERO
		if grip.side>=0:
			var span: float = links[8][2]+links[9][2]
			lead = flat(hand-x[SL+grip.side])
			# Her arm stretches out towards whoever leads her.
			lead = lead-lead.limit_length(span*lerpf(.94,.83,agreement))
			lead *= 1.-smoothstep(.72,.95,(hand-x[SL+grip.side]).normalized().y)
		else:
			lead = flat(hand-grip_point())
			lead = lead-lead.limit_length(.05)
		var wanted := lead.length()>.012
		agreement = move_toward(agreement,float(wanted),dt/(.3+.45*startle if wanted else .5))
		goal = (lead*3.).limit_length(TOP_SPEED)*smoothstep(.1,.6,agreement)*(1.-.5*startle)
	else: agreement = move_toward(agreement,0.,dt*3.)
	if returning:
		# She slows down early enough to arrive, not to run past it.
		var there := offset+velocity*.42
		goal = -there.normalized()*clampf(there.length()*2.2,.4,.95)
		if there.length()<.09 and offset.length()<.2:
			returning = false
			goal = Vector3.ZERO
	# The room has walls.
	for axis in [0,2]:
		var room: float = ROOM[axis]-absf(offset[axis])
		if goal[axis]*offset[axis]>0.: goal[axis] *= clampf(room/.25,0.,1.)
	wish = wish.lerp(goal,1.-exp(-dt*(5. if goal.length()>wish.length() else 7.)))
	halting = goal==Vector3.ZERO
	if halting and wish.length()<.02: wish = Vector3.ZERO
	# Knees give way to a downward pull and the heels leave the floor for an upward one.
	var down := maxf(0.,-pull.y-(1.1 if walking else .4)) if held_foot<0 else 0.
	var up := maxf(0.,pull.y) if held_foot<0 else 0.
	crouch = lerpf(crouch,minf(2.6*unit,down*1.25*unit)+.22*unit*startle,1.-exp(-dt*7.))
	rise = lerpf(rise,minf(.62*unit,maxf(0.,up-.5)*.4*unit)*(1.-smoothstep(.1,.4,velocity.length())),1.-exp(-dt*8.))
	# Facing
	var speed := wish.length()
	standing = 0. if speed>.2 or walking else standing+dt
	# Once let go she finishes the step the way she was facing.
	# A tug away from the viewer is answered with a step back. If it lasts, she turns
	# around and follows.
	leaving = move_toward(leaving,1. if speed>.2 and wish.z<-.25*speed else 0.,dt*1.8)
	if speed>.2 and not halting and not (returning and offset.length()<.4):
		var course := atan2(wish.x,wish.z+.14*speed)
		var most := lerpf(1.45,2.7,smoothstep(.5,1.,leaving))
		if absf(course)>2.4 and absf(yaw)>.3: course = absf(course)*signf(yaw)
		yaw_goal = clampf(course,-most,most)
	# Coming home she turns to the viewer with her last steps.
	elif returning and offset.length()<.45: yaw_goal = 0.
	elif held: yaw_goal = clampf(yaw_goal+twist*dt*2.2,-1.3,1.3)
	elif standing>.4: yaw_goal = 0.
	if held and moved and held_foot<0 and grip.side>=0: ease_arm()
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

# An arm that is led behind her back or too far across the chest is unpleasant.
# She turns until it is in front of her or at her side again.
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
	elif not walking and not halting and wish.length()>.13: set_off()
	var still := not walking and com_speed.length()<.12 and not held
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
		var urgent := outside>(.02 if held or walking else .05)
		var errors := [0.,0.]
		# Feet only care about each other. Where the weight rests is up to balance.
		var gap_now := flat(feet[0].place-feet[1].place)
		var gap_goal := flat(feet[0].rest+feet[0].loose-feet[1].rest-feet[1].loose).rotated(Vector3.UP,yaw_goal)
		for i in 2: errors[i] = gap_now.distance_to(gap_goal)+.16*absf(angle_difference(feet[i].yaw,yaw_goal+feet[i].loose_yaw))+(.01 if feet[i].loose!=Vector3.ZERO else 0.)
		if homing and not walking and offset.length()<.5:
			for i in 2: errors[i] = foot_center(i).distance_to(home_spot(i))+.16*absf(angle_difference(feet[i].yaw,feet[i].loose_yaw))
		var misfit := maxf(errors[0],errors[1])
		restless = restless+dt if misfit>(.1 if held else .055) and not walking else 0.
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
			shift_time = 0.
		if shifting>=0:
			shift_time += dt
			var support := 1-shifting
			var base := foot_center(support)
			reference = base.lerp(center,.12)
			var gap := lead.distance_to(inside(sole_corners(support,.035*10.*unit),lead))
			var patience := .1 if urgent else .5
			# A foot taken by the hand leaves the floor only when the other one carries her.
			if lifted>=0: patience = 1.6
			elif not urgent: patience = .6
			if gap<(.004 if lifted>=0 else .02) or shift_time>patience: lift_foot(shifting,urgent)
	else: anchor = Vector3.INF
	if swinging>=0 and not walking: swing(dt,lead,side)
	if not anchor.is_finite(): anchor = reference
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	stride = lerpf(stride,clampf((feet[0].place-feet[1].place).dot(forward)/.4,-1.,1.),1.-exp(-dt*14.))

# ------------------------------------------------------------------ walking

const TOP_SPEED := 1.15
const BOTH := .2              # share of a step during which both feet stand

func set_off():
	walking = true
	closing = false
	paces = 0
	shift_time = 0.
	track = poise()
	track_speed = flat(com_speed)
	sway = 0.
	sway_speed = 0.
	if swinging<0:
		# The foot on the side she turns to opens the way.
		var turn := angle_difference(yaw,atan2(wish.x,wish.z))
		shifting = (0 if turn>0. else 1) if absf(turn)>.3 else 1-last_swing

# One step after another. The weight moves on evenly, passes over the standing foot
# in the middle of the step and sinks a little when both feet are down.
func stroll(dt: float):
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	if not halting: closing = false
	if closing:
		# The end of the walk: come to rest between the feet.
		var rest := (foot_center(0)+foot_center(1))*.5
		if swinging>=0: rest = (foot_center(1-swinging)+flat(feet[swinging].landing)+Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5).rotated(Vector3.UP,feet[swinging].landing_yaw))*.5
		track_speed += ((rest-track)*30.-track_speed*10.)*dt
	else:
		var want := wish if not halting else track_speed.limit_length(.5)
		# She walks where she looks. Sideways and backwards there are only small steps
		# until she has turned.
		if not halting and want.length()>.4: want = want.limit_length(maxf(.4,want.length()*lerpf(.4,1.,smoothstep(-.1,.85,side.cross(Vector3.UP).dot(want.normalized())))))
		track_speed = track_speed.move_toward(want,dt*1.9)
	track += track_speed*dt
	# The body may be held back. Her plan waits for it.
	track += (poise()-side*sway-track).limit_length(.2)*(1.-exp(-dt*2.5))
	var support := 1-swinging if swinging>=0 else (1-shifting if shifting>=0 else last_swing)
	# How far the standing foot is ahead of the hips. This, not a clock, leads the steps.
	var pace := track_speed.length()
	var way := track_speed/maxf(pace,.001)
	var under := (foot_center(support)-flat(x[P])).dot(way)/unit if pace>.12 else 0.
	outrun = move_toward(outrun,smoothstep(2.4,4.5,-under) if swinging>=0 and not closing else 0.,dt*9.)
	var goal := clampf((foot_center(support)-track).dot(side)*.42,-.055,.055)
	if closing: goal = 0.
	sway_speed += ((goal-sway)*80.-sway_speed*17.)*dt
	sway += sway_speed*dt
	if swinging<0:
		shift_time += dt
		if closing and shifting<0:
			if track_speed.length()<.12: walking = false
			return
		if shifting<0: shifting = 1-last_swing
		var wait := .06 if paces==0 else BOTH*step_time()
		var trailing := (foot_center(shifting)-flat(x[P])).dot(way)/unit if pace>.12 else 0.
		if shift_time>=wait or trailing<-4.4:
			if halting: closing = true
			lift_foot(shifting,false)
			duration = step_time()*(1.-BOTH) if not closing else .5
			paces += 1
	if swinging>=0:
		# When the hips get ahead of the plan the leg hurries to catch them.
		var plan := (footfall() if paces>1 else pace*.05)-pace*(BOTH*step_time()*float(paces>1)+progress*duration)
		var hurry := 1. if closing or pace<.12 else clampf(1.+.3*(plan/unit-under),1.,1.9)
		stride_foot(dt,hurry)

# How far ahead of the hips a foot comes down, so that they pass over it in the
# middle of its time on the floor.
func footfall() -> float:
	return track_speed.length()*step_time()*.5*(1.+BOTH)*(1. if paces>1 else .8)

func stride_foot(dt: float, hurry := 1.):
	var foot := feet[swinging]
	var support := 1-swinging
	var sign_side := 1. if swinging==0 else -1.
	var base := foot_center(support)
	var begins := progress<=0.
	progress = minf(1.,progress+dt/duration*hurry)
	var t := progress
	var middle := Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5)
	var from: float = feet[support].yaw-feet[support].loose_yaw
	var goal_yaw := from+clampf(angle_difference(from,yaw_goal),-.95,.95)
	var across := Vector3.RIGHT.rotated(Vector3.UP,goal_yaw)
	var spot: Vector3
	# Decided once per step, so the foot never changes its mind in the air.
	if begins: arriving = homing and not held and (offset+velocity*.4).length()<.34
	if arriving: spot = base+(home_spot(swinging)-base).limit_length(6.4*unit)
	elif closing: spot = base+across*sign_side*absf(feet[0].rest.x-feet[1].rest.x)
	else:
		spot = track.lerp(flat(x[P])+across*(track-flat(x[P])).dot(across),.7)
		spot += track_speed*(duration*(1.-t)/hurry)+track_speed.normalized()*footfall()+across*sign_side*gait_width()*.5
		# Legs do not cross and do not stretch further than they can.
		var way := spot-base
		var along := across.cross(Vector3.UP)
		spot = base+across*sign_side*clampf(way.dot(across)*sign_side,1.2*unit,5.2*unit)+along*clampf(way.dot(along),-5.*unit,7.2*unit)
	spot -= middle.rotated(Vector3.UP,goal_yaw)
	var commit := 1. if begins else (1.-smoothstep(.5,.95,t))*(1.-exp(-dt*24.))
	foot.landing = foot.landing.lerp(Vector3(spot.x,foot.rest.y,spot.z),commit)
	foot.landing_yaw = lerp_angle(foot.landing_yaw,goal_yaw,commit)
	var travel := t*t*t*(10.+t*(-15.+6.*t))
	foot.place = foot.from.lerp(foot.landing,travel)
	foot.yaw = lerp_angle(foot.from_yaw,foot.landing_yaw,travel)
	var length := smoothstep(.05,.7,foot.from.distance_to(foot.landing))
	foot.lift = maxf(foot.lift*(1.-travel),lerpf(.25,1.1,length)*unit*pow(sin(PI*pow(t,.68)),2.))
	# The toe leaves last and trails behind, the shin swings through, the heel lands first.
	var trail := maxf(foot.from_pitch,1.05*length*smoothstep(0.,.3,t))
	foot.pitch = lerpf(foot.from_pitch,trail,smoothstep(0.,.3,t))*(1.-smoothstep(.2,.8,t))-.2*length*smoothstep(.55,.95,t)
	if t>=1.:
		foot.lift = 0.
		foot.peel = minf(0.,foot.pitch)
		foot.peel_speed = 0.
		foot.pitch = 0.
		foot.place = foot.landing
		swinging = -1
		shift_time = 0.
		shifting = -1 if closing else support

# Feet stand at the width of the authored stance and walk closer together.
func gait_width() -> float:
	return absf(feet[0].rest.x-feet[1].rest.x)*lerpf(1.,.48,smoothstep(.1,.5,track_speed.length()))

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
	return lerpf(.6,.48,smoothstep(.2,TOP_SPEED,track_speed.length()))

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
	spot = spot.lerp(neat,calm)
	# One good step does most of a turn.
	var from: float = feet[support].yaw-feet[support].loose_yaw
	var goal_yaw: float = from+clampf(angle_difference(from,yaw_goal),-.95,.95)+foot.loose_yaw
	spot -= Vector3(0.,0.,(sole[0]+sole[1]*.8)*.5).rotated(Vector3.UP,goal_yaw)
	# Legs do not cross and do not stretch further than they can.
	var other := flat(feet[support].place)
	var step_vector := spot-other
	var lateral := clampf(step_vector.dot(side)*sign_side,1.75*unit,5.8*unit)*sign_side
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
	if not living or walking or held:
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
	var side := 1. if k==0 else -1.
	if custom[k]: return [trunk*custom_dir[k][0],trunk*custom_dir[k][1]]
	var sway := .32*stride*side*smoothstep(.05,.5,velocity.length())
	var alarm := .35*startle+.9*wobble
	var drift := .025*sin(clock*.67+side*1.7)
	var upper := Vector3(side*(.31+.5*alarm+drift),-.95,-.02-sway-.1*alarm)
	var lower := Vector3(side*(.22+.3*alarm),-.93,.27-sway*1.1+.5*alarm+drift)
	return [trunk*upper.normalized(),trunk*lower.normalized()]

func simulate(h: float):
	for i in COUNT: last[i] = x[i]
	mass_center()
	var facing := Basis(Vector3.UP,yaw)
	var trunk := trunk_frame()
	var acc := PackedVector3Array()
	acc.resize(COUNT)
	# Trunk: the back holds itself upright and hands every reaction to the pelvis.
	var stoop := crouch/unit*.11+.05*smoothstep(.1,.9,velocity.length())
	var upright := facing*Basis(Vector3.RIGHT,stoop)*Basis(Vector3.UP,-.13*stride*smoothstep(.1,.6,velocity.length()))*Basis(Vector3.BACK,-.035*weight)
	var firm := 1.+.45*bracing
	muscle(acc,C,P,x[P]+upright*r[C],23.*firm,.95)
	var bend := Basis(trunk.get_rotation_quaternion().slerp(upright.get_rotation_quaternion(),.55))
	muscle(acc,N,C,x[C]+bend*(r[N]-r[C]),34.*firm,.9)
	muscle(acc,H,N,x[N]+bend*(r[H]-r[N]),23.*firm,.9)
	for k in 2: muscle(acc,SL+k,N,x[N]+bend*(r[SL+k]-r[N]),32.*firm,.9)
	# Arms: loose pendulums with a little will of their own.
	for k in 2:
		var dirs := arm_goal(k,Basis(trunk.get_rotation_quaternion().slerp(upright.get_rotation_quaternion(),.35)))
		var will: float = tone[k]
		var strength := (14. if custom[k] else 6.6*firm)*will
		if not custom[k]:
			for i in [EL+k,WL+k,TL+k]: acc[i] += Vector3.DOWN*G*lerpf(.55,.4,will)
		if not custom[k]:
			dirs[0] = lower_arm(x[EL+k]-x[SL+k],dirs[0],trunk,1. if k==0 else -1.)
			dirs[1] = lower_arm(x[WL+k]-x[EL+k],dirs[1],trunk,1. if k==0 else -1.)
		muscle(acc,EL+k,SL+k,x[SL+k]+dirs[0]*links[8+k*3][2],strength,.85)
		muscle(acc,WL+k,EL+k,x[EL+k]+dirs[1]*links[9+k*3][2],strength,.85)
		var forearm := (x[WL+k]-x[EL+k]).normalized()
		muscle(acc,TL+k,WL+k,x[WL+k]+(forearm+Vector3.DOWN*.22).normalized()*links[10+k*3][2],21.,.9)
	# The user's hand: a spring with limited strength, never a constraint.
	force = Vector3.ZERO
	if held and held_foot<0:
		var arm: bool = grip.side>=0
		var point := grip_point()
		var speed := v[grip.a].lerp(v[grip.b],grip.t)
		var stiff := 9. if arm else 13.
		var damp := .85 if arm else 2.1
		force = (hand-point)*stiff-speed*damp
		force = force.limit_length(2.1 if arm else 2.7)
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
	if walking:
		# On the way her steps are even: the legs push where the track leads.
		var plan := track+facing.x*sway-poise()
		var drive := (plan.limit_length(.15)*110.+(track_speed+facing.x*sway_speed-flat(com_speed))*21.).limit_length(26.)
		# The standing leg holds her back before she would have to fall into the next step.
		var faster := flat(com_speed).dot(track_speed.normalized())-track_speed.length()*.6
		drive -= track_speed.normalized()*outrun*clampf(faster,0.,.8)*16.
		acc[P] += drive*.45*.945/MASS[P]
		for i in COUNT: acc[i] += drive*.55
	else:
		var lead := falling_point()+flat(force)/(omega*omega)
		pressure = inside(soles,anchor+(lead-reference)*2.1)
		acc[P] += omega*omega*(poise()-pressure)/MASS[P]*.945
	# Legs carry the pelvis at the height the feet allow.
	var level: float = rest_pos[pelvis].y-crouch+rise-height_drop
	acc[P].y += (level-x[P].y)*(1400. if walking else 420.)-v[P].y*(70. if walking else 34.)-force.y*.8/MASS[P]
	# Pelvis and shoulders wind up against each other.
	twist = angle_difference(yaw,atan2(trunk.z.x,trunk.z.z))
	var ankle_yaw := lerp_angle(feet[0].yaw-feet[0].loose_yaw,feet[1].yaw-feet[1].loose_yaw,.5)
	# Hips cannot turn further than the planted feet allow.
	var room := 1. if walking else .65
	var aim := ankle_yaw+clampf(angle_difference(ankle_yaw,yaw_goal),-room,room)
	var limit := clampf(angle_difference(yaw,aim),-.9,.9)
	yaw_speed += (limit*(60. if walking else 24.)+twist*(12. if walking else 26.)-yaw_speed*12.5+clampf(angle_difference(yaw,ankle_yaw),-1.,1.)*(2. if walking else 9.))*h
	yaw_speed = clampf(yaw_speed,-3.2,3.2)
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

# A spine bends, it does not fold.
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
	return (facing*Vector3(side*.55,-.62,lerpf(-.75,.55,folded))).slide(axis).normalized()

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
		var back := -.62-upper.z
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
		if bent>.9:
			var straight := forearm.slerp(palm.normalized(),.9/bent)*palm.length()
			x[TL+k] += (straight-palm)*.5

func collide():
	walls = solids()
	for k in 2:
		var own := .4*unit
		press_out(SL+k,EL+k,.45,own)
		press_out(EL+k,WL+k,0.,.36*unit)
		press_out(WL+k,TL+k,0.,.34*unit)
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
	for t in ([.5,1.,1.5] if b>=TL else [.5,1.]):
		var cloth := skirt_push(x[a].lerp(x[b],t),radius)*.6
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
	var speed := smoothstep(.05,.6,velocity.length())
	var support := 0. if swinging<0 else (-1. if swinging==0 else 1.)
	var arc := 0. if swinging<0 else sin(PI*progress)
	model.rotation.y = yaw
	var hips := facing*Quaternion(Vector3.UP,.15*stride*speed)*Quaternion(Vector3.BACK,.05*weight+.07*support*arc*speed)*Quaternion(Vector3.RIGHT,crouch/unit*.05)
	orient(pelvis,hips)
	model.position += x[P]-at(pelvis)
	# Spread the bend over the whole back.
	var trunk := trunk_frame().get_rotation_quaternion()
	var lean := between(facing*(r[C]-r[P]),x[C]-x[P])*facing
	for i in spine.size():
		var t := float(i)/spine.size()
		orient(spine[i],hips.slerp(lean,.8).slerp(trunk,t*.75))
	orient(chest,trunk)
	# Neck and head carry only what the touch did to them. Attention is added later.
	var nod := between(trunk*(r[H]-r[N]),x[H]-x[N])
	var turn := Quaternion(Vector3.UP,head_twist)
	if neck>=0:
		orient(neck,Quaternion.IDENTITY.slerp(turn,.4)*Quaternion.IDENTITY.slerp(nod,.55)*trunk)
	orient(head,turn*nod*trunk)
	for k in 2: pose_arm(k,trunk)
	pose_legs(hips)
	for a in appends:
		var source: Quaternion = rig.get_bone_rest(a[1]).basis.get_rotation_quaternion().inverse()*rig.get_bone_pose_rotation(a[1])
		if source.w<0.: source = -source
		var angle := source.get_angle()
		if angle<.0001: continue
		rig.set_bone_pose_rotation(a[0],rig.get_bone_rest(a[0]).basis.get_rotation_quaternion()*Quaternion(Vector3(source.x,source.y,source.z).normalized(),angle*a[2]))
		modified[a[0]] = true

func pose_arm(k: int, trunk: Quaternion):
	var arm := arms[k]
	var side := 1. if k==0 else -1.
	var collar: int = clavicles[k]
	if collar>=0:
		var root: Vector3 = rest_pos[collar]-rest_pos[pelvis]
		var joint := at(collar)
		var lift := between(trunk*(r[SL+k]-root),x[SL+k]-joint)
		# A raised arm takes the shoulder with it.
		var up := smoothstep(-.1,.95,(x[EL+k]-x[SL+k]).normalized().y)*.3
		orient(collar,(trunk*Quaternion(Vector3.BACK,side*up)*trunk.inverse())*Quaternion.IDENTITY.slerp(lift,.8)*trunk)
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
	bend = (bend+pole*.12*unit).normalized()
	# The hinge of an elbow has one direction. Whatever happens, it never folds backwards.
	var off := bend.angle_to(pole)
	if off>.8: bend = pole.slerp(bend,(.8+.25*(1.-exp(-(off-.8)*2.)))/off).slide(axis).normalized()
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
		orient(arm.x,Quaternion(upper,spin*.25)*swing_turn)
		orient(bone,Quaternion(upper,spin)*swing_turn)
	else: orient(arm.x,Quaternion(upper,spin)*swing_turn)
	var full := fold*Quaternion(upper,spin)*swing_turn
	# Straight from the rest pose the forearm is not exactly in line with the upper arm.
	full = between(full*(r[WL+k]-r[EL+k]).normalized(),lower)*full
	orient(arm.y,full)
	# The palm turns towards the body when the arm hangs.
	var raised := smoothstep(-.8,.2,lower.y)
	roll[k] = lerpf(roll[k],side*-.35*(1.-raised),.12)
	var wrist_turn := Quaternion(lower,roll[k])*full
	if twists[k][1]>=0: orient(twists[k][1],wrist_turn)
	var tip := (x[TL+k]-x[WL+k]).normalized()
	var drop := between(lower,tip)
	orient(arm.z,Quaternion.IDENTITY.slerp(drop,.85)*wrist_turn)

func pose_legs(hips: Quaternion):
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
			var early := .8*smoothstep(.13,.42,trail)*smoothstep(.08,.4,velocity.length())
			want = maxf(want,early)
			foot.peel_speed += ((want-foot.peel)*900.-foot.peel_speed*56.)*frame_time
			foot.peel_speed = clampf(foot.peel_speed,-7.,7.)
			foot.peel = clampf(foot.peel+foot.peel_speed*frame_time,-.3,1.)
			pitch = foot.peel
		# Pelvis height at which this leg reaches the floor without tiptoeing.
		var care := 1. if planted else (smoothstep(.55 if walking else .25,.95,progress) if held_foot!=k else 0.)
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
			var soft := (a+b)*.94
			if length>soft: length = lerpf(length,soft+(a+b)*.05*(1.-exp(-(length-soft)/((a+b)*.05))),smoothstep(0.,.2,progress)*(1.-smoothstep(.75,1.,progress)))
		var axis := span.normalized()
		var along := (length*length+a*a-b*b)/(2.*length)
		var out := Vector3((.05 if k==0 else -.05),0.,1.)
		var pole := (facing.slerp(heading,.6)*out).slide(axis).normalized()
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
	# Only what the heels cannot cover lowers the pelvis.
	height_drop = lerpf(height_drop,clampf(needed,0.,1.15*unit),1.-exp(-frame_time*(30. if walking else 16.)))

# Ankle of a foot that rolls over its ball or, landing, over its heel.
func goal_for(goal: Vector3, pitch: float, heading: Quaternion) -> Vector3:
	var pivot := Vector3(0.,ball.x,ball.y if pitch>0. else sole[0])
	return goal+heading*(pivot-pivot.rotated(Vector3.RIGHT,pitch))
