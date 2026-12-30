extends RefCounted

# Poses and animations that came inside the model file. While one is shown it moves the
# whole skeleton, afterwards the character goes back to living on her own. Every change
# melts from whatever was on the screen.
const MELT := .42

class Clip:
	var key: StringName
	var title: String
	var length: float
	var still: bool        # a pose: nothing in it moves
	var player: AnimationPlayer

# Runs before the other modifiers and mixes the last visible pose into the new one.
class Melt extends SkeletonModifier3D:
	var from: Array[Transform3D] = []
	var shown: Array[Transform3D] = []
	var share := 1.
	func capture():
		var rig := get_skeleton()
		var halfway := active and shown.size()==rig.get_bone_count()
		var next: Array[Transform3D] = []
		for i in rig.get_bone_count(): next.append(shown[i] if halfway else rig.get_bone_pose(i))
		from = next
		share = 0.
		active = true
	func _process_modification():
		var rig := get_skeleton()
		if not rig or from.size()!=rig.get_bone_count(): return
		shown.resize(from.size())
		for i in from.size():
			var pose := rig.get_bone_pose(i)
			# Bones scaled to nothing cannot be turned half way.
			if share<1. and absf(from[i].basis.determinant())>1e-9 and absf(pose.basis.determinant())>1e-9:
				pose = from[i].interpolate_with(pose,share)
			shown[i] = pose
			rig.set_bone_pose(i,pose)

var clips: Array[Clip] = []
var current := -1
var playing := false
var loop := true
var time := 0.
var model: Node3D
var rests := []          # [object, property, value] as the file had them
var melts: Array[Melt] = []
var progress := 1.
var root_from := Transform3D.IDENTITY

func poses() -> int:
	return clips.filter(func(c): return c.still).size()

func chosen() -> Clip:
	return clips[current] if current>=0 else null

func bind(holder: Node3D):
	clips.clear()
	rests.clear()
	melts.clear()
	current = -1
	playing = false
	progress = 1.
	time = 0.
	model = holder
	if not model: return
	var known := {}
	var titles := {}
	for player: AnimationPlayer in model.find_children("*","AnimationPlayer",true,false):
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for key in player.get_animation_list():
			var animation := player.get_animation(key)
			if key==&"RESET" or animation.get_track_count()==0: continue
			var clip := Clip.new()
			clip.key = key
			clip.player = player
			clip.length = animation.length
			clip.still = is_still(animation)
			clip.title = readable(key)
			if clip.title.is_empty(): clip.title = "Поза" if clip.still else "Анімація"
			titles[clip.title] = titles.get(clip.title,0)+1
			if titles[clip.title]>1: clip.title += " %d"%titles[clip.title]
			clips.append(clip)
			remember_rest(player,animation,known)

# Exporters wrap names in their own words: "Armature|Walk_Cycle|BaseLayer".
static func readable(key: String) -> String:
	var parts := Array(key.get_slice("/",key.get_slice_count("/")-1).split("|",false)).filter(func(p):
		return p.to_lower() not in ["armature","baselayer","base layer","layer0","mixamo.com","take 001","rig","scene"])
	return "" if parts.is_empty() else String(parts.back()).replace("_"," ").strip_edges()

static func is_still(animation: Animation) -> bool:
	if animation.length<=.05: return true
	for track in animation.get_track_count():
		var first = null
		for k in animation.track_get_key_count(track):
			var value = animation.track_get_key_value(track,k)
			if k==0: first = value
			elif not alike(first,value): return false
	return true

static func alike(a, b) -> bool:
	match typeof(a):
		TYPE_QUATERNION: return absf(a.dot(b))>.999995
		TYPE_VECTOR3: return a.distance_to(b)<=.0005*maxf(1.,a.length())
		TYPE_FLOAT: return absf(a-b)<.001
	return a==b

func remember_rest(player: AnimationPlayer, animation: Animation, known: Dictionary):
	var base := player.get_node_or_null(player.root_node)
	if not base: return
	for track in animation.get_track_count():
		var path := animation.track_get_path(track)
		var node := base.get_node_or_null(NodePath(path.get_concatenated_names()))
		if not node: continue
		if node is Skeleton3D:
			if known.has(node): continue
			known[node] = true
			for i in node.get_bone_count(): rests.append([node,i,node.get_bone_pose(i)])
			var melt := Melt.new()
			melt.active = false
			node.add_child(melt)
			node.move_child(melt,0)
			melts.append(melt)
			continue
		var place := [node,"transform"]
		match animation.track_get_type(track):
			Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D: pass
			Animation.TYPE_BLEND_SHAPE: place[1] = "blend_shapes/"+path.get_concatenated_subnames()
			_:
				var found := base.get_node_and_resource(path)
				place = [found[1] if found[1] else found[0],String(found[2]).trim_prefix(":")]
		if known.has(place): continue
		known[place] = true
		rests.append([place[0],place[1],place[0].get_indexed(place[1])])

func to_rest():
	for rest in rests:
		if rest[1] is int: rest[0].set_bone_pose(rest[1],rest[2])
		else: rest[0].set_indexed(rest[1],rest[2])

func melt_from_here():
	for melt in melts: melt.capture()
	root_from = model.transform
	progress = 0.

func play(index: int):
	melt_from_here()
	if current>=0 and clips[current].player!=clips[index].player: clips[current].player.active = false
	# Parts that this clip does not mention must not keep the shape of the previous one.
	to_rest()
	current = index
	time = 0.
	playing = not chosen().still
	chosen().player.active = true
	chosen().player.assigned_animation = chosen().key
	show_time()

func stop():
	if current<0: return
	melt_from_here()
	chosen().player.active = false
	to_rest()
	current = -1
	playing = false

func toggle():
	if current<0 or chosen().still: return
	if not playing and time>=chosen().length-.001: time = 0.
	playing = not playing

func seek(to: float):
	if current<0: return
	time = clampf(to,0.,chosen().length)
	show_time()

func show_time():
	chosen().player.seek(time,true)

func shift(by: Vector3):
	root_from.origin += by

func step(dt: float):
	if not is_instance_valid(model): return
	if current>=0:
		if playing:
			time += dt
			if time>=chosen().length:
				time = fposmod(time,chosen().length) if loop else chosen().length
				playing = loop
		show_time()
	if progress>=1.:
		# The last mixed picture was the pure pose already.
		for melt in melts: melt.active = false
		return
	progress = minf(progress+dt/MELT,1.)
	var share := smoothstep(0.,1.,progress)
	model.transform = root_from.interpolate_with(model.transform,share)
	for melt in melts: melt.share = share
