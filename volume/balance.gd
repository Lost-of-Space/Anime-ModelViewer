extends RefCounted

# Distances are in the viewer's normalized world units (a character is ~2 tall).
var velocity := Vector3.ZERO
var yaw := 0.
var tip := 0.
var swing := 0.
var steps := 0
var duration := .28
var from_yaw := 0.
var foot_yaw := [0.,0.]
var feet: Array[Vector3] = []
var rest: Array[Vector3] = []
var pivot := Vector3(0.,-.16,.162)
const LIMIT := Vector3(1.75,0.,1.25)
var bounds := LIMIT # how far from the middle she may walk
var rig: Skeleton3D
var model: Node3D
var home := Vector3.ZERO
var offset := Vector3.ZERO
var lean := Vector3.ZERO
# Independent damped masses. XZ are lateral deflection, negative Y compresses the legs.
class Spring:
	var value := Vector3.ZERO
	var speed := Vector3.ZERO

	func update(target: Vector3, frequency: float, damping: float, dt: float):
		var remaining := minf(dt,.1)
		while remaining>0.:
			var h := minf(remaining,1./120.)
			speed += ((target-value)*frequency-speed*(2.*damping))*frequency*h
			value += speed*h
			remaining -= h
		if target.is_zero_approx() and value.length_squared()<1.e-8 and speed.length_squared()<.00001:
			value = Vector3.ZERO
			speed = Vector3.ZERO

var hips := Spring.new()
var chest_motion := Spring.new()
var twist := Spring.new()
# Weight carried by one leg, -1 right to 1 left, with the other foot set loosely.
var weight := Spring.new()
var weight_goal := 0.
var quiet := 0.
var next_shift := 3.5
var loose: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var loose_yaw := [0.,0.]
var pelvis := -1
var living := false
var startle := 0.
var tension := 0.
# How far she has understood the pull as an invitation to come along.
var comply := 0.
var standing := 10.
var rng := RandomNumberGenerator.new()
var skirt: Array[Vector2i] = []
var following := false
var acceleration := Vector3.ZERO
var landing := Vector3.ZERO

func reset_response():
	hips = Spring.new()
	chest_motion = Spring.new()
	twist = Spring.new()
	weight = Spring.new()
	weight_goal = 0.
	quiet = 0.
	next_shift = 3.5
	loose = [Vector3.ZERO,Vector3.ZERO]
	loose_yaw = [0.,0.]
	tension = 0.
	comply = 0.
	standing = 10.
	following = false
	acceleration = Vector3.ZERO

var progress := 1.
var from := Vector3.ZERO
var lead := 0
var returning := false
var legs: Array[Vector3i] = []
var spine := -1
var upper := -1
var modified: Array[int] = []

func bind(holder: Node3D, skeleton: Skeleton3D, touch):
	model = holder
	rig = skeleton
	home = model.position
	lean = Vector3.ZERO
	offset = Vector3.ZERO
	progress = 1.
	reset_response()
	returning = false
	modified.clear()
	feet.clear()
	pivot = Vector3(0.,-.16,.162)
	rest.clear()
	velocity = Vector3.ZERO
	yaw = 0.
	tip = 0.
	swing = 0.
	steps = 0
	foot_yaw = [0.,0.]
	legs.clear()
	skirt.clear()
	pelvis = -1
	living = false
	if not rig: return
	pelvis = rig.find_bone("下半身")
	if rig.has_meta("brow_shapes"):
		for row in [2,3,4]:
			for col in range(-3,4):
				var panel := rig.find_bone("裙_%d_%d"%[row,posmod(col,15)])
				if panel>=0: skirt.append(Vector2i(panel,col))
	upper = touch.chest
	spine = rig.find_bone("上半身")
	if spine<0: spine = upper
	for i in 2:
		var jp := "左" if i==0 else "右"
		var suffix := " L" if i==0 else " R"
		var side := "Left" if i==0 else "Right"
		# Vivian has an unweighted control chain and a separately skinned D chain.
		for names in [[jp+"足D",jp+"ひざD",jp+"足首D"],[jp+"足",jp+"ひざ",jp+"足首"],["Стегно"+suffix,"Коліно"+suffix,"Стопа"+suffix],[side+"UpperLeg",side+"LowerLeg",side+"Foot"]]:
			var leg := Vector3i(rig.find_bone(names[0]),rig.find_bone(names[1]),rig.find_bone(names[2]))
			if leg.x>=0 and leg.y>=0 and leg.z>=0 and touch.ancestor(leg.x,leg.y) and touch.ancestor(leg.y,leg.z):
				legs.append(leg)
				rest.append(position(leg.z))
				feet.append(position(leg.z))
				break

