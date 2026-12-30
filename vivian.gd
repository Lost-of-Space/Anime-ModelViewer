extends RefCounted

# This reader targets the fixed PMX 2.0 layout in the original 1.7 archive.
const DIR = "res://Models/Vivian/"
const PATH = DIR + "薇薇安.pmx"
const DIGEST = "c6b0f02794a1cc89a1aeef1e3cc1f5a20891e3c2f25370981dffe1f6b827cc6f"
var f: FileAccess
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var uv := PackedVector2Array()
var ids := PackedInt32Array()
var weights := PackedFloat32Array()
var parts := []
var shapes := {}
var brows := {}

const JOINTS = {
	"全ての親":"Корінь", "操作中心":"Центр керування", "センター":"Центр",
	"グルーブ":"Зсув тулуба", "腰":"Таз", "下半身":"Низ тулуба",
	"上半身":"Тулуб", "上半身1":"Спина", "上半身2":"Груди",
	"首":"Шия", "頭":"Голова", "両目":"Обидва ока", "目":"Око",
	"足":"Стегно", "ひざ":"Коліно", "足首":"Щиколотка", "つま先":"Носок",
	"肩":"Плече", "腕":"Плечова кістка", "ひじ":"Лікоть", "手首":"Зап’ясток"
}

static func display_name(key: String) -> String:
	if JOINTS.has(key): return JOINTS[key]
	if key.left(1) in ["左","右"] and JOINTS.has(key.substr(1)):
		return JOINTS[key.substr(1)] + (" L" if key.begins_with("左") else " R")
	return key

func skip(n: int):
	f.seek(f.get_position()+n)

func string() -> String:
	return f.get_buffer(f.get_32()).get_string_from_utf16()

func vector() -> Vector3:
	return Vector3(f.get_float(), f.get_float(), -f.get_float())

func read_vertices():
	for i in f.get_32():
		vertices.append(vector())
		normals.append(vector())
		uv.append(Vector2(f.get_float(),f.get_float()))
		skip(48) # three additional UV channels
		var mode := f.get_8()
		var count: int = [1,2,4,2][mode]
		for j in 4:
			var index := f.get_16() if j < count else 0
			ids.append(0 if index == 65535 else index)
		if count == 4:
			for j in 4: weights.append(f.get_float())
		else:
			var w := f.get_float() if count == 2 else 1.0
			weights.append_array([w,1.0-w,0,0])
			if mode == 3: skip(36) # linear approximation of SDEF
		skip(4)

func surface(indices: PackedInt32Array) -> Array:
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var coords := PackedVector2Array()
	var bones := PackedInt32Array()
	var influence := PackedFloat32Array()
	var remap := {}
	for i in indices.size():
		var v := indices[i]
		if not remap.has(v):
			remap[v] = points.size()
			points.append(vertices[v])
			directions.append(normals[v])
			coords.append(uv[v])
			for j in 4:
				bones.append(ids[v*4+j])
				influence.append(weights[v*4+j])
		indices[i] = remap[v]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = directions
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = influence
	arrays[Mesh.ARRAY_INDEX] = indices
	parts.append([arrays,remap])
	return arrays

func read_mesh() -> bool:
	read_vertices()
	var indices := PackedInt32Array()
	for i in f.get_32(): indices.append(f.get_16())
	var textures := []
	for i in f.get_32():
		var path := DIR + string().replace("\\","/")
		var img := Image.load_from_file(path)
		if not img: return false
		img.generate_mipmaps()
		textures.append(ImageTexture.create_from_image(img))
	var start := 0
	for i in f.get_32():
		var title := string()
		string()
		var mat := StandardMaterial3D.new()
		mat.resource_name = title
		mat.albedo_color = Color(f.get_float(),f.get_float(),f.get_float(),f.get_float())
		skip(28)
		var flags := f.get_8()
		skip(20)
		var tex := f.get_8()
		skip(4)
		string()
		var n := f.get_32()
		# The additive hair pass duplicates the base geometry.
		if n and mat.albedo_color.a > 0 and title != "髮+":
			if tex < textures.size(): mat.albedo_texture = textures[tex]
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED if flags & 1 else BaseMaterial3D.CULL_BACK
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.25
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			surface(indices.slice(start,start+n))
			parts.back().append(mat)
		start += n
	return true

