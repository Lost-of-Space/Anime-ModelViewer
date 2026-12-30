extends RefCounted

# Reads what hangs on a model: which bones form a skirt, a sleeve or a cape, and which
# are single strands of hair, ribbons or tails. Authors name these bones as they like,
# so everything is told by the joints between them, by the place where they are sewn on
# and by their shape, not by their names. The built-in model keeps the names it was
# tuned with.
enum {SKIRT,SLEEVE,CAPE,TAIL,LOCK,RIBBON,BOW,PLUME,EAR}
enum {TRUNK,HEAD,ARM,LEG}

# Soft parts of the body itself. They do not hang.
const FLESH := ["胸","おっぱい","尻","臀","足2","ひざ2","乳"]
# The panels of the skirt are drawn outside of their bones. How far, in the lower
# half, by column from the front to the back. Measured on the mesh of the first dress.
const LAYER := [.32,.26,.34,.3,.26,.68,.86,.86]
# Limbs of the first model at the height where they were measured, see thickness().
const LIMBS := [["足D","足"],["ひざD","ひざ"],["腕"],["ひじ"]]
const ENDS := [["足首D","足首"],["足首D","足首"],["手首"],["手首"]]
const THICK := [Vector2(1.02,.86),Vector2(.8,.55),Vector2(.5,.42),Vector2(.42,.34)]
const SEEN := [Vector2(.94,.67),Vector2(.76,.43),Vector2(.48,.42),Vector2(.42,.34)]

var guest := false            # not the built-in model
var bodies := {}              # bone -> rigid body
var hangs := {}               # bones that take part
var ends := {}                # bone -> place of the bone below it that does not hang
# {columns: bones from top to bottom, rows, ring: closed around, kind, side, part,
#  layer: thickness by column}
var sheets: Array[Dictionary] = []
var strands: Array[int] = []  # single bones, every one after the bone above it
# Long plaits of many bones are led by a few knots, the bones between them follow a
# smooth curve: {bones, knots: indices of the bones that are simulated}.
var plaits: Array[Dictionary] = []
var over := {}                # knot -> knot above it
var left := {}                # knot -> how many links are below it
var kinds := {}               # bone of a strand -> kind
var parts := {}               # bone of a strand -> Vector2i(part of the body, side)
var clasps := {}              # bones on the head that hold ribbons
var outline := PackedVector3Array()  # how far hips and thighs reach to all sides
var thick := {}               # limb*2+side -> radii, only where they were measured
var rig: Skeleton3D
var up := {}
var places := PackedVector3Array()

# Vertices are only there while the file is being read.
static func read(skeleton: Skeleton3D, vertices := PackedVector3Array(), ids := PackedInt32Array(), weights := PackedFloat32Array()) -> RefCounted:
	if skeleton.has_meta("weave"): return skeleton.get_meta("weave")
	var w = load("res://living/weave.gd").new()
	w.look(skeleton,vertices,ids,weights)
	skeleton.set_meta("weave",w)
	return w

func bone(names: Array) -> int:
	for key in names:
		var i := rig.find_bone(key)
		if i>=0: return i
	return -1

func under(i: int, top: int) -> bool:
	if top<0: return false
	while i>=0:
		if i==top: return true
		i = rig.get_bone_parent(i)
	return false

