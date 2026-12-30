extends SkeletonModifier3D

# Cloth, hair and ribbons of Glass 05.
#
# Every hanging bone becomes a point with weight. Points of one chain keep their
# distance, the columns of the skirt and of the sleeves are sewn together sideways,
# and a soft spring remembers the shape the dress was drawn with. Legs, arms and
# trunk are solid: they are read from the final pose of this very frame, so cloth
# lies on the body she has now.
#
# Lengths in tables are model units, everything is simulated in world space.
enum {SKIRT,SLEEVE,TAIL,LOCK,RIBBON,BOW}
const RATE := 120.
# How far a chain may fold: share of the straight distance over two links.
const FOLD := {SKIRT:.975,SLEEVE:.97,TAIL:.965,LOCK:.96,RIBBON:.9,BOW:.86}
const GRAVITY := 12.3

# Own bend of the family from its root to its tip, in radians per second, then
# damping, share of gravity, resistance of the air. The air is what makes things trail
# behind a movement and then sink: it acts against the room, damping against the body.
const FEEL := {
	SKIRT:[30.,9.6,.37,.6,2.45],
	SLEEVE:[28.,11.,.55,.42,1.55],
	TAIL:[13.,4.6,.29,.8,2.9],
	LOCK:[19.,8.,.45,.55,2.2],
	RIBBON:[22.,9.,.39,.6,2.1],
	# The bows on her heels: next to no spring, a lot of air.
	BOW:[15.,8.5,.25,.8,7.]
}

# The panels of the skirt are drawn outside of their bones. How far, in the lower
# half, by column from the front to the back. Measured on the mesh.
const LAYER := [.32,.26,.34,.3,.26,.68,.86,.86]

static func layer(row: float, column: int) -> float:
	return LAYER[mini(column,15-column)]*clampf((row+.5)/6.,0.,1.)

class Root:
	var bone: int
	var rest: Vector3
	var now: Transform3D
	var turn: Basis
	var hang: Basis
	var tail := false

var paused := false
var brush := [1.,1.]          # how much an arm pushes the skirt, nothing while it swings by
var draught := 0.             # how fast she runs, 0..1: long hair streams behind her
var compression := 0.         # deep crouch crowds the hem between the limbs
var flow := Vector3.ZERO
var lift_pressure := 0.
var exposure := PackedFloat32Array()
var depth_weight := PackedFloat32Array()
var fresh := true
var roots: Array[Root] = []
var scale_now := .1

# One entry per point
var count := 0
var bone := PackedInt32Array()
var parent := PackedInt32Array()
var root := PackedInt32Array()
var pin := PackedInt32Array()      # first point of the chain
var free := PackedByteArray()
var rest := PackedVector3Array()
var span := PackedFloat32Array()
var stiff := PackedFloat32Array()
var damp := PackedFloat32Array()
var sag := PackedFloat32Array()
var air := PackedFloat32Array()
var aim := PackedInt32Array()      # the point this bone looks at
var kind := PackedInt32Array()
var fold := PackedFloat32Array()
var fat := PackedFloat32Array()    # half thickness of what hangs on the point
var x := PackedVector3Array()
var q := PackedVector3Array()
var goal := PackedVector3Array()
var before := PackedVector3Array()
# Steps have a fixed length whatever the screen does. The picture is taken between the
# last two of them, as a distance from the goal, so it neither trembles nor lags.
var led := PackedVector3Array()    # goals of the last step
var off_a := PackedVector3Array()
var off_b := PackedVector3Array()
var shown := PackedVector3Array()
var debt := 0.
var turns: Array[Basis] = []

# Sewn sheets: [first point, columns, rows with the tip, kind, side]
var sheets := []
var seams := PackedInt32Array()
var seam_span := PackedFloat32Array()
var seam_give := PackedFloat32Array()
var seam_least := PackedFloat32Array()
var outward := {}                  # sheet index -> rest normals of its columns
var frames := {}                   # sheet index -> rest frames of its points
var lean := PackedVector3Array()   # how far legs carry each column of the skirt
var lap := PackedFloat32Array()    # how far a column lies on both thighs, 0..1
var tails: Array[int] = []
var locks: Array[int] = []
var bows: Array[Vector2i] = []     # point and leg

