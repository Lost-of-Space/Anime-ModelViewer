extends Node3D

const Shirt = preload("res://customizer/shirt.gd")

# Each garment is a set of closed cross sections. UV.y runs from the
# attached edge to the free hem, UV.x starts at the centre back.
const TOPS = ["e0d9f1","78bcb4","dc91ad","494359","fafbff"]
const BOTTOMS = ["393356","1b5956","812e4c","292937"]
const FABRIC = preload("res://customizer/fabric.gdshader")
const U = 56
const V = 16
const STRIDE = U+1

class Piece extends MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var arrays := []
	var surface := ArrayMesh.new()
	var mat := ShaderMaterial.new()
	var upper: bool
	var side: int
	var draggable := true
	var rows := 0
	var split := false
	var previous := PackedVector3Array()
	var ready_motion := false
	var lag := Vector3.ZERO
	var speeds := PackedVector3Array()
	var offsets := PackedVector3Array()

	func _init(is_top: bool, limb: int):
		upper = is_top
		side = limb
		mat.shader = FABRIC
		mat.set_shader_parameter("blouse",upper)
		mat.set_shader_parameter("cuff",side!=0)
		material_override = mat
		mesh = surface
		arrays.resize(Mesh.ARRAY_MAX)
		resample(V)

	func resample(count: int, force := false):
		if rows==count and not force: return
		rows = count
		vertices.resize(STRIDE*(rows+1))
		normals.resize(vertices.size())
		var uv := PackedVector2Array()
		var indices := PackedInt32Array()
		for j in rows+1:
			for i in STRIDE:
				uv.append(Vector2(float(i)/U,float(j)/rows))
				var p := j*STRIDE+i
				if i<U and j<rows:
					indices.append_array(PackedInt32Array([p,p+1,p+STRIDE,p+1,p+STRIDE+1,p+STRIDE]))
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices

	func commit():
		for j in rows+1:
			var row := STRIDE*j
			for i in STRIDE:
				var p := row+i
				var prev := maxi(0,i-1) if split else (i+U-1)%U
				var next := mini(U,i+1) if split else (i+1)%U
				var across := vertices[row+next]-vertices[row+prev]
				var along := vertices[p+STRIDE if j<rows else p]-vertices[p-STRIDE if j>0 else p]
				normals[p] = across.cross(along).normalized()
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		surface.clear_surfaces()
		surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)

var rig: Skeleton3D
var parts: Array[Piece] = []
var v := {}
var picked: Piece
var held := false
var anchor := Vector3.ZERO
var press := Vector2.ZERO
var column := 0
var grip_fraction := 1.
var pull := Vector3.ZERO
var target := Vector3.ZERO
var velocity := Vector3.ZERO
var dirs := PackedVector2Array()
var bones := {}
var shirt := Shirt.new()

func setup(skeleton: Skeleton3D):
	rig = skeleton
	rig.add_child(self)
	add_child(shirt)
	for i in rig.get_bone_count(): bones[rig.get_bone_name(i)] = i
	for upper in [true,false]:
		for side in [0,-1,1]:
			var part := Piece.new(upper,side)
			add_child(part)
			parts.append(part)
	for i in STRIDE:
		var a := TAU*float(i)/U-PI
		dirs.append(Vector2(sin(a),-cos(a)))

func adjust(values: Dictionary):
	var was_shirt = v.get("blouse")==3
	if v.get("blouse")!=values.blouse or v.get("bottom")!=values.bottom:
		release()
		picked = null
		pull = Vector3.ZERO
		velocity = Vector3.ZERO
	v = values.duplicate()
	shirt.visible = v.blouse==3
	var clearance := 0.
	if shirt.visible:
		clearance = .19+.14*smoothstep(-30.,95.,v.shirt_length)
	rig.set_meta("sleeve_clearance",clearance)
	if shirt.visible: shirt.fit(v,Color(TOPS[v.top_color]))
	for part in parts:
		if was_shirt!=shirt.visible or v.get("swing",0)==-100:
			part.ready_motion = false
			part.lag = Vector3.ZERO
			part.speeds.fill(Vector3.ZERO)
		part.split = shirt.visible and part.upper and part.side==0
		if part.upper and was_shirt and not shirt.visible:
			part.resample(V,true)
		part.visible = v.blouse!=2 if part.upper else (v.bottom!=3 and (part.side==0 or v.bottom==2))
		part.draggable = not (not part.upper and part.side==0 and v.bottom==2)
		part.mat.set_shader_parameter("cut",v.blouse if part.upper else v.bottom)
		part.mat.set_shader_parameter("cotton",Color(TOPS[v.top_color] if part.upper else BOTTOMS[v.bottom_color]))

