extends RefCounted

# Arm positions are evaluated in skeleton space, including any twist bones
# between the three joints. Only the two local rotations are temporarily changed.
var rig: Skeleton3D
var arms: Array[Vector3i] = []
var head := -1
var chest := -1
var anchor_world := Vector3.ZERO
var shoulder_world := Vector3.ZERO
var grab_offset := Vector3.ZERO
var held := false
var chain := Vector3i(-1,-1,-1)
var original := {}
var start := {}
var frames := {}
var pointer := Vector2.ZERO
var press := Vector2.ZERO
var offset := Vector2.ZERO
var depth := 0.
var initial_depth := 0.
var reach := 0.
var moved := false
var fraction := 0.
var shoulder := Vector3.ZERO
var upper := Vector3.ZERO
var lower := Vector3.ZERO
var goal := Vector3.ZERO
var speed := Vector3.ZERO
var pole := Vector3.ZERO
const FOLLOW := 20.
var radius := 0.
const Zone = preload("res://volume/presence.gd").Zone
const RETURN_TIME := 1.15
var zone := Zone.NONE
var grabs := 0 # tells a new touch from the previous one
var contact := Vector3.ZERO
var grip := Vector3.ZERO # contact relative to the grabbed joint
# Limbs on their way back to rest. Several can settle at the same time.
var fades: Array[Dictionary] = []

func bind(skeleton: Skeleton3D):
	cancel()
	rig = skeleton
	arms.clear()
	head = -1
	chest = -1
	if not rig: return
	var names := {}
	for i in rig.get_bone_count():
		var n := rig.get_bone_name(i).to_lower()
		for part in ["mixamorig","_"," ",":","-","."]:
			n = n.replace(part,"")
		names[n] = i
	head = names.get("頭",names.get("head",names.get("голова",-1)))
	chest = find_bone(names,["上半身2","上半身２","上半身1","上半身１","上半身","тулуб","upperchest","chest","spine2","spine"])
	for left in [true,false]:
		var jp := "左" if left else "右"
		var side := "left" if left else "right"
		var s := side.left(1)
		var a := find_bone(names,[jp+"腕","плече"+s,side+"upperarm",side+"arm","upperarm"+s,s+"upperarm"])
		var b := find_bone(names,[jp+"ひじ",jp+"肘","лікоть"+s,side+"lowerarm",side+"forearm","forearm"+s,"lowerarm"+s,s+"forearm"])
		var c := find_bone(names,[jp+"手首","кисть"+s,side+"hand",side+"wrist","hand"+s,s+"hand"])
		if a<0 or b<0 or c<0: continue
		if not ancestor(a,b) or not ancestor(b,c): continue
		if pos(a).distance_to(pos(b))>.00001 and pos(b).distance_to(pos(c))>.00001:
			arms.append(Vector3i(a,b,c))

func find_bone(names: Dictionary, keys: Array) -> int:
	for key in keys:
		if names.has(key): return names[key]
	return -1

func ancestor(a: int,b: int) -> bool:
	while b>=0:
		if b==a: return true
		b = rig.get_bone_parent(b)
	return false

func pos(i: int) -> Vector3:
	return rig.get_bone_global_pose(i).origin

func world(p: Vector3) -> Vector3:
	return rig.global_transform*p

func pick(camera: Camera3D, mouse: Vector2) -> Vector3i:
	var result := Vector3i(-1,-1,-1)
	if not is_instance_valid(rig): return result
	var best := 1.
	for arm in arms:
		var a := world(pos(arm.x))
		var b := world(pos(arm.y))
		var c := world(pos(arm.z))
		if camera.is_position_behind(b): continue
		var span := b.distance_to(c)
		var pixels := camera.unproject_position(c+camera.global_basis.x*span).distance_to(camera.unproject_position(c))
		var width := maxf(10.,pixels*.23)
		var start := camera.unproject_position(a.lerp(b,.18))
		var joint := camera.unproject_position(b)
		var end := camera.unproject_position(c+(c-b)*.63)
		var d := minf(mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse,start,joint)),
			mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse,joint,end)))
		if d/width < best:
			best = d/width
			result = arm
	if head>=0 and result.x<0:
		var pivot := world(pos(head))
		if camera.is_position_behind(pivot): return result
		var center := pivot+Vector3.UP*.096
		var size := camera.unproject_position(center+camera.global_basis.x*.125).distance_to(camera.unproject_position(center))
		if camera.unproject_position(center).distance_to(mouse)<size:
			result = Vector3i(head,-1,-1)
	if chest>=0 and result.x<0:
		var torso := world(pos(chest))
		if not camera.is_position_behind(torso):
			var top := world(pos(head)) if head>=0 else torso+Vector3.UP*.32
			var bottom := torso-Vector3.UP*.36
			var a := camera.unproject_position(top.lerp(bottom,.23))
			var b := camera.unproject_position(bottom)
			var pixels := camera.unproject_position(torso+camera.global_basis.x*.15).distance_to(camera.unproject_position(torso))
			if mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse,a,b))<pixels:
				result = Vector3i(chest,-1,-1)
	return result

