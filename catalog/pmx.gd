extends "res://vivian.gd"

# PMX models vary in index width, deformation bones and available expressions.
var data: PackedByteArray
var pos := 17
var failed := false
var textures := []

func take(n: int) -> int:
	if n<0 or pos+n>data.size():
		failed = true
		return 0
	pos += n
	return pos-n

func number(width := 4) -> int:
	var at := take(width)
	if failed: return 0
	match width:
		1: return data[at]
		2: return data.decode_u16(at)
		_: return data.decode_u32(at)

func real32() -> float:
	var value := data.decode_float(take(4))
	if not is_finite(value) or absf(value)>1000000:
		failed = true
		return 0.
	return value

func vector() -> Vector3:
	return Vector3(real32(),real32(),-real32())

func string() -> String:
	var size := number()
	if size>1048576: failed = true
	var at := take(size)
	if failed: return ""
	var bytes := data.slice(at,at+size)
	return bytes.get_string_from_utf8() if data[9] else bytes.get_string_from_utf16()

func index(width: int) -> int:
	var value := number(width)
	return -1 if value==(1<<(width*8))-1 else value

func texture_for(bytes: PackedByteArray) -> Texture2D:
	if bytes.size()<24: return null
	var img := Image.new()
	var err := ERR_UNAVAILABLE
	match bytes[0]:
		137: err = img.load_png_from_buffer(bytes)
		255: err = img.load_jpg_from_buffer(bytes)
		66: err = img.load_bmp_from_buffer(bytes)
		82: err = img.load_webp_from_buffer(bytes)
	if err!=OK: return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func read_face():
	# Unsupported morphs never invalidate the already parsed body.
	var count := number()
	if count>2048: return
	var wanted := ["まばたき","ウィンク","笑い","びっくり","にやり","お","ワ２","にこり","悲しむ","怒り目","口角下げ左","口角下げ右","下眼上","下眼上左","下眼上右"]
	var widths := [data[15]+4,data[11]+12,data[14]+28,data[11]+16,data[11]+16,data[11]+16,data[11]+16,data[11]+16,data[13]+113,data[15]+4,data[16]+25]
	var budget := 120000
	for i in count:
		var key := string()
		string()
		take(1)
		var kind := number(1)
		var changes := number()
		if failed or kind>=widths.size(): return
		if kind!=1 or key not in wanted or changes>budget:
			take(changes*widths[kind])
			continue
		var offsets := {}
		for j in changes:
			var v := number(data[11])
			var delta := vector()
			if failed or v>=vertices.size(): return
			offsets[v] = delta
		budget -= changes
		if not offsets.is_empty(): shapes[key] = offsets

func parse(files: Dictionary, path: String) -> Skeleton3D:
	data = files.get(path,PackedByteArray())
	if data.size()<32 or data.decode_u32(0)!=0x20584d50 or data[8]!=8 or data[10]>4: return null
	for i in range(11,17):
		if data[i] not in [1,2,4]: return null
	for i in 4: string()
	var n := number()
	if n<1 or n>300000: return null
	var bw := data[14]
	for i in n:
		vertices.append(vector())
		normals.append(vector())
		uv.append(Vector2(real32(),real32()))
		take(16*data[10])
		var mode := number(1)
		if failed or mode>4: return null
		var count: int = [1,2,4,2,4][mode]
		for j in 4: ids.append(maxi(0,index(bw)) if j<count else 0)
		if count==4:
			for j in 4: weights.append(real32())
		else:
			var w := real32() if count==2 else 1.
			weights.append_array([w,1.-w,0.,0.])
		take(40 if mode==3 else 4)
	var indices := PackedInt32Array()
	var total := number()
	if total>1800000: return null
	for i in total:
		var v := number(data[11])
		if failed or v>=n: return null
		indices.append(v)
	var maps := number()
	if maps>512: return null
	var paths := []
	for i in maps:
		var name := string().replace("\\","/").to_lower()
		paths.append(path.get_base_dir().path_join(name).simplify_path())
		textures.append(null)
	var start := 0
	var mats := number()
	if mats>256: return null
	for i in mats:
		var mat := StandardMaterial3D.new()
		mat.resource_name = string()
		string()
		mat.albedo_color = Color(real32(),real32(),real32(),real32())
		take(28)
		var flags := number(1)
		take(20)
		var tex := index(data[12])
		take(data[12]+1)
		take(1 if number(1) else data[12])
		string()
		var length := number()
		if failed or length%3 or start+length>total: return null
		if length and mat.albedo_color.a>.01 and not mat.resource_name in ["髮+","发+"]:
			if tex>=0 and tex<maps:
				if textures[tex]==null:
					textures[tex] = texture_for(files.get(paths[tex],PackedByteArray()))
				mat.albedo_texture = textures[tex]
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED if flags&1 else BaseMaterial3D.CULL_BACK
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = .25
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			surface(indices.slice(start,start+length))
			parts.back().append(mat)
		start += length
	if parts.is_empty() or start!=total: return null
	var count := number()
	if count<1 or count>4096: return null
	var parents := []
	var points := []
	var names := []
	var appends := []
	for i in count:
		var title := string().replace(":","_").replace("/","_")
		string()
		if title=="" or title in names: title = "Bone_%d"%i
		if title in names: return null
		names.append(title)
		points.append(vector())
		var parent := index(bw)
		if parent>=count or parent==i or failed: return null
		parents.append(parent)
		take(4)
		var flags := number(2)
		take(bw if flags&1 else 12)
		if flags&0x300:
			var source := index(bw)
			var ratio := real32()
			if flags&0x100 and source>=0 and source<count and source!=i:
				appends.append([i,source,ratio])
		if flags&0x400: take(12)
		if flags&0x800: take(24)
		if flags&0x2000: take(4)
		if flags&0x20:
			take(bw+8)
			var links := number()
			if links>count: return null
			for j in links:
				take(bw)
				if number(1): take(24)
	if failed: return null
	for bone in ids:
		if bone>=count: return null
	for i in count:
		var x := i
		for j in 256:
			x = parents[x]
			if x<0: break
		if x>=0: return null
	var rig := Skeleton3D.new()
	for title in names: rig.add_bone(title)
	for i in count:
		var parent: int = parents[i]
		if parent>=0: rig.set_bone_parent(i,parent)
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,points[i]-points[parent] if parent>=0 else points[i]))
	rig.reset_bone_poses()
	rig.set_meta("catalog_pmx",true)
	rig.set_meta("pmx_appends",appends)
	var influence := PackedFloat32Array()
	influence.resize(count)
	for i in ids.size(): influence[ids[i]] += weights[i]
	rig.set_meta("skin_influence",influence)
	read_face()
	if not shapes.is_empty() and parts.size()<128:
		attach_meshes(rig)
		rig.remove_meta("brow_shapes")
		return rig
	round_face()
	var even := smooth_normals()
	for part in parts:
		var tangent := PackedFloat32Array()
		tangent.resize(part[1].size()*4)
		for v in part[1]:
			var k: int = part[1][v]*4
			tangent[k] = even[v].x
			tangent[k+1] = even[v].y
			tangent[k+2] = even[v].z
			tangent[k+3] = 1.
		part[0][Mesh.ARRAY_TANGENT] = tangent
	var skin := rig.create_skin_from_rest_transforms()
	for offset in range(0,parts.size(),128):
		var mesh := ArrayMesh.new()
		for part in parts.slice(offset,offset+128):
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part[0])
			mesh.surface_set_material(mesh.get_surface_count()-1,part[2])
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = mesh
		body.skin = skin
		rig.add_child(body,true)
		body.skeleton = NodePath("..")
	return rig
