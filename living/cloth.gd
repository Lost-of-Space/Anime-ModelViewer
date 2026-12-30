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
# What hangs where is read by weave.gd, so any model with loose bones is dressed.
const Weave = preload("res://living/weave.gd")
enum {SKIRT,SLEEVE,CAPE,TAIL,LOCK,RIBBON,BOW,PLUME,EAR}
const RATE := 120.
# How far a chain may fold: share of the straight distance over two links.
const FOLD := {SKIRT:.975,SLEEVE:.97,CAPE:.97,PLUME:.98,EAR:.98,TAIL:.965,LOCK:.96,RIBBON:.9,BOW:.86}
const GRAVITY := 12.3
# How far a full run turns long hair back: at the nape and at the ends, in radians.
const ARC := Vector2(.85,-.35)

# Own bend of the family from its root to its tip, in radians per second, then
# damping, share of gravity, resistance of the air. The air is what makes things trail
# behind a movement and then sink: it acts against the room, damping against the body.
const FEEL := {
	SKIRT:[30.,9.6,.37,.6,2.45],
	SLEEVE:[28.,11.,.55,.42,1.55],
	CAPE:[26.,8.5,.42,.6,2.4],
	TAIL:[13.,6.2,.27,.8,1.1],
	LOCK:[19.,8.,.45,.55,2.2],
	RIBBON:[22.,9.,.39,.6,2.1],
	# The bows on her heels: next to no spring, a lot of air.
	BOW:[15.,8.5,.25,.8,7.],
	# The tail of an animal is held, it does not dangle. Ears only quiver.
	PLUME:[17.,6.5,.42,.2,1.9],
	EAR:[34.,21.,.4,.15,1.6]
}

# How far the panel is drawn outside of its bones at a height of the sheet.
static func layer(sheet: Dictionary, row: float, column: int) -> float:
	return sheet.layer[column]*clampf((row+.5)/(sheet.rows*.6),0.,1.)

class Root:
	var bone: int
	var rest: Vector3
	var now: Transform3D
	var turn: Basis
	var hang: Basis
	var calm: Basis           # the same without any wind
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
var sail := PackedFloat32Array()   # hair in front of the shoulders cannot fly back
var middle := PackedFloat32Array() # where the link above the point lies along the strand
var limp := PackedFloat32Array()   # a long ribbon on a limb hangs down however the limb is held
var drop := {}                     # first point of such a ribbon -> turn that lets it hang
var loft := PackedFloat32Array()   # how much the wind lifts it: a long plait is heavy
var debt := 0.
var turns: Array[Basis] = []

# Sewn sheets: [first point, columns, rows with the tip, kind, side, Sheet]
var sheets := []
class Sheet:
	var weave: Dictionary
	var ring := true
	var low := 2          # first row that can reach a thigh
	var shins := 6        # first row that can reach a shin
	var reach := 5.2      # hands further away than this do not touch it
	var iron := 0.        # how much a dense sheet resists small creases
	var held := []        # parts that push it away
	var inside := []      # parts that belong inside of it
var weave
# Where a model is drawn closer to the body than the solid parts are thick, the parts
# leave it there: point*SOLIDS+part -> how much less they push. Empty: all fits.
var slack := {}
var touched := {}                  # point of a strand -> parts it meets
var sweeps := 1                    # long dresses need another look at their threads
var riders := {}                   # point of a strand sewn to a sheet -> where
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
var thick := [Vector2(1.02,.86),Vector2(1.02,.86),Vector2(.8,.55),Vector2(.8,.55),Vector2(.5,.42),Vector2(.5,.42),Vector2(.42,.34),Vector2(.42,.34),Vector2(.4,.36),Vector2(.4,.36),Vector2(1.,1.),Vector2(.86,.86),Vector2(.9,.9),Vector2(.85,.85),Vector2(.55,.55),Vector2(.45,.45),Vector2(1.05,1.05)]