func grab(camera: Camera3D, mouse: Vector2) -> bool:
	var hit := pick(camera,mouse)
	if hit.x<0: return false
	original.clear()
	for fade in fades:
		if fade.original.has(hit.x):
			original = fade.original
			fades.erase(fade)
			break
	start.clear()
	frames.clear()
	chain = hit
	held = true
	grabs += 1
	moved = false
	pointer = mouse
	press = mouse
	speed = Vector3.ZERO
	for i in [hit.x,hit.y]:
		if hit.x==chest: break
		if i<0: continue
		start[i] = rig.get_bone_pose_rotation(i)
		if not original.has(i): original[i] = start[i]
		var parent := rig.get_bone_parent(i)
		frames[i] = Quaternion.IDENTITY if parent<0 else rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	if hit.y<0:
		anchor_world = world(pos(hit.x))
		shoulder_world = anchor_world
		depth = (anchor_world-camera.global_position).dot(-camera.global_basis.z)
		initial_depth = depth
		offset = camera.unproject_position(anchor_world)-mouse
		reach = .65
		contact = camera.project_position(mouse,depth)
		grip = contact-anchor_world
		zone = Zone.HEAD
		if hit.x==chest:
			var local := (contact-anchor_world).dot(rig.global_basis.x.normalized())
			zone = Zone.SHOULDER if absf(local)>.055 and contact.y>anchor_world.y-.03 else Zone.TORSO
		return true
	shoulder = pos(hit.x)
	shoulder_world = world(shoulder)
	upper = pos(hit.y)-shoulder
	lower = pos(hit.z)-pos(hit.y)
	var elbow := camera.unproject_position(world(pos(hit.y)))
	var forearm := camera.unproject_position(world(pos(hit.z)))-elbow
	fraction = clampf((mouse-elbow).dot(forearm)/maxf(.001,forearm.length_squared()),0.,1.6)
	if fraction<.22: fraction = 0.
	goal = shoulder+upper+lower*fraction
	var anchor := world(goal)
	anchor_world = anchor
	contact = anchor
	zone = Zone.HAND if fraction>.6 else Zone.ARM
	depth = (anchor-camera.global_position).dot(-camera.global_basis.z)
	initial_depth = depth
	offset = camera.unproject_position(anchor)-mouse
	radius = upper.length()+lower.length()*fraction
	reach = world(shoulder).distance_to(world(shoulder+upper.normalized()*radius))
	var outward := Vector3.RIGHT*signf(upper.x)
	pole = Vector3.DOWN*.75+outward*.6+Vector3.FORWARD
	return true

func shift(by: Vector3):
	contact += by
	anchor_world += by
	shoulder_world += by

func move_depth(amount: float):
	var travel := maxf(reach,1.45)
	depth = clampf(depth+amount*maxf(.055,reach*.09),maxf(.1,initial_depth-travel),initial_depth+travel)
	moved = true

func release():
	if not held: return
	held = false
	if is_instance_valid(rig) and not original.is_empty():
		var released := {}
		for i in original: released[i] = rig.get_bone_pose_rotation(i)
		fades.append({"original":original,"released":released,"time":0.})
	original = {}
	chain = Vector3i(-1,-1,-1)

# The resting rotations of a limb that the hand controls or that is settling.
# Liveliness keeps them moving, so the limb returns to a living pose.
func resting(bone: int) -> Dictionary:
	if original.has(bone): return original
	for fade in fades:
		if fade.original.has(bone): return fade.original
	return {}

