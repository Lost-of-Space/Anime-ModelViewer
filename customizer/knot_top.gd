extends MeshInstance3D

const DIR = "res://customizer/source/local/"
const COUNT = 36
const STEP = .01
var fabric := StandardMaterial3D.new()
var flat := ShaderMaterial.new()

func sync_color():
	flat.set_shader_parameter("tint",fabric.albedo_color)

func set_anime_v2(active: bool):
	sync_color()
	material_override=flat if active else fabric
var centers := PackedVector2Array()
var outlines: Array[PackedVector2Array] = []
var height := 1.51
var original: ArrayMesh
var last := []

func _init():
	name = "KnotTop"
	flat.shader=preload("res://volume/anime_v2.gdshader")
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.roughness = .89
	material_override = fabric
	extra_cull_margin = .3

func fit_guest(scene: Node3D, id: int):
	height = 1.492
	var pts := PackedVector3Array()
	for part in scene.get_children():
		if part is MeshInstance3D and ("Skin" in part.name or "Bikini" in part.name or "Swimsuit" in part.name):
			pts.append_array(part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	for j in COUNT:
		var y := height-j*STEP
		var tilt := smoothstep(1.17,1.47,y)
		var x: float = [0.,0.,0.,-.024+.052*tilt,.008+.024*tilt][id]
		var z := -.034*tilt
		var width := .109+.052*smoothstep(1.19,1.32,y)
		var ring := PackedVector2Array()
		for p in pts:
			if absf(p.y-y)<.018 and absf(p.x-x)<width and p.z-z>-.124 and p.z-z<.22:
				ring.append(Vector2(p.x,p.z))
		centers.append(Vector2(x,z))
		outlines.append(Geometry2D.convex_hull(ring))
	rebuild(null,null,0)

func fit_base(rig: Skeleton3D, pattern, ease: int):
	var key := [pattern.shape_key,ease]
	if key==last: return
	last=key
	height=1.506
	rebuild(rig,pattern,ease)

func rebuild(rig: Skeleton3D,pattern,ease: int):
	if not original: original=load(DIR+"knot.res")
	var arrays := original.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	if rig and not skin:
		skin=Skin.new()
		for key in ["UpperChest","Chest","Spine"]:
			var bone := rig.find_bone(key)
			skin.add_bind(bone,rig.get_bone_global_rest(bone).affine_inverse())
	for i in points.size():
		var src := points[i]
		var down := (.749-src.y)*.248
		var y := height-down
		var upper := 1.-smoothstep(.017,.146,down)
		var row := clampi(floori(down/STEP),0,COUNT-2)
		var center := Vector2.ZERO
		var source_axis := -.138*upper+.018
		var raw := Vector2(src.x-.045,src.z-source_axis)
		var ray := raw.normalized()
		var radius := .075
		if rig:
			var f := maxf(0.,(pattern.TOP-y)/pattern.STEP)
			var n := floori(f)
			center.y = -lerpf(pattern.centers[n],pattern.centers[n+1],f-n)
			var angle := atan2(-ray.x,ray.y)
			radius = lerpf(pattern.radius(n,angle),pattern.radius(n+1,angle),f-n)
		else:
			var fraction := down/STEP-row
			center = centers[row].lerp(centers[row+1],fraction)
			radius = lerpf(distance_at(row,ray),distance_at(row+1,ray),fraction)
		var knot := smoothstep(.41,.63,src.x)*smoothstep(.14,.225,down)
		var detail := clampf((raw.length()-.47)*.18,-.005,.022)+.026*knot
		var clearance := .01+ease*(.000055 if rig else .000095)
		var fitted := center+ray*(radius+clearance+detail)
		var shoulder := center+Vector2(raw.x*.272,raw.y*.30)
		fitted=fitted.lerp(shoulder,upper)
		var p := Vector3(fitted.x,y,fitted.y)
		if rig:
			p=Vector3(-p.x,y,-p.z)
			var a := smoothstep(.13,.268,down)
			var b := smoothstep(.268,.39,down)
			bones.append_array(PackedInt32Array([0,1,2,0]))
			weights.append_array(PackedFloat32Array([1.-a,a-b,b,0.]))
		points[i]=p
	for j in range(0,indices.size(),3):
		var a := indices[j]
		var b := indices[j+1]
		var c := indices[j+2]
		var n := (points[c]-points[a]).cross(points[b]-points[a])
		normals[a]+=n
		normals[b]+=n
		normals[c]+=n
	for i in normals.size(): normals[i]=normals[i].normalized()
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TANGENT]=null
	if rig:
		arrays[Mesh.ARRAY_BONES]=bones
		arrays[Mesh.ARRAY_WEIGHTS]=weights
	var fitted_mesh := ArrayMesh.new()
	fitted_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh=fitted_mesh

func distance_at(row: int,ray: Vector2) -> float:
	var center := centers[row]
	var ring := outlines[row]
	for k in range(1,ring.size()):
		var hit = Geometry2D.segment_intersects_segment(center,center+ray*.32,ring[k-1],ring[k])
		if hit!=null: return center.distance_to(hit)
	return .075
