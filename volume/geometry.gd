extends RefCounted

# Rounded rectangle swept through a filleted cross section. Local +Z faces the eye.
static func build(size: Vector2, radius: float, depth: float, ring: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var ids := PackedInt32Array()
	var steps := 24
	var count := 4*(steps+1)
	var bevel := minf(depth*.48,radius*.84)
	var corner := size*.5-Vector2.ONE*radius
	var profile := []
	if ring:
		for j in 33:
			var t := TAU*j/32.
			profile.append(Vector4(radius-8.+8.*cos(t),depth*.5*sin(t),cos(t),sin(t)))
	else:
		profile.append(Vector4(0,-depth*.5,0,-1))
		for face in [-1.,1.]:
			for j in 13:
				var a: float = (j/12.-.5)*PI*.5 + face*PI*.25
				profile.append(Vector4(radius-bevel+bevel*cos(a),face*(depth*.5-bevel)+bevel*sin(a),cos(a),sin(a)))
		profile.append(Vector4(0,depth*.5,0,1))
	for j in profile.size():
		var v: Vector4 = profile[j]
		for quadrant in 4:
			var sign_corner := Vector2(1 if quadrant in [0,3] else -1,1 if quadrant<2 else -1)
			for k in steps+1:
				var unit := Vector2.from_angle((quadrant+float(k)/steps)*PI*.5)
				var pos := sign_corner*corner+unit*v.x
				points.append(Vector3(pos.x,pos.y,v.y))
				normals.append(Vector3(unit.x*v.z,unit.y*v.z,v.w))
				if j>0:
					var i := points.size()-1
					var next := j*count+(i+1)%count
					ids.append_array([i-count,i,next,next,next-count,i-count])
	if not ring:
		var end := (profile.size()-1)*count
		for i in count:
			var next := (i+1)%count
			ids.append_array([0,i,next,end,end+next,end+i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=ids
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result
