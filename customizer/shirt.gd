extends Node3D

# Lengths are in skeleton metres. Adding length extends the pattern past
# the previous hem, leaving the shoulder, elbow and fasteners in place.
const U = 56
const STRIDE = U+1
const STEP = .012
const FIRST = .087
const PITCH = .057
const CUFF = .034
const MAX_BUTTONS = 10
const ALL = (1<<MAX_BUTTONS)-1

var buttons: Array[MeshInstance3D] = []
var opening := PackedFloat32Array()
var collar := MeshInstance3D.new()
var lapels := ImmediateMesh.new()
var facing := StandardMaterial3D.new()
var v := {}
var length := .43
var count := 0
var mask := 0
var initialized := false

func _ready():
	var stud := CylinderMesh.new()
	stud.height = .004
	stud.top_radius = .0062
	stud.bottom_radius = .0064
	stud.radial_segments = 16
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("e6b975")
	brass.roughness = .28
	brass.metallic = .54
	stud.material = brass
	for i in MAX_BUTTONS:
		var button := MeshInstance3D.new()
		button.mesh = stud
		button.hide()
		buttons.append(button)
		opening.append(0.)
		add_child(button)
	facing.cull_mode = BaseMaterial3D.CULL_DISABLED
	facing.roughness = .76
	collar.mesh = lapels
	add_child(collar)

static func pattern_length(setting: int) -> float:
	return .437+setting*.00126

static func button_count(setting: int) -> int:
	return clampi(floori((pattern_length(setting)-FIRST-.029)/PITCH)+1,1,MAX_BUTTONS)

func fit(values: Dictionary, color: Color):
	v = values
	length = pattern_length(v.shirt_length)
	count = button_count(v.shirt_length)
	mask = v.fasteners
	facing.albedo_color = color.darkened(.18)
	for i in MAX_BUTTONS:
		buttons[i].visible = i<count
		if not initialized: opening[i] = float((mask>>i)&1)
	initialized = true

func hit(camera: Camera3D, mouse: Vector2) -> int:
	if not visible: return -1
	var best := 13.
	var found := -1
	for i in count:
		var button := buttons[i]
		var p := button.global_position
		if camera.is_position_behind(p) or button.global_basis.y.dot(camera.global_position-p)<=0.: continue
		var dist := camera.unproject_position(p).distance_to(mouse)
		if dist<best:
			best = dist
			found = i
	return found

func gap(s: float) -> float:
	var k := clampf((s-FIRST)/PITCH,0.,count-1.)
	var i := floori(k)
	var amt := lerpf(opening[i],opening[mini(i+1,count-1)],smoothstep(0.,1.,k-i))
	# A single open button makes a small lens-shaped gap. Adjacent open
	# buttons let the two front edges fall farther to either side.
	var room := .103
	for n in count:
		room = minf(room,.103*opening[n]+.55*absf(s-FIRST-PITCH*n))
	return .026*(1.-smoothstep(0.,FIRST,s))+amt*room*smoothstep(-.04,.115,s)

# Cross sections are cached in bind space; posing does not reslice the mesh.
var shape_key := PackedFloat32Array()
var contours: Array[PackedFloat32Array] = []
var centers := PackedFloat32Array()
const SLICES = 50
const TOP = 1.5004

func measure(form: MeshInstance3D):
	var weights := PackedFloat32Array()
	for i in form.get_blend_shape_count(): weights.append(form.get_blend_shape_value(i))
	if shape_key==weights: return
	shape_key = weights
	var mesh := form.mesh
	var base: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points := base.duplicate()
	var targets := mesh.surface_get_blend_shape_arrays(0)
	for i in weights.size():
		if weights[i]<=0.: continue
		var shape: PackedVector3Array = targets[i][Mesh.ARRAY_VERTEX]
		var relative: bool = mesh.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_RELATIVE
		for k in points.size():
			points[k] += (shape[k] if relative else shape[k]-base[k])*weights[i]
	var bins := []
	for j in SLICES: bins.append(PackedVector2Array())
	for p in points:
		var row := roundi((TOP-p.y)/STEP)
		if row<0 or row>=SLICES: continue
		# Terminate the torso at the armhole in the T-pose.
		var limit: float = .151+v.shoulders*.00019
		if row<11 and absf(p.x)>limit: continue
		if absf(p.x)>.21: continue
		for j in range(maxi(0,row-1),mini(row+2,SLICES)):
			bins[j].append(Vector2(p.x,p.z))
	contours.clear()
	centers.clear()
	for j in SLICES:
		var hull := Geometry2D.convex_hull(bins[j])
		var low := 0.
		var high := 0.
		for p in hull:
			low=minf(low,p.y)
			high=maxf(high,p.y)
		var center := Vector2(0.,(low+high)*.5)
		centers.append(center.y)
		var radii := PackedFloat32Array()
		for i in U:
			var ray := Vector2.from_angle(TAU*i/U-PI*.5)
			var r := .035
			for k in range(1,hull.size()):
				var hit = Geometry2D.segment_intersects_segment(center,center+ray*.4,hull[k-1],hull[k])
				if hit!=null:
					r = center.distance_to(hit)
					break
			radii.append(r)
		contours.append(radii)
	# Smooth the pattern, preserving clearance across sharp changes in slope.
	var raw := contours.duplicate()
	for j in range(2,SLICES-2):
		var row := PackedFloat32Array()
		for i in U:
			var avg := 0.
			for k in range(j-2,j+3):
				avg += (raw[k][(i+U-1)%U]+2.*raw[k][i]+raw[k][(i+1)%U])*.05
			row.append(maxf(raw[j][i]-.002,avg+.001))
		contours[j]=row