func read_expressions():
	# The verified PMX has two-byte vertex and bone indices. Japanese names
	# are unique here, while several of the English aliases are duplicates.
	for i in f.get_32():
		var key := string()
		string()
		skip(1)
		var kind := f.get_8()
		var changes := {}
		for j in f.get_32():
			var index := f.get_16()
			var offset := vector()
			if kind==1:
				changes[index] = offset
			elif kind==2:
				var q := Quaternion(-f.get_float(),-f.get_float(),f.get_float(),f.get_float())
				changes[index] = Transform3D(Basis(q.normalized()),offset)
			else: return
		if kind==1: shapes[key] = changes
		else: brows[key] = changes

func raw_vector() -> Vector3:
	return Vector3(f.get_float(),f.get_float(),f.get_float())

func read_physics(rig: Skeleton3D):
	# Display frames in this digest use 16-bit bones and 8-bit morphs.
	for i in f.get_32():
		string()
		string()
		skip(1)
		for j in f.get_32():
			var kind := f.get_8()
			skip(2 if kind==0 else 1)
	var bodies := []
	for i in f.get_32():
		var name := string()
		string()
		var bone := f.get_16()
		var group := f.get_8()
		var mask := f.get_16()
		var shape := f.get_8()
		var size := raw_vector()
		var center := vector()
		var rotation := -vector()
		var mass := f.get_float()
		var drag := f.get_float()
		var damping := f.get_float()
		skip(8)
		var mode := f.get_8()
		bodies.append({ "name":name, "bone":bone, "group":group, "mask":mask, "shape":shape,
			"size":size, "center":center, "rotation":rotation, "mass":mass, "drag":drag,
			"damping":damping, "mode":mode })
	var joints := []
	for i in f.get_32():
		string()
		string()
		skip(1)
		var a := f.get_16()
		var b := f.get_16()
		skip(12)
		var frame := Basis.from_euler(-vector())
		skip(24)
		var lo := raw_vector()
		var hi := raw_vector()
		skip(12)
		var spring := raw_vector()
		joints.append({"a":a,"b":b,"frame":frame,"lo":Vector3(-hi.x,-hi.y,lo.z),
			"hi":Vector3(-lo.x,-lo.y,hi.z),"spring":spring})
	rig.set_meta("pmx_bodies",bodies)
	rig.set_meta("pmx_joints",joints)

# Normals without hard edges for the outlines. They travel as tangents, so the skeleton
# turns them together with the skin.
func smooth_normals() -> PackedVector3Array:
	var meeting := {}
	for i in vertices.size():
		var spot := Vector3i((vertices[i]*2000.).round())
		if not meeting.has(spot): meeting[spot] = PackedInt32Array()
		meeting[spot].append(i)
	var result := normals.duplicate()
	for group in meeting.values():
		if group.size()<2: continue
		for i in group:
			var sum := Vector3.ZERO
			for j in group:
				if normals[i].dot(normals[j])>-.3: sum += normals[j]
			if sum.length()>.01: result[i] = sum.normalized()
	return result

# The face takes its shading from an even egg shape instead of every fold around the
# nose and the mouth, the way faces are drawn.
func round_face():
	var egg := AABB()
	for part in parts:
		if part[2].resource_name!="颜": continue
		egg = AABB(part[0][Mesh.ARRAY_VERTEX][0],Vector3.ZERO)
		for p in part[0][Mesh.ARRAY_VERTEX]: egg = egg.expand(p)
	if not egg.has_volume(): return
	var middle := egg.position+egg.size*Vector3(.5,.5,.12)
	var radius := egg.size*Vector3(.5,.62,.88)
	for part in parts:
		if not part[2].resource_name in ["颜","颜2"]: continue
		var points: PackedVector3Array = part[0][Mesh.ARRAY_VERTEX]
		var directions: PackedVector3Array = part[0][Mesh.ARRAY_NORMAL]
		for i in points.size():
			var way := ((points[i]-middle)/(radius*radius)).normalized()
			# Under the chin the face has to meet the neck.
			directions[i] = directions[i].lerp(way,.88*smoothstep(-.85,-.35,directions[i].y)).normalized()
		part[0][Mesh.ARRAY_NORMAL] = directions

