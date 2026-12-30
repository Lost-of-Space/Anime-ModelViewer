extends RefCounted

# How the interface looks. The values go to the shaders of the glass as global uniforms,
# see [shader_globals] in project.godot, so a change is seen everywhere at once.
const START := {
	"milk":Color(.93,.95,.96,.216),      # the panels, alpha is how dense they are
	"mint":Color(.36,.85,.80,.74),       # what is chosen
	"night":Color(.075,.07,.115,.915),   # the main buttons
	"halo":Color(.60,.27,.94,1.),        # the light they shed, alpha is its strength
	"shade":1.,"shine":1.,"rainbow":1.,"lift":1.,"carve":1.,
	"cards":1.                           # colour behind the characters, 0 is clear glass, not part of a look
}
# Whole looks. What is not named stays as in START.
const SETS := {
	"Прозоре":{},
	"Концепт":{"milk":Color(.86,.895,.92,.80)},
	"Тепле":{"milk":Color(.945,.905,.86,.76),"mint":Color(.96,.70,.42,.78),"halo":Color(.95,.45,.22,1.)},
	"Лаванда":{"milk":Color(.885,.87,.945,.78),"mint":Color(.68,.60,.96,.76),"halo":Color(.60,.27,.94,1.)}
}
static var values := START.duplicate()

static func change(key: String, to):
	values[key] = to
	tell(key)

static func tell(key: String):
	if key=="carve": return
	var v = values[key]
	RenderingServer.global_shader_parameter_set("ui_"+key,Vector4(v.r,v.g,v.b,v.a) if v is Color else v)

static func wear(title: String):
	for key in START:
		if key!="cards": change(key,SETS[title].get(key,START[key]))

# The name of the whole look that is worn now, or nothing.
static func worn() -> String:
	for title in SETS:
		if START.keys().all(func(key): return key=="cards" or same(values[key],SETS[title].get(key,START[key]))): return title
	return ""

static func same(a, b) -> bool:
	return a.is_equal_approx(b) if a is Color else is_equal_approx(a,b)

static func load_from(config: ConfigFile):
	for key in START:
		var v = config.get_value("look",key,START[key])
		change(key,v if typeof(v)==typeof(START[key]) else START[key])

static func save_to(config: ConfigFile):
	for key in START: config.set_value("look",key,values[key])

static func as_text() -> String:
	var lines := PackedStringArray()
	for key in START:
		var v = values[key]
		lines.append("%s = %s"%[key,"Color(%.3f, %.3f, %.3f, %.3f)"%[v.r,v.g,v.b,v.a] if v is Color else "%.2f"%v])
	return "\n".join(lines)