func settle(dt: float):
	for k in range(fades.size()-1,-1,-1):
		var fade := fades[k]
		fade.time += dt
		# The hand lingers for a moment, then the arm sinks under its own weight.
		var t := clampf((fade.time-.09)/RETURN_TIME,0.,1.)
		for i in fade.original:
			var rate := 5.6 if arms.any(func(arm): return arm.y==i) else 7.
			var weight := (1.+rate*t)*exp(-rate*t)-t*(1.+rate)*exp(-rate)
			rig.set_bone_pose_rotation(i,fade.original[i].slerp(fade.released[i],weight).normalized())
		if t>=1.: fades.remove_at(k)

func cancel():
	if is_instance_valid(rig):
		for fade in fades:
			for i in fade.original: rig.set_bone_pose_rotation(i,fade.original[i])
		for i in original: rig.set_bone_pose_rotation(i,original[i])
	fades.clear()
	original.clear()
	start.clear()
	frames.clear()
	chain = Vector3i(-1,-1,-1)
	held = false

func step(camera: Camera3D, dt: float):
	if not is_instance_valid(rig): return
	settle(dt)
	if chain.x<0 or not held: return
	if chain.y<0: contact = camera.project_position(pointer,depth)
	else: contact = world(pos(chain.y)).lerp(world(pos(chain.z)),clampf(fraction,0.,1.))
	if not moved:
		if pointer.distance_squared_to(press)<2.25: return
		moved = true
	if chain.y<0:
		if chain.x==chest: return
		var drag := (pointer-press)/camera.get_viewport().get_visible_rect().size.y
		var turn := Vector3(clampf(drag.y*2.4,-.4,.45),clampf(drag.x*2.6,-.7,.7),clampf(-drag.x*1.6,-.22,.22))
		var q: Quaternion = start[head]*Quaternion.from_euler(turn)
		rig.set_bone_pose_rotation(head,rig.get_bone_pose_rotation(head).slerp(q,1.-exp(-dt*10.)))
		return
	# Solve in the shoulder frame captured at grab time, compensating for torso motion.
	var dest := rig.to_local(camera.project_position(pointer+offset,depth))
	var parent := rig.get_bone_parent(chain.x)
	var frame := Quaternion.IDENTITY if parent<0 else rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	dest = shoulder+frames[chain.x]*(frame.inverse()*(dest-pos(chain.x)))
	var delta := dest-shoulder
	# Straighten the elbow progressively instead of locking it at full reach.
	var length := delta.length()
	var knee := radius*.86
	if length>knee: length = knee+(radius-knee)*(1.-exp(-(length-knee)/(radius-knee)))
	dest = shoulder+delta.normalized()*length
	# Critically damped hand motion. The arm has weight, so it trails the pointer a little.
	var error := goal-dest
	var b := speed+error*FOLLOW
	var decay := exp(-FOLLOW*dt)
	goal = dest+(error+b*dt)*decay
	speed = (speed-b*FOLLOW*dt)*decay
	solve(goal-shoulder,dt)

func solve(delta: Vector3,dt: float):
	if delta.length_squared()<.00000001: return
	var axis := delta.normalized()
	var a := upper.length()
	var b := lower.length()*fraction
	var elbow := axis*a
	var wrist := elbow
	if b>0.:
		# Law of cosines with a 145 degree flexion limit.
		var minimum := sqrt(maxf(0.,a*a+b*b+2.*a*b*cos(deg_to_rad(145.))))
		var distance := clampf(delta.length(),minimum,a+b)
		var along := (a*a+distance*distance-b*b)/(2.*distance)
		var bend := pole.slide(axis)
		if bend.length_squared()<.00001: bend = Vector3.UP.slide(axis)
		elbow = axis*along+bend.normalized()*sqrt(maxf(0.,a*a-along*along))
		wrist = axis*distance
	var alpha := 1.-exp(-dt*52.)
	var swing := Quaternion(upper.normalized(),elbow.normalized())
	rotate_from_start(chain.x,swing,alpha)
	if b>0.:
		var direction := swing.inverse()*(wrist-elbow).normalized()
		rotate_from_start(chain.y,Quaternion(lower.normalized(),direction.normalized()),alpha)

func rotate_from_start(i: int, swing: Quaternion, alpha: float):
	var frame: Quaternion = frames[i]
	var target: Quaternion = (frame.inverse()*swing*frame*start[i]).normalized()
	rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i).slerp(target,alpha).normalized())
