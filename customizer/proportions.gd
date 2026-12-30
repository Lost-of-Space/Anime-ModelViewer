extends RefCounted

# Shift the midpoint of each slider while retaining its original limits.
const OFFSETS = {"head":-78,"shoulders":60,"torso":26,"waist":22,
	"arms":24,"legs":18,"biceps":22,"calves":16,"height":18}

static func adjusted(source: Dictionary) -> Dictionary:
	var result := source.duplicate()
	for key in OFFSETS:
		var t := float(source[key])
		result[key] = t+OFFSETS[key]*(1.-absf(t)*.01)
	return result

# A monotone vertical map, shared by the face, mouth, lids and eyeballs.
# Preserve the seam with the neck and the upper scalp in rest space.
static func lift(y: float) -> float:
	return .014*smoothstep(1.534,1.608,y)-.011*smoothstep(1.605,1.655,y)-.003*smoothstep(1.655,1.716,y)

static func face_copy(source: ArrayMesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.blend_shape_mode = source.blend_shape_mode
	var relative := source.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_RELATIVE
	for index in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(index))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var shapes := source.surface_get_blend_shape_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for shape in shapes:
			var target: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
			for i in target.size():
				var y := target[i].y
				if relative and y==0.: continue
				var rest := points[i].y
				target[i].y += lift(rest+y)-lift(rest) if relative else lift(y)
			shape[Mesh.ARRAY_VERTEX] = target
		for i in points.size():
			var y := points[i].y
			points[i].y += lift(y)
			normals[i].y /= 1.+(lift(y+.0001)-lift(y-.0001))/.0002
			normals[i] = normals[i].normalized()
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface),arrays,shapes)
		result.surface_set_material(surface,source.surface_get_material(surface))
	return result