# Solid parts, refreshed every frame
var spine := -1
var pelvis := -1
var chest := -1
var head := -1
var neck := -1
var legs: Array[Vector3i] = []
var arms: Array[Vector4i] = []
var was_a := PackedVector3Array()
var was_b := PackedVector3Array()
var solid_a := PackedVector3Array()
var solid_b := PackedVector3Array()
var solid_r := PackedVector2Array()
enum {THIGH_L,THIGH_R,SHIN_L,SHIN_R,UPPER_L,UPPER_R,FORE_L,FORE_R,HAND_L,HAND_R,HIPS,WAIST,CHEST,BUST,SHOULDERS,NECK,SKULL,SOLIDS}
const THICK := [Vector2(1.02,.86),Vector2(1.02,.86),Vector2(.8,.55),Vector2(.8,.55),Vector2(.5,.42),Vector2(.5,.42),Vector2(.42,.34),Vector2(.42,.34),Vector2(.4,.36),Vector2(.4,.36),Vector2(1.,1.),Vector2(.86,.86),Vector2(.9,.9),Vector2(.85,.85),Vector2(.55,.55),Vector2(.45,.45),Vector2(1.05,1.05)]

func _ready():
	var rig := get_skeleton()
	var find := func(key: String) -> int: return rig.find_bone(key)
	spine = find.call("上半身1")
	pelvis = find.call("下半身")
	chest = find.call("上半身2")
	head = find.call("頭")
	neck = find.call("首")
	for jp in ["左","右"]:
		legs.append(Vector3i(find.call(jp+"足D"),find.call(jp+"ひざD"),find.call(jp+"足首D")))
		arms.append(Vector4i(find.call(jp+"腕"),find.call(jp+"ひじ"),find.call(jp+"手首"),find.call(jp+"中指１")))
	solid_a.resize(SOLIDS)
	solid_b.resize(SOLIDS)
	solid_r.resize(SOLIDS)
	build(rig)

# ------------------------------------------------------------------ building

func place(rig: Skeleton3D, i: int) -> Vector3:
	return rig.get_bone_global_rest(i).origin

func root_of(rig: Skeleton3D, i: int, tail: bool) -> int:
	for k in roots.size():
		if roots[k].bone==i and roots[k].tail==tail: return k
	var r := Root.new()
	r.bone = i
	r.rest = place(rig,i)
	r.tail = tail
	roots.append(r)
	return roots.size()-1

func add(i: int, p: Vector3, above: int, from: int, what: int, depth: float, thickness: float) -> int:
	var n := count
	count += 1
	bone.append(i)
	parent.append(above)
	root.append(from)
	pin.append(n if above<0 else pin[above])
	free.append(0 if above<0 else 1)
	rest.append(p)
	span.append(0. if above<0 else p.distance_to(rest[above]))
	var feel: Array = FEEL[what]
	var w := lerpf(feel[0],feel[1],sqrt(clampf(depth,0.,1.)))
	stiff.append(w*w)
	damp.append(2.*feel[2]*w)
	sag.append(feel[3]*GRAVITY*depth)
	air.append(feel[4])
	depth_weight.append(depth*depth)
	exposure.append(0.)
	aim.append(-1)
	kind.append(what)
	fold.append(FOLD[what]*p.distance_to(rest[parent[above]]) if above>=0 and parent[above]>=0 else 0.)
	fat.append(thickness)
	turns.append(Basis.IDENTITY)
	if above>=0 and aim[above]<0: aim[above] = n
	return n