func attach_meshes(rig: Skeleton3D):
	var body := ArrayMesh.new()
	var face := ArrayMesh.new()
	var affected := {}
	for key in shapes: affected.merge(shapes[key])
	# Shapes are stored whole, not as differences. The format packs a normal into two
	# numbers and cannot hold a zero, so differences used to turn the light on her face
	# with every blink.
	face.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var even := smooth_normals()
	round_face()
	for part in parts:
		var moving := false
		for index in part[1]:
			if affected.has(index):
				moving = true
				break
		# Blending would bend these. The face has no hard edges anyway.
		if moving: continue
		var tangents := PackedFloat32Array()
		tangents.resize(part[1].size()*4)
		for i in part[1]:
			var k: int = part[1][i]*4
			tangents[k] = even[i].x
			tangents[k+1] = even[i].y
			tangents[k+2] = even[i].z
			tangents[k+3] = 1.
		part[0][Mesh.ARRAY_TANGENT] = tangents
	for key in shapes: face.add_blend_shape(key)
	for part in parts:
		var arrays: Array = part[0]
		var remap: Dictionary = part[1]
		var facial := false
		for index in remap:
			if affected.has(index):
				facial = true
				break
		var mesh := face if facial else body
		var blends: Array[Array] = []
		if facial:
			for key in shapes:
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
				for index in shapes[key]:
					if remap.has(index): points[remap[index]] += shapes[key][index]
				var blend := []
				blend.resize(Mesh.ARRAY_MAX)
				blend[Mesh.ARRAY_VERTEX] = points
				blend[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
				blends.append(blend)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,blends)
		mesh.surface_set_material(mesh.get_surface_count()-1,part[2])
	var skin := rig.create_skin_from_rest_transforms()
	for mesh in [body,face]:
		var instance := MeshInstance3D.new()
		instance.name = "Face" if mesh==face else "Body"
		instance.mesh = mesh
		instance.skin = skin
		rig.add_child(instance)
		instance.skeleton = NodePath("..")
	rig.set_meta("brow_shapes",brows)

func read_rig() -> Skeleton3D:
	var rig := Skeleton3D.new()
	var positions := PackedVector3Array()
	var parents := PackedInt32Array()
	var appends := []
	for i in f.get_32():
		var title := string().replace(":","_").replace("/","_")
		string()
		if not title or rig.find_bone(title) >= 0: title += "_%d" % i
		rig.add_bone(title)
		positions.append(vector())
		parents.append(f.get_16())
		skip(4)
		var flags := f.get_16()
		skip(2 if flags & 1 else 12)
		if flags & 0x300:
			var source := f.get_16()
			var ratio := f.get_float()
			if flags & 0x100 and source!=65535: appends.append([i,source,ratio])
		if flags & 0x400: skip(12)
		if flags & 0x800: skip(24)
		if flags & 0x2000: skip(4)
		if flags & 0x20:
			skip(10)
			for j in f.get_32():
				skip(2)
				if f.get_8(): skip(24)
	for i in positions.size():
		var parent := parents[i]
		var local := positions[i]
		if parent != 65535:
			rig.set_bone_parent(i,parent)
			local -= positions[parent]
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,local))
	rig.reset_bone_poses()
	rig.set_meta("pmx_appends",appends)
	return rig

func build() -> Skeleton3D:
	if FileAccess.get_sha256(PATH) != DIGEST: return null
	f = FileAccess.open(PATH,FileAccess.READ)
	skip(17)
	for i in 4: string()
	if not read_mesh(): return null
	var rig := read_rig()
	read_expressions()
	read_physics(rig)
	attach_meshes(rig)
	return rig