func pose(key: String) -> Transform3D:
	return rig.get_bone_global_pose(bones[key])

func _process(dt: float):
	if v.is_empty(): return
	if picked:
		# Track precisely while held. Allow a small, damped overshoot on release.
		var step := minf(dt,.08)
		var rate := 32. if held else 14.
		var drift := pull-target
		var speed := velocity+rate*drift
		var decay := exp(-rate*step)
		var omega: float = 0. if held else 18.*(1.+v.get("swing",0)*.01)
		var c := cos(omega*step)
		var s := sin(omega*step)/omega if omega>.001 else step
		pull = target+(drift*c+speed*s)*decay
		velocity = (velocity*c-(speed*rate+drift*omega*omega)*s)*decay
		if not held and pull.length_squared()<.0000001 and velocity.length_squared()<.0001:
			picked = null
			pull = Vector3.ZERO
			velocity = Vector3.ZERO
	var hips := pose("Hips")
	var chest := pose("UpperChest")
	var spine := pose("Spine")
	var neck := pose("Neck")
	for part in parts:
		if not part.visible: continue
		if shirt.visible and part.upper:
			if part.side==0:
				shirt.body(part,hips,spine,chest,neck,dt)
			else:
				var side := "Left" if part.side<0 else "Right"
				shirt.sleeve(part,pose(side+"UpperArm"),pose(side+"LowerArm"),pose(side+"Hand"))
			if picked==part: pull_shirt(part)
			sway(part,dt)
		elif part.side!=0:
			limb(part)
		elif part.upper:
			blouse(part,hips,spine,chest,neck)
		else:
			bottom(part,hips,spine)
		part.commit()
		if part.split: shirt.finish(part)

func sway(part: Piece, dt: float):
	var strength: float = 1.+v.get("swing",0)*.01
	if dt<=0. or strength<=0.: return
	# Each strip follows its own moving anchor. A turn drives opposite
	# edges in opposite directions, while the cuff remains near the wrist.
	const N = 8
	const STEP = U/N
	var end := part.rows*STRIDE
	var reset := not part.ready_motion or dt>.1
	if reset:
		part.previous.resize(N+1)
		part.offsets.resize(N+1)
		part.speeds.resize(N+1)
		part.ready_motion = true
	var rate := 7.5 if part.split else 9.5
	var omega := rate*1.95
	var decay := exp(-rate*dt)
	var c := cos(omega*dt)
	var s := sin(omega*dt)/omega
	var inv := global_basis.inverse()
	var local := PackedVector3Array()
	part.lag = Vector3.ZERO
	for i in N+1:
		var k := end+i*STEP
		var p := to_global(part.vertices[k])
		var delta := p-part.previous[i]
		part.previous[i] = p
		if reset or delta.length()>.25:
			part.offsets[i] = Vector3.ZERO
			part.speeds[i] = Vector3.ZERO
		else:
			var x := part.offsets[i]-delta*.66
			var speed := part.speeds[i]+rate*x
			part.offsets[i] = ((x*c+speed*s)*decay).limit_length(.026)
			part.speeds[i] = ((part.speeds[i]*c-(speed*rate+x*omega*omega)*s)*decay).limit_length(1.)
		if part.offsets[i].length_squared()>part.lag.length_squared():
			part.lag = part.offsets[i]
		local.append(inv*part.offsets[i]*strength)
	if part.lag.length_squared()<1e-10: return
	if not part.split or shirt.gap(shirt.length)<.006:
		local[0] = local[0].lerp(local[N],.5)
		local[N] = local[0]
	var ring_points := part.vertices.slice(end)
	for i in STRIDE:
		var sector := mini(i/STEP,N-1)
		var offset := local[sector].lerp(local[sector+1],float(i-sector*STEP)/STEP)
		# Use the current unmodified ring. Feeding last frame's lighting
		# normals back into the spring amplifies tiny wrinkles each frame.
		var radial := (ring_points[i]-ring_points[(i+U/2)%U]).normalized()
		offset -= radial*minf(0.,radial.dot(offset))*.9
		for j in range(part.rows/3,part.rows+1):
			var t := float(j)/part.rows
			var weight := smoothstep(.36,1.,t)
			if not part.split:
				weight *= 1.25-.95*smoothstep(.79,.96,t)
			var k := j*STRIDE+i
			part.vertices[k] += offset*weight

