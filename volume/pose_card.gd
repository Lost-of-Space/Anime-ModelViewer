extends "res://catalog/cell.gd"

# A pose on a dark card. The picture comes from volume/pose_pictures.gd.
var photo: Texture2D:
	get: return pictures.photos.get(look[0])

func show_pose(key: String, title: String, source):
	toggle_mode = true
	centered = true
	setup([key,"","photo",.5,.5,1.,"33384a"],title,"",false,source)
	mat.set_shader_parameter("place",Vector2(.5,.5))
	# From (.36,.40,.48) in the middle to (.10,.115,.15) in the corners.
	mat.set_shader_parameter("hue",Vector3(.36,.40,.48))
	mat.set_shader_parameter("bright",0.)
	mat.set_shader_parameter("deep",.29)
	mat.set_shader_parameter("ground",.85)

func frame():
	mat.set_shader_parameter("extent",size)

func _process(dt: float):
	picked = button_pressed
	super(dt)
