extends SceneTree

# A model from the catalogue has to move like the built-in one. The built-in file goes the way of a
# download here, so no other model is needed; packs may be added: -- pack.zip ...
var app
var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if ok: return
	failures += 1
	push_error(what)
	print("FAIL ",what)

func pack(path: String) -> Dictionary:
	if path.get_extension()=="pmx": return {"files":{"model.pmx":FileAccess.get_file_as_bytes(path)},"name":"model.pmx"}
	var archive = preload("res://catalog/archive.gd").new()
	archive.read(path)
	if archive.variants.is_empty(): return {}
	var chosen: String = archive.variants[0].path
	archive = preload("res://catalog/archive.gd").new()
	archive.read(path,chosen)
	return {"files":archive.files,"name":chosen.get_slice("|",chosen.get_slice_count("|")-1)}

func watch(seconds: float, what: String):
	var c = app.cloth
	var worst := 0.
	var t := 0.
	while t<seconds:
		await process_frame
		t += root.get_process_delta_time()
		for i in c.count:
			if not c.shown[i].is_finite():
				check(false,what+": a point is lost")
				return
			if c.free[i]==1 and c.span[i]>.05: worst = maxf(worst,c.shown[i].distance_to(c.shown[c.parent[i]])/c.scale_now/c.span[i])
	check(worst<1.9,"%s: torn apart, %.2f"%[what,worst])

# One stored file with a Chinese name, the smallest RAR 5 there is.
func rar_block(header: PackedByteArray, content := PackedByteArray()) -> PackedByteArray:
	var sized := PackedByteArray([header.size()])+header
	var sum := PackedByteArray([0,0,0,0])
	sum.encode_u32(0,preload("res://catalog/rar.gd").crc(sized))
	return sum+sized+content