func look(skeleton: Skeleton3D, vertices: PackedVector3Array, ids: PackedInt32Array, weights: PackedFloat32Array):
	rig = skeleton
	guest = rig.has_meta("catalog_pmx")
	for i in rig.get_bone_count(): places.append(rig.get_bone_global_rest(i).origin)
	collect()
	for i in hangs:
		var above := rig.get_bone_parent(i)
		if hangs.has(above): up[i] = above
	var runs := cut()
	var used := {}
	for group in gather(runs):
		var sheet := lay(group,runs)
		if sheet.is_empty(): continue
		sheets.append(sheet)
		for column in sheet.columns:
			for i in column: used[i] = true
	sheets.sort_custom(func(a,b): return a.kind*2+a.side<b.kind*2+b.side)
	if guest:
		for run in runs:
			sort_strand(run,used)
			var loose: Array = run.filter(func(i): return not used.has(i))
			if loose.size()==run.size(): loose = tie(run)
			strands.append_array(loose)
	else:
		for i in rig.get_bone_count():
			if not hangs.has(i) or used.has(i): continue
			var key := rig.get_bone_name(i)
			strands.append(i)
			kinds[i] = TAIL if key.begins_with("Skn_B_Hair") else LOCK if "_Hair_" in key else BOW if "鞋飾" in key else RIBBON
	if guest and vertices.size(): measure(vertices,ids,weights)
	rig = null

func collect():
	var influence: PackedFloat32Array = rig.get_meta("skin_influence",PackedFloat32Array())
	var bones := rig.get_bone_count()
	for b in rig.get_meta("pmx_bodies",[]):
		if b.mode!=0 and b.bone<bones and not bodies.has(b.bone): bodies[b.bone] = b
	for i in bodies:
		var key := rig.get_bone_name(i)
		if key.ends_with("錘") or FLESH.any(func(word): return word in key): continue
		# Numbered bumps on thighs and knees keep their round shape, they do not hang.
		if guest and key.length()<6 and key.rstrip("0123456789").trim_prefix("左").trim_prefix("右") in ["足","ひざ","腿","膝"]: continue
		hangs[i] = true
	if not guest: return
	rehang()
	# A bone that moves no skin, and has nothing below it that does, only pulls the
	# strand down.
	if influence.size()==bones:
		var weight := influence.duplicate()
		for i in range(bones-1,-1,-1):
			var above := rig.get_bone_parent(i)
			if above>=0 and above<i: weight[above] += weight[i]
		for i in hangs.keys():
			if weight[i]<.01: hangs.erase(i)
	# Loose bones with stiff ones between them are one strand. A little ornament that
	# carries a whole plait does not swing: the plait does.
	var load_of := {}
	for i in hangs:
		var above: int = i
		while above>=0:
			load_of[above] = load_of.get(above,0)+1
			above = rig.get_bone_parent(above)
	for i in hangs.keys():
		if not hangs.has(i): continue
		var between := []
		var above := rig.get_bone_parent(i)
		while above>=0 and not hangs.has(above):
			between.append(above)
			above = rig.get_bone_parent(above)
		if above<0 or between.is_empty(): continue
		var higher := []
		while above>=0:
			if hangs.has(above): higher.append(above)
			above = rig.get_bone_parent(above)
		if load_of[i]>2*higher.size()+2 or between.size()>3:
			for k in higher: hangs.erase(k)
		else:
			for k in between: hangs[k] = true
	pin_ornaments()
	for i in bones:
		var above := rig.get_bone_parent(i)
		if hangs.has(above) and not hangs.has(i) and places[i].distance_to(places[above])>.05: ends[above] = places[i]

# Now and then a bow is a child of the wrong plait, and only its joint ties it to the right
# one. The joint is what its author looked at.
func rehang():
	var all: Array = rig.get_meta("pmx_bodies",[])
	var mates := {}
	for j in rig.get_meta("pmx_joints",[]):
		var a: int = all[j.a].bone
		var b: int = all[j.b].bone
		if a==b or not hangs.has(a) or not hangs.has(b): continue
		mates.get_or_add(a,[]).append(b)
		mates.get_or_add(b,[]).append(a)
	for i in mates:
		var above := rig.get_bone_parent(i)
		if not hangs.has(above) or mates[i].any(func(k): return under(i,k)): continue
		var best := -1
		for k in mates[i]:
			if k<i and (best<0 or places[k].distance_to(places[i])<places[best].distance_to(places[i])): best = k
		var far := places[above].distance_to(places[i])
		if best<0 or far<2. or places[best].distance_to(places[i])>far*.25: continue
		var stays := rig.get_bone_global_rest(i)
		rig.set_bone_parent(i,best)
		rig.set_bone_rest(i,rig.get_bone_global_rest(best).affine_inverse()*stays)
		rig.reset_bone_pose(i)

