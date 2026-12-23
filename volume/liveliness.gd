extends SkeletonModifier3D

# Named PMX offsets. Blink and wink override only the eyelids.
const PRESETS := {
	"Спокій": {},
	"Усмішка": {"にやり":.92,"下眼上":.28,"にこり":.42},
	"Радість": {"笑い":.94,"ワ２":.74,"にこり":.58},
	"Здивування": {"びっくり":.85,"お":.55,"上":.56},
	"Смуток": {"悲しむ":.74,"口角下げ左":.7,"口角下げ右":.7,"困る":.65},
	"Сердита": {"怒り目":.69,"怒り":.65,"口角下げ左":.42,"口角下げ右":.42}
}
const REACTIONS := ["びっくり","お","上","笑い","下眼上","にやり","にこり","困る","口角下げ左","口角下げ右"]
const LIDS := ["笑い","下眼上","びっくり","悲しむ","怒り目"]
var face: MeshInstance3D
var brows: Dictionary
var bones := {}
var weights := {}
var expression := "Спокій"
var idle := true
var paused := false
var interacting := false
var stride := 0.
var travel := 0.
var follow := Vector3.ZERO
var rise := 0.
var weight := 0.
var presence
var inertia := Vector3.ZERO
var squat := 0.
var time := 0.
var next_blink := 2.2
var wink_time := -1.
var blink := 0.
var wink := 0.
var strength := 0.
# Yaw and pitch in the body frame. Eyes arrive first, then the head, then the chest.
var gaze := Vector2.ZERO
var look := Vector2.ZERO
var look_speed := Vector2.ZERO
var aim := Vector2.ZERO
var jitter := Vector2.ZERO
var next_jitter := 0.
var tilt := 0.
var awake := 0.
var breath_phase := 0.
var held_bone := -1
var fingers := []
var mood := {}
var arm_lag := {}
var rng := RandomNumberGenerator.new()
var relaxation := 0.

# Apply the resting arm angle before picking so the mouse sees the same wrist
# positions as the skin. A grabbed arm remains owned by the IK controller.
func rest_arms(dt: float, touch, angles: Array[Vector3], origin: Array[Quaternion]):
	var rig := get_skeleton()
	var rest := idle and not paused
	for arm in touch.arms:
		if not angles[arm.x].is_zero_approx() or not angles[arm.y].is_zero_approx(): rest = false
	relaxation = move_toward(relaxation,float(rest),dt*3.)
	var amount := smoothstep(0.,1.,relaxation)
	for arm in touch.arms:
		var side := 1. if rig.get_bone_name(arm.x)=="左腕" else -1.
		var start: float = presence.startle if presence else 0.
		# Each arm drifts on its own and trails the body, so the pair never mirrors.
		var seed := time*.61+side*1.9
		var drift := Vector2(sin(seed)+.6*sin(seed*2.31+1.),sin(seed*.83+2.)+.5*sin(seed*1.77))
		var goal := Vector3(-.08+side*.3*stride+.026*inertia.z-.48*squat-.1*start+.022*drift.x,0,
			-side*.55+follow.x*.42-.024*inertia.x+side*(.13*squat+.2*start+.018*drift.y)+.045*weight)
		var lag: Vector3 = arm_lag.get(arm.x,goal)
		lag = lag.lerp(goal,1.-exp(-dt*9.))
		arm_lag[arm.x] = lag
		var fold := -.24-.17*absf(stride)-.3*start-.05*side*weight+.03*drift.y
		# A held or settling arm belongs to the hand. Only its destination moves.
		var guest: Dictionary = touch.resting(arm.x)
		if angles[arm.x].is_zero_approx():
			var pose := origin[arm.x]*Quaternion.from_euler(lag*amount)
			if guest.is_empty(): rig.set_bone_pose_rotation(arm.x,pose)
			else: guest[arm.x] = pose
		if angles[arm.y].is_zero_approx():
			var pose := origin[arm.y]*Quaternion.from_euler(Vector3(fold,0,side*.04)*amount)
			if guest.is_empty(): rig.set_bone_pose_rotation(arm.y,pose)
			else: guest[arm.y] = pose

func _ready():
	var rig := get_skeleton()
	face = rig.get_node("Face")
	brows = rig.get_meta("brow_shapes")
	for key in ["上半身","上半身2","首","頭","左目","右目","左肩","右肩","左手首","右手首"]:
		bones[key] = rig.find_bone(key)
	for key in REACTIONS: weights[key] = 0.
	find_fingers(rig)
	for preset in PRESETS.values():
		for key in preset: weights[key] = 0.
	rng.randomize()