func _ready():
	var rig := get_skeleton()
	var find := func(names: Array) -> int:
		for key in names:
			var i := rig.find_bone(key)
			if i>=0: return i
		return -1
	spine = find.call(["上半身1","上半身"])
	pelvis = find.call(["下半身"])
	chest = find.call(["上半身2","上半身1","上半身"])
	head = find.call(["頭"])
	neck = find.call(["首","頭"])
	for jp in ["左","右"]:
		var leg := Vector3i(find.call([jp+"足D"]),find.call([jp+"ひざD"]),find.call([jp+"足首D"]))
		if leg.x<0 or leg.y<0 or leg.z<0: leg = Vector3i(find.call([jp+"足"]),find.call([jp+"ひざ"]),find.call([jp+"足首"]))
		legs.append(leg)
		arms.append(Vector4i(find.call([jp+"腕"]),find.call([jp+"ひじ"]),find.call([jp+"手首"]),find.call([jp+"中指１",jp+"中指1",jp+"人指１",jp+"人指1",jp+"手首"])))
	# Not a figure this simulation knows how to dress.
	for i in [pelvis,chest,head,legs[0].x,legs[0].y,legs[0].z,legs[1].x,legs[1].y,legs[1].z,arms[0].x,arms[0].y,arms[0].z,arms[1].x,arms[1].y,arms[1].z]:
		if i<0: return
	solid_a.resize(SOLIDS)
	solid_b.resize(SOLIDS)
	solid_r.resize(SOLIDS)
	weave = Weave.read(rig)
	for n in weave.thick: thick[n] = weave.thick[n]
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
	middle.append(clampf((depth+sqrt(depth_weight[above]))*.5,0.,1.) if above>=0 else 0.)
	loft.append(1.)
	limp.append(0.)
	sail.append(1.)
	aim.append(-1)
	kind.append(what)
	fold.append(FOLD[what]*p.distance_to(rest[parent[above]]) if above>=0 and parent[above]>=0 else 0.)
	fat.append(thickness)
	turns.append(Basis.IDENTITY)
	if above>=0 and aim[above]<0: aim[above] = n
	return n

func build(rig: Skeleton3D):
	var body_of: Dictionary = weave.bodies
	var known := {}
	for sheet in weave.sheets: add_sheet(rig,sheet,known)
	# Everything else hangs in single chains.
	for i in weave.strands:
		var above: int = weave.over.get(i,rig.get_bone_parent(i))
		var what: int = weave.kinds[i]
		var p := place(rig,i)
		var tip: Vector3 = weave.tip_of(i)
		var length := 1
		var next: int = i
		while true:
			var child := -1
			for c in rig.get_bone_children(next):
				if weave.hangs.has(c): child = c
			if child<0: break
			next = child
			length += 1
		if weave.left.has(i):
			length = weave.left[i]
			tip = weave.tip_of(next)
		var up: int = known.get(above,-1)
		var level := 0
		var walk := up
		while walk>=0:
			level += 1
			walk = parent[walk]
		var total := level+length
		var thickness: float = body_of[i].size.x*(.5 if what==TAIL else .8) if body_of.has(i) else .1
		if weave.guest: thickness = minf(thickness,.5)
		var n := add(i,p,up,root[up] if up>=0 else root_of(rig,above,what==TAIL),what,float(level)/total,thickness)
		# A side branch stays where it is sewn to its parent.
		if up>=0 and aim[up]!=n: free[n] = 0
		known[i] = n
		if length==1:
			var end := add(-1,tip,n,root[n],what,1.,thickness)
			if weave.guest: meet(end,weave.parts[i])
			else: (tails if what==TAIL else locks).append(end)
		if up>=0:
			if weave.guest: meet(n,weave.parts[i])
			elif what==TAIL: tails.append(n)
			elif what==LOCK: locks.append(n)
			if kind[up]<TAIL or riders.has(up): riders[n] = riders.get(up,up)
			if length==1 and riders.has(n): riders[n+1] = riders[n]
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
	for plait in weave.plaits: braid(rig,plait,known)
	if weave.guest: fit(rig)