func pull_shirt(part: Piece):
	var row := roundi(grip_fraction*part.rows)
	var index := row*STRIDE+column
	for j in range(maxi(1,row-12),mini(part.rows,row+12)+1):
		var falloff := smoothstep(0.,1.,1.-absf(float(row-j))/12.)*smoothstep(0.,5.,j)
		var joined := not part.split or shirt.gap(shirt.length*j/part.rows)<.006
		for i in STRIDE:
			var distance := absi(i-column)
			if joined: distance = mini(distance,U-distance)
			var weight := exp(-.04*distance*distance)*falloff
			var p := j*STRIDE+i
			part.vertices[p] += (pull+part.normals[index]*pull.length()*.32)*weight

func ring(part: Piece,j: int,center: Vector3,basis: Basis,w: float,d: float,fold: float,count: int):
	var t := float(j)/V
	for i in STRIDE:
		var dir := dirs[i]
		var ripple := fold*cos(TAU*i*count/U)
		var offset := basis*Vector3(dir.x*(w+ripple),0.,dir.y*(d+ripple))
		if picked==part:
			var distance := 1.-dirs[column].dot(dir)
			var weight := exp(-distance*4.)*t*t*t
			var outward := offset.normalized()
			offset += (pull+outward*(pull.length()*.36-minf(0.,outward.dot(pull))))*weight
		part.vertices[STRIDE*j+i] = center+offset

func blouse(part: Piece,hips: Transform3D,spine: Transform3D,chest: Transform3D,neck: Transform3D):
	var girth: float = v.torso*.00016
	var bust: float = v.get("bust_depth",0)*.00032+absf(v.get("bust_curve",0))*.00006
	var shoulder: float = v.shoulders*.00019
	var waist: float = v.waist*.00023
	var end: Vector3 = hips.origin.lerp(spine.origin,.65)-hips.basis.y*v.blouse_length*.00049
	var upper := neck.origin-chest.basis.y*.003
	var fullest := chest.origin+chest.basis*Vector3(0.,v.get("bust_level",0)*.00013,-.046-bust*.5)
	for j in V+1:
		var t := float(j)/V
		var a := smoothstep(0.,.28,t)
		var b := smoothstep(.34,.87,t)
		var collar := smoothstep(0.,.128,t)
		var center := upper.lerp(fullest,minf(1.,t/.345)).lerp(end,maxf(0.,(t-.345)/.655))
		center -= chest.basis.z*(.015*sin(PI*t)+.014*a*(1.-b))
		var w: float = lerpf(.068,.169+shoulder,collar)
		w = lerpf(w,.162+girth+v.get("bust_width",0)*.00009,smoothstep(.13,.35,t))
		w = lerpf(w,.146+waist*(1.-.64*t),b)
		var d: float = lerpf(.06,.116,collar)
		d = lerpf(d,.17+girth+bust*.55,a)
		d = lerpf(d,.14+waist*.35,b)
		var peplum := smoothstep(.73,1.,t)*(.054 if v.blouse==1 else .022)
		var flare := peplum+maxf(0.,v.blouse_length*.00031)*b+maxf(0.,v.hips*.00016)*b
		ring(part,j,center,chest.basis.slerp(spine.basis,b),w+flare,d+flare,.003+.22*peplum,12)