func build(rig: Skeleton3D):
	var bodies: Array = rig.get_meta("pmx_bodies",[])
	var body_of := {}
	for b in bodies:
		if b.mode!=0 and b.bone<rig.get_bone_count() and not body_of.has(b.bone): body_of[b.bone] = b
	add_sheet(rig,body_of,"裙_%d_%d",10,15,SKIRT,0)
	add_sheet(rig,body_of,"左袖_%d_%d",3,6,SLEEVE,0)
	add_sheet(rig,body_of,"右袖_%d_%d",3,6,SLEEVE,1)
	# Everything else hangs in single chains.
	var known := {}
	for i in rig.get_bone_count():
		var key := rig.get_bone_name(i)
		if not body_of.has(i) or key.ends_with("錘") or key.begins_with("裙_") or "袖_" in key or "胸" in key: continue
		# Bumps on thigh and knee are part of the leg, they do not hang.
		if key.ends_with("足2") or key.ends_with("ひざ2"): continue
		var above := rig.get_bone_parent(i)
		var what := RIBBON
		if key.begins_with("Skn_B_Hair"): what = TAIL
		elif "_Hair_" in key: what = LOCK
		elif "鞋飾" in key: what = BOW
		var body: Dictionary = body_of[i]
		var p := place(rig,i)
		var tip: Vector3 = p+(body.center-p)*2.
		var length := 1
		var next := i
		while true:
			var child := -1
			for c in rig.get_bone_children(next):
				if body_of.has(c) and not rig.get_bone_name(c).ends_with("錘"): child = c
			if child<0: break
			next = child
			length += 1
		var up: int = known.get(above,-1)
		var level := 0
		var walk := up
		while walk>=0:
			level += 1
			walk = parent[walk]
		var total := level+length
		var thickness: float = body.size.x*(.5 if what==TAIL else .8)
		var n := add(i,p,up,root[up] if up>=0 else root_of(rig,above,what==TAIL),what,float(level)/total,thickness)
		# A side branch stays where it is sewn to its parent.
		if up>=0 and aim[up]!=n: free[n] = 0
		known[i] = n
		if length==1:
			var end := add(-1,tip,n,root[n],what,1.,thickness)
			(tails if what==TAIL else locks).append(end)
		if up>=0:
			if what==TAIL: tails.append(n)
			elif what==LOCK: locks.append(n)
	# Bows keep the distance from the ankle they were drawn with.
	for i in count:
		if kind[i]!=BOW or free[i]==0: continue
		var leg := 0 if rest[i].x>0. else 1
		var a := place(rig,legs[leg].y)
		var d := place(rig,legs[leg].z)-a
		var t := clampf((rest[i]-a).dot(d)/d.length_squared(),0.,1.)
		fat[i] = minf(.62,rest[i].distance_to(a+d*t)*.92)
		bows.append(Vector2i(i,leg))
	x.resize(count)
	q.resize(count)
	goal.resize(count)
	before.resize(count)
	for list in [led,off_a,off_b,shown]: list.resize(count)

func add_sheet(rig: Skeleton3D, body_of: Dictionary, pattern: String, rows: int, columns: int, what: int, side: int):
	if rig.find_bone(pattern%[0,0])<0: return
	var first := count
	var middle := Vector3.ZERO
	for row in rows+1:
		for c in columns:
			var i := rig.find_bone(pattern%[mini(row,rows-1),c])
			var p := place(rig,i)
			if row==rows: p += (body_of[i].center-p)*2.
			var above := -1 if row==0 else first+(row-1)*columns+c
			add(i if row<rows else -1,p,above,root_of(rig,rig.get_bone_parent(i),false) if row==0 else root[above],what,float(row)/rows,.12)
			if row==0: middle += p/columns
	var index := sheets.size()
	sheets.append([first,columns,rows+1,what,side])
	for row in range(1,rows+1):
		for c in columns:
			seams.append(first+row*columns+c)
			seams.append(first+row*columns+(c+1)%columns)
			seam_span.append(rest[seams[-1]].distance_to(rest[seams[-2]]))
			# Pleats in front open easily, the stiff panels around them do not.
			seam_least.append((.75 if what==SKIRT else .88)*seam_span[-1])
			seam_give.append(2. if what==SKIRT and (c<2 or c>12) else 1.02)
	var normals := PackedVector3Array()
	var axis := Vector3.DOWN
	if what==SLEEVE:
		axis = Vector3.ZERO
		for c in columns: axis += rest[first+rows*columns+c]-rest[first+c]
		axis = axis.normalized()
	for c in columns:
		var a := rest[first+(rows-1)*columns+(c+1)%columns]-rest[first+(rows-1)*columns+(c+columns-1)%columns]
		var n := a.cross(axis).normalized()
		if n.dot(rest[first+c]-middle)<0.: n = -n
		normals.append(n)
		if what==SKIRT:
			# The trailing panels catch the air. Pleats above the knees stay close.
			for row in range(1,rows+1):
				exposure[first+row*columns+c] = smoothstep(.5,-.82,n.z)
	outward[index] = normals
	var rest_frames: Array[Basis] = []
	for row in rows:
		for c in columns: rest_frames.append(sheet_frame(rest,first,columns,row,c).transposed())
	frames[index] = rest_frames

func sheet_frame(p: PackedVector3Array, first: int, columns: int, row: int, c: int) -> Basis:
	var i := first+row*columns+c
	var below := first+(row+1)*columns
	var up := (p[i]-p[i+columns]).normalized()
	var side := p[below+(c+1)%columns]-p[below+(c+columns-1)%columns]
	side = side.slide(up).normalized()
	return Basis(side,up,side.cross(up))

