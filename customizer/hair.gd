extends BoneAttachment3D

const DIR = "res://customizer/source/local/"
const FILES = ["hair1","hair3","style1","style2"]
const DYES = ["533778","291e37","7b4438","d5b079","c6bede","ae5879"]
var current := -1
var piece := MeshInstance3D.new()
var paint := ShaderMaterial.new()
var previous := Transform3D.IDENTITY
var motion := Vector2.ZERO
var speed := Vector2.ZERO
var initial := true
var scalp := StandardMaterial3D.new()
var cache := {}

static func add_static_style(scene: Node3D,id: int):
	var style = load("res://customizer/hair.gd").new()
	style.add_child(style.piece)
	style.paint.shader = preload("res://customizer/hair.gdshader")
	style.piece.material_override=style.paint
	style.adjust({"style_hair":[1,0,1][id-2],"dye":[3,2,5][id-2],"tips":0})
	var piece: MeshInstance3D = style.piece
	style.remove_child(piece)
	style.free()
	scene.add_child(piece)
	piece.position = [Vector3(0.,1.541,-.048),Vector3(.06,1.55,-.031),Vector3(-.008,1.542,-.038)][id-2]
	piece.scale=Vector3(1.13,1.08,1.14)
	piece.rotation.y=PI+[.32,-.09,-.17][id-2]
	return piece

func setup(rig: Skeleton3D, form: MeshInstance3D):
	rig.add_child(self)
	bone_idx = rig.find_bone("Head")
	add_child(piece)
	paint.shader = preload("res://customizer/hair.gdshader")
	piece.material_override = paint
	piece.extra_cull_margin = .35
	form.set_surface_override_material(1,scalp)

func texture_from(path: String) -> ImageTexture:
	var image := Image.load_from_file(path)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func select(index: int):
	current = index
	piece.visible = index<FILES.size()
	if not piece.visible: return
	if not cache.has(index):
		var id: String = FILES[index]
		var fitted := fit(index,id)
		if not fitted:
			piece.hide()
			return
		cache[index] = [fitted, texture_from(DIR+id+"Albedo_white.png") if index<2 else null,
			texture_from(DIR+id+"AO.png") if index<2 else null]
	piece.mesh = cache[index][0]
	paint.set_shader_parameter("textured",index<2)
	paint.set_shader_parameter("strands",cache[index][1])
	paint.set_shader_parameter("occlusion",cache[index][2])

func fit(index: int,id: String) -> ArrayMesh:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(DIR+id+".glb",state)!=OK: return null
	var scene := doc.generate_scene(state)
	var mesh: ArrayMesh = scene.find_children("*","MeshInstance3D",true,false)[0].mesh
	var arrays := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var scale_fit := Vector3(.59,.56,.53) if index<2 else Vector3(.105,.107,.106)
	var origin := Vector3(0.,3.40,.018) if index<2 else Vector3(0.,-1.54,-.26)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in pos.size():
		var p := (pos[i]-origin)*scale_fit
		if index==1:
			p.y += .025*smoothstep(.045,.105,-p.z)*smoothstep(.015,.09,p.y)
		elif index==2:
			p.z -= .015*smoothstep(.025,.08,-p.z)
			p.x *= 1.045
		elif index==3:
			p.z += .033*smoothstep(.06,.14,p.z)*(1.-smoothstep(-.18,.03,p.y))
		pos[i] = p
		normals[i] = (normals[i]/scale_fit).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_VERTEX] = pos
	var fitted := ArrayMesh.new()
	fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	scene.free()
	return fitted

func adjust(values):
	if values.style_hair!=current: select(values.style_hair)
	var color := Color(DYES[values.dye])
	paint.set_shader_parameter("dye",color)
	paint.set_shader_parameter("length_bias",values.tips*.003)
	scalp.albedo_color = color.darkened(.3)

func _process(delta):
	var now := global_transform.orthonormalized()
	if not initial and piece.visible:
		var relative := now.affine_inverse()*previous
		var drag := relative.origin + (relative.basis*Vector3.DOWN-Vector3.DOWN)*.28
		var dt := clampf(delta,.001,.04)
		var goal := (Vector2(drag.x,drag.z)*.14/dt).limit_length(.32)
		speed += ((goal-motion)*132.-speed*15.)*dt
		motion += speed*dt
		paint.set_shader_parameter("sway",motion)
	previous = now
	initial = false
