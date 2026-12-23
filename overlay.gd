extends CanvasLayer

# A single scene capture is shared by every glass surface in this layer.
var surfaces: Array[ShaderMaterial] = []

func _init():
	layer = 4
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(capture)

func frame(content: Control, padding: int, radius: int):
	var face := ColorRect.new()
	var parent := content.get_parent()
	parent.add_child(face)
	parent.move_child(face,content.get_index())
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://glass.gdshader")
	mat.set_shader_parameter("radius",float(radius))
	face.material = mat
	surfaces.append(mat)
	var sync := func():
		var outer := content.get_rect().grow(padding+32)
		face.position = outer.position
		face.size = outer.size
		mat.set_shader_parameter("extent",face.size)
		face.visible = content.visible
	content.item_rect_changed.connect(sync)
	content.visibility_changed.connect(sync)
	sync.call()

func _input(event: InputEvent):
	if event is InputEventMouseMotion:
		for mat in surfaces:
			mat.set_shader_parameter("pointer",event.position)