func fit_shoe(sole: PackedVector3Array, floor_y: float):
	if legs.size()!=2 or sole.is_empty(): return
	# Find the lowest point of a pitched shoe relative to the ankle.
	var ankle := rest[0]
	var min_y := INF
	for p in sole:
		min_y = minf(min_y,(p-ankle).rotated(Vector3.RIGHT,.42).y)
	pivot.y = floor_y-ankle.y
	pivot.z = clampf((pivot.y*cos(.42)-min_y)/sin(.42),.06,.22)

func recenter():
	returning = true
	following = false

func fence(on: bool):
	bounds = LIMIT if on else Vector3(INF,0.,INF)

func shift(by: Vector3):
	offset += by
	from += by
	landing += by
	for i in feet.size(): feet[i] += by
	model.position += by

# A light touch moves the body before the character decides anything.
func nudge(camera: Camera3D, touch, amount: float):
	var push := -camera.global_basis.z.slide(Vector3.UP).normalized()
	var arm: Vector3 = (touch.contact-position(touch.chest)).slide(Vector3.UP) if touch.chest>=0 else Vector3.ZERO
	chest_motion.speed += push*amount*(.9 if touch.chain.y<0 else .4)
	twist.speed.y += clampf(arm.cross(push).y*5.,-1.,1.)*amount

# Nobody stands evenly for long. Rest on one leg and loosen the other foot.
func rest_weight(dt: float, touch, idle: bool):
	var still: bool = idle and velocity.length()<.05 and tip<.02 and absf(hips.value.y)<.03 and not returning
	quiet = quiet+dt if still and not touch.held else 0.
	if not still:
		weight_goal = 0.
		loose = [Vector3.ZERO,Vector3.ZERO]
		loose_yaw = [0.,0.]
	elif quiet>next_shift:
		quiet = 0.
		next_shift = rng.randf_range(5.,10.)
		weight_goal = (-1. if weight_goal>0. else 1.)*rng.randf_range(.65,1.)
		var free := 1 if weight_goal>0. else 0
		var side := 1. if free==0 else -1.
		loose[1-free] = Vector3.ZERO
		loose_yaw[1-free] = 0.
		loose[free] = Vector3(side*rng.randf_range(.0,.03),0.,rng.randf_range(.02,.06))
		loose_yaw[free] = side*rng.randf_range(.08,.24)
	weight.update(Vector3(weight_goal,0.,0.),3.4,1.,dt)

func position(i: int) -> Vector3:
	return rig.global_transform*rig.get_bone_global_pose(i).origin

func turn_world(i: int, rot: Quaternion):
	var parent := rig.get_bone_parent(i)
	var frame := rig.global_basis
	if parent>=0: frame *= rig.get_bone_global_pose(parent).basis
	var q := frame.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(i,(q.inverse()*rot*q*rig.get_bone_pose_rotation(i)).normalized())
	modified.append(i)

func plant(leg: Vector3i, displacement: Vector3, ankle: Quaternion):
	var hip := position(leg.x)
	var knee := position(leg.y)
	var foot := position(leg.z)
	var a := hip.distance_to(knee)
	var b := knee.distance_to(foot)
	if minf(a,b)<.001: return
	var goal := foot+displacement-hip
	var length := clampf(goal.length(),absf(a-b)+.001,a+b)
	var axis := goal.normalized()
	var along := (length*length+a*a-b*b)/(2.*length)
	var pole := Vector3.BACK.rotated(Vector3.UP,yaw).slide(axis).normalized()
	var bend := axis*along+pole*sqrt(maxf(0.,a*a-along*along))
	var first := Quaternion((knee-hip).normalized(),bend.normalized())
	var second := Quaternion((first*(foot-knee)).normalized(),(axis*length-bend).normalized())
	turn_world(leg.x,first)
	turn_world(leg.y,second)
	turn_world(leg.z,ankle*(second*first).inverse())

