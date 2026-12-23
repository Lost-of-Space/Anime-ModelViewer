extends Node3D

const Iris = preload("res://volume/iris.gdshader")
const Line = preload("res://volume/ink_outline.gdshader")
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

func shade(source: StandardMaterial3D) -> ShaderMaterial:
	var name_id := source.resource_name
	var mat := ShaderMaterial.new()
	mat.shader = Iris
	mat.set_shader_parameter("paint",source.albedo_texture)
	mat.set_shader_parameter("tint",source.albedo_color)
	mat.set_shader_parameter("hair",name_id=="髮")
	mat.set_shader_parameter("face",name_id in ["颜","颜2"])
	mat.set_shader_parameter("skin",name_id in ["肌","颜","颜2"])
	mat.set_shader_parameter("detail",name_id in ["目","目光","眉睫","白目","口线","口舌","齿","目影"])
	mat.set_shader_parameter("iris",name_id=="目")
	mat.set_shader_parameter("jewel",name_id=="宝石")
	if name_id in ["髮","肌","体","体2","足","颜"]:
		var outline := ShaderMaterial.new()
		outline.shader = Line
		outline.set_shader_parameter("paint",source.albedo_texture)
		outline.set_shader_parameter("width",.8 if name_id in ["颜","肌"] else 1.05)
		mat.next_pass = outline
	return mat

func bind(skeleton: Skeleton3D, platform: MeshInstance3D, use_iris: bool):
	surfaces.clear()
	stage = platform
	original_floor = stage.position.y
	rig = skeleton if skeleton and skeleton.has_meta("brow_shapes") else null
	if rig:
		# The imported bounds include padding for skinning. Use actual sole vertices.
		var lowest := INF
		sole.clear()
		for part in rig.get_children():
			if not part is MeshInstance3D: continue
			for i in part.mesh.get_surface_count():
				surfaces.append([part,i,shade(part.mesh.surface_get_material(i))])
				for v in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var p: Vector3 = part.global_transform*v
					lowest = minf(lowest,p.y)
					if p.y<lowest+.08: sole.append(p)
		floor_plane.position.y = lowest-.001
	apply(use_iris)

func apply(use_iris: bool):
	enabled = use_iris and is_instance_valid(rig)
	stage.position.y = floor_plane.position.y if enabled else original_floor
	for entry in surfaces:
		if is_instance_valid(entry[0]):
			entry[0].set_surface_override_material(entry[1],entry[2] if enabled else null)
	for light in original_lights: light.visible = not enabled
	visible = enabled

func update_light(angle: float):
	if not enabled or not is_instance_valid(rig): return
	floor_plane.position.x = stage.position.x
	floor_plane.position.z = stage.position.z
	var azimuth := angle-.68
	key.rotation = Vector3(-.89,azimuth,0.)
	for i in 2:
		var foot := rig.find_bone("左足首D" if i==0 else "右足首D")
		var p := rig.global_transform*rig.get_bone_global_pose(foot).origin
		contacts[i].position = Vector3(p.x,floor_plane.position.y+.0005,p.z+.04)
		contacts[i].visible = p.y-floor_plane.position.y<.32
		contacts[i].material_override.set_shader_parameter("lift",maxf(0.,p.y-floor_plane.position.y-.17))