func radius(row: int, angle: float) -> float:
	var f := fposmod(angle/TAU*U,U)
	var i := floori(f)%U
	return lerpf(contours[row][i],contours[row][(i+1)%U],f-floorf(f))

func body(part,hips: Transform3D,spine: Transform3D,chest: Transform3D,neck: Transform3D,dt: float):
	if contours.is_empty(): return
	for i in MAX_BUTTONS:
		opening[i] = lerpf(opening[i],float((mask>>i)&1),1.-exp(-19.*dt))
	part.resample(ceili(length/STEP))
	part.mat.set_shader_parameter("panel_length",length)
	var ease: float = .006+maxf(0.,v.ease)*.00016+minf(0.,v.ease)*.000035
	var waist_at: float = .389-v.legs*.00062
	var bend := spine.basis.y.angle_to(chest.basis.y)
	for j in part.rows+1:
		var s: float = j*length/part.rows
		var row := s/STEP
		var n := floori(row)
		var z0 := lerpf(centers[n],centers[n+1],row-n)
		var rest := Vector3(0.,TOP-s,z0)
		var b := smoothstep(.151,waist_at,s)
		var lower := smoothstep(waist_at,waist_at+.09,s)
		var basis := chest.basis.slerp(spine.basis,b).slerp(hips.basis,lower)
		var center := chest*(rest-Vector3(0.,1.34925,-.01396))
		center = center.lerp(neck*(rest-Vector3(0.,1.48838,.02638)),1.-smoothstep(0.,.15,s))
		center = center.lerp(spine*(rest-Vector3(0.,TOP-waist_at,-.026)),b)
		center = center.lerp(hips*(rest-Vector3(0.,TOP-waist_at-.06024,-.01214)),lower)
		var belt := smoothstep(waist_at-.145,waist_at-.042,s) if v.bottom!=3 and length>waist_at-.05 else 0.
		var flare := smoothstep(waist_at-.065,waist_at+.19,s)
		var aperture := gap(s)
		var front := radius(n,0.)+ease
		var first_angle := asin(clampf((aperture-.011)/front,-.94,.94))
		for i in STRIDE:
			var a := lerpf(first_angle,TAU-first_angle,float(i)/U)
			var r := lerpf(radius(n,a),radius(n+1,a),row-n)+ease
			var side := absf(sin(a))
			var hem: float = .119+v.waist*.00017*(1.-flare)+flare*(.118+v.hips*.00018+v.flare*.00027)
			if v.bottom==2: hem = .12+flare*.076
			r = lerpf(r,maxf(r,hem-.008*(1.-side)+cos(a)*(.006+.016*flare)),belt)
			var waist_fold := exp(-pow((s-waist_at+.087)/.078,2.))
			var diagonal := sin(94.*s+side*5.+sin(a)*.8)
			var fold := waist_fold*side*(.0035+.009*bend)*diagonal
			fold += (.002+.003*flare)*sin(a*11.+s*5.)*smoothstep(.19,.36,s)
			r += fold*smoothstep(.02,.07,absf(sin(a))*r)
			var x := sin(a)*r
			var z := -cos(a)*r
			if i<2: z-=.0035*(1.-i*.5)
			var tail := smoothstep(length-.085,length,s)*.026*pow(side,4.)
			part.vertices[j*STRIDE+i] = center+basis*Vector3(x,tail,z)
	metric_uv(part)

