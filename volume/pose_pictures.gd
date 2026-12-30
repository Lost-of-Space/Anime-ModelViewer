extends Node

# Pictures of the poses with the character herself, and of her face in every style. A copy
# of her stands in a small hidden view, is photographed once for each, and is thrown away.
# The meshes and materials belong to the original, so this costs little memory, and
# nothing at all once the photos exist.
const Body = preload("res://living/body.gd")
const Liveliness = preload("res://volume/liveliness.gd")
const SIZE := Vector2i(336,400)
const BUDGET := 2000          # microseconds of one frame for moving into a pose
const TIME := 2.3             # seconds she needs to arrive in it
# What makes a pose: the camera comes as close as these joints allow. The head and the
# chest are always there. `turn` walks around her.
const VIEW := {
	"": {"joints":["hips"]},
	"Руки на поясі": {"joints":["left hand","right hand","left elbow","right elbow"]},
	"Рука на поясі": {"joints":["right hand","right elbow"],"turn":.25},
	"Привітання": {"joints":["right hand"]},
	"Задума": {"joints":["left hand","right hand"]},
	"Руки за спиною": {"joints":["left hand","right hand","hips"],"turn":2.55},
	"Руки складені": {"joints":["left hand","right hand"]},
	"Реверанс": {"joints":["left hand","right hand"]},
	"Перемога": {"joints":["right hand"]},
	"Потягнутися": {"joints":["left hand","right hand"]},
	"Т-поза": {"joints":["left hand","right hand"]}
}
signal taken(key: String, picture: Texture2D)
signal faced(style: int, picture: Texture2D)
var app
var photos := {}
var faces := {}
var known := []
var asked := []
var waiting := 0.
var known_face := []
var asked_face := []
var waiting_face := 0.

func fetch(look: Array, _large := false) -> Texture2D:
	return photos.get(look[0])

func signature() -> Array:
	var looks = 0
	var creator = app.get("creator")
	if creator and creator.is_current(app.model): looks = hash(creator.values)
	return [app.model.get_instance_id() if is_instance_valid(app.model) else 0,looks]

# Called while the page of the poses is in view.
func want(keys: Array, dt: float):
	if not app.rig or not app.can_pose(): return
	var now := signature()+[app.model_style]
	if now==known: return
	# Sliders and quick changes of the style settle first.
	if now!=asked:
		asked = now
		waiting = .35
		leave(poses_job)
	waiting -= dt
	if waiting>0.: return
	if known.is_empty() or known[0]!=now[0]: photos.clear()
	known = now
	shoot(keys)

# The faces are wanted all the time, they change only with the character.
func want_faces(count: int, dt: float):
	if not app.rig or not app.lighting.available(): return
	var now := signature()
	if now==known_face: return
	if now!=asked_face:
		asked_face = now
		waiting_face = .7
		leave(faces_job)
	waiting_face -= dt
	if waiting_face>0.: return
	if known_face.is_empty() or known_face[0]!=now[0]: faces.clear()
	known_face = now
	shoot_faces(count)

# One series of each kind at a time. They go on by small steps in _process(): a function
# that waits with `await` would keep the materials alive after the viewer is gone, and the
# engine crashes over them on its way out.
var poses_job := {}
var faces_job := {}

func _init():
	process_mode = PROCESS_MODE_ALWAYS

func _process(_dt: float):
	if not faces_job.is_empty(): step_faces()
	if not poses_job.is_empty(): step_poses()

func _exit_tree():
	leave(poses_job)
	leave(faces_job)

func leave(job: Dictionary):
	if job.has("view") and is_instance_valid(job.view): job.view.queue_free()
	job.clear()

func current(job: Dictionary) -> bool:
	return is_instance_valid(app.rig) and app.rig.get_instance_id()==job.source

# A picture is ready two frames after it was asked for.
func develop(job: Dictionary) -> Texture2D:
	if not job.has("due"):
		job.due = Engine.get_process_frames()+2
		job.view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if Engine.get_process_frames()<job.due: return null
	job.erase("due")
	var img: Image = job.view.get_texture().get_image()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# A hidden view with a copy of her in it.
