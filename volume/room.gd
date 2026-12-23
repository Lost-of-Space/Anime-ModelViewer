extends Node3D

const Surface = preload("res://volume/room.gdshader")
var fade_shader := Shader.new()
var groups := []

func piece(parent: Node3D, mesh: Mesh, point: Vector3, color: String, finish:=0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	parent.add_child(node)
	node.mesh = mesh
	node.position = point
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	mat.set_shader_parameter("finish",finish)
	mat.set_shader_parameter("tint",Color(color))
	if mesh is BoxMesh: mat.set_shader_parameter("extent",mesh.size)
	node.material_override = mat
	return node

func box(parent: Node3D, p: Vector3, extent: Vector3, color: String, finish:=0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = extent
	return piece(parent,mesh,p,color,finish)

func group(angle: float, distance: float) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.rotation.y = angle
	holder.position = -holder.basis.z*distance
	groups.append(holder)
	holder.set_meta("fade",1.)
	return holder

func _ready():
	fade_shader.code = "#define FADE\n"+Surface.code
	var floor_group := group(0.,0.)
	box(floor_group,Vector3(0,-.052,0),Vector3(5.8,.1,4.8),"c9b7a9",1)
	for i in 4:
		var length := 5.8 if i%2==0 else 4.8
		var wall := group(i*PI*.5,2.4 if i%2==0 else 2.9)
		box(wall,Vector3(0,1.62,-.045),Vector3(length,3.24,.09),"dad8d4" if i%2==0 else "b3c0c7",2)
		box(wall,Vector3(0,.06,.018),Vector3(length,.12,.04),"fff8ea")
		box(wall,Vector3(0,3.17,.018),Vector3(length,.14,.04),"fff8ea")
		if i%2==0: window_and_print(wall)
		else: alcove(wall)

func window_and_print(wall: Node3D):
	box(wall,Vector3(-1.53,1.71,.05),Vector3(2.16,2.36,.12),"fffaf3")
	box(wall,Vector3(-1.53,1.71,.12),Vector3(2.01,2.2,.02),"ffffff",3)
	for x in [-1.88,-1.18]:
		box(wall,Vector3(x,1.71,.14),Vector3(.035,2.22,.03),"fffcf4")
	box(wall,Vector3(-1.53,2.25,.14),Vector3(2.04,.04,.03),"fffcf4")
	box(wall,Vector3(-1.53,.54,.14),Vector3(2.3,.07,.34),"e6c49c")
	box(wall,Vector3(1.46,1.84,.04),Vector3(.93,1.13,.09),"98765a")
	box(wall,Vector3(1.46,1.84,.091),Vector3(.88,1.08,.018),"fff9ee")
	box(wall,Vector3(1.46,1.84,.105),Vector3(.72,.92,.014),"f4e7d6",4)
	box(wall,Vector3(1.5,.4,.23),Vector3(1.88,.57,.46),"d9b58e")
	for x in [.91,1.5,2.09]:
		box(wall,Vector3(x,.4,.47),Vector3(.58,.51,.035),"f4ebda")
		box(wall,Vector3(x,.57,.492),Vector3(.13,.023,.018),"997650")
	plant(wall,Vector3(1.92,.7,.26))

func alcove(wall: Node3D):
	for i in 14:
		box(wall,Vector3(-2.26+i*.092,1.61,.035),Vector3(.068,3.08,.07),"d5ac85")
	for y in [1.04,1.62,2.2]:
		box(wall,Vector3(.8,y,.145),Vector3(1.92,.055,.29),"dbb994")
		for j in 5:
			var h := .2+.04*((j*7+int(y*10))%4)
			box(wall,Vector3((1.21 if y>2. else .25)+.081*j,y+.03+h*.5,.14),Vector3(.074,h,.16),["546975","e1c499","82918d","efeadc","ae7868"][j])
	plant(wall,Vector3(1.34,1.66,.15))

func plant(wall: Node3D, point: Vector3):
	var pot := CylinderMesh.new()
	pot.height = .2
	pot.top_radius = .135
	pot.bottom_radius = .095
	piece(wall,pot,point+Vector3.UP*.1,"faf1de")
	var leaf := SphereMesh.new()
	leaf.radial_segments = 10
	leaf.rings = 5
	for i in 11:
		var angle := i*2.4
		var dir := Vector3(cos(angle),1.+(i%3)*.6,sin(angle)).normalized()
		var node := piece(wall,leaf,point+Vector3.UP*.18+dir*.16,["578570","92ad86","436c60"][i%3])
		node.basis = Basis(Quaternion(Vector3.UP,dir))*Basis.from_scale(Vector3(.096,.21,.041))

func update_view(camera: Camera3D, ground: float):
	position.y = ground
	if not visible: return
	for holder in groups:
		var local: Vector3 = holder.to_local(camera.global_position)
		var distance := local.y if holder==groups[0] else local.z
		var fade := smoothstep(.02,.64,distance)
		if is_equal_approx(fade,holder.get_meta("fade")): continue
		holder.set_meta("fade",fade)
		holder.visible = fade>0.
		if not holder.visible: continue
		for node in holder.get_children():
			var mat: ShaderMaterial = node.material_override
			var shader := Surface if fade>=1. else fade_shader
			if mat.shader!=shader: mat.shader = shader
			mat.set_shader_parameter("opacity",fade)