func bottom(part: Piece,hips: Transform3D,spine: Transform3D):
	var waist: float = v.waist*.00017
	var width: float = v.hips*.00021+v.get("seat_width",0)*.000065
	var depth: float = v.get("seat_depth",0)*.00019+v.hips*.0001+absf(v.get("seat_curve",0))*.00005
	var left := pose("LeftLowerLeg").origin
	var right := pose("RightLowerLeg").origin
	var knee := (left+right)*.5
	var top := spine.origin+spine.basis.y*.047
	var end := top.lerp(knee,.76+v.hem*.0019)
	if v.bottom==2: end = hips.origin-hips.basis.y*.196
	var spread := hips.basis.inverse()*(left-right)
	for j in V+1:
		var t := float(j)/V
		var u: float = t*(.75 if v.bottom==2 else 1.+v.hem*.002)
		var hip := smoothstep(.0,.40,u)
		var fall := smoothstep(.12,1.,t) if v.bottom!=2 else 0.
		var center := top.lerp(end,t)
		center += hips.basis.z*lerpf(-.015 if shirt.visible else -.036,.005,hip)
		var w: float = lerpf(.128+waist,.183+width,hip)+fall*(.098+v.flare*.00064+maxf(0.,absf(spread.x)-.16)*.46)
		var d: float = lerpf(.119+waist*.6,.145+depth,hip)+fall*(.08+v.flare*.0005+absf(spread.z)*.46)
		if shirt.visible:
			w -= .017*(1.-hip)
			d -= .025*(1.-hip)
		if v.bottom==2:
			w -= .025*smoothstep(.5,1.,t)
			d -= .062*smoothstep(.52,1.,t)
		var fold := (.007+fall*.012)*smoothstep(.08,.38,t) if v.bottom==0 else .003*hip
		ring(part,j,center,spine.basis.slerp(hips.basis,hip),w,d,fold,14 if v.bottom==0 else 8)

func limb(part: Piece):
	var side := "Left" if part.side<0 else "Right"
	var upper := pose(side+("UpperArm" if part.upper else "UpperLeg"))
	var joint := pose(side+("LowerArm" if part.upper else "LowerLeg"))
	var end := pose(side+("Hand" if part.upper else "Foot"))
	var axis := (upper.origin-joint.origin).normalized()
	var forward := upper.basis.z
	var right := axis.cross(forward).normalized()
	var frame := Basis(right,axis,right.cross(axis))
	for j in V+1:
		var t := float(j)/V
		if part.upper:
			var center := upper.origin.lerp(joint.origin,t*(.58 if v.blouse==0 else .81)-.18)
			var r: float = lerpf(.025,.079,smoothstep(0.,.28,t))-.022*smoothstep(.36,1.,t)+v.biceps*.000083
			if v.blouse==1: r+=.018*sin(PI*t)
			ring(part,j,center,frame,r,r+.004,.003,8)
		else:
			var k: float = t*(1.84+v.hem*.0015)
			var center := upper.origin.lerp(joint.origin,minf(1.,k)).lerp(end.origin,maxf(0.,k-1.))
			var shin := smoothstep(.8,1.2,k)
			var r: float = lerpf(.096+v.thighs*.00009,.076+v.calves*.000064,smoothstep(.44,1.,k))
			r+=v.flare*.00013*smoothstep(1.22,1.74,k)
			r-=.028*(1.-smoothstep(0.,.34,k))
			center.z+=.022*shin
			ring(part,j,center,frame.slerp(end.basis,shin*.48),r*.94,r+.01+.022*(1.-shin),.002,6)

func grab(camera: Camera3D,mouse: Vector2) -> bool:
	var best := INF
	var choice: Piece
	for part in parts:
		if not part.visible or not part.draggable or part.surface.get_surface_count()==0: continue
		var first := part.rows
		if shirt.visible and part.upper: first = ceili(part.rows*.55)
		for j in range(part.rows,first-1,-1):
			var edge := j==part.rows
			if not edge and part.split and shirt.gap(shirt.length*j/part.rows)<.009: continue
			if not edge and not part.split and j%2!=0: continue
			for i in range(0,STRIDE,U if part.split and not edge else 1):
				var k := j*STRIDE+i
				var p := to_global(part.vertices[k])
				if camera.is_position_behind(p): continue
				var toward := camera.global_position-p
				if not edge and (global_basis*part.normals[k]).dot(toward)<0.: continue
				var dist := camera.unproject_position(p).distance_to(mouse)
				if dist>(14. if edge else 7.): continue
				var score := dist+toward.length()*14.
				if score<best:
					best = score
					choice = part
					grip_fraction = float(j)/part.rows
					column = i
					anchor = p
	if not choice: return false
	if choice!=picked:
		pull = Vector3.ZERO
		velocity = Vector3.ZERO
	picked = choice
	press = mouse
	held = true
	return true

func drag(camera: Camera3D,mouse: Vector2):
	var depth := (anchor-camera.global_position).dot(-camera.global_basis.z)
	var world := camera.project_position(mouse,depth)-camera.project_position(press,depth)
	target = (global_basis.inverse()*world).limit_length(.105 if picked.upper else .24)

func release():
	held = false
	target = Vector3.ZERO