func metric_uv(part):
	# Measure the width of the placket along the actual surface.
	var uv: PackedVector2Array = part.arrays[Mesh.ARRAY_TEX_UV]
	for j in part.rows+1:
		var row: int = j*STRIDE
		var s: float = length*j/part.rows
		for sign_i in [-1,1]:
			var start: int = row if sign_i==1 else row+U
			var distance := 0.
			for i in U/2+1:
				var p: int = start+sign_i*i
				if i>0: distance += part.vertices[p].distance_to(part.vertices[p-sign_i])
				uv[p] = Vector2(distance,s)
	part.arrays[Mesh.ARRAY_TEX_UV] = uv

func sleeve(part, shoulder: Transform3D,elbow: Transform3D,wrist: Transform3D):
	var a := shoulder.origin
	var b := elbow.origin
	var c := wrist.origin
	var fore := b.distance_to(c)
	var upper := a.distance_to(b)
	var span := upper+fore
	var actual: float = lerpf(.115,span-.012,(v.sleeve_length+100.)*.005)
	var cap := .055
	var total := actual+cap
	part.resample(ceili(total/STEP))
	part.mat.set_shader_parameter("panel_length",total)
	var top := (b-a).normalized()
	var bottom := (c-b).normalized()
	for j in part.rows+1:
		var s: float = total*j/part.rows
		var t := s-cap
		var blend := smoothstep(upper-.064,upper+.064,t)
		var center := a+top*minf(upper,t)+bottom*maxf(0.,t-upper)
		var axis := -top.lerp(bottom,blend).normalized()
		var right := axis.cross(shoulder.basis.z)
		if right.length_squared()<.001: right = axis.cross(shoulder.basis.x)
		right = right.normalized()
		var front := right.cross(axis)
		var radius: float = .069+v.biceps*.00007+v.ease*.00005
		radius = lerpf(radius,.051+v.ease*.00005,smoothstep(.028,upper,t))
		radius = lerpf(radius,.039+v.ease*.00004,smoothstep(upper+.035,span,t))
		radius *= lerpf(.12,1.,smoothstep(0.,cap,s))
		var cuff := smoothstep(actual-CUFF-.024,actual-CUFF,t)
		var gather := exp(-pow((actual-t-CUFF-.04)/.033,2.))
		radius = lerpf(radius+.006*gather,maxf(.035,radius*.85),cuff)
		var fold := (1.-cuff)*smoothstep(0.,cap,s)
		for i in STRIDE:
			var angle := TAU*float(i)/U
			var ripple := (.0015+.003*gather)*sin(angle*8.+s*6.)
			ripple += .005*sin(88.*s+angle*2.)*sin(PI*blend)+.003*gather*sin(142.*s-angle)
			part.vertices[j*STRIDE+i] = center+(right*sin(angle)-front*cos(angle))*(radius+ripple*fold)

func edge(part, side: int, s: float, offset: float) -> Vector3:
	var row: float = clampf(s/length*part.rows,0.,part.rows-.0001)
	var start := int(row)*STRIDE+(0 if side==1 else U)
	var p: Vector3 = part.vertices[start].lerp(part.vertices[start+STRIDE],row-int(row))
	for i in U/2:
		start += side
		var q: Vector3 = part.vertices[start].lerp(part.vertices[start+STRIDE],row-int(row))
		var span := p.distance_to(q)
		if span>=offset: return p.move_toward(q,offset)
		offset -= span
		p = q
	return p

func finish(part):
	for i in count:
		var s := FIRST+i*PITCH
		var p := edge(part,1,s,.011)
		var across := p.direction_to(edge(part,1,s,.022))
		var down := p.direction_to(edge(part,1,s+.005,.011))
		var normal := across.cross(down).normalized()
		buttons[i].transform = Transform3D(Basis(across,normal,across.cross(normal)),p+normal*.003)
	# Fold the collar out above the moving panels.
	lapels.clear_surfaces()
	lapels.surface_begin(Mesh.PRIMITIVE_TRIANGLES,facing)
	for side in [-1,1]:
		var last := PackedVector3Array()
		for j in 9:
			var t := float(j)/8.
			var pair := PackedVector3Array()
			for k in 2:
				var s := lerpf(.008,.064+.046*(1.-t),float(k))
				var u := lerpf(.01,.081,t)
				var p := edge(part,side,s,u)
				var n: Vector3 = (edge(part,side,s,u+.004)-p).cross(edge(part,side,s+.004,u)-p).normalized()*side
				pair.append(p+n*(.009+.01*sin(PI*t)))
			if j>0:
				var corners := [last[0],last[1],pair[0],pair[1]]
				var normal: Vector3 = (pair[0]-last[0]).cross(last[1]-last[0]).normalized()*side
				for index in ([0,1,2,1,3,2] if side==1 else [0,2,1,1,2,3]):
					lapels.surface_set_normal(normal)
					lapels.surface_add_vertex(corners[index])
			last = pair
	lapels.surface_end()
