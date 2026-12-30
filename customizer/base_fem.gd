extends Node3D

const SOURCE = "res://customizer/source/local/BaseFem.glb"
const EXPRESSIONS = ["Neutral","Fun","Joy","Surprised","Angry","Sorrow"]
const FABRIC = ["48467f","287b79","9b4156","343444"]
const EYES = ["ad74f0","36cba3","60adff","efad38","985331","91a1ba","dc4670"]
var iris_styles := []
var iris_color := Color(EYES[0])
var skeleton: Skeleton3D
var face: MeshInstance3D
const Proportions = preload("res://customizer/proportions.gd")
var standard_face: ArrayMesh
var mature_face: ArrayMesh
var form: MeshInstance3D
var suit := ShaderMaterial.new()
var blink := -1
var expression := 0
var time := 0.
var dimensions := Vector3.ZERO
var resized := false
var original_skin: Skin
var skin_styles := []
var cloth_styles := []
var head_bone := -1
var hairstyle := preload("res://customizer/hair.gd").new()
var wardrobe := preload("res://customizer/wardrobe.gd").new()
var knot := preload("res://customizer/knot_top.gd").new()

func load_mesh() -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(SOURCE,state)!=OK: return false
	var scene := doc.generate_scene(state)
	if not scene: return false
	add_child(scene)
	rotation.y = PI
	skeleton = find_children("*","Skeleton3D",true,false)[0]
	suit.shader = preload("res://customizer/suit.gdshader")
	for mesh in find_children("*","MeshInstance3D",true,false):
		mesh.extra_cull_margin = .4
		if mesh.get_blend_shape_count()==56:
			face = mesh
			blink = face.find_blend_shape_by_name("Fcl_EYE_Close")
		else:
			form = mesh
			# The fitted layer uses rest-space UVs, preserving the source mesh.
			form.mesh.surface_set_material(0,suit)
	if not form or not face or blink<0: return false
	standard_face = face.mesh
	skeleton.set_meta("base_fem",self)
	head_bone = skeleton.find_bone("Head")
	hairstyle.setup(skeleton,form)
	wardrobe.setup(skeleton)
	wardrobe.add_child(knot)
	knot.skeleton = knot.get_path_to(skeleton)
	knot.hide()
	original_skin = form.skin.duplicate()
	for side in ["Left","Right"]:
		var i := skeleton.find_bone(side+"UpperArm")
		if i<0: return false
		skeleton.set_bone_pose_rotation(i,Quaternion(Vector3.BACK,deg_to_rad(69. if side=="Left" else -69.)))
	return true

func styled_surface(part: MeshInstance3D, index: int, source: Material) -> Array:
	if part==form and index!=0: return [] # Preserve the VRM hair material.
	var role := "Suit"
	var paint: Texture2D
	if part==face:
		role = source.resource_name.get_slice("_",3)
		paint = source.albedo_texture
	var pair := []
	for style in [1,2,3]:
		var anime := bool(style!=1)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://customizer/portrait.gdshader")
		mat.set_shader_parameter("anime",anime)
		mat.set_shader_parameter("anime_v2",style==3)
		mat.set_shader_parameter("kind",["Suit","Face","EyeIris","EyeHighlight","EyeWhite","FaceMouth"].find(role))
		if paint: mat.set_shader_parameter("paint",paint)
		if role=="EyeIris":
			iris_styles.append(mat)
			mat.set_shader_parameter("iris_color",iris_color)
		if role=="Face": skin_styles.append(mat)
		if role=="Suit":
			cloth_styles.append(mat)
			mat.set_shader_parameter("fabric",suit.get_shader_parameter("fabric"))
			mat.set_shader_parameter("sport",suit.get_shader_parameter("sport"))
		if anime and role in ["Face","Suit"]:
			var line := ShaderMaterial.new()
			line.shader = preload("res://volume/ink_outline.gdshader")
			line.set_shader_parameter("width",.56 if style==3 else (.65 if role=="Face" else .95))
			line.set_shader_parameter("ink",Color("713d50" if role=="Face" else "241c3c"))
			if paint: line.set_shader_parameter("paint",paint)
			mat.next_pass = line
		pair.append(mat)
	return pair

func update_head_light(direction: Vector3,look: int):
	if skin_styles.is_empty(): return
	var head := skeleton.global_basis*skeleton.get_bone_global_pose(head_bone).basis
	skin_styles[look-1].set_shader_parameter("head_light",head.orthonormalized().transposed()*direction)