func studio(size: Vector2i) -> Dictionary:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.gui_disable_input = true
	add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.fov = 18.
	camera.environment = app.camera.environment
	var lamps := [[],[]]      # for the original materials, for the drawn styles
	for light in app.lighting.original_lights+[app.lighting.key]:
		var lamp := DirectionalLight3D.new()
		lamp.light_energy = light.light_energy
		lamp.light_color = light.light_color
		view.add_child(lamp)
		lamp.basis = light.global_basis
		lamps[int(light==app.lighting.key)].append(lamp)
	var copy: Node3D = app.model.duplicate(0)
	copy.transform = Transform3D.IDENTITY
	copy.scale = app.model.scale
	copy.position.y = app.model.position.y
	# Names may change in a copy, the order does not.
	var way := []
	var from_rig: Node = app.rig
	while from_rig!=app.model:
		way.push_front(from_rig.get_index())
		from_rig = from_rig.get_parent()
	var found: Node = copy
	for i in way: found = found.get_child(i)
	var rig: Skeleton3D = found
	var parts := app.lighting.surfaces.map(func(entry): return [rig.get_child(entry[0].get_index()) if is_instance_valid(entry[0]) and entry[0].get_parent()==app.rig else null,entry]) as Array
	# What moves cloth and hair stays with the original.
	for child in rig.get_children():
		if child is SkeletonModifier3D:
			rig.remove_child(child)
			child.free()
	for i in app.origin.size(): rig.set_bone_pose_rotation(i,app.origin[i])
	return {"view":view,"camera":camera,"lamps":lamps,"copy":copy,"rig":rig,"parts":parts,"soft":[],"source":app.rig.get_instance_id()}

func light_for(place: Dictionary, style: int):
	var drawn: bool = style!=0 and app.lighting.available()
	for i in 2:
		for lamp in place.lamps[i]: lamp.visible = drawn==(i==1)

func shoot(keys: Array):
	leave(poses_job)
	poses_job = studio(SIZE)
	var job := poses_job
	light_for(job,app.model_style)
	job.view.add_child(job.copy)
	job.keys = keys.duplicate()
	job.origins = app.origin.duplicate()
	var angles: Array[Vector3] = []
	angles.resize(job.origins.size())
	job.angles = angles
	var rig: Skeleton3D = job.rig
	if rig.get_node_or_null("Face") is MeshInstance3D:
		var life := Liveliness.new()
		life.active = false
		life.idle = false
		rig.add_child(life)
		life.set_process(false)
		life.awake = 1.
		job.life = life

func step_poses():
	var job := poses_job
	if not current(job) or job.keys.is_empty():
		leave(job)
		return
	var key: String = job.keys[0]
	if not job.has("body"):
		var body := Body.new()
		if not body.bind(job.copy,job.rig):
			leave(job)
			return
		if app.lighting.rig: body.fit_shoe(app.lighting.sole,app.lighting.floor_plane.position.y+.001)
		body.living = false
		body.strike(key)
		job.body = body
		job.left = ceili(TIME*60.)
	if job.left>0:
		var from := Time.get_ticks_usec()
		while job.left>0 and Time.get_ticks_usec()-from<BUDGET:
			job.body.step(job.camera,1./60.,job.origins,job.angles,false)
			job.left -= 1
		if job.left>0: return
		if job.has("life"): dress(job.life,job.rig,job.body,job.origins)
		aim(job.camera,job.body,VIEW.get(key,VIEW[""]))
	var picture := develop(job)
	if not picture: return
	photos[key] = picture
	taken.emit(key,picture)
	job.body.step(job.camera,0.,job.origins,job.angles,true)
	for i in job.origins.size(): job.rig.set_bone_pose_rotation(i,job.origins[i])
	job.erase("body")
	job.keys.pop_front()