func stance(i: int, center: Vector3, angle: float) -> Vector3:
	return center+(rest[i]+loose[i]).rotated(Vector3.UP,angle)

func walk(dt: float, drive: Vector3):
	# A damped center of mass keeps moving across successive footfalls.
	var moving := velocity.length()>.035
	var desired := drive.limit_length(1.08)
	var old_velocity := velocity
	velocity = velocity.move_toward(desired,minf(3.6*dt,velocity.distance_to(desired)*(1.-exp(-dt*9.))))
	acceleration = acceleration.lerp((velocity-old_velocity)/maxf(dt,.0001),1.-exp(-dt*14.))
	if acceleration.length()<.01: acceleration = Vector3.ZERO
	if desired.is_zero_approx() and velocity.length()<.01: velocity = Vector3.ZERO
	offset = (offset+velocity*dt).clamp(-bounds,bounds)
	var speed := velocity.length()
	var amount := smoothstep(.015,.82,speed)
	# Turn into the walk. Afterwards stay put for a moment before facing front.
	var travelling := amount*smoothstep(.06,.3,velocity.length())
	standing = 0. if travelling>.25 else standing+dt
	var heading := yaw
	if travelling>0.: heading = lerpf(yaw,atan2(velocity.x,maxf(velocity.z,-.2*absf(velocity.x))+.24),travelling)
	elif standing>.55: heading = 0.
	var turn_rate := 5. if travelling>0. else 3.6
	yaw = move_toward(yaw,lerpf(yaw,heading,1.-exp(-dt*turn_rate)),dt*(3.4 if travelling>0. else 1.9))
	if heading==0. and absf(yaw)<.004: yaw = 0.
	# Predict the landing point one half-step ahead. Leave the support foot fixed.
	if progress>=1.:
		var error0 := feet[0].distance_to(stance(0,offset,yaw))
		var error1 := feet[1].distance_to(stance(1,offset,yaw))
		if speed>.07 or maxf(error0,error1)>.004 or absf(foot_yaw[0]-yaw-loose_yaw[0])+absf(foot_yaw[1]-yaw-loose_yaw[1])>.07:
			lead = 1-lead
			if not moving and speed>.07: lead = 0 if velocity.x>0. else 1
			elif speed<=.07:
				error0 += .12*absf(foot_yaw[0]-yaw-loose_yaw[0])
				error1 += .12*absf(foot_yaw[1]-yaw-loose_yaw[1])
				lead = 0 if error0>error1 else 1
			from = feet[lead]
			from_yaw = foot_yaw[lead]
			duration = lerpf(.46,.31,amount)
			landing = from
			progress = 0.
			steps += 1
	var lift := 0.
	var roll := 0.
	var wave := 0.
	if progress<1.:
		progress = minf(1.,progress+dt/duration)
		var t := progress
		# Land ahead of the hips, so half of each stride falls behind them.
		var ahead := hips.value.slide(Vector3.UP)*amount
		var prediction := (offset+ahead+velocity*duration*(1.5-t)).clamp(-bounds,bounds)
		var angle := lerpf(yaw,heading,.38)
		var goal := stance(lead,prediction,angle)
		angle += float(loose_yaw[lead])
		# Commit to the landing before contact, even during a sudden reversal.
		landing = goal if t<=.38 else landing.lerp(goal,(1.-smoothstep(.38,.86,t))*minf(1.,dt*38.))
		goal = landing
		var intensity := smoothstep(.003,.21,from.distance_to(goal))
		var travel := smoothstep(0.,1.,t)
		feet[lead] = from.lerp(goal,travel)
		foot_yaw[lead] = lerpf(from_yaw,angle,travel)
		wave = sin(PI*t)*intensity
		lift = .088*maxf(wave*wave,.2*pow(sin(PI*t),2.))*(1.15-.3*t)
		roll = wave*(.31-.47*t)
	var support := -1. if lead==0 else 1.
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	var stride := clampf((feet[0]-feet[1]).dot(forward)/.36,-1.,1.)
	swing = lerpf(swing,stride,1.-exp(-dt*14.))
	var sway := side*support*.034*wave
	# Pivot both shoes about the balls of the feet, keeping toes on the floor.
	var toe_angle := tip*.42
	var rise_shift := pivot-pivot.rotated(Vector3.RIGHT,toe_angle)
	var shift := hips.value+sway+rise_shift.rotated(Vector3.UP,yaw)
	shift += side*.036*weight.value.x
	# A straight supporting leg reads as walking, a lowered pelvis as sneaking.
	shift.y -= .002*amount+.006*absf(stride)+.003*wave+.005*absf(weight.value.x)
	model.rotation.y = yaw
	model.position = home.rotated(Vector3.UP,yaw)+offset+shift
	if progress>=1. and speed==0. and yaw==0. and tip==0. and weight.value.is_zero_approx() and hips.value.is_zero_approx() and feet[0].distance_to(stance(0,offset,0.))<.004 and feet[1].distance_to(stance(1,offset,0.))<.004:
		return
	# The pelvis turns with the stride and rises over the leg that carries it.
	var tilt := Quaternion.IDENTITY
	if pelvis>=0:
		tilt = Quaternion(forward,.05*weight.value.x+.045*support*wave)*Quaternion(Vector3.UP,-.13*stride*amount)
		turn_world(pelvis,tilt)
	# Lower the hips when a planted ankle would be outside the leg's reach.
	var drop := 0.
	for i in 2:
		var leg := legs[i]
		var hip := position(leg.x)
		var knee := position(leg.y)
		var reach := hip.distance_to(knee)+knee.distance_to(position(leg.z))
		var gap := hip-feet[i]-rise_shift.rotated(Vector3.UP,foot_yaw[i])
		if i==lead: gap.y -= lift
		var height := sqrt(maxf(0.,reach*reach-gap.x*gap.x-gap.z*gap.z))
		drop = maxf(drop,gap.y-height)
	model.position.y -= minf(drop,.12)
	for i in 2:
		var target := feet[i]+rise_shift.rotated(Vector3.UP,foot_yaw[i])
		var pitch := toe_angle
		if i==lead:
			target.y += lift
			pitch += roll
		var ankle := Quaternion(Vector3.UP,foot_yaw[i])*Quaternion(Vector3.RIGHT,pitch)*Quaternion(Vector3.UP,-yaw)*tilt.inverse()
		plant(legs[i],target-position(legs[i].z),ankle)