# A bow or a clasp on a long plait is tied fast. It goes with the plait as one piece and has
# no life of its own.
func pin_ornaments():
	var order := hangs.keys()
	order.sort()
	var along := {}
	var reach := {}
	for i in order:
		var above := rig.get_bone_parent(i)
		along[i] = along[above]+places[i].distance_to(places[above]) if along.has(above) else 0.
	for k in range(order.size()-1,-1,-1):
		var i: int = order[k]
		reach[i] = maxf(reach.get(i,0.),places[i].distance_to(tip_of(i)))
		var above := rig.get_bone_parent(i)
		if hangs.has(above): reach[above] = maxf(reach.get(above,0.),reach[i]+places[i].distance_to(places[above]))
	for i in order:
		var above := rig.get_bone_parent(i)
		if above<0 or not along.has(above): continue
		# Set beside the strand, small, far down on it, and the strand goes on without it.
		var small: bool = reach[i]<1.3 and along[i]>5.*reach[i]
		var goes_on := false
		for k in rig.get_bone_children(above):
			if k!=i and hangs.has(k) and reach[k]>1.5*reach[i]: goes_on = true
		if small and goes_on or not hangs.has(above): hangs.erase(i)
	pin_roots(reach)

# What grows from the head in several branches has a root that sits on the head: a clasp, a
# knot of ribbons, the parting of a fringe. The root stays put and so do its little parts
# and the loops of a bow. Only the long ends swing.
func pin_roots(reach: Dictionary):
	var top := bone(["頭"])
	for i in reach:
		if not hangs.has(i) or hangs.has(rig.get_bone_parent(i)) or not under(i,top): continue
		var kids := Array(rig.get_bone_children(i)).filter(func(k): return hangs.has(k))
		if kids.size()<2: continue
		var longest := 0.
		var shortest := INF
		for k in kids:
			longest = maxf(longest,reach[k])
			shortest = minf(shortest,reach[k])
		var clasp := kids.size()>3 and shortest<.35*longest
		hangs.erase(i)
		if clasp: clasps[i] = true
		for k in kids:
			var way := end_of(k)-places[i]
			var loop: bool = clasp and reach[k]<2.6 and way.normalized().y>-.85
			if loop or reach[k]<1.2: unhang(k)

func unhang(i: int):
	hangs.erase(i)
	for k in rig.get_bone_children(i): unhang(k)

# The far end of the longest branch below a bone.
func end_of(i: int) -> Vector3:
	var best := places[i]
	for k in rig.get_bone_children(i):
		if not hangs.has(k): continue
		var far := end_of(k)
		if far.distance_to(places[i])>best.distance_to(places[i]): best = far
	return best if best!=places[i] else tip_of(i)

func tip_of(i: int) -> Vector3:
	if ends.has(i): return ends[i]
	if bodies.has(i):
		var far: Vector3 = (bodies[i].center-places[i])*2.
		if not guest or far.length()>.05: return places[i]+far
	var above := rig.get_bone_parent(i) if rig else -1
	return places[i]*2.-places[above] if above>=0 and hangs.has(above) else places[i]+Vector3.DOWN*.3

