extends RefCounted

# Short upper-body actions over the foot solver. Directions are relative
# to the chest, so the same action fits different arm lengths.
enum { BRAKE, LAUNCH }
const Turn = preload("res://living/turn.gd")
const ACTIONS := [
	[
		# Open both elbows to balance, catch the weight with the forearms,
		# or sweep one arm behind the hips.
		[.68, Vector3(.89,-.38,-.25), Vector3(.68,-.45,.54), Vector3(.06,.09,-.10)],
		[.56, Vector3(.28,-.94,.16), Vector3(-.22,.48,.88), Vector3(-.09,-.11,.04)],
		[.75, Vector3(.45,-.55,-.74), Vector3(.33,-.92,.18), Vector3(.14,.17,-.05)],
	],
	[
		# A compact pump, a long backswing, or a wider drive across the body.
		[.54, Vector3(.18,-.91,.36), Vector3(-.10,.68,.73), Vector3(.13,-.12,.03)],
		[.65, Vector3(.25,-.52,-.82), Vector3(.12,-.69,.71), Vector3(.20,.16,-.07)],
		[.61, Vector3(.67,-.68,.32), Vector3(-.59,.28,.76), Vector3(.06,-.19,.09)],
	],
]

var rng := RandomNumberGenerator.new()
var bags := [[],[]]
var last := [-1,-1]
var pulses := []
var chest := Vector3.ZERO
var arms := [0.,0.]
var upper := [Vector3.ZERO,Vector3.ZERO]
var lower := [Vector3.ZERO,Vector3.ZERO]
var running := false
var peak := 0.
var cutting := false
var waiting_exit := false

func choose(kind: int) -> int:
	var bag: Array = bags[kind]
	if bag.is_empty():
		bag.assign(range(ACTIONS[kind].size()))
	# Exclude the last choice even when starting a fresh bag.
	var options := bag.duplicate()
	options.erase(last[kind])
	var index: int = options[rng.randi_range(0,options.size()-1)]
	bag.erase(index)
	last[kind] = index
	return index

func play(b, kind: int, intensity: float):
	var support: int = 0 if b.feet[0].phase<b.feet[1].phase else 1
	if b.feet[0].air!=b.feet[1].air: support = 1 if b.feet[0].air else 0
	var lead := support if kind==LAUNCH else 1-support
	if b.held and b.grip.side>=0: lead = 1-b.grip.side
	var action: Array = ACTIONS[kind][choose(kind)]
	# Let an interrupted action fade while the new one gathers strength.
	for p in pulses: p.ending = true
	pulses.append({ "action":action, "lead":lead, "age":0., "fade":1., "ending":false,
		"power":intensity, "duration":action[0]*lerpf(1.18,.94,intensity) })

func update(b, dt: float):
	var speed: float = b.track_speed.length()
	var cut: bool = b.turn_plan.phase==Turn.Phase.CUT
	var active: bool = b.turn_plan.enabled and b.walking and b.held_foot<0 and not b.homing
	if not active:
		running = false
		waiting_exit = false
		peak = 0.
	elif running:
		peak = maxf(peak,speed)
		if b.halting or (cut and not cutting) or (not cut and speed<1.75 and b.wish.length()<1.35):
			play(b,BRAKE,smoothstep(1.35,3.9,peak))
			running = false
			waiting_exit = cut
	else:
		# Launch during the turn as soon as the weight travels out of it.
		var exit_cut: bool = waiting_exit and b.track_speed.dot(b.turn_plan.destination)>.15
		if not b.halting and (exit_cut or (not cut and speed>1.85 and b.wish.length()>2.)):
			var power := smoothstep(1.35,3.9,peak if exit_cut else maxf(speed,b.wish.length()))
			play(b,LAUNCH,lerpf(.48,1.,power))
			peak = speed
			running = true
			waiting_exit = false
		elif not cut: waiting_exit = false
	cutting = cut
	chest = Vector3.ZERO
	arms.fill(0.)
	upper.fill(Vector3.ZERO)
	lower.fill(Vector3.ZERO)
	for i in range(pulses.size()-1,-1,-1):
		var p: Dictionary = pulses[i]
		p.age += dt
		var t: float = p.age/p.duration
		if p.ending: p.fade = move_toward(p.fade,0.,dt/.22)
		if t>=1. or p.fade<=0.:
			pulses.remove_at(i)
			continue
		var a: Array = p.action
		var weight: float = p.power*smoothstep(0.,1.,p.fade)
		var side := 1. if p.lead==0 else -1.
		chest += a[3]*Vector3(1.,side,side)*weight*smoothstep(0.,.32,t)*(1.-smoothstep(.36,1.,t))
		for k in 2:
			if b.custom[k] or (b.held and b.grip.side==k): continue
			var first: bool = k==p.lead
			var u := t if first else t-.08
			var amount := weight*smoothstep(0.,.34,u)*(1.-smoothstep(.4,.92,u))
			amount *= smoothstep(.3,1.,b.tone[k])*(.9 if first else .62)
			var mirror := Vector3(1. if k==0 else -1.,1.,1.)
			# The opposite elbow counters the leading arm's swing.
			var back: bool = a[1].z>0.
			var up: Vector3 = a[1] if first else Vector3(.36,-.8,-.58 if back else .28)
			var fore: Vector3 = a[2] if first else Vector3(.12,-.55 if back else .38,.86)
			upper[k] += up*mirror*amount
			lower[k] += fore*mirror*amount
			arms[k] += amount

func blend(k: int, trunk: Basis, dirs: Array):
	var w := minf(.92,arms[k])
	if w<=0.: return
	dirs[0] = dirs[0].lerp(trunk*upper[k].normalized(),w).normalized()
	dirs[1] = dirs[1].lerp(trunk*lower[k].normalized(),w).normalized()
