extends SkeletonModifier3D

# Reduced angular dynamics in the joint frames of the bundled Vivian PMX.
# The authored skeleton carries the load. Only secondary bones receive offsets.
class Link:
	var bone: int
	var kind: String
	var frame: Basis
	var lo: Vector3
	var hi: Vector3
	var arm: Vector3
	var frequency: float
	var damping: float
	var gain: float
	var previous := Vector3.ZERO
	var speed := Vector3.ZERO
	var angle := Vector3.ZERO
	var spin := Vector3.ZERO
	var torque := Vector3.ZERO
	var shift := Vector3.ZERO
	var shift_speed := Vector3.ZERO
	var compliance := 1.
	# The active links array owns the bodies. Seams must not keep discarded
	# cloth chains alive when Glass 05 replaces them with its cloth solver.
	var neighbours: Array[WeakRef] = []

var links: Array[Link] = []
var fresh := true
# The two long strands hang down her back instead of turning rigidly with the head.
const HANG := .8
const SEGMENTS := 4
var strands: Array[PackedInt32Array] = []
var hang := Vector3.ZERO
var hang_speed := Vector3.ZERO
var head := -1
var chest := -1
var paused := false

func _ready():
	var rig := get_skeleton()
	head = rig.find_bone("頭")
	chest = rig.find_bone("上半身2")
	for key in ["A","B"]:
		var strand := PackedInt32Array()
		for i in SEGMENTS:
			var bone := rig.find_bone("Skn_B_Hair%s_%02d"%[key,i+1])
			if bone>=0: strand.append(bone)
		if strand.size()==SEGMENTS: strands.append(strand)
	var bodies: Array = rig.get_meta("pmx_bodies")
	var lookup := {}
	var seen := {}
	for j in rig.get_meta("pmx_joints"):
		var body: Dictionary = bodies[j.b]
		var i: int = body.bone
		if body.mode==0 or i>=rig.get_bone_count(): continue
		if lookup.has(j.b):
			# Lateral seam constraints share movement between adjacent panels.
			if lookup.has(j.a):
				lookup[j.a].neighbours.append(weakref(lookup[j.b]))
				lookup[j.b].neighbours.append(weakref(lookup[j.a]))
			continue
		var key := rig.get_bone_name(i)
		if seen.has(i) or key.ends_with("錘"): continue
		var l := Link.new()
		var limit := .09
		l.kind = "ribbon"
		l.gain = 1.6
		if key.begins_with("裙_"):
			l.kind = "skirt"
			var row := key.get_slice("_",1).to_int()
			l.gain = .23+.095*row
			limit = .026+.005*row
		elif "袖_" in key:
			l.kind = "sleeve"
			l.gain = 2.1
			limit = .12
		elif "Hair" in key:
			l.kind = "hair"
			l.gain = 1.25 if key.begins_with("Skn_B") else 2.1
			limit = .085
		elif "胸" in key and body.mode==1:
			l.kind = "soft"
			l.gain = 2.35
			l.compliance = clampf(.7+body.mass*1.7,.7,1.1)
			limit = .065
		elif not key.begins_with("Ctr_"): continue
		l.bone = i
		l.frame = j.frame
		l.arm = (body.center-rig.get_bone_global_rest(i).origin).normalized()
		if l.arm.is_zero_approx(): l.arm = Vector3.DOWN
		l.lo = j.lo.clamp(Vector3.ONE*(-limit),Vector3.ZERO)
		l.hi = j.hi.clamp(Vector3.ZERO,Vector3.ONE*limit)
		var inertia := 1.+.12*sqrt(body.mass)
		l.frequency = (19.+sqrt(j.spring.length()))/inertia
		l.damping = .22+.29*body.damping
		links.append(l)
		lookup[j.b] = l
		seen[i] = true