# Strands from their first bone to the last. Side branches start a strand of their own.
func cut() -> Array:
	var all: Array = rig.get_meta("pmx_bodies",[])
	var tied := {}
	for j in rig.get_meta("pmx_joints",[]):
		var a: int = all[j.a].bone
		var b: int = all[j.b].bone
		if hangs.has(a) and hangs.has(b) and up.get(a,-1)!=b and up.get(b,-1)!=a:
			tied[a] = true
			tied[b] = true
	var below := {}
	var order := hangs.keys()
	order.sort()
	for i in order:
		if up.has(i): below.get_or_add(up[i],[]).append(i)
	var deep := {}
	for i in order:
		var n := 1
		var k: int = i
		while deep.get(k,0)<n:
			deep[k] = n
			if not up.has(k): break
			k = up[k]
			n += 1
	var runs := []
	var starts := order.filter(func(i): return not up.has(i))
	while starts.size():
		var i: int = starts.pop_front()
		var run := [i]
		while below.has(i):
			var next := -1
			var best := -1
			for k in below[i]:
				var worth: int = deep[k]+(1000 if tied.has(k) else 0)
				if worth>best:
					best = worth
					next = k
			for k in below[i]:
				if k!=next: starts.append(k)
			run.append(next)
			i = next
		runs.append(run)
	return runs

# Strands that are held together sideways, in the order they lie next to each other.
func gather(runs: Array) -> Array:
	var run_of := {}
	for n in runs.size():
		for i in runs[n]: run_of[i] = n
	var all: Array = rig.get_meta("pmx_bodies",[])
	var seams := {}
	var seen := {}
	for j in rig.get_meta("pmx_joints",[]):
		var a: int = all[j.a].bone
		var b: int = all[j.b].bone
		var pair := Vector2i(mini(a,b),maxi(a,b))
		if not run_of.has(a) or not run_of.has(b) or run_of[a]==run_of[b] or seen.has(pair): continue
		seen[pair] = true
		var key := Vector2i(mini(run_of[a],run_of[b]),maxi(run_of[a],run_of[b]))
		seams[key] = seams.get(key,0)+1
	var pairs := seams.keys().filter(func(k): return seams[k]>=maxf(2.,mini(runs[k.x].size(),runs[k.y].size())*.5))
	# Nobody has more than two neighbours. Further joints are braces: the closest stay.
	pairs.sort_custom(func(a,b): return gap(runs[a.x],runs[a.y])<gap(runs[b.x],runs[b.y]))
	var near := {}
	for pair in pairs:
		var a: Array = near.get_or_add(pair.x,[])
		var b: Array = near.get_or_add(pair.y,[])
		if a.size()>1 or b.size()>1: continue
		a.append(pair.y)
		b.append(pair.x)
	var groups := []
	seen = {}
	for n in runs.size():
		if seen.has(n) or not near.has(n) or near[n].is_empty(): continue
		var group := [n]
		seen[n] = true
		var k := 0
		while k<group.size():
			for m in near[group[k]]:
				if not seen.has(m):
					seen[m] = true
					group.append(m)
			k += 1
		if group.size()<4: continue
		# Along the hem, from an open end or from the first bone of a ring.
		var open := group.filter(func(m): return near[m].size()==1)
		var line := [group.min() if open.is_empty() else open.min()]
		var next: int = near[line[0]].min()
		while next>=0:
			line.append(next)
			var further := -1
			for m in near[next]:
				if not m in line: further = m
			next = further
		# A ring may be left unsewn at one place.
		var ring := open.is_empty()
		if not ring and line.size()>5:
			var step := 0.
			for c in line.size()-1: step += gap(runs[line[c]],runs[line[c+1]])/(line.size()-1)
			ring = gap(runs[line[0]],runs[line[-1]])<step*1.6
		groups.append({"line":line,"ring":ring})
	return groups

func gap(a: Array, b: Array) -> float:
	var sum := 0.
	var n := mini(a.size(),b.size())
	for i in n: sum += places[a[i]].distance_to(places[b[i]])
	return sum/n