# Bones between the knots of a long plait. Each keeps its place beside the curve.
class Plait:
	var bones := PackedInt32Array()
	var points := PackedInt32Array()   # the knots and the tip
	var rest := PackedVector3Array()   # of the bones and the tip
	var knot := PackedInt32Array()     # last knot above the bone
	var share := PackedFloat32Array()  # way to the next one, 0..1
	var aside := PackedVector3Array()
var plaits := {}                       # first point -> Plait

func braid(rig: Skeleton3D, plan: Dictionary, known: Dictionary):
	var p := Plait.new()
	for i in plan.bones:
		p.bones.append(i)
		p.rest.append(place(rig,i))
	p.rest.append(weave.tip_of(plan.bones[-1]))
	var marks: Array = plan.knots.duplicate()
	for k in marks:
		p.points.append(known[plan.bones[k]])
		bone[p.points[-1]] = -1
	p.points.append(p.points[-1]+1)
	marks.append(plan.bones.size())
	for n in marks.size()-1:
		var length := 0.
		for k in range(marks[n],marks[n+1]): length += p.rest[k].distance_to(p.rest[k+1])
		var way := 0.
		for k in range(marks[n],marks[n+1]):
			p.knot.append(n)
			p.share.append(way/maxf(length,.0001))
			p.aside.append(p.rest[k]-curve(rest,p.points,n,p.share[-1]))
			way += p.rest[k].distance_to(p.rest[k+1])
	plaits[p.points[0]] = p

func curve(p: PackedVector3Array, points: PackedInt32Array, n: int, t: float) -> Vector3:
	var a := p[points[n]]
	var b := p[points[n+1]]
	var before_a := p[points[n-1]] if n>0 else a*2.-b
	var after_b := p[points[n+2]] if n+2<points.size() else b*2.-a
	return a.cubic_interpolate(b,before_a,after_b,t)

func write_plait(rig: Skeleton3D, p: Plait, inverse: Transform3D, flat: Basis, up: Basis, from: Vector3, base: Basis):
	var s := scale_now
	var n := p.bones.size()
	var places := PackedVector3Array()
	for k in n:
		var place_now := curve(shown,p.points,p.knot[k],p.share[k])
		places.append(place_now)
	places.append(shown[p.points[-1]])
	for k in n:
		# Turned like the bones above, so far as they are known.
		var next := places[k+1]
		if k+1<n: next += base*p.aside[k+1]*s
		base = between(base*(p.rest[k+1]-p.rest[k]),next-places[k])*base
		if k+1<n: places[k+1] = next
		if p.share[k]==0.: turns[p.points[p.knot[k]]] = base
		var back := up.transposed()
		var here := inverse*places[k]
		rig.set_bone_pose_rotation(p.bones[k],(back*(flat*base)).get_rotation_quaternion())
		rig.set_bone_pose_position(p.bones[k],back*(here-from))
		up = flat*base
		from = here

# Which parts of the body a loose strand of an unknown model can lean on.
func meet(i: int, part: Vector2i):
	var list := []
	var level := rest[i].y
	match part.x:
		Weave.HEAD: list = [SHOULDERS,CHEST,BUST]+([WAIST,HIPS,UPPER_L,UPPER_R] if kind[i]==TAIL else [])
		Weave.ARM: list = [UPPER_L+part.y,FORE_L+part.y]
		Weave.LEG: list = [THIGH_L+part.y,SHIN_L+part.y]
		Weave.TRUNK: list = [HIPS,WAIST,CHEST,BUST,THIGH_L,THIGH_R]
	if part.x!=Weave.LEG and part.x!=Weave.ARM and level<get_skeleton().get_bone_global_rest(legs[0].y).origin.y+1.5:
		list.append_array([THIGH_L,THIGH_R,SHIN_L,SHIN_R].filter(func(p): return not p in list))
	touched[i] = list