func shift_bone(key: String, offset: Vector3):
	var i := skeleton.find_bone(key)
	skeleton.set_bone_pose_position(i,skeleton.get_bone_rest(i).origin+offset)

# Joint offsets already appear in the shape keys. Subtract them in bind
# space to avoid applying them again through the skin weights at each joint.
func update_skin():
	var skin := form.skin
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone<0: bone = skeleton.find_bone(skin.get_bind_name(i))
		var offset := Vector3.ZERO
		while bone>=0:
			offset += skeleton.get_bone_pose_position(bone)-skeleton.get_bone_rest(bone).origin
			bone = skeleton.get_bone_parent(bone)
		var bind := original_skin.get_bind_pose(i)
		bind.origin -= bind.basis*offset
		skin.set_bind_pose(i,bind)

func adjust(settings):
	var mature: bool = settings.get("proportions",0)==1
	var values: Dictionary = Proportions.adjusted(settings) if mature else settings
	if mature and not mature_face:
		mature_face = Proportions.face_copy(standard_face)
	var selected_face := mature_face if mature else standard_face
	if face.mesh!=selected_face:
		var overrides := []
		for i in face.mesh.get_surface_count():
			overrides.append(face.get_surface_override_material(i))
		face.mesh = selected_face
		for i in overrides.size():
			face.set_surface_override_material(i,overrides[i])
	hairstyle.adjust(values)
	var worn: Dictionary = values.duplicate()
	if values.get("hide_top",0): worn.blouse=2
	if values.get("hide_bottom",0): worn.bottom=3
	knot.visible = worn.blouse==4
	if knot.visible: worn.blouse=2
	wardrobe.adjust(worn)
	iris_color = Color(EYES[values.eyes])
	for mat in iris_styles: mat.set_shader_parameter("iris_color",iris_color)
	scale.y = 1.+values.height*.0008
	for mat in cloth_styles+[suit]:
		mat.set_shader_parameter("fabric",Color(FABRIC[values.outfit]))
		mat.set_shader_parameter("sport",values.get("base_layer",0)==1)
	for i in form.get_blend_shape_count():
		var key := String(form.mesh.get_blend_shape_name(i))
		var weight: float = values.get(key.trim_suffix("Plus").trim_suffix("Minus"),0)*.01
		form.set_blend_shape_value(i,maxf(0.,weight if key.ends_with("Plus") else -weight))
	if wardrobe.shirt.visible or knot.visible:
		wardrobe.shirt.v = worn
		wardrobe.shirt.measure(form)
	if knot.visible:
		knot.fabric.albedo_color = Color(wardrobe.TOPS[values.top_color])
		knot.sync_color()
		knot.fit_base(skeleton,wardrobe.shirt,values.ease)
	var size := Vector3(values.legs,values.shoulders,values.arms)
	if size!=dimensions:
		dimensions = size
		resized = true
		var leg := size.x*.00062
		shift_bone("Hips",Vector3.UP*leg)
		shift_bone("Chest",Vector3.DOWN*leg*.45)
		shift_bone("UpperChest",Vector3.DOWN*leg*.55)
		for side in ["Left","Right"]:
			var axis := Vector3.LEFT if side=="Left" else Vector3.RIGHT
			shift_bone(side+"LowerLeg",Vector3.DOWN*leg*.48)
			shift_bone(side+"Foot",Vector3.DOWN*leg*.52)
			shift_bone(side+"UpperArm",axis*size.y*.00021)
			shift_bone(side+"LowerArm",axis*size.z*.00028)
			shift_bone(side+"Hand",axis*size.z*.00026)
		update_skin()
	skeleton.set_bone_pose_scale(skeleton.find_bone("Head"),Vector3.ONE*(1.+values.head*.001))
	expression = values.expression
	for i in range(1,EXPRESSIONS.size()):
		var idx := face.find_blend_shape_by_name("Fcl_ALL_"+EXPRESSIONS[i])
		if idx>=0: face.set_blend_shape_value(idx,.83 if i==expression else 0.)

func _process(delta):
	if blink<0: return
	time = fmod(time+delta,4.3)
	face.set_blend_shape_value(blink,0. if expression==2 else exp(-pow((time-3.65)*24.,2.)))
