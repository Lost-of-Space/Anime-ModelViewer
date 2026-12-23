extends Skeleton3D

const WHITE = Color("dce5ed")
const DARK = Color("233044")
const ORANGE = Color("ff7338")
const CYAN = Color("49faff")

func joint(title: String, parent: int, offset: Vector3) -> BoneAttachment3D:
	var i := add_bone(title)
	set_bone_parent(i, parent)
	set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
	reset_bone_pose(i)
	var socket := BoneAttachment3D.new()
	add_child(socket)
	socket.bone_idx = i
	socket.transform = get_bone_global_pose(i)
	part(socket, Vector3.ZERO, Vector3.ONE * 0.155, DARK, true)
	return socket

func part(socket: Node3D, center: Vector3, extent: Vector3, color: Color, curved := false):
	var item := MeshInstance3D.new()
	item.mesh = SphereMesh.new() if curved else BoxMesh.new()
	item.scale = extent
	item.position = center
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.38
	if color == CYAN:
		paint.emission_enabled = true
		paint.emission = color
	item.material_override = paint
	socket.add_child(item)

func _init():
	var hips := joint("Таз", -1, Vector3.UP * 0.88)
	part(hips, Vector3.ZERO, Vector3(0.41,0.17,0.26), DARK)
	var chest := joint("Тулуб", 0, Vector3.UP * 0.13)
	part(chest, Vector3.UP * 0.21, Vector3(0.49,0.37,0.31), WHITE)
	part(chest, Vector3(0,0.26,0.16), Vector3(0.24,0.09,0.02), DARK)
	part(chest, Vector3(0,0.26,0.18), Vector3(0.14,0.03,0.02), CYAN)
	var head := joint("Голова", 1, Vector3.UP * 0.46)
	part(head, Vector3.UP * 0.19, Vector3(0.63,0.45,0.5), WHITE, true)
	part(head, Vector3(0,0.18,0.14), Vector3(0.54,0.31,0.32), DARK, true)
	for s in [-1.0, 1.0]:
		var suffix := " L" if s > 0 else " R"
		part(head, Vector3(s*0.095,0.18,0.288), Vector3(0.042,0.092,0.027), CYAN, true)
		part(head, Vector3(s*0.3,0.18,0), Vector3(0.09,0.19,0.19), ORANGE, true)
		var arm := joint("Плече"+suffix, 1, Vector3(s*0.35,0.31,0))
		part(arm, Vector3.DOWN*0.14, Vector3(0.15,0.23,0.18), ORANGE)
		var elbow := joint("Лікоть"+suffix, arm.bone_idx, Vector3.DOWN*0.32)
		part(elbow, Vector3.DOWN*0.17, Vector3(0.16,0.23,0.19), WHITE)
		var hand := joint("Кисть"+suffix, elbow.bone_idx, Vector3.DOWN*0.33)
		part(hand, Vector3.DOWN*0.065, Vector3(0.16,0.19,0.2), DARK, true)
		var leg := joint("Стегно"+suffix, 0, Vector3(s*0.125,-0.1,0))
		part(leg, Vector3.DOWN*0.16, Vector3(0.17,0.24,0.2), WHITE)
		var knee := joint("Коліно"+suffix, leg.bone_idx, Vector3.DOWN*0.33)
		part(knee, Vector3.DOWN*0.19, Vector3(0.18,0.26,0.21), WHITE)
		var foot := joint("Стопа"+suffix, knee.bone_idx, Vector3.DOWN*0.35)
		part(foot, Vector3(0,-0.03,0.045), Vector3(0.2,0.14,0.32), ORANGE)
	force_update_all_bone_transforms()