func lay(group: Dictionary, runs: Array) -> Dictionary:
	# Most columns decide how long the sheet is. Longer ones end in a loose strand,
	# shorter ones are continued without a bone.
	var votes := {}
	for n in group.line: votes[runs[n].size()] = votes.get(runs[n].size(),0)+1
	var rows := 0
	for size in votes:
		if rows==0 or votes[size]>votes[rows] or votes[size]==votes[rows] and size>rows: rows = size
	if rows<2: return {}
	var columns := []
	var top := Vector3.ZERO
	var hem := Vector3.ZERO
	for n in group.line:
		var column: Array = runs[n].slice(0,rows)
		columns.append(column)
		top += places[column[0]]/group.line.size()
		hem += places[column[-1]]/group.line.size()
	var at := part_of(rig.get_bone_parent(columns[columns.size()/2][0]))
	# Locks that touch each other are still hair.
	if at.x==HEAD and columns.size()<7: return {}
	var sheet := {"columns":columns,"rows":rows,"ring":group.ring,"kind":CAPE,"side":at.y,"part":at.x,"layer":PackedFloat32Array()}
	if at.x==ARM or at.x==LEG:
		if group.ring: sheet.kind = SLEEVE
	elif at.x==TRUNK and top.y<places[bone(["上半身2","上半身"])].y+.3 and hem.y<places[bone(["下半身"])].y+.6: sheet.kind = SKIRT
	for c in columns.size(): sheet.layer.append(LAYER[mini(c,15-c)] if not guest and columns.size()==15 else .3)
	return sheet

func part_of(i: int) -> Vector2i:
	if under(i,bone(["頭"])): return Vector2i(HEAD,0)
	for k in 2:
		var jp: String = ["左","右"][k]
		if under(i,bone([jp+"腕"])): return Vector2i(ARM,k)
		for name in ["足D","足"]:
			if under(i,rig.find_bone(jp+name)): return Vector2i(LEG,k)
	return Vector2i(TRUNK,0)

func sort_strand(run: Array, used: Dictionary):
	var above := rig.get_bone_parent(run[0])
	var at := part_of(above)
	var a := places[run[0]]
	var tip := tip_of(run[-1])
	var length := places[run[-1]].distance_to(tip)
	for k in range(1,run.size()): length += places[run[k]].distance_to(places[run[k-1]])
	var kind := RIBBON
	# A branch is made of the same stuff as the strand it grows from.
	if kinds.has(above) and kinds[above]!=PLUME: kind = kinds[above]
	elif clasps.has(above): kind = RIBBON
	elif at.x==HEAD:
		var neck := bone(["首","頭"])
		if tip.y>a.y+.35*length: kind = EAR
		elif length>2.6 and tip.y<places[neck].y+.3: kind = TAIL
		else: kind = LOCK
	elif at.x==TRUNK and length>4.5 and run.size()>4 and absf(a.x)<.4 and absf(tip.x)<.15*length and tip.z<a.z-.6*length: kind = PLUME
	for i in run:
		if used.has(i): continue
		kinds[i] = kind
		parts[i] = at

func tie(run: Array) -> Array:
	var n := run.size()
	var length := 0.
	for k in range(1,n): length += places[run[k]].distance_to(places[run[k-1]])
	# As few joints as its length needs. A short lock is one swinging piece.
	var links := clampi(roundi(length/1.1),1,6)
	if n<=links: return run
	var marks := {}
	for j in links: marks[roundi(float(j)*n/links)] = true
	# Whatever is sewn on needs a real point to hang from.
	for k in n:
		for child in rig.get_bone_children(run[k]):
			if hangs.has(child) and (k==n-1 or child!=run[k+1]): marks[k] = true
	var knots := marks.keys()
	knots.sort()
	var result := knots.map(func(k): return run[k])
	for k in result.size():
		left[result[k]] = result.size()-k
		if k>0: over[result[k]] = result[k-1]
	plaits.append({"bones":run,"knots":knots})
	return result

# ------------------------------------------------------------------ measuring

