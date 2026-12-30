extends RefCounted

# A turn has its own trajectory. Measure the gesture in screen heights/s
# before the arm spring or the following camera can mask a change of mind.
enum Phase { TRAVEL, CUT, PUSH }
var phase := Phase.TRAVEL
var previous := Vector2.ZERO
var gesture := 0.
var destination := Vector3.ZERO
var urgency := 0.
var strength := 0.
var lead := 0.
var load := 0.
var load_speed := 0.
var support := 0.
var support_speed := 0.
var drive := 0.
var sign_turn := 1.
var elapsed := 0.
var enabled := true
var raw := Vector3.ZERO
var entry_speed := 0.
var momentum := 0.
var bank := 0.
var brake_leg := -1
var foot_load := 0.
var entry_direction := Vector3.ZERO
var impulse := Vector3.ZERO
var shoulder := Vector3.ZERO
var torso := Vector3.ZERO
var pulled_side := -1
var flick := 0.
var camera_front := Vector3.BACK

func sample(b, camera: Camera3D, dt: float):
	raw = Vector3.ZERO
	impulse *= exp(-dt*10.)
	flick *= exp(-dt*5.)
	shoulder = shoulder.lerp(impulse,1.-exp(-dt*32.))
	torso = torso.lerp(shoulder,1.-exp(-dt*15.))
	if not enabled or not b.held or not b.moved or b.held_foot>=0:
		previous = b.pointer
		gesture = 0.
		return
	var screen := camera.get_viewport().get_visible_rect().size
	var delta: Vector2 = (b.pointer-previous)/maxf(1.,screen.y)
	previous = b.pointer
	var motion := camera.global_basis.x*delta.x-camera.global_basis.y*delta.y
	var facing := Vector3.BACK.rotated(Vector3.UP,b.yaw)
	var speed := maxf(0.,-motion.dot(facing))/dt
	gesture = maxf(gesture*exp(-dt*4.),smoothstep(.55,2.6,speed))
	# Only anticipate a flick that crosses the body. Normal reaching and
	# dragging up to tiptoe still use the hand solver's full reach test.
	var origin: Vector3 = camera.project_ray_origin(b.pointer)
	var ray: Vector3 = camera.project_ray_normal(b.pointer)
	var point: Vector3 = origin+ray*b.depth/maxf(.1,ray.dot(-camera.global_basis.z))
	var reach: Vector3 = b.flat(point-b.x[b.C])
	camera_front = b.flat(camera.global_basis.z).normalized()
	# Only the outward component of mouse travel loads the grip. Use the
	# raw pointer here, not camera motion or the speed-limited wrist.
	var arm: int = b.grip.side
	var span: float = b.links[8][2]+b.links[9][2]
	var line: Vector3 = point-(b.x[b.SL+arm] if arm>=0 else b.grip_point())
	var slack: float = span*.82 if arm>=0 else b.unit*.65
	var tension := smoothstep(slack,slack+span*.95,line.length())
	var outward := maxf(0.,motion.dot(line.normalized())/dt)
	var kick := tension*smoothstep(.28,3.8,outward)
	if kick>impulse.length():
		pulled_side = arm
		impulse = line.normalized()*kick
		flick = maxf(flick,kick)
	if reach.length()>7.*b.unit and b.walking and gesture>.45:
		raw = reach.normalized()

func change(next: Phase):
	phase = next
	elapsed = 0.