# The solid parts are simple, the drawn figure is not. Nothing may be pushed out of the
# place it was drawn in while she stands as she was drawn.
func fit(rig: Skeleton3D):
	var longest := {}
	var along := PackedFloat32Array()
	for i in count:
		along.append(span[i]+(along[parent[i]] if parent[i]>=0 else 0.))
		longest[pin[i]] = maxf(longest.get(pin[i],0.),along[i])
	for i in count: loft[i] = clampf(3.6/maxf(.1,longest[pin[i]]),.2,1.)
	if weave.guest:
		# Models are drawn with their arms spread, and the ribbons along with them.
		weave.rig = rig
		for i in count:
			var on := pin[i]
			if kind[on]!=RIBBON or parent[i]<0 or along[i]<.99*longest[on] or not weave.part_of(roots[root[on]].bone).x in [Weave.ARM,Weave.LEG]: continue
			var way := (rest[i]-rest[on]).normalized()
			if way.y<-.05: drop[on] = Basis(Quaternion(way,Vector3.DOWN))
		weave.rig = null
		for i in count:
			if parent[i]>=0 and drop.has(pin[i]) and not riders.has(i): limp[i] = smoothstep(1.2,3.2,longest[pin[i]])
	var most_front := {}
	for i in count: most_front[pin[i]] = maxf(most_front.get(pin[i],-INF),rest[i].z if parent[i]>=0 else -INF)
	var shoulder := (place(rig,arms[0].x).z+place(rig,arms[1].x).z)*.5
	for i in count: sail[i] = smoothstep(.7,-.1,most_front[pin[i]]-shoulder)
	# A short trimming is sewn to its limb and turns with it.
	for i in touched.keys():
		if longest[pin[i]]<1.2 and touched[i].size()==2: touched.erase(i)
	for sheet in sheets: sweeps = maxi(sweeps,1+int(sheet[2]>13))
	var was := scale_now
	scale_now = 1.
	read_body(rig,true)
	for i in count: x[i] = rest[i]
	for i in touched:
		for part in touched[i]:
			var a := solid_a[part]
			var near := Geometry3D.get_closest_point_to_segment(rest[i],a,solid_b[part])
			var t := near.distance_to(a)/maxf(.001,a.distance_to(solid_b[part]))
			var over := lerpf(solid_r[part].x,solid_r[part].y,t)+fat[i]-rest[i].distance_to(near)
			if over>0.: slack[i*SOLIDS+part] = over
	for index in sheets.size():
		var sheet: Array = sheets[index]
		var info: Sheet = sheet[5]
		for row in range(1,sheet[2]):
			for c in sheet[1]:
				var i: int = sheet[0]+row*sheet[1]+c
				for part in info.held:
					var near := Geometry3D.get_closest_point_to_segment(rest[i],solid_a[part],solid_b[part])
					var over := maxf(solid_r[part].x,solid_r[part].y)+.1-rest[i].distance_to(near)
					if over>0.: slack[i*SOLIDS+part] = over
				for part in info.inside:
					var less := 0.
					while less<1. and press_inside(rest[i],part,outward[index][c],.24-less).length()>.02: less += .06
					if less>0.: slack[i*SOLIDS+part] = less
	scale_now = was