# ------------------------------------------------------------------ solid body

func read_body(rig: Skeleton3D):
	var frame := rig.global_transform
	var at := func(i: int) -> Vector3: return frame*rig.get_bone_global_pose(i).origin
	var s := scale_now
	for k in 2:
		var hip: Vector3 = at.call(legs[k].x)
		var knee: Vector3 = at.call(legs[k].y)
		var ankle: Vector3 = at.call(legs[k].z)
		solid_a[THIGH_L+k] = hip
		solid_b[THIGH_L+k] = knee
		solid_a[SHIN_L+k] = knee
		solid_b[SHIN_L+k] = ankle
		var shoulder: Vector3 = at.call(arms[k].x)
		var elbow: Vector3 = at.call(arms[k].y)
		var wrist: Vector3 = at.call(arms[k].z)
		var palm: Vector3 = at.call(arms[k].w)
		solid_a[UPPER_L+k] = shoulder
		solid_b[UPPER_L+k] = elbow
		solid_a[FORE_L+k] = elbow
		solid_b[FORE_L+k] = wrist
		solid_a[HAND_L+k] = wrist
		solid_b[HAND_L+k] = palm+(palm-wrist)*1.15
	var hips := (frame.basis*rig.get_bone_global_pose(pelvis).basis).orthonormalized()
	var trunk := (frame.basis*rig.get_bone_global_pose(chest).basis).orthonormalized()
	var p: Vector3 = at.call(pelvis)
	var c: Vector3 = at.call(chest)
	var n: Vector3 = at.call(neck)
	var h: Vector3 = at.call(head)
	var lines := [
		[HIPS,p-hips.x*.4*s-hips.y*.4*s,p+hips.x*.4*s-hips.y*.4*s],
		[WAIST,(p+c)*.5-trunk.x*.2*s,(p+c)*.5+trunk.x*.2*s],
		[CHEST,c-trunk.x*.35*s+trunk.z*.05*s,c+trunk.x*.35*s+trunk.z*.05*s],
		[BUST,c-trunk.x*.45*s+trunk.y*.9*s+trunk.z*.1*s,c+trunk.x*.45*s+trunk.y*.9*s+trunk.z*.1*s],
		[SHOULDERS,solid_a[UPPER_L],solid_a[UPPER_R]],
		[NECK,n,h],
		[SKULL,h+trunk.y*1.1*s,h+trunk.y*1.3*s]
	]
	for line in lines:
		solid_a[line[0]] = line[1]
		solid_b[line[0]] = line[2]
	for i in SOLIDS: solid_r[i] = THICK[i]*s

# Pushes a point straight away from a limb.
func press(i: int, part: int, extra: float):
	var a := solid_a[part]
	var d := solid_b[part]-a
	var p := x[i]
	var t := clampf((p-a).dot(d)/maxf(d.length_squared(),.000001),0.,1.)
	var way := p-a-d*t
	var r := lerpf(solid_r[part].x,solid_r[part].y,t)+extra
	var gap := way.length_squared()
	if gap>=r*r or gap<.0000001: return
	gap = sqrt(gap)
	var push := way*((r-gap)/gap)
	x[i] = p+push
	q[i] += push*.92

# Pushes a point out of a limb that belongs on the other side of the sheet. The way
# out is given by the sheet, even when a quick leg is already half through it.
func press_inside(p: Vector3, part: int, normal: Vector3, extra: float, most := 2.4) -> Vector3:
	var a := solid_a[part]
	var d := solid_b[part]-a
	var t := clampf((p-a).dot(d)/d.length_squared(),0.,1.)
	var way := p-a-d*t
	var r := lerpf(solid_r[part].x,solid_r[part].y,t)+extra
	# Over a raised thigh cloth lies on top of it.
	var over := normal.slide(d.normalized())
	normal = (over+Vector3.UP*(1.-smoothstep(.2,.6,over.length()))).normalized()
	var deep := way.dot(normal)
	if deep>=r or deep<-most*r: return Vector3.ZERO
	# Beside the limb the sheet comes down like the side of a tent. A leg that slides
	# in under it lifts it gradually, not by its whole thickness at once.
	var beside := sqrt(maxf(0.,way.length_squared()-deep*deep))
	var top := sqrt(r*r-beside*beside) if beside<.894*r else .447*r-(beside-.894*r)*2.
	if top<=deep: return Vector3.ZERO
	return normal*((top-deep)*smoothstep(-most*r,-.6*most*r,deep))