func check_rar():
	var Rar = preload("res://catalog/rar.gd")
	check(Rar.crc("123456789".to_utf8_buffer())==0xcbf43926,"The checksum is wrong")
	var content := "model".to_utf8_buffer()
	var name := "模型/蕾米.PMX".to_utf8_buffer()
	var data := PackedByteArray(Rar.SIGN)+rar_block(PackedByteArray([1,0,0]))
	data += rar_block(PackedByteArray([2,2,content.size(),0,content.size(),0,0,1,name.size()])+name,content)+rar_block(PackedByteArray([5,0,0]))
	check(Rar.fits(data),"RAR is not recognised")
	var names: Dictionary = Rar.new().aliases(data)
	check(names.keys()==["模型/蕾米.pmx"],"The names of a RAR are not readable")
	check(Rar.new().aliases(data.slice(0,30)).is_empty(),"A broken RAR is taken for a good one")
	if names.is_empty(): return
	var tmp := "user://guests_%d"%OS.get_process_id()
	DirAccess.make_dir_absolute(tmp)
	var f := FileAccess.open(tmp+".rar",FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	var key: String = names.values()[0][0]
	check(Rar.unpack(tmp+".rar",tmp,[key]) and FileAccess.get_file_as_bytes(tmp.path_join(key))==content,"RAR is not unpacked")
	for path in [tmp.path_join(key),tmp,tmp+".rar"]: DirAccess.remove_absolute(path)

# Two plaits, and the bow of the left one is a child of the right one, as in Yuzuha's file.
func check_bow():
	var rig := Skeleton3D.new()
	var bodies := []
	var joints := []
	var add := func(title: String, above: int, at: Vector3, mode: int):
		var i := rig.add_bone(title)
		if above>=0: rig.set_bone_parent(i,above)
		rig.set_bone_rest(i,Transform3D(Basis(),at-(rig.get_bone_global_rest(above).origin if above>=0 else Vector3.ZERO)))
		bodies.append({"name":title,"bone":i,"group":0,"mask":0,"shape":0,"size":Vector3.ONE*.2,"center":at+Vector3.DOWN*.2,"rotation":Vector3.ZERO,"mass":1.,"drag":0.,"damping":0.,"mode":mode})
		return i
	var head: int = add.call("頭",-1,Vector3(0.,18.,0.),0)
	var ends := []
	for side in [1.,-1.]:
		var above := head
		for k in 12:
			var i: int = add.call("plait%d_%d"%[side,k],above,Vector3(side*3.,17.-k*.7,0.),1)
			joints.append({"a":above,"b":i})
			above = i
			if k==7: ends.append(i)
	var bow: int = add.call("bow",ends[1],rig.get_bone_global_rest(ends[0]).origin+Vector3(.2,0.,-.2),1)
	var stays := rig.get_bone_global_rest(bow).origin
	joints.append({"a":ends[0],"b":bow})
	# A clasp with a pendant, two loops and two ribbons.
	var clasp: int = add.call("clasp",head,Vector3(0.,19.5,-1.5),1)
	var little: int = add.call("pendant",clasp,Vector3(0.,19.3,-1.7),1)
	var loops := []
	var ribbons := []
	for side in [1.,-1.]:
		loops.append(add.call("loop%d"%side,clasp,Vector3(side*.6,19.4,-1.5),1))
		add.call("loop end%d"%side,loops[-1],Vector3(side*1.4,19.1,-1.5),1)
		var above := clasp
		for k in 4:
			above = add.call("ribbon%d_%d"%[side,k],above,Vector3(side*.3,18.8-k*.8,-1.8),1)
			if k==0: ribbons.append(above)
	rig.set_meta("catalog_pmx",true)
	rig.set_meta("pmx_bodies",bodies)
	rig.set_meta("pmx_joints",joints)
	var weave = preload("res://living/weave.gd").read(rig)
	check(rig.get_bone_parent(bow)==ends[0] and rig.get_bone_global_rest(bow).origin.distance_to(stays)<.001,"The bow stays on the wrong plait")
	check(not weave.hangs.has(bow) and weave.plaits.filter(func(p): return p.bones.size()==12).size()==2,"The bow is not one piece with its plait")
	check(not weave.hangs.has(clasp) and not weave.hangs.has(little) and not weave.hangs.has(loops[0]) and not weave.hangs.has(loops[1]),"The clasp does not sit still on the head")
	check(ribbons.all(func(i): return weave.hangs.has(i) and weave.kinds[i]==weave.RIBBON),"The ribbons of the clasp do not hang")
	rig.free()

# How much it trembles: the change of speed, not the slow sway of breathing.
func tremble() -> float:
	var c = app.cloth
	var last: PackedVector3Array = c.shown.duplicate()
	var speed := PackedVector3Array()
	speed.resize(c.count)
	var sum := 0.
	var t := 0.
	var frames := 0
	while t<1.5:
		await process_frame
		var dt := maxf(.001,root.get_process_delta_time())
		t += dt
		for i in c.count:
			var now: Vector3 = (c.shown[i]-last[i])/c.scale_now/dt
			if frames>0: sum += (now-speed[i]).length()*dt/c.count
			speed[i] = now
		last = c.shown.duplicate()
		frames += 1
	return sum/t

func run():
	var names = preload("res://catalog/archive.gd").new()
	check(names.decode_name("菲欧妮.zip".to_utf8_buffer(),false)=="菲欧妮.zip","A Mac archive is not readable")
	check(names.decode_name(PackedByteArray([0xc4,0xe3,0x2e,0x7a]),false)=="你.z","A Chinese archive is not readable")
	check_rar()
	check_bow()
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://guests_%d.json"%OS.get_process_id()
	app.settings_path = "user://guests_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.6).timeout
	app.set_room(false)
	app.set_following(true)
	var paths: Array = [preload("res://vivian.gd").PATH]
	paths.append_array(OS.get_cmdline_user_args())
	for path in paths:
		var what: String = path.get_file()
		var got := pack(path)
		var rig = preload("res://catalog/pmx.gd").new().parse(got.files,got.name) if not got.is_empty() else null
		check(rig!=null,what+": not readable")
		if rig==null: continue
		app.install(rig,"Guest   /   test")
		await create_timer(1.).timeout
		var c = app.cloth
		check(c!=null and c.count>10 and c.weave.guest,what+": nothing moves")
		if c==null or c.count==0: continue
		print(what,": ",c.count," points, ",c.sheets.size()," sheets")
		# Resting hands lie beside the legs.
		var b = app.body
		for k in 2:
			var fingers: Vector3 = b.x[b.TL+k]+(b.x[b.TL+k]-b.x[b.WL+k])*.3
			check(b.skirt_push(fingers,.12*b.unit).length()<.1*b.unit,what+": a hand sinks into the leg")
		if path==paths[0]:
			check(c.sheets.any(func(s): return s[3]==0),"The skirt was not found")
			check(c.kind.has(3),"The long hair was not found")
		var still: float = await tremble()
		check(still<4.,"%s: trembles, %.2f"%[what,still])
		var rest: PackedVector3Array = c.shown.duplicate()
		app.body.march(Vector3(-.75,0.,.66)*4.3)
		await watch(2.5,what)
		var moved := 0.
		for i in c.count: moved = maxf(moved,(c.shown[i]-c.goal[i]).length()/c.scale_now)
		check(moved>.2 and rest.size()==c.count,what+": stiff in a run")
		app.body.march(Vector3.ZERO)
		await watch(1.2,what)
	for path in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("OK guests" if failures==0 else "FAILED guests")
	quit(mini(failures,1))