func add_sheet(rig: Skeleton3D, plan: Dictionary, known: Dictionary):
	var first := count
	var rows: int = plan.rows
	var columns: int = plan.columns.size()
	var what: int = plan.kind
	var ring: bool = plan.ring
	var middle := Vector3.ZERO
	for row in rows+1:
		for c in columns:
			var line: Array = plan.columns[c]
			var i: int = line[mini(row,line.size()-1)]
			var p := place(rig,i)
			if row>=line.size(): p += (weave.tip_of(i)-p)*(row-line.size()+1)
			var above := -1 if row==0 else first+(row-1)*columns+c
			var n := add(i if row<line.size() else -1,p,above,root_of(rig,rig.get_bone_parent(i),what==CAPE) if row==0 else root[above],what,float(row)/rows,.12)
			if row<line.size(): known[i] = n
			if row==0: middle += p/columns
	var index := sheets.size()
	var info := Sheet.new()
	info.weave = plan
	info.ring = ring
	sheets.append([first,columns,rows+1,what,plan.side,info])
	if weave.guest:
		if what==SKIRT:
			var hip := place(rig,legs[0].x)
			var knee := place(rig,legs[0].y)
			middle = Vector3(hip.x*.5+place(rig,legs[1].x).x*.5,middle.y,lerpf(middle.z,hip.z,0. if ring else 1.))
			info.low = rows
			info.shins = rows+1
			var hem := middle
			for row in range(rows,0,-1):
				var level := 0.
				for c in columns: level += rest[first+row*columns+c].y/columns
				if level<hip.y+1.: info.low = row
				if level<lerpf(hip.y,knee.y,.2): info.shins = row
				if row==rows: hem.y = level
			info.reach = maxf(5.2,(middle.y-hem.y)*.5+2.6)
			info.inside = [THIGH_L,THIGH_R,SHIN_L,SHIN_R]
		elif what==SLEEVE and plan.part==Weave.LEG:
			info.held = [THIGH_L+1-plan.side,SHIN_L+1-plan.side]
			info.inside = [SHIN_L+plan.side]
		elif what==SLEEVE:
			info.held = [WAIST,CHEST,BUST,HIPS]
			info.inside = [FORE_L+plan.side,HAND_L+plan.side]
		elif plan.part==Weave.ARM: info.held = [WAIST,CHEST,BUST,HIPS,THIGH_L,THIGH_R]
		else:
			# Arms rest on a jacket. They would only squeeze it against the chest.
			info.held = [HIPS,WAIST,CHEST,BUST,SHOULDERS]
			for c in columns:
				if rest[first+rows*columns+c].y<place(rig,legs[0].x).y+1. and not THIGH_L in info.held: info.held.append_array([THIGH_L,THIGH_R])
	elif what==SLEEVE:
		info.held = [WAIST,CHEST,BUST,HIPS]
		info.inside = [FORE_L+plan.side,HAND_L+plan.side]
	for row in range(1,rows+1):
		for c in columns if ring else columns-1:
			seams.append(first+row*columns+c)
			seams.append(first+row*columns+(c+1)%columns)
			seam_span.append(rest[seams[-1]].distance_to(rest[seams[-2]]))
			# Pleats in front open easily, the stiff panels around them do not.
			seam_least.append((.75 if what==SKIRT else .88)*seam_span[-1])
			seam_give.append(2. if what==SKIRT and not weave.guest and (c<2 or c>12) else 1.02)
	if weave.guest and what!=SLEEVE:
		var links := 0.
		for n in rows*columns: links += span[first+columns+n]/(rows*columns)
		info.iron = clampf(1.-links/.9,0.,.6)
	var normals := PackedVector3Array()
	var axis := Vector3.DOWN
	if what!=SKIRT:
		axis = Vector3.ZERO
		for c in columns: axis += rest[first+rows*columns+c]-rest[first+c]
		axis = axis.normalized()
	for c in columns:
		var a := rest[first+(rows-1)*columns+after(c,columns,ring)]-rest[first+(rows-1)*columns+ahead(c,columns,ring)]
		var n := a.cross(axis).normalized()
		if n.dot(rest[first+c]-middle)<0.: n = -n
		normals.append(n)
		if what==SKIRT:
			# The trailing panels catch the air. Pleats above the knees stay close.
			for row in range(1,rows+1):
				exposure[first+row*columns+c] = smoothstep(.5,-.82,n.z)
	outward[index] = normals
	if what==SKIRT and weave.guest:
		# In front the cloth opens for a leg. A narrow skirt also has to let two legs
		# take a long step, so it gives as much as the step needs at that height.
		var across := columns if ring else columns-1
		var hip := place(rig,legs[0].x).y
		for row in rows:
			var from := seam_span.size()-(rows-row)*across
			var around := 0.
			for e in across: around += seam_span[from+e]
			var level := 0.
			for c in columns: level += rest[first+(row+1)*columns+c].y/columns
			var need := clampf((2.6*maxf(0.,hip-level)+4.4*thick[THIGH_L].x)/around,1.04,2.) if ring else 1.04
			for e in across:
				var open := smoothstep(.45,.85,(normals[e]+normals[(e+1)%columns]).normalized().z)
				seam_give[from+e] = maxf(need,lerpf(1.04,1.8,open))
	var rest_frames: Array[Basis] = []
	for row in rows:
		for c in columns: rest_frames.append(sheet_frame(rest,first,columns,row,c,ring).transposed())
	frames[index] = rest_frames