# How thick the limbs are and how far the drawn dress stands off its bones.
func measure(vertices: PackedVector3Array, ids: PackedInt32Array, weights: PackedFloat32Array):
	var limb_of := PackedInt32Array()
	limb_of.resize(places.size())
	limb_of.fill(-1)
	var from := []
	var way := []
	for limb in 4:
		for k in 2:
			var jp: String = ["左","右"][k]
			var a := bone(LIMBS[limb].map(func(n): return jp+n))
			var next: Array = LIMBS[limb+1] if limb%2==0 else ENDS[limb]
			var b := bone(next.map(func(n): return jp+n))
			from.append(places[a] if a>=0 else Vector3.ZERO)
			way.append(places[b]-places[a] if a>=0 and b>=0 else Vector3.UP)
			for name in LIMBS[limb]:
				var i := rig.find_bone(jp+name)
				if i>=0: limb_of[i] = limb*2+k
	for k in 2:
		for name in ENDS:
			for end in name:
				var i := rig.find_bone(["左","右"][k]+end)
				if i>=0: limb_of[i] = -2
	# Twist and helper bones belong to the limb they sit on.
	for i in places.size():
		var above := rig.get_bone_parent(i)
		if hangs.has(i): limb_of[i] = -2
		elif limb_of[i]==-1 and above>=0 and above<i: limb_of[i] = limb_of[above]
	var column_of := {}
	var middles := []
	for n in sheets.size():
		var sheet := sheets[n]
		var middle := Vector3.ZERO
		for c in sheet.columns.size():
			middle += places[sheet.columns[c][-1]]/sheet.columns.size()
			for row in range(sheet.rows/2,sheet.columns[c].size()): column_of[sheet.columns[c][row]] = Vector2i(n,c)
		middles.append(middle)
	var near := []
	var far := []
	for n in 8:
		near.append(PackedFloat32Array())
		far.append(PackedFloat32Array())
	var off := {}
	var hips := bone(["下半身"])
	var middle := places[hips] if hips>=0 else Vector3.ZERO
	var cells := {}
	for v in vertices.size():
		var best := v*4
		for j in range(v*4+1,v*4+4):
			if weights[j]>weights[best]: best = j
		var i := ids[best]
		if limb_of[i] in [0,1] or i==hips or limb_of[i]==-1 and hips>=0 and rig.get_bone_parent(i)==hips:
			# The outermost point of the body for every direction and height.
			var flat := Vector2(vertices[v].x-middle.x,vertices[v].z-middle.z)
			var cell := Vector2i(roundi(flat.angle()/TAU*36.),roundi(vertices[v].y/.25))
			var old = cells.get(cell)
			if old==null or flat.length()>Vector2(old.x-middle.x,old.z-middle.z).length(): cells[cell] = vertices[v]
		if limb_of[i]>=0:
			var n := limb_of[i]
			var d: Vector3 = way[n]
			var p: Vector3 = vertices[v]-from[n]
			var t := p.dot(d)/d.length_squared()
			if t>.1 and t<.4: near[n].append((p-d*t).length())
			elif t>.6 and t<.95: far[n].append((p-d*t).length())
		elif column_of.has(i):
			var key: Vector2i = column_of[i]
			var out: Vector3 = (places[i]-middles[key.x])*Vector3(1.,0.,1.)
			if out.length()>.1: off.get_or_add(key,PackedFloat32Array()).append((vertices[v]-places[i]).dot(out.normalized()))
	outline = PackedVector3Array(cells.values())
	for n in 8:
		var limb := n/2
		var radii: Vector2 = THICK[limb]
		for end in 2:
			var list: PackedFloat32Array = [near,far][end][n]
			if list.size()<12: continue
			list.sort()
			radii[end] *= clampf(list[int(list.size()*.7)]/SEEN[limb][end],.75,1.5)
		thick[n] = radii
	for key in off:
		var list: PackedFloat32Array = off[key]
		list.sort()
		sheets[key.x].layer[key.y] = clampf(list[int(list.size()*.8)],.1,1.)