func update(b, goal: Vector3, dt: float):
	elapsed += dt
	var speed: float = b.track_speed.length()
	var forward := Vector3.BACK.rotated(Vector3.UP,b.yaw)
	var desired := goal.normalized()
	var valid: bool = enabled and b.held and b.moved and b.held_foot<0
	if valid and raw.dot(forward)<-.48: desired = raw
	elif goal.length()<.16: desired = Vector3.ZERO
	var opposite := desired.dot(forward)<-.30 or (speed>.7 and desired.dot(b.track_speed)<-.32*speed)
	if not valid:
		change(Phase.TRAVEL)
	elif phase==Phase.TRAVEL or phase==Phase.PUSH:
		if opposite and (b.walking or b.stretch>b.unit*.15):
			destination = desired
			urgency = gesture
			# Store incoming momentum before braking. Only the component that
			# must be cancelled contributes to the braking impulse.
			entry_speed = speed
			entry_direction = b.track_speed.normalized()
			var energy := speed*speed*(1.-entry_direction.dot(desired))*.5
			momentum = smoothstep(.85,7.,energy/maxf(.4,b.leg_length(0)))
			brake_leg = -1
			var arc := angle_difference(b.yaw,atan2(desired.x,desired.z))
			sign_turn = signf(arc)
			if absf(arc)>2.72:
				# Open towards the person pulling rather than winding the arm
				# behind the back on alternate left/right reversals.
				var toward := forward.cross(camera_front).y
				if absf(toward)>.55: sign_turn = signf(toward)
				elif b.swinging>=0: sign_turn = 1. if b.swinging==0 else -1.
			change(Phase.CUT)
		elif phase==Phase.PUSH and (elapsed>.24 or desired==Vector3.ZERO):
			change(Phase.TRAVEL)
		elif phase==Phase.PUSH:
			destination = destination.lerp(desired,1.-exp(-dt*16.)).normalized()
	else:
		if desired!=Vector3.ZERO and desired.dot(destination)>.15:
			destination = destination.lerp(desired,1.-exp(-dt*14.)).normalized()
		elif (elapsed>.19 or raw.dot(destination)<-.5) and (desired==Vector3.ZERO or desired.dot(destination)<-.25):
			change(Phase.TRAVEL)
		if phase==Phase.CUT:
			urgency = maxf(urgency,gesture)
			if forward.dot(destination)>.79 and b.track_speed.dot(destination)>.05:
				change(Phase.PUSH)
	var turning := phase==Phase.CUT
	var contact := -1
	for k in 2:
		if b.feet[k].air: continue
		if contact<0 or b.feet[k].phase<b.feet[contact].phase: contact = k
	if contact>=0 and turning:
		brake_leg = contact
	foot_load = lerpf(foot_load,float(contact>=0 and turning),1.-exp(-dt*28.))
	var rate := 1.-exp(-dt*lerpf(8.,17.,urgency))
	strength = lerpf(strength,float(turning),rate)
	var angle := angle_difference(b.yaw,atan2(destination.x,destination.z))
	if absf(angle)>2.5 and angle*sign_turn<0.: angle += sign_turn*TAU
	var anticipation := clampf(angle,-1.,1.)*lerpf(.24,.48,urgency) if turning else 0.
	lead = lerpf(lead,anticipation,rate)
	var crossing := 1.-absf(forward.dot(destination))
	var sink := (.18+.32*urgency+momentum*(.6+.55*urgency))*float(turning)*(.35+.65*foot_load)*(.68+.55*crossing)
	bank = lerpf(bank,sign_turn*(.07+.13*momentum+.06*urgency)*crossing if turning else 0.,rate)
	# Contact switches in a single tick. Give the centre of mass continuous
	# vertical and lateral velocity through the transfer.
	var spring := 16. if turning else 10.
	var slope := load_speed+spring*(load-sink)
	var decay := exp(-spring*dt)
	load = sink+(load-sink+slope*dt)*decay
	load_speed = (load_speed-spring*dt*slope)*decay
	var stance := 0.
	if turning and brake_leg>=0 and b.feet[0].air!=b.feet[1].air:
		stance = (1. if brake_leg==0 else -1.)*foot_load
	slope = support_speed+spring*(support-stance)
	support = stance+(support-stance+slope*dt)*decay
	support_speed = (support_speed-spring*dt*slope)*decay
	var launch := (.45*urgency+.55*momentum)*smoothstep(-.9,.42,forward.dot(destination)) if phase!=Phase.TRAVEL else 0.
	drive = lerpf(drive,launch,rate if launch>drive else 1.-exp(-dt*6.))

func steering(b, goal: Vector3, dt: float) -> bool:
	if phase==Phase.TRAVEL: return false
	b.turn_sign = sign_turn
	b.pivoting = phase==Phase.CUT
	b.pivot_share = strength
	b.intent = destination*maxf(.5,goal.length())
	# Redirect momentum continuously. As the inside leg opens, move through
	# a shallow arc even when the desired and incoming velocities cancel.
	var forward := Vector3.BACK.rotated(Vector3.UP,b.yaw)
	var aligned := forward.dot(destination)
	var opening := smoothstep(-.68,.79,aligned)
	var pace := minf(goal.length(),lerpf(.26,lerpf(1.55,3.85,urgency),opening))
	var curve := forward.slide(destination)*lerpf(.21,.35,urgency)*strength
	b.wish = destination*pace+curve
	if b.pivoting: b.urge = minf(b.urge,.35+.45*momentum)
	return true

func acceleration(b, want: Vector3) -> Vector3:
	# The same ground reaction absorbs the incoming stride and drives
	# the next one. Preserve flight momentum until either shoe lands.
	if b.feet[0].air and b.feet[1].air: return Vector3.ZERO
	var incoming := maxf(0.,-b.track_speed.dot(destination))
	var brake := smoothstep(0.,maxf(.6,.48*entry_speed),incoming)
	var push := lerpf(3.,7.,urgency)+2.*drive
	var force := lerpf(push,lerpf(5.,9.,urgency)+momentum*6.,brake)
	return ((want-b.track_speed)*13.).limit_length(force*(.58+.42*foot_load))

func target_yaw(b) -> float:
	var angle := angle_difference(b.yaw,atan2(destination.x,destination.z))
	if absf(angle)>2.5 and angle*sign_turn<0.: angle += sign_turn*TAU
	var remaining := maxf(0.,-b.track_speed.dot(destination))/maxf(.2,entry_speed)
	var reach := lerpf(1.2,1.85,urgency)*(1.-.79*momentum*smoothstep(.22,1.,remaining))
	return b.yaw+clampf(angle,-reach,reach)

func rotate(speed: float, error: float, dt: float) -> float:
	var frequency := lerpf(8.,15.,urgency)
	var accel := error*frequency*frequency-speed*frequency*1.85
	var limit := lerpf(3.25,7.9,urgency)
	return clampf(speed+accel*dt,-limit,limit)