# Neighbours along the hem. An open sheet ends at its sides.
func after(c: int, columns: int, ring: bool) -> int:
	return (c+1)%columns if ring else mini(c+1,columns-1)

func ahead(c: int, columns: int, ring: bool) -> int:
	return (c+columns-1)%columns if ring else maxi(c-1,0)

func sheet_frame(p: PackedVector3Array, first: int, columns: int, row: int, c: int, ring: bool) -> Basis:
	var i := first+row*columns+c
	var below := first+(row+1)*columns
	var up := (p[i]-p[i+columns]).normalized()
	var side := p[below+after(c,columns,ring)]-p[below+ahead(c,columns,ring)]
	side = side.slide(up).normalized()
	return Basis(side,up,side.cross(up))

# ------------------------------------------------------------------ solid body

func read_body(rig: Skeleton3D, resting := false):
	var frame := Transform3D.IDENTITY if resting else rig.global_transform
	var pose := rig.get_bone_global_rest if resting else rig.get_bone_global_pose
	var at := func(i: int) -> Vector3: return frame*pose.call(i).origin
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
		solid_b[HAND_L+k] = palm+(palm-wrist)*1.15 if arms[k].w!=arms[k].z else wrist+(wrist-elbow)*.35
	var hips: Basis = (frame.basis*pose.call(pelvis).basis).orthonormalized()
	var trunk: Basis = (frame.basis*pose.call(chest).basis).orthonormalized()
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
	for i in SOLIDS: solid_r[i] = thick[i]*s

# Pushes a point straight away from a limb.
func press(i: int, part: int, extra: float, most := INF):
	var a := solid_a[part]
	var d := solid_b[part]-a
	var p := x[i]
	var t := clampf((p-a).dot(d)/maxf(d.length_squared(),.000001),0.,1.)
	var way := p-a-d*t
	var r := lerpf(solid_r[part].x,solid_r[part].y,t)+extra
	var gap := way.length_squared()
	if gap>=r*r or gap<.0000001: return
	gap = sqrt(gap)
	var push := way*(minf(r-gap,most)/gap)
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
			r.calm = r.hang
			# Airflow lifts the hair at the nape first, the curls catch up
			# through the strand constraints. A sideways pull bends it sideways.
			var axis := Vector3.UP.cross(flow)
			if axis.length_squared()>.0001:
				r.hang = Basis(axis.normalized(),.29*lift_pressure)*r.hang
		elif r.bone==spine or weave.guest and r.bone==rig.get_bone_parent(spine): r.hang = Basis(r.turn.get_rotation_quaternion().slerp(hips.get_rotation_quaternion(),.6))
	var gust := Vector3.UP.cross(flow)
	if gust.length_squared()>.0001: gust = gust.normalized()
	else: gust = Vector3.RIGHT
	for i in count:
		var r := roots[root[i]]
		if parent[i]<0: goal[i] = r.now.origin+r.turn*(rest[i]-r.rest)*scale_now
		elif kind[i]==TAIL:
			# Running, long hair rises from the nape in an arc and its ends hang down from
			# there. It is not a flag that stands straight out in the wind.
			var bow := sail[i]*lift_pressure*lerpf(.8,1.,loft[i])*(ARC.x+(ARC.y-ARC.x)*middle[i])
			goal[i] = goal[parent[i]]+Basis(gust,bow)*(r.calm*(rest[i]-rest[parent[i]]))*scale_now
		elif limp[i]>0.: goal[i] = goal[pin[i]]+Basis(r.hang.get_rotation_quaternion().slerp((level*drop[pin[i]]).get_rotation_quaternion(),limp[i]))*(rest[i]-rest[pin[i]])*scale_now
		else: goal[i] = goal[pin[i]]+r.hang*(rest[i]-rest[pin[i]])*scale_now
	for index in sheets.size():
		if sheets[index][3]==SKIRT: lay_over_legs(rig,sheets[index],outward[index],hips)
	for i in riders: goal[i] = goal[riders[i]]+turns[riders[i]]*(rest[i]-rest[riders[i]])*scale_now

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
		# Whichever knee is higher leads. While they change places, both do.
		var first_knee: Vector3 = over[0][c]
		var other: Vector3 = over[1][c]
		var ahead_by := first_knee.length()-other.length()
		var high := other.lerp(first_knee,smoothstep(-.3,.3,ahead_by))
		var low := other if ahead_by>0. else first_knee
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
		for row in range(sheet[5].low,sheet[2]):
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
		var pull := (g-p)*stiff[i]+pulls[root[i]]*(sag[i]*(1.-limp[i]))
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
				# Vertical motion is less damped than forward travel, so the ends
				# float over each footfall.
				pull.y += depth*step.y/h*wind*.47*draught
			SKIRT:
				var edge := depth*exposure[i]
				var rise := clampf(motion.y,-1.6,1.6)
				# It flies up when she pushes off and sinks while she is in the air.
				pull.y += edge*lift_pressure*(3.-rise*34.)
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
			for row in range(sheet[5].low,sheet[2]):
				var i: int = sheet[0]+row*sheet[1]+c
				var by := (led[i]-x[i])*carried
				x[i] += by
				q[i] += by
	for n in sweeps: hold(s)
	for sheet in sheets:
		if sheet[5].iron>0.: smooth(sheet)
	collide()
	for n in sweeps: hold(s)
	for i in count:
		off_a[i] = off_b[i]
		off_b[i] = x[i]-led[i]