func drape(rig: Skeleton3D, dt: float):
	if head<0 or chest<0 or strands.is_empty(): return
	var skull := rig.get_bone_global_pose(head).basis.orthonormalized().get_rotation_quaternion()
	var back := rig.get_bone_global_pose(chest).basis.orthonormalized().get_rotation_quaternion()
	var q := (skull.inverse()*back).normalized()
	if q.w<0.: q = -q
	var goal := q.get_axis()*q.get_angle()*HANG if q.w<.99999 else Vector3.ZERO
	var remaining := dt
	while remaining>0.:
		var h := minf(remaining,1./120.)
		hang_speed += ((goal-hang)*68.-hang_speed*7.4)*h
		hang += hang_speed*h
		remaining -= h
	if hang.length()<.0001: return
	var part := Quaternion(hang.normalized(),hang.length()/SEGMENTS)
	for strand in strands:
		for i in strand: rig.set_bone_pose_rotation(i,(part*rig.get_bone_pose_rotation(i)).normalized())

func shift(by: Vector3):
	for l in links: l.previous += by

func _process_modification():
	var rig := get_skeleton()
	var dt := get_process_delta_time()
	if not paused: drape(rig,clampf(dt,0.,.08))
	if paused or dt<=0. or dt>.12:
		fresh = true
		return
	var count := ceili(dt*120.)
	var h := dt/count
	var scale_factor := rig.global_basis.x.length()
	# Sample all bones first. Otherwise parent deflection feeds back into its
	# own chain as acceleration and amplifies numerical noise at the tips.
	for l in links:
		var pose := rig.global_transform*rig.get_bone_global_pose(l.bone)
		var basis := pose.basis.orthonormalized()
		var point := pose.origin+basis*l.arm*.045
		var speed := (point-l.previous)/dt
		l.previous = point
		if fresh:
			l.speed = Vector3.ZERO
			l.angle = Vector3.ZERO
			l.spin = Vector3.ZERO
			l.shift = Vector3.ZERO
			l.shift_speed = Vector3.ZERO
			continue
		var response := 1.-exp(-dt*19.)
		var accel := ((speed-l.speed)*response/dt).limit_length(17.)
		l.speed = l.speed.lerp(speed,response)
		var force := basis.transposed()*(Vector3.DOWN*9.81-accel)-Vector3.DOWN*9.81
		l.torque = l.frame.transposed()*l.arm.cross(force)*l.gain
		if l.kind=="soft":
			# The supporting bones and the outer weights move together, but
			# the heavier outer weights settle slightly later. Limit strain
			# smoothly instead of clipping every landing at the same height.
			var load := force*Vector3(.52,1.,.68)*l.compliance
			var target := load*.0012/sqrt(1.+load.length_squared()/235.)
			var w := 26./sqrt(l.compliance)
			var drag := 2.*w*(l.damping+.055)
			for k in count:
				l.shift_speed += ((target-l.shift)*w*w-l.shift_speed*drag)*h
				l.shift += l.shift_speed*h
	if fresh:
		fresh = false
		return
	for k in count:
		for l in links:
			var force := l.torque-l.angle*l.frequency*l.frequency
			for neighbour in l.neighbours:
				var n: Link = neighbour.get_ref()
				if n: force += (n.angle-l.angle)*85.
			l.spin += (force-l.spin*(2.*l.damping*l.frequency))*h
		for l in links:
			var next := l.angle+l.spin*h
			l.angle = next.clamp(l.lo,l.hi)
			for axis in 3:
				if next[axis]!=l.angle[axis]: l.spin[axis] = 0.
	for l in links:
		if l.angle.length_squared()>.00000001:
			var q := (l.frame*Basis.from_euler(l.angle)*l.frame.transposed()).get_rotation_quaternion()
			rig.set_bone_pose_rotation(l.bone,(rig.get_bone_pose_rotation(l.bone)*q).normalized())
		if l.kind=="soft":
			rig.set_bone_pose_position(l.bone,rig.get_bone_pose_position(l.bone)+l.shift/scale_factor)