# Hinge axes come from the hand itself. All PMX rest frames are unrotated,
# so an axis measured between rest positions is also a local axis.
func find_fingers(rig: Skeleton3D):
	fingers.clear()
	for left in [true,false]:
		var jp := "左" if left else "右"
		var wrist := rig.find_bone(jp+"手首")
		var index := rig.find_bone(jp+"人指１")
		var little := rig.find_bone(jp+"小指１")
		if wrist<0 or index<0 or little<0: continue
		var at := func(i: int) -> Vector3: return rig.get_bone_global_rest(i).origin
		var along: Vector3 = (at.call(index).lerp(at.call(little),.5)-at.call(wrist)).normalized()
		var palm: Vector3 = along.cross(at.call(index)-at.call(little)).normalized()
		if palm.y>0.: palm = -palm
		var names := ["人指","中指","薬指","小指"]
		for f in names.size():
			for k in 3:
				var bone := rig.find_bone(jp+names[f]+["１","２","３"][k])
				if bone<0: continue
				var tip := rig.find_bone(jp+names[f]+["１","２","３"][mini(k+1,2)])
				var base := rig.find_bone(jp+names[f]+["１","２","３"][mini(k,1)])
				var direction: Vector3 = (at.call(tip)-at.call(base)).normalized()
				fingers.append({"bone":bone,"wrist":wrist,"axis":direction.cross(palm).normalized(),
					"gain":[.8,1.,.65][k]*(1.+.12*f),"order":f+k*.4,"side":1. if left else -1.,"curl":.2})
		for k in 2:
			var bone := rig.find_bone(jp+"親指"+["１","２"][k])
			if bone<0: continue
			var direction: Vector3 = (at.call(rig.find_bone(jp+"親指２"))-at.call(rig.find_bone(jp+"親指１"))).normalized()
			fingers.append({"bone":bone,"wrist":wrist,"axis":direction.cross(palm).normalized(),
				"gain":.45,"order":4.+k,"side":1. if left else -1.,"curl":.1})

func bend_fingers(rig: Skeleton3D, dt: float):
	var start: float = presence.startle if presence else 0.
	for f in fingers:
		var goal: float = .27+.07*sin(time*.53+f.side*2.+f.order*.35)+.05*sin(time*1.13+f.order)
		# She holds the hand that leads her, a little tighter when surprised.
		if held_bone==f.wrist: goal = .72+.14*start+.12*travel
		else: goal = lerpf(goal,.06,start*.8)
		f.curl = lerpf(f.curl,goal,1.-exp(-dt*(7.-f.order*.6)))
		var i: int = f.bone
		rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i)*Quaternion(f.axis,f.curl*f.gain*awake))

func feel():
	mood.clear()
	if not presence or paused: return
	var calm: float = 1.-presence.startle
	var pet: float = presence.petting*calm
	mood = {
		"びっくり":.5*presence.startle, "お":.34*presence.startle, "上":.6*presence.startle,
		"笑い":.96*smoothstep(.4,.8,pet), "下眼上":.3*presence.comfort*calm,
		"にやり":maxf(.55*presence.comfort,.7*pet)*calm*(1.-presence.strain),
		"にこり":maxf(.5*presence.comfort,.8*pet)*calm*(1.-presence.strain),
		"困る":.75*presence.strain*calm, "口角下げ左":.35*presence.strain, "口角下げ右":.35*presence.strain
	}

func wink_once():
	wink_time = time
	next_blink = time+2.5

func _process(dt: float):
	time += minf(dt,.08)
	var moving := idle and not paused
	var amount := .55 if interacting else 1.
	strength = lerpf(strength,amount if moving else 0.,1.-exp(-dt*9.))
	awake = lerpf(awake,0. if paused else 1.,1.-exp(-dt*7.))
	var alarm: float = presence.startle if presence else 0.
	breath_phase += dt*(1.5+2.2*alarm+1.1*travel)
	if time>next_jitter:
		next_jitter = time+rng.randf_range(.35,1.3)
		jitter = Vector2(rng.randf_range(-.022,.022),rng.randf_range(-.012,.012))
	# A big change of attention is usually covered by a blink.
	if presence and presence.shifted:
		presence.shifted = false
		if rng.randf()<.45 and alarm<.15 and next_blink-time>.5: next_blink = time
	feel()
	var t := time-next_blink
	if t>.25: next_blink = time+rng.randf_range(2.3,5.7)
	blink = smoothstep(0.,.082,t)*(1.-smoothstep(.11,.235,t)) if moving else 0.
	var w := time-wink_time
	wink = smoothstep(0.,.11,w)*(1.-smoothstep(.34,.56,w))
	var preset: Dictionary = PRESETS[expression]
	for key in weights:
		var goal: float = preset.get(key,0.)
		if expression=="Спокій": goal = mood.get(key,0.)
		if key=="にやり" and expression=="Спокій":
			goal += (1.-goal)*strength*(1.-minf(1.,2.*alarm))*(.12+.12*sin(time*.87)+.34*smoothstep(.3,1.,sin(time*.51)))
		var value := lerpf(weights[key],goal,1.-exp(-dt*(16. if goal>weights[key] and alarm>.2 else 6.5)))
		weights[key] = goal if absf(goal-value)<.0001 else value
		if key in brows: continue
		if key in LIDS: value *= 1.-maxf(blink,wink)
		if key=="にやり" and expression=="Спокій": value = maxf(value,wink*.68)
		set_shape(key,value)
	set_shape("まばたき",blink)
	set_shape("ウィンク",wink)