# Many short links crumple like foil. Cloth bends in wide folds: every point keeps to
# what its neighbours do, so the cut of the dress stays.
func smooth(sheet: Array):
	var first: int = sheet[0]
	var columns: int = sheet[1]
	var info: Sheet = sheet[5]
	var away := PackedVector3Array()
	for n in columns*sheet[2]: away.append(x[first+n]-led[first+n])
	for row in range(1,sheet[2]):
		for c in columns:
			var n: int = row*columns+c
			var mean := away[row*columns+after(c,columns,info.ring)]+away[row*columns+ahead(c,columns,info.ring)]+away[n-columns]
			mean = (mean+away[n+columns])*.25 if row<sheet[2]-1 else mean/3.
			var by := (mean-away[n])*info.iron
			x[first+n] += by
			q[first+n] += by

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
				# A strand bent as far as it goes rubs against itself. Without that a short
				# end can circle there for ever.
				if weave.guest: q[i] += ((x[i]-q[i])-(x[above]-q[above]))*.25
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
	for i in touched:
		if free[i]==0: continue
		# Short links give way little by little, or they would tremble between two duties.
		for part in touched[i]: press(i,part,(fat[i]-slack.get(i*SOLIDS+part,0.))*s,.3*span[i]*s)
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
	var info: Sheet = sheet[5]
	var turn := roots[root[first]].hang
	var ways := PackedVector3Array()
	for c in columns: ways.append(turn*normals[c])
	# Hands and sleeves press from the outside, but only when they are near.
	var half: int = first+(sheet[2]/2-1)*columns
	var middle := (x[half]+x[half+columns/2])*.5
	for part in [FORE_L,FORE_R,HAND_L,HAND_R]:
		var firm_hand: float = brush[(part-FORE_L)%2]
		if firm_hand<.02: continue
		var reach := info.reach*s
		if solid_b[part].distance_to(middle)>reach+solid_a[part].distance_to(solid_b[part]): continue
		var dents := {}
		for n in range(mini(2,info.low)*columns,sheet[2]*columns):
			var push := press_inside(x[first+n],part,-ways[n%columns],(.06+layer(info.weave,n/float(columns),n%columns))*s,1.2).limit_length(.2*s)*firm_hand
			if push==Vector3.ZERO: continue
			# Fabric gives way as a soft dent, not at a single point.
			var row := n-n%columns
			for m in [[n,1.],[row+after(n%columns,columns,info.ring),.45],[row+ahead(n%columns,columns,info.ring),.45],[n-columns,.4],[n+columns,.6]]:
				if m[0]>=sheet[2]*columns: continue
				if weave.guest:
					# On a dense cloth the pushes of many neighbours would add up to a jump.
					if push.length()*m[1]>dents.get(m[0],Vector3.ZERO).length(): dents[m[0]] = push*m[1]
					continue
				x[first+m[0]] += push*m[1]
				q[first+m[0]] += push*m[1]
		for n in dents:
			x[first+n] += dents[n]
			# It also drags along the hand instead of bouncing on it.
			q[first+n] += dents[n]+(x[first+n]-q[first+n]-dents[n])*.3
	var fitted := slack.is_empty()
	for row in range(info.low,sheet[2]):
		for c in columns:
			var i := first+row*columns+c
			var j := first+row*columns+after(c,columns,info.ring)
			var normal := ways[c]
			var between := (normal+ways[(c+1)%columns]).normalized()
			var firm := .3*s*(1.-.9*maxf(lap[c],lap[(c+1)%columns])) if lap.size()==columns else .3*s
			for leg in 2:
				# Cloth behind the other leg cannot reach this one.
				var side := (1. if leg==0 else -1.)*normals[c].x
				if side<-.75: continue
				for part in ([THIGH_L+leg,SHIN_L+leg] if row>=info.shins else [THIGH_L+leg]):
					var less: float = 0. if fitted else slack.get(i*SOLIDS+part,0.)
					var push := press_inside(x[i],part,normal,(.24-less)*s).limit_length(firm)
					if push!=Vector3.ZERO:
						x[i] += push
						q[i] += push*.98
					if i==j: continue
					if not fitted: less = maxf(less,slack.get(j*SOLIDS+part,0.))
					push = press_inside((x[i]+x[j])*.5,part,between,(.2-less)*s).limit_length(firm)
					if push!=Vector3.ZERO:
						x[i] += push
						x[j] += push
						q[i] += push*.98
						q[j] += push*.98