# ------------------------------------------------------------------ simulation

func aim_goals(rig: Skeleton3D):
	var frame := rig.global_transform
	var hips := (frame.basis*rig.get_bone_global_pose(pelvis).basis).orthonormalized()
	var back := (frame.basis*rig.get_bone_global_pose(chest).basis).orthonormalized()
	var level := Basis(Vector3.UP,atan2(back.z.x,back.z.z))
	for r in roots:
		r.now = frame*rig.get_bone_global_pose(r.bone)
		r.turn = r.now.basis.orthonormalized()
		r.hang = r.turn
		# Long hair hangs from the head. It does not nod together with it.
		if r.tail:
			r.hang = Basis(r.turn.get_rotation_quaternion().slerp(level.get_rotation_quaternion(),.8))
			# Airflow lifts the hair at the nape first, the curls catch up
			# through the strand constraints. A sideways pull bends it sideways.
			var axis := Vector3.UP.cross(flow)
			if axis.length_squared()>.0001:
				r.hang = Basis(axis.normalized(),.29*lift_pressure)*r.hang
		elif r.bone==spine: r.hang = Basis(r.turn.get_rotation_quaternion().slerp(hips.get_rotation_quaternion(),.6))
	for i in count:
		var r := roots[root[i]]
		if parent[i]<0: goal[i] = r.now.origin+r.turn*(rest[i]-r.rest)*scale_now
		else: goal[i] = goal[pin[i]]+r.hang*(rest[i]-rest[pin[i]])*scale_now
	for index in sheets.size():
		if sheets[index][3]==SKIRT: lay_over_legs(rig,sheets[index],outward[index],hips)

# A raised thigh takes the cloth in front of it along: from the waist the skirt runs
# over the leg in its full length, the panels beside it hang down as before.
func lay_over_legs(rig: Skeleton3D, sheet: Array, normals: PackedVector3Array, hips: Basis):
	var frame := rig.global_transform
	var hang := roots[root[sheet[0]]].hang
	var first: int = sheet[0]
	var columns: int = sheet[1]
	var wanted := PackedVector3Array()
	wanted.resize(columns)
	var taken := PackedFloat32Array()
	taken.resize(columns)
	var over := [PackedVector3Array(),PackedVector3Array()]
	for k in 2:
		over[k].resize(columns)
		var joint := rig.get_bone_global_rest(legs[k].x).origin
		var straight := (rig.get_bone_global_rest(legs[k].y).origin-joint).normalized()
		var hip := frame*rig.get_bone_global_pose(legs[k].x).origin
		var way := hips.transposed()*(frame*rig.get_bone_global_pose(legs[k].y).origin-hip).normalized()
		var axis := straight.cross(way)
		if axis.length()<.05: continue
		axis = axis.normalized()
		var angle := straight.angle_to(way)
		if angle<.12: continue
		var towards := axis.cross(Vector3.DOWN).normalized()
		for c in columns:
			var side := rest[first+(sheet[2]-1)*columns+c].x*(1. if k==0 else -1.)
			var share := smoothstep(-.1,.75,towards.dot(normals[c]))
			if share<.01: continue
			# The dress stands off the legs, most of all behind her. A thigh takes a panel
			# along only after it has crossed that room.
			var arm := rest[first+(sheet[2]-1)*columns+c]-joint
			var room := maxf(.12,atan2(arm.dot(towards),-arm.y)-.95/arm.length())
			share *= smoothstep(room,room+.65,angle)
			var own := smoothstep(-.1,1.8,side)
			over[k][c] = axis*angle*share
			wanted[c] += over[k][c]*own
			taken[c] += own
	# Knees bent together carry the pleats between them like a lap. Hanging down there,
	# the cloth would be thrown up by one thigh and by the other in turn.
	var resting := PackedFloat32Array()
	for c in columns:
		var high: Vector3 = over[0][c]
		var low: Vector3 = over[1][c]
		if high.length()<low.length():
			high = over[1][c]
			low = over[0][c]
		# As high as the higher knee, as soon as the other one is up as well.
		var both := smoothstep(.05,.35,low.length())
		wanted[c] += high*both*maxf(0.,1.-taken[c])
		resting.append(both)
	# Fabric does not change its mind at once when a leg passes by.
	if fresh or lean.size()!=columns:
		lean = wanted
		lap = resting
	var ease := 1.-exp(-get_process_delta_time()*20.)
	var joint_y := rig.get_bone_global_rest(legs[0].x).origin.y
	for c in columns:
		lean[c] = lean[c].lerp(wanted[c],ease)
		lap[c] = lerpf(lap[c],resting[c],ease)
		var angle := lean[c].length()
		if angle<.001: continue
		for row in range(2,sheet[2]):
			var i := first+row*columns+c
			var bend := Basis(lean[c]/angle,angle*smoothstep(2.,-.4,rest[i].y-joint_y))
			goal[i] = goal[i-columns]+hang*(bend*(rest[i]-rest[i-columns]))*scale_now