func skirt_clearance():
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	if skirt.is_empty() or legs.size()!=2: return
	var bend := Vector2.ZERO
	for i in 2:
		var leg := legs[i]
		var thigh := (position(leg.y)-position(leg.x)).normalized()
		bend[i] = maxf(0.,atan2(thigh.dot(forward),-thigh.y)-.15)
	for panel in skirt:
		var weight := lerpf(.5,1.,minf(1.,absf(panel.y)))
		var angle := lerpf(bend.y,bend.x,weight if panel.y>=0 else 1.-weight)
		angle *= (1.-smoothstep(1.,3.5,absf(panel.y)))*.35
		if angle>.0001: turn_world(panel.x,Quaternion(side,-angle))

func step(camera: Camera3D, touch, dt: float, origin: Array[Quaternion], angles: Array[Vector3], editing: bool):
	if not is_instance_valid(rig): return
	# Restore the authored pose before composing this frame, including slider edits.
	for i in modified:
		rig.set_bone_pose_rotation(i,origin[i]*Quaternion.from_euler(angles[i]*PI/180.))
	modified.clear()
	if editing:
		progress = 1.
		returning = false
		reset_response()
		lean = Vector3.ZERO
		model.position = home+offset
		model.rotation.y = 0.
		velocity = Vector3.ZERO
		tip = 0.
		yaw = 0.
		swing = 0.
		for i in legs.size():
			feet[i] = rest[i]+offset
			foot_yaw[i] = 0.
		return
	dt = minf(dt,.08)
	rest_weight(dt,touch,living)
	var rise := 0.
	var pull := Vector3.ZERO
	var excess := Vector3.ZERO
	var turn := 0.
	var stretch := 0.
	var compression := 0.
	if touch.held and (touch.moved or touch.pointer.distance_to(touch.press)>1.5):
		returning = false
		var point := camera.project_position(touch.pointer+touch.offset,touch.depth)
		var drag: Vector3 = point-touch.anchor_world-offset+touch.grab_offset
		if touch.chain.y>=0:
			# Blend actual shoulder displacement with its neutral position so the
			# constraint releases gradually as the chest turns towards the hand.
			var neutral: Vector3 = touch.shoulder_world+offset-touch.grab_offset
			var delta := point-neutral.lerp(position(touch.chain.x),.42)
			stretch = delta.length()/maxf(touch.reach,.001)
			var full := delta-delta.limit_length(touch.reach*.98)
			# Once she understands the pull she walks before the arm is taut.
			excess = delta-delta.limit_length(touch.reach*lerpf(.98,.8,comply))
			pull = drag*.12+full
			# Only a mostly vertical pull lifts her heels or bends her knees.
			var slope := delta.y/maxf(delta.length(),.001)
			rise = smoothstep(.005,.12,full.y)*smoothstep(.35,.7,slope)
			compression = smoothstep(.01,.42,-full.y)*smoothstep(.6,.88,-slope)
			if touch.chest>=0:
				turn = (position(touch.chain.x)-position(touch.chest)).cross(drag.slide(Vector3.UP)).y*1.9
		else:
			excess = drag-drag.limit_length(.15)
			pull = drag*.72
			rise = smoothstep(.035,.23,drag.y)
			compression = smoothstep(.035,.5,-drag.y)
			if touch.chain.x==touch.chest: turn = (touch.grip).cross(drag.slide(Vector3.UP)).y*6.
		excess.y = 0.
		pull.y = 0.
	var led := stretch>.84 and Vector2(excess.x,excess.z).length()>.01 and rise<.5
	comply = move_toward(comply,1. if led else 0.,dt/(.26+.5*startle if led else .6))
	tension = lerpf(tension,excess.length(),1.-exp(-dt*8.))
	twist.update(Vector3(0.,clampf(turn,-.34,.34),0.),9.,.85,dt)
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	var speed := smoothstep(.1,.85,velocity.length())
	var load := (excess*.56).limit_length(.105)*(1.-.7*speed)
	load -= forward*.07*compression
	load.y = -.205*compression*(1.-.5*speed)-.022*startle*(1.-rise)
	hips.update(load,11. if touch.held else 18.,.93,dt)
	var aim := (pull*1.1).limit_length(.24-.15*speed)
	aim += forward*.32*compression-acceleration.limit_length(6.)*.012
	chest_motion.update(aim.limit_length(.41),19.,.78,dt)
	lean = chest_motion.value
	if legs.size()==2:
		var drive := Vector3.ZERO
		# Step when projected weight leaves the support area, with hysteresis
		# so subsequent steps do not require another initial tug.
		var burden := hips.value.slide(Vector3.UP)
		if returning:
			drive = -offset*5.
			if offset.length()<.008 and velocity.length()<.07:
				offset = Vector3.ZERO
				velocity = Vector3.ZERO
				returning = false
		else:
			if not touch.held or excess.length()<.038:
				following = false
			elif burden.dot(excess.normalized())>.086 or (velocity.length()>.18 and excess.length()>.12):
				following = true
			if following:
				drive = (excess-excess.limit_length(.028))*3.4*(1.-.45*startle)
		drive = ((offset+drive*.19).clamp(-bounds,bounds)-offset)/.19
		tip = lerpf(tip,rise*(1.-smoothstep(.02,.32,velocity.length())),1.-exp(-dt*12.))
		if tip<.0002: tip = 0.
		walk(dt,drive)
	if spine>=0 and (not lean.is_zero_approx() or absf(swing)>.001 or tip>0. or not weight.value.is_zero_approx() or not twist.value.is_zero_approx()):
		var tilt := Vector3(lean.z-.07*tip,lean.x*.3-.15*swing+twist.value.y,-lean.x+.03*swing-.045*weight.value.x)
		if upper>=0 and upper!=spine:
			turn_world(spine,Quaternion.from_euler(tilt*.66))
			turn_world(upper,Quaternion.from_euler(tilt*.34))
		else: turn_world(spine,Quaternion.from_euler(tilt))
	skirt_clearance()
