extends MeshInstance3D

# The floor of the open scene. A sheet that stays under the character while the
# pattern stays in the world, so there is always more of it.
const PERIOD := 16. # TILE*REPEAT of the shader
var mat := ShaderMaterial.new()
var origin := Vector2(-2.,-2.) # she starts in the middle of a slab

func _ready():
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(26.,26.)
	mesh = sheet
	mat.shader = preload("res://volume/open_floor.gdshader")
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func shift(by: Vector3):
	origin.x = fposmod(origin.x+by.x,PERIOD)
	origin.y = fposmod(origin.y+by.z,PERIOD)

func update_view(ground: Vector3, orbit: float):
	if not visible: return
	position = ground-Vector3.UP*.002
	mat.set_shader_parameter("center",Vector2(ground.x,ground.z))
	mat.set_shader_parameter("origin",origin)
	mat.set_shader_parameter("orbit",orbit)
