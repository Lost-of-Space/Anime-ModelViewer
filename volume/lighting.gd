extends Node3D

const Iris = preload("res://volume/iris.gdshader")
const Line = preload("res://volume/ink_outline.gdshader")
const Anime = preload("res://volume/anime.gdshader")
const AnimeLine = preload("res://volume/anime_outline.gdshader")
const AnimeV2 = preload("res://volume/anime_v2.gdshader")
enum {ORIGINAL,IRIS,ANIME,ANIME_V2}
var guest: Node3D
var extras := []

func available() -> bool:
	return is_instance_valid(rig) or is_instance_valid(guest)

func shade_v2(source: StandardMaterial3D, kind: int, baked: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=AnimeV2
	mat.set_shader_parameter("paint",source.albedo_texture)
	mat.set_shader_parameter("tint",source.albedo_color)
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("baked",baked)
	if kind<6 and (baked or outlined(source.resource_name)):
		var line := ShaderMaterial.new()
		line.shader=Line
		line.set_shader_parameter("paint",source.albedo_texture)
		line.set_shader_parameter("width",.58 if kind==3 else .82)
		line.set_shader_parameter("ink",Color("803d55" if kind in [2,3] else "34253e"))
		mat.next_pass=line
	return mat
const KINDS := {"髮":1,"体2":1,"肌":2,"颜":3,"颜2":3,"足":4,"宝石":5,"目":6,"目光":7,"眉睫":7,"白目":7,"口线":7,"口舌":7,"齿":7,"目影":7}
# Where silver lies in the two textures of Vivian: clothes, then hair with accessories.
const SILVER_BODY := [Vector4(0.,0.,.197,.152),Vector4(.082,.228,.136,.31),Vector4(0.,.225,.0225,.545),Vector4(.022,.32,.075,.5),Vector4(.11,.38,.25,.5),Vector4(.17,.45,.36,.585),Vector4(0.,.64,.125,.79),Vector4(.145,.88,.31,.96)]
const SILVER_HAIR := [Vector4(0.,0.,.023,.042),Vector4(0.,.08,.046,.166),Vector4(0.,.265,.038,.395),Vector4(.115,.335,.17,.44),Vector4(.225,.44,.41,.66),Vector4(.375,.57,.43,.63),Vector4(.38,.62,.4,.815),Vector4(.43,.64,.462,.79),Vector4(.41,.8,.432,.856),Vector4(.345,.835,.38,.925),Vector4(.512,.615,.562,.71),Vector4(.455,.965,.502,.99),Vector4(0.,.87,.07,.95)]
# Light of the room and of the open scene.
const ROOM_LIGHT := {"sun":Vector3(1.05,.97,.88),"above":Vector3(.97,.97,.98),"below":Vector3(.83,.70,.61),"side_left":Vector3(.82,.86,.92),"side_right":Vector3(.95,.91,.86),"sides_on_screen":0.}
const OPEN_LIGHT := {"sun":Vector3(1.03,1.,.97),"above":Vector3(.96,.98,1.02),"below":Vector3(.80,.80,.86),"side_left":Vector3(1.02,.95,.88),"side_right":Vector3(.72,.82,.95),"sides_on_screen":1.}
var imported := false
var look := ORIGINAL
var in_room := true
var lamp := INF
var key := DirectionalLight3D.new()
var original_lights: Array[DirectionalLight3D] = []
var surfaces := []
var contacts: Array[MeshInstance3D] = []
var sole := PackedVector3Array()
var floor_plane: MeshInstance3D
var rig: Skeleton3D
var stage: MeshInstance3D
var original_floor := 0.
var enabled := false

func plane(shader: Shader, extent: Vector2) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = extent
	node.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = -20
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _ready():
	for node in get_parent().get_children():
		if node is DirectionalLight3D: original_lights.append(node)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 6.
	key.shadow_bias = .035
	key.shadow_normal_bias = 1.3
	key.shadow_blur = 1.6
	add_child(key)
	floor_plane = plane(preload("res://volume/floor.gdshader"),Vector2(5.,5.))
	for i in 2:
		contacts.append(plane(preload("res://volume/contact.gdshader"),Vector2(.46,.82)))
	visible = false

func category(label: String) -> int:
	if imported:
		if label in ["发","髪","頭髪","头发"]: return 1
		if label in ["肌+","手","脖","胳膊","皮肤"]: return 2
		if label in ["脸","顔"]: return 3
		if label in ["袜","丝袜"]: return 4
		if label in ["眉","睫","二重","目白","口","舌"] or label.begins_with("目光"): return 7
		if label=="体2": return 0
	return KINDS.get(label,0)

func outlined(label: String) -> bool:
	return label in ["髮","肌","体","体2","足","颜"] or (imported and (
		category(label) in [1,2,4] or label in ["发","衣","袖","裙","裤","鞋","脸","顔","头发"]))

# What the surface is made of: the same for both drawn styles.
func material(source: StandardMaterial3D, shader: Shader) -> ShaderMaterial:
	var name_id := source.resource_name
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("paint",source.albedo_texture)
	mat.set_shader_parameter("tint",source.albedo_color)
	mat.set_shader_parameter("kind",category(name_id))
	if not imported and name_id in ["体","体2","髮"]:
		var list := PackedVector4Array(SILVER_BODY if name_id=="体" else SILVER_HAIR)
		mat.set_shader_parameter("silver_count",list.size())
		list.resize(16)
		mat.set_shader_parameter("silver",list)
		mat.set_shader_parameter("silver_from",.50 if name_id=="体" else .38)
	return mat

# Soft light and a thin line.
func shade(source: StandardMaterial3D) -> ShaderMaterial:
	var name_id := source.resource_name
	var mat := material(source,Iris)
	if outlined(name_id):
		var outline := ShaderMaterial.new()
		outline.shader = Line
		outline.set_shader_parameter("paint",source.albedo_texture)
		outline.set_shader_parameter("width",.8 if name_id in ["颜","肌"] else 1.05)
		mat.next_pass = outline
	return mat

# Drawn light with clear borders. Everything but the eyes gets an outline.
func shade_anime(source: StandardMaterial3D) -> ShaderMaterial:
	var name_id := source.resource_name
	if name_id=="目影":
		var veil := ShaderMaterial.new()
		veil.shader = preload("res://volume/eye_shadow.gdshader")
		return veil
	var mat := material(source,Anime)
	if outlined(name_id):
		var outline := ShaderMaterial.new()
		outline.shader = AnimeLine
		outline.set_shader_parameter("paint",source.albedo_texture)
		outline.set_shader_parameter("evened",name_id!="颜")
		outline.set_shader_parameter("width",.85 if name_id in ["颜","肌"] else 1.1)
		mat.next_pass = outline
	return mat

func set_place(room: bool):
	in_room = room
	var light := ROOM_LIGHT if room else OPEN_LIGHT
	for entry in surfaces:
		for key in light:
			entry[2].set_shader_parameter(key,light[key])
			entry[3].set_shader_parameter(key,light[key])
			entry[4].set_shader_parameter(key,light[key])

func bind(skeleton: Skeleton3D, platform: MeshInstance3D, style: int, figure: Node3D=null):
	surfaces.clear()
	extras.clear()
	guest=figure
	for contact in contacts: contact.hide()
	stage = platform
	original_floor = stage.position.y
	imported = skeleton!=null and skeleton.has_meta("catalog_pmx")
	var custom = skeleton.get_meta("base_fem") if skeleton and skeleton.has_meta("base_fem") else null
	rig = skeleton if skeleton and (custom or imported or skeleton.has_meta("brow_shapes")) else null
	if available():
		# The imported bounds include padding for skinning. Use actual sole vertices.
		var lowest := INF
		sole.clear()
		var root: Node3D = rig if rig else guest
		for extra in root.find_children("*","MeshInstance3D",true,false):
			if extra.material_override is ShaderMaterial:
				var shader: Shader = extra.material_override.shader
				if shader in [preload("res://customizer/hair.gdshader"),preload("res://customizer/fabric.gdshader")]:
					extras.append(extra.material_override)
		for part in root.get_children():
			if not part is MeshInstance3D: continue
			if guest and part.material_override: continue
			# This inverted shell already uses back-face culling for its ink.
			if guest and "cs_solid_black" in part.name: continue
			for i in part.mesh.get_surface_count():
				var source: Material = part.mesh.surface_get_material(i)
				if custom:
					var styles: Array = custom.styled_surface(part,i,source)
					if styles.is_empty(): continue
					surfaces.append([part,i,styles[0],styles[1],styles[2]])
				else:
					var kind := category(source.resource_name)
					if guest:
						var label := String(part.name)
						kind=2 if "Skin" in label else (3 if "Head" in label else (6 if "Eye" in label else (1 if "Hair" in label else 0)))
					var soft := shade(source)
					var toon := shade_anime(source)
					if guest:
						soft.set_shader_parameter("kind",kind)
						toon.set_shader_parameter("kind",kind)
					surfaces.append([part,i,soft,toon,shade_v2(source,kind,guest!=null)])
				for v in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var p: Vector3 = part.global_transform*v
					lowest = minf(lowest,p.y)
					if p.y<lowest+.08: sole.append(p)
		floor_plane.position.y = lowest-.001
		set_place(in_room)
		lamp = INF
	apply(style)

func material_for(entry: Array, style: int) -> Material:
	if style!=ORIGINAL: return entry[1+style]
	# The eyes of an own character are drawn even in the original style.
	var iris: bool = is_instance_valid(rig) and rig.has_meta("base_fem") and entry[2].get_shader_parameter("kind")==2
	return entry[2] if iris else null

func apply(style: int):
	look = style
	if not stage: return
	enabled = style!=ORIGINAL and available()
	for mat in extras: mat.set_shader_parameter("anime_v2",style==ANIME_V2)
	if is_instance_valid(guest):
		guest.get_node("KnotTop").set_anime_v2(style==ANIME_V2)
	elif is_instance_valid(rig) and rig.has_meta("base_fem"):
		rig.get_meta("base_fem").knot.set_anime_v2(style==ANIME_V2)
	stage.position.y = floor_plane.position.y if enabled else original_floor
	for entry in surfaces:
		if is_instance_valid(entry[0]):
			entry[0].set_surface_override_material(entry[1],material_for(entry,style if enabled else ORIGINAL))
	for light in original_lights: light.visible = not enabled
	visible = enabled

func update_light(angle: float):
	if not enabled or not available(): return
	floor_plane.position.x = stage.position.x
	floor_plane.position.z = stage.position.z
	var azimuth := angle-.68
	key.rotation = Vector3(-.89,azimuth,0.)
	if rig and rig.has_meta("base_fem"):
		rig.get_meta("base_fem").update_head_light(key.basis.z,look)
	if lamp!=angle:
		lamp = angle
		for entry in surfaces:
			entry[2].set_shader_parameter("sun_dir",key.basis.z)
			entry[3].set_shader_parameter("sun_dir",key.basis.z)
			entry[4].set_shader_parameter("sun_dir",key.basis.z)
	if not rig: return
	for i in 2:
		var foot := rig.find_bone("左足首D" if i==0 else "右足首D")
		if foot<0: foot = rig.find_bone("左足首" if i==0 else "右足首")
		if foot<0 and rig.has_meta("base_fem"): foot = rig.find_bone("LeftFoot" if i==0 else "RightFoot")
		if foot<0:
			contacts[i].hide()
			continue
		var p := rig.global_transform*rig.get_bone_global_pose(foot).origin
		contacts[i].position = Vector3(p.x,floor_plane.position.y+.0005,p.z+.04)
		contacts[i].visible = p.y-floor_plane.position.y<.32
		contacts[i].material_override.set_shader_parameter("lift",maxf(0.,p.y-floor_plane.position.y-.17))
