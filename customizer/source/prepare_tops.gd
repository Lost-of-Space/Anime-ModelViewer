extends SceneTree
# Local conversion: GLBs extracted from the two supplied archives and KnotTop.obj.
const DIR = "res://customizer/source/local/"
func _initialize(): run.call_deferred()

func run():
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in FileAccess.get_file_as_string(DIR+"KnotTop.obj").split("\n"):
		var p := line.split(" ",false)
		if line.begins_with("v "): pos.append(Vector3(-float(p[3]),float(p[2]),float(p[1])))
		if line.begins_with("vt "): uv.append(Vector2(float(p[1]),1.-float(p[2])))
		if line.begins_with("f "):
			for j in [1,3,2]:
				st.set_uv(uv[int(p[j].get_slice("/",1))-1])
				st.add_vertex(pos[int(p[j].get_slice("/",0))-1])
	st.index()
	st.generate_normals()
	ResourceSaver.save(st.commit(),DIR+"knot.res")
	for source in [1,2]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(DIR+"guest%d.glb"%source,state)!=OK:
			quit(1)
			return
		var scene := doc.generate_scene(state)
		root.add_child(scene)
		var figures := [Node3D.new(),Node3D.new(),Node3D.new()]
		for m in scene.find_children("*","MeshInstance3D",true,false):
			var mesh: ArrayMesh = m.mesh
			var arr := mesh.surface_get_arrays(0)
			var points: PackedVector3Array = m.global_transform*arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var groups := [PackedInt32Array(),PackedInt32Array(),PackedInt32Array()]
			if source==1: groups[0]=idx
			else:
				# Assign connected components together to preserve hands and hair.
				var parents := PackedInt32Array()
				for k in points.size(): parents.append(k)
				for j in range(0,idx.size(),3):
					var r := find_root(parents,idx[j])
					for k in [1,2]: parents[find_root(parents,idx[j+k])]=r
				var totals := {}
				for k in points.size():
					var r := find_root(parents,k)
					totals[r]=totals.get(r,Vector2.ZERO)+Vector2(points[k].x,1.)
				for j in range(0,idx.size(),3):
					var t: Vector2 = totals[find_root(parents,idx[j])]
					var x := t.x/t.y
					var id := 0 if x<-.74 else (2 if x>.48 else 1)
					if "Skin" in m.name and x<-.74 and x>-.99 and points[find_root(parents,idx[j])].y<.45: id=1
					if "Bikini 3" in m.name or "Eyes  3" in m.name: id=1
					if "Bikini 2" in m.name: id=0
					if "Swimsuit" in m.name or "Eye 1" in m.name: id=2
					groups[id].append_array(idx.slice(j,j+3))
			for id in 3:
				if groups[id].is_empty(): continue
				var out := SurfaceTool.new()
				out.begin(Mesh.PRIMITIVE_TRIANGLES)
				var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var tex: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
				var origin: Vector3 = [Vector3(-1.33,0,-.47),Vector3(-.11,0,.01),Vector3(1.08,0,-.46)][id] if source==2 else Vector3.ZERO
				var rot: Basis = m.global_basis.orthonormalized()
				for k in groups[id]:
					out.set_normal(rot*normals[k])
					out.set_uv(tex[k])
					out.add_vertex((points[k]-origin)*.385)
				out.index()
				var mat = mesh.surface_get_material(0)
				if mat.emission_texture:
					mat.albedo_texture=mat.emission_texture
					mat.emission_enabled=false
					mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.roughness=1.
				mat.metallic=0.
				out.set_material(mat)
				var piece := MeshInstance3D.new()
				piece.mesh=out.commit()
				piece.name=m.name
				figures[id].add_child(piece)
				piece.owner=figures[id]
		for id in 3:
			if figures[id].get_child_count():
				var packed := PackedScene.new()
				packed.pack(figures[id])
				print("Save ",source+id,ResourceSaver.save(packed,DIR+"figure%d.scn"%(source+id),ResourceSaver.FLAG_COMPRESS))
			figures[id].free()
		scene.free()
	quit()

func find_root(parents: PackedInt32Array,k: int) -> int:
	while k!=parents[k]:
		parents[k]=parents[parents[k]]
		k=parents[k]
	return k