func shift(by: Vector3):
	for points in [x,q,goal,before,led,shown,solid_a,solid_b,was_a,was_b]:
		for i in points.size(): points[i] += by

func _process_modification():
	var rig := get_skeleton()
	var dt := get_process_delta_time()
	if paused or count==0:
		fresh = true
		return
	if dt<=0.: dt = .000001
	scale_now = rig.global_basis.x.length()
	aim_goals(rig)
	was_a = solid_a.duplicate()
	was_b = solid_b.duplicate()
	read_body(rig)
	if fresh or goal[0].distance_to(before[0])>.4 or dt>.25:
		fresh = false
		flow = Vector3.ZERO
		lift_pressure = 0.
		for i in count:
			x[i] = goal[i]
			q[i] = goal[i]
			before[i] = goal[i]
			turns[i] = roots[root[i]].hang
		for n in 12: collide()
		was_a = solid_a.duplicate()
		was_b = solid_b.duplicate()
		debt = 0.
		for i in count:
			q[i] = x[i]
			led[i] = goal[i]
			off_a[i] = x[i]-goal[i]
			off_b[i] = off_a[i]
			shown[i] = x[i]
	var now_a := solid_a.duplicate()
	var now_b := solid_b.duplicate()
	dt = minf(dt,.06)
	debt += dt
	while debt>=1./RATE:
		debt -= 1./RATE
		var share := clampf(1.-debt/dt,0.,1.)
		for i in SOLIDS:
			solid_a[i] = was_a[i].lerp(now_a[i],share)
			solid_b[i] = was_b[i].lerp(now_b[i],share)
		advance(1./RATE,share)
	solid_a = now_a
	solid_b = now_b
	var part := debt*RATE
	var soften := compression*exp(-dt*32.)
	for i in count:
		var moved := goal[i]-before[i]
		before[i] = goal[i]
		var next := goal[i]+off_a[i].lerp(off_b[i],part)
		# Keep the animated attachment in sync, filter rapid changes of
		# collision displacement when a fold touches both knees at once.
		if kind[i]==SKIRT and free[i]!=0 and soften>0.:
			next = next.lerp(shown[i]+moved,soften)
		shown[i] = next
	write(rig)