# The face and the fingers of the pose.
func dress(life: Liveliness, rig: Skeleton3D, body, origins: Array[Quaternion]):
	var face := life.face
	for i in face.get_blend_shape_count(): face.set_blend_shape_value(i,0.)
	var looks: Dictionary = body.pose.get("face",{})
	for shape in looks: life.set_shape(shape,looks[shape])
	for k in 2:
		life.grasping[k] = body.holding(k)
		if body.hold[k]>0.:
			life.grasp[k] = body.curls(k)
			life.spread[k] = body.grips[k].get("spread",0.)
	for f in life.fingers: rig.set_bone_pose_rotation(f.bone,origins[f.bone])
	life.bend_fingers(rig,100.)

func aim(camera: Camera3D, body, wish: Dictionary):
	var look := Basis(Vector3.UP,wish.get("turn",0.)-.16)*Basis(Vector3.RIGHT,-.05)
	var unit := absf(body.at(body.head).y-body.at(body.pelvis).y)
	var head: Vector3 = body.at(body.head)
	var points := [head+Vector3.UP*unit*.50,head,body.at(body.chest)]
	for joint in wish.joints:
		if joint=="hips":
			points.append(body.at(body.pelvis))
			continue
		var arm: Vector3i = body.arms[0 if joint.begins_with("left") else 1]
		if joint.ends_with("elbow"): points.append(body.at(arm.y))
		else:
			# The hand reaches further than the wrist.
			var hand: Vector3 = body.at(arm.z)
			points.append_array([hand,hand+(hand-body.at(arm.y)).normalized()*unit*.30])
	var box := AABB(look.inverse()*points[0],Vector3.ZERO)
	for p in points: box = box.expand(look.inverse()*p)
	box = box.grow(unit*.10)
	var ratio := float(SIZE.x)/SIZE.y
	# The lowest quarter lies in the dark under the name.
	var tall := maxf(maxf(box.size.y/.76,box.size.x/ratio),unit*1.25)
	var middle := box.get_center()
	middle.y = lerpf(box.end.y-tall*.5,box.get_center().y-tall*.12,.35 if box.size.y/.76<tall*.98 else 0.)
	camera.basis = look
	camera.position = look*middle+look.z*(tall*.5/tan(deg_to_rad(camera.fov*.5)))

func shoot_faces(count: int):
	leave(faces_job)
	faces_job = studio(Vector2i(300,400))
	var place := faces_job
	place.count = count
	place.style = 0
	var rig: Skeleton3D = place.rig
	place.view.add_child(place.copy)
	var head := -1
	for title in ["頭","Head","Голова","head"]:
		if head<0: head = rig.find_bone(title)
	var hips := -1
	for title in ["下半身","Hips","Таз","hips"]:
		if hips<0: hips = rig.find_bone(title)
	if head<0 or hips<0:
		leave(place)
		return
	# Hair and clothes of an own character carry the style in their materials.
	for part in rig.find_children("*","MeshInstance3D",true,false):
		if part.material_override in app.lighting.extras:
			part.material_override = part.material_override.duplicate()
			place.soft.append(part.material_override)
	var at: Vector3 = rig.global_transform*rig.get_bone_global_pose(head).origin
	var unit := absf(at.y-(rig.global_transform*rig.get_bone_global_pose(hips).origin).y)
	var look := Basis(Vector3.UP,-.22)*Basis(Vector3.RIGHT,-.03)
	place.camera.basis = look
	place.camera.position = at+Vector3.UP*unit*.13+look.z*(unit*.50/tan(deg_to_rad(9.)))
	paint(place,0)

func step_faces():
	var job := faces_job
	if not current(job):
		leave(job)
		return
	var picture := develop(job)
	if not picture: return
	faces[job.style] = picture
	faced.emit(job.style,picture)
	job.style += 1
	if job.style<job.count: paint(job,job.style)
	else: leave(job)

func paint(place: Dictionary, style: int):
	light_for(place,style)
	for mat in place.soft: mat.set_shader_parameter("anime_v2",style==app.lighting.ANIME_V2)
	for part in place.parts:
		if not part[0]: continue
		var entry: Array = part[1]
		part[0].set_surface_override_material(entry[1],app.lighting.material_for(entry,style))