func set_shape(key: String, weight: float):
	var index := face.find_blend_shape_by_name(key)
	if absf(face.get_blend_shape_value(index)-weight)>.0001:
		face.set_blend_shape_value(index,weight)

func rotate_joint(rig: Skeleton3D, key: String, angles: Vector3, amount: float):
	var i: int = bones[key]
	rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i)*Quaternion.from_euler(angles*amount))

# Turn the head towards a world point. Most of the torso's lean is cancelled,
# because people keep their eyes level while the body underneath them moves.
func aim_head(rig: Skeleton3D, dt: float):
	if not presence: return
	var frame := rig.global_basis.orthonormalized()
	var head: int = bones["頭"]
	var eyes := rig.global_transform*rig.get_bone_global_pose(head).origin+Vector3.UP*.07
	var way: Vector3 = frame.inverse()*(presence.gaze-eyes)
	var goal := Vector2(atan2(way.x,way.z),atan2(way.y,Vector2(way.x,way.z).length()))
	# Something behind her back is out of reach, so attention lets go of it.
	goal *= 1.-smoothstep(1.7,2.5,absf(goal.x))
	goal = goal.clamp(Vector2(-1.35,-.6),Vector2(1.35,.5))
	aim = aim.lerp(goal,1.-exp(-dt*24.))
	var grabbed: bool = held_bone==head
	var follow_head := goal*Vector2(presence.head_share())*(.4 if grabbed else 1.)
	var rate := 6.2+5.*float(presence.startle)
	for i in 2:
		var a := look[i]-follow_head[i]
		var b := look_speed[i]+rate*a
		var e := exp(-rate*dt)
		look[i] = follow_head[i]+(a+b*dt)*e
		look_speed[i] = (look_speed[i]-rate*b*dt)*e
	look = look.clamp(Vector2(-1.05,-.42),Vector2(1.05,.38))
	gaze = (aim-look+jitter).clamp(Vector2(-.3,-.15),Vector2(.3,.14))
	var pet: float = presence.petting
	var lean := .045*sin(time*.41)+.03*sin(time*.97)-.1*look.x
	if pet>.01:
		# Lean into the palm.
		var side: float = clampf((frame.inverse()*(presence.last_contact-eyes)).x*7.,-1.,1.)
		lean += pet*(-.13*side+.035*sin(time*2.1))
	tilt = lerpf(tilt,lean,1.-exp(-dt*4.))
	rotate_joint(rig,"上半身2",Vector3(-look.y*.1,look.x*.17,0),awake)
	var torso := rig.get_bone_global_pose(bones["上半身2"]).basis.orthonormalized().get_rotation_quaternion()
	var level := Quaternion.IDENTITY.slerp(torso,.82)
	var pitch := -look.y-.12*rise+.14*pet-.1*float(presence.startle)
	var wanted := level.inverse()*Quaternion.from_euler(Vector3(pitch,look.x,tilt))
	var limit := 1.15
	var angle := wanted.get_angle()
	if angle>PI: angle = TAU-angle
	if angle>limit: wanted = Quaternion.IDENTITY.slerp(wanted,limit/angle)
	wanted = Quaternion.IDENTITY.slerp(wanted,awake)
	var neck := Quaternion.IDENTITY.slerp(wanted,.42)
	var i: int = bones["首"]
	rig.set_bone_pose_rotation(i,(neck*rig.get_bone_pose_rotation(i)).normalized())
	rig.set_bone_pose_rotation(head,(neck.inverse()*wanted*rig.get_bone_pose_rotation(head)).normalized())
	for eye in ["左目","右目"]: rotate_joint(rig,eye,Vector3(-gaze.y,gaze.x,0),awake)

# Godot restores the authored pose after applying this modifier to the skin.
func _process_modification():
	if not is_node_ready(): return
	var rig := get_skeleton()
	var dt := minf(get_process_delta_time(),.08)
	# Breathing in is quicker than breathing out.
	var breath := sin(breath_phase+.38*sin(breath_phase))
	var sway := sin(.72*time)
	if strength>.001:
		rotate_joint(rig,"上半身",Vector3(.012*breath,.022*sway,.018*sin(.57*time)),strength)
		rotate_joint(rig,"上半身2",Vector3(-.036*breath,.014*sway,0),strength)
	# Shoulders rise with the breath and jump when she is startled.
	var shrug: float = .034*breath*strength+(.13*float(presence.startle) if presence else 0.)*awake
	rotate_joint(rig,"左肩",Vector3(0,0,shrug+.03*weight*awake),1.)
	rotate_joint(rig,"右肩",Vector3(0,0,-shrug+.03*weight*awake),1.)
	aim_head(rig,dt)
	bend_fingers(rig,dt)
	for key in brows:
		var weight: float = weights.get(key,0.)
		if weight<.001: continue
		for i in brows[key]:
			var offset: Transform3D = brows[key][i]
			rig.set_bone_pose_position(i,rig.get_bone_pose_position(i)+offset.origin*weight)
			var q := Quaternion.IDENTITY.slerp(offset.basis.get_rotation_quaternion(),weight)
			rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i)*q)