func advance(h: float, share: float):
	var s := scale_now
	var pulls: Array[Vector3] = []
	for r in roots: pulls.append(Vector3.DOWN-r.hang*Vector3.DOWN)
	var hh := h*h
	# A wake takes a moment to develop and fades during braking. Use the
	# measured movement, including lateral turns, rather than a looping wave.
	var motion := (before[0].lerp(goal[0],share)-led[0])/h
	flow = flow.lerp(motion.slide(Vector3.UP).limit_length(5.),1.-exp(-h*10.))
	var pressure := smoothstep(.85,4.3,flow.length())
	lift_pressure = lerpf(lift_pressure,pressure,1.-exp(-h*7.))
	for i in count:
		var g := before[i].lerp(goal[i],share)
		var lead := g-led[i]
		led[i] = g
		if free[i]==0:
			q[i] = x[i]
			x[i] = g if parent[i]<0 else x[parent[i]]+turns[parent[i]]*(rest[i]-rest[parent[i]])*s
			continue
		var p := x[i]
		var step := p-q[i]
		q[i] = p
		var pull := (g-p)*stiff[i]+pulls[root[i]]*sag[i]
		var depth := depth_weight[i]
		var wind := air[i]*(1.+.45*draught)
		# Damp excessive lag when a strand's attachment rotates rapidly.
		if kind[i]==SKIRT or kind[i]==TAIL:
			var swing := smoothstep(1.6,6.5,((lead/h)-flow).length())
			var gain := swing*(.3+.7*depth)
			pull += (g-p)*gain*(82. if kind[i]==SKIRT else 44.)
			pull -= (step-lead)/h*gain*7.
			if p.y>g.y: pull.y -= (p.y-g.y)*gain*48.
		match kind[i]:
			TAIL:
				# More drag on the loose ends. Vertical motion is less damped
				# than forward travel, so the ends float over each footfall.
				wind += (1.5+3.5*depth)*draught
				pull.y += depth*(13.*lift_pressure+step.y/h*wind*.47*draught)
			SKIRT:
				var edge := depth*exposure[i]
				var rise := clampf(motion.y,-1.6,1.6)
				pull.y += edge*lift_pressure*(7.-rise*14.)
				pull -= flow*edge*.55
			SLEEVE:
				# Keep the cuff around the wrist, with room for the seam to lag.
				pull += (g-p).limit_length(.12)*depth*38.
		x[i] = p+step*(1.-wind*h)-(step-lead)*(damp[i]*h)+pull*hh
	# On the lap cloth lies still. It is carried there, not balanced on two knees.
	for sheet in sheets:
		if sheet[3]!=SKIRT or lap.size()!=sheet[1]: continue
		for c in sheet[1]:
			# Running it lies on the thigh that comes up and does not gather in front of it.
			var back := exposure[sheet[0]+sheet[1]+c]
			var lies := maxf(lap[c],.6*draught*(1.-.92*back))
			if lies<.01: continue
			var carried := 1.-exp(-h*32.*lies)
			for row in range(2,sheet[2]):
				var i: int = sheet[0]+row*sheet[1]+c
				var by := (led[i]-x[i])*carried
				x[i] += by
				q[i] += by
	hold(s)
	collide()
	hold(s)
	for i in count:
		off_a[i] = off_b[i]
		off_b[i] = x[i]-led[i]

# Chains keep their length and seams do not tear.
func hold(s: float):
	for i in count:
		if free[i]==0: continue
		var above := parent[i]
		var d := x[i]-x[above]
		var length := d.length()
		if length<.00001: continue
		d *= 1.-span[i]*s/length
		if free[above]==1:
			x[above] += d*.2
			x[i] -= d*.8
		else: x[i] -= d
		if fold[i]>0.:
			d = x[i]-x[parent[above]]
			length = d.length()
			var least := fold[i]*s
			if length<least and length>.00001:
				d *= .3*(least/length-1.)
				x[i] += d
				q[i] += d
	var k := 0
	for e in seam_span.size():
		var a := seams[k]
		var b := seams[k+1]
		k += 2
		var d := x[b]-x[a]
		var length := d.length()
		var wide := seam_span[e]*s
		var most := wide*seam_give[e]
		if length>most: d *= .5*(1.-most/length)
		elif length<seam_least[e]*s and length>.00001: d *= .25*(1.-seam_least[e]*s/length)
		else: continue
		x[a] += d
		x[b] -= d

func collide():
	var s := scale_now
	for index in sheets.size():
		var sheet: Array = sheets[index]
		if sheet[3]==SKIRT: collide_skirt(sheet,outward[index],s)
		else: collide_sleeve(sheet,outward[index],s)
	for i in tails:
		if free[i]==0: continue
		var extra := fat[i]*s
		for part in [WAIST,CHEST,BUST,SHOULDERS,UPPER_L,UPPER_R]: press(i,part,extra)
	for b in bows:
		var part := SHIN_L+b.y
		var a := solid_a[part]
		var d := solid_b[part]-a
		var way := x[b.x]-a-d*clampf((x[b.x]-a).dot(d)/d.length_squared(),0.,1.)
		var gap := fat[b.x]*s-way.length()
		if gap>0. and gap<fat[b.x]*s*.99:
			var push := way.normalized()*gap
			x[b.x] += push
			q[b.x] += push*.92
	for i in locks:
		if free[i]==0: continue
		var extra := fat[i]*s*.6
		for part in [CHEST,BUST,SHOULDERS]: press(i,part,extra)