func collide_sleeve(sheet: Array, normals: PackedVector3Array, s: float):
	var first: int = sheet[0]
	var columns: int = sheet[1]
	var info: Sheet = sheet[5]
	var fitted := slack.is_empty()
	for row in range(1,sheet[2]):
		for c in columns:
			var i := first+row*columns+c
			for part in info.held: press(i,part,(.1 if fitted else .1-slack.get(i*SOLIDS+part,0.))*s)
			for part in info.inside:
				var push := press_inside(x[i],part,roots[root[i]].turn*normals[c],(.1 if fitted else .1-slack.get(i*SOLIDS+part,0.))*s)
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
				turns[sheet[0]+k] = sheet_frame(shown,sheet[0],sheet[1],row,c,sheet[5].ring)*rest_frames[k]
				k += 1
	var inverse := rig.global_transform.affine_inverse()
	var flat := inverse.basis.orthonormalized()
	var local: Array[Transform3D] = []
	for r in roots:
		var pose := rig.get_bone_global_pose(r.bone)
		local.append(Transform3D(pose.basis.orthonormalized(),pose.origin))
	for i in count:
		var above := parent[i]
		if plaits.has(i):
			write_plait(rig,plaits[i],inverse,flat,local[root[i]].basis if above<0 else flat*turns[above],
				local[root[i]].origin if above<0 else inverse*shown[above],roots[root[i]].turn if above<0 else turns[above])
		var b := bone[i]
		if b<0: continue
		if kind[i]>=TAIL:
			var base: Basis = turns[above] if above>=0 else roots[root[i]].turn
			var way := shown[aim[i]]-shown[i]
			turns[i] = between(base*(rest[aim[i]]-rest[i]),way)*base
		var up: Basis = local[root[i]].basis if above<0 else flat*turns[above]
		var from: Vector3 = local[root[i]].origin if above<0 else inverse*shown[above]
		var back := up.transposed()
		rig.set_bone_pose_rotation(b,(back*(flat*turns[i])).get_rotation_quaternion())
		rig.set_bone_pose_position(b,back*(inverse*shown[i]-from))