func collide_skirt(sheet: Array, normals: PackedVector3Array, s: float):
	var first: int = sheet[0]
	var columns: int = sheet[1]
	var turn := roots[root[first]].hang
	var ways := PackedVector3Array()
	for c in columns: ways.append(turn*normals[c])
	# Hands and sleeves press from the outside, but only when they are near.
	var middle := (x[first+4*columns]+x[first+4*columns+7])*.5
	for part in [FORE_L,FORE_R,HAND_L,HAND_R]:
		var firm_hand: float = brush[(part-FORE_L)%2]
		if firm_hand<.02: continue
		var reach := 5.2*s
		if solid_b[part].distance_to(middle)>reach+solid_a[part].distance_to(solid_b[part]): continue
		for n in range(2*columns,sheet[2]*columns):
			var push := press_inside(x[first+n],part,-ways[n%columns],(.06+layer(n/float(columns),n%columns))*s,1.2).limit_length(.2*s)*firm_hand
			if push==Vector3.ZERO: continue
			# Fabric gives way as a soft dent, not at a single point.
			var row := n-n%columns
			for m in [[n,1.],[row+(n+1)%columns,.45],[row+(n+columns-1)%columns,.45],[n-columns,.4],[n+columns,.6]]:
				if m[0]>=sheet[2]*columns: continue
				x[first+m[0]] += push*m[1]
				q[first+m[0]] += push*m[1]
	for row in range(2,sheet[2]):
		for c in columns:
			var i := first+row*columns+c
			var j := first+row*columns+(c+1)%columns
			var normal := ways[c]
			var between := (normal+ways[(c+1)%columns]).normalized()
			var firm := .3*s*(1.-.9*maxf(lap[c],lap[(c+1)%columns])) if lap.size()==columns else .3*s
			for leg in 2:
				# Cloth behind the other leg cannot reach this one.
				var side := (1. if leg==0 else -1.)*normals[c].x
				if side<-.75: continue
				for part in ([THIGH_L+leg,SHIN_L+leg] if row>5 else [THIGH_L+leg]):
					var push := press_inside(x[i],part,normal,.24*s).limit_length(firm)
					if push!=Vector3.ZERO:
						x[i] += push
						q[i] += push*.98
					push = press_inside((x[i]+x[j])*.5,part,between,.2*s).limit_length(firm)
					if push!=Vector3.ZERO:
						x[i] += push
						x[j] += push
						q[i] += push*.98
						q[j] += push*.98

func collide_sleeve(sheet: Array, normals: PackedVector3Array, s: float):
	var first: int = sheet[0]
	var columns: int = sheet[1]
	var side: int = sheet[4]
	var turn := roots[root[first]].turn
	for row in range(1,sheet[2]):
		for c in columns:
			var i := first+row*columns+c
			for part in [WAIST,CHEST,BUST,HIPS]: press(i,part,.1*s)
			for part in [FORE_L+side,HAND_L+side]:
				var push := press_inside(x[i],part,turn*normals[c],.1*s)
				if push==Vector3.ZERO: continue
				x[i] += push
				q[i] += push*.92

# ------------------------------------------------------------------ bones

func between(a: Vector3, b: Vector3) -> Basis:
	var axis := a.cross(b)
	var l := axis.length()
	if l<.000001: return Basis.IDENTITY
	return Basis(axis/l,atan2(l,a.dot(b)))

func write(rig: Skeleton3D):
	for index in sheets.size():
		var sheet: Array = sheets[index]
		var rest_frames: Array[Basis] = frames[index]
		var k := 0
		for row in sheet[2]-1:
			for c in sheet[1]:
				turns[sheet[0]+k] = sheet_frame(shown,sheet[0],sheet[1],row,c)*rest_frames[k]
				k += 1
	var inverse := rig.global_transform.affine_inverse()
	var flat := inverse.basis.orthonormalized()
	var local: Array[Transform3D] = []
	for r in roots:
		var pose := rig.get_bone_global_pose(r.bone)
		local.append(Transform3D(pose.basis.orthonormalized(),pose.origin))
	for i in count:
		var b := bone[i]
		if b<0: continue
		var above := parent[i]
		if kind[i]>=TAIL:
			var base: Basis = turns[above] if above>=0 else roots[root[i]].turn
			var way := shown[aim[i]]-shown[i]
			turns[i] = between(base*(rest[aim[i]]-rest[i]),way)*base
		var up: Basis = local[root[i]].basis if above<0 else flat*turns[above]
		var from: Vector3 = local[root[i]].origin if above<0 else inverse*shown[above]
		var back := up.transposed()
		rig.set_bone_pose_rotation(b,(back*(flat*turns[i])).get_rotation_quaternion())
		rig.set_bone_pose_position(b,back*(inverse*shown[i]-from))
