extends SceneTree
# Poses read off the films in VisualConcepts/movement, and the way from them to the tables of
# strides.gd. After a change here:
#   .tools/Godot.exe --headless --path . --script res://living/strides_source.gd
# Pixels are those of a film frame cut to its middle and scaled to 480 across.
const HEAD := """extends RefCounted

# Three gaits read frame by frame off films of the game the model comes from, taken from
# the side, the front and behind (VisualConcepts/movement). Every table is one stride of
# 64 moments, told for the left side; the right side is its mirror image half a stride
# later. Lengths are shares of the leg. Written by strides_source.gd.
"""
const N := 64
const LEG := .9329
const REST := .197   # ankle over the floor
const BACK := 18.    # px from the ankle strap to the joint
# time, leg (0 far, 1 near), strap x, y, sole pitch (toes down +), shin lean back
const RUN_LEGS := [[2.0,0,297,438,25,17],[2.0,1,200,447,45,37],[2.033,0,312,442,12,13],[2.033,1,185,440,54,43],
[2.067,0,343,447,-3,-8],[2.067,1,160,410,57,55],[2.1,0,350,455,-15,-11],[2.1,1,157,385,68,82],[2.133,0,362,450,-18,-14],[2.133,1,158,377,72,90],
[2.167,0,355,467,-10,-17],[2.167,1,172,357,92,107],[2.2,0,340,472,-4,-10],[2.2,1,185,357,99,110],[2.233,0,333,472,0,-5],[2.233,1,193,355,98,110],
[2.267,0,273,475,0,12],[2.267,1,230,375,88,103],[2.3,0,242,478,0,20],[2.3,1,240,388,77,91],[2.333,0,230,474,15,20],[2.333,1,252,407,62,73],
[2.367,0,197,447,56,36],[2.367,1,310,447,35,25],[2.4,0,175,422,60,50],[2.4,1,350,452,12,-5],[2.433,0,165,412,64,59],[2.433,1,358,454,3,-9],
[2.467,0,157,382,70,76],[2.467,1,378,452,-10,-17],[2.5,0,165,367,85,90],[2.5,1,380,454,-15,-18]]
const WALK_LEGS := [[4.0,0,308,470,12,3],[4.0,1,238,480,0,16],[4.067,0,328,478,-6,-9],[4.067,1,217,487,0,20],[4.133,0,340,478,-20,-17],[4.133,1,203,485,0,25],
[4.2,0,343,487,-17,-14],[4.2,1,182,485,8,30],[4.267,0,332,480,0,-7],[4.267,1,182,475,35,38],[4.333,0,315,480,0,0],[4.333,1,195,465,52,43],
[4.4,0,288,480,0,5],[4.4,1,238,460,55,40],[4.467,0,260,480,0,8],[4.467,1,272,464,38,33],[4.533,0,240,478,0,13],[4.533,1,295,470,25,22],
[4.6,0,225,480,0,17],[4.6,1,335,478,0,-5],[4.667,0,205,480,0,25],[4.667,1,363,477,-12,-20],[4.733,0,188,480,3,28],[4.733,1,360,485,-12,-19],
[4.8,0,173,469,28,36],[4.8,1,342,482,0,-8],[4.867,0,180,462,48,43],[4.867,1,323,485,0,-2],[4.933,0,208,452,60,50],[4.933,1,305,484,0,3],[5.0,0,255,457,55,38],[5.0,1,272,482,0,8]]
const WALK_HIP := {4.0:274,4.067:274,4.133:274,4.2:271,4.267:276,4.333:279,4.4:278,4.467:274,4.533:272,4.6:271,4.667:271,4.733:269,4.8:275,4.867:278,4.933:279,5.0:276}
# phase, upper arm and forearm in the side view: degrees from hanging, forwards +
const RUN_ARMS := [[.66,-24,46],[.70,-30,53],[.75,-34,52],[.80,-37,55],[.85,-36,53],[.90,-36,54],[.95,-35,55],[0.,-33,57],[.04,-30,56],[.10,-18,66],[.15,-13,76],[.19,-7,86],[.25,5,100],[.29,4,113],[.34,10,120],[.40,12,120],[.44,11,109],[.48,8,98],[.52,6,97],[.575,-3,76],[.62,-5,60],[.66,-12,51],[.71,-24,53],[.75,-34,58]]
const WALK_ARMS := [[.295,0,27],[.36,2,41],[.42,2,46],[.48,4,48],[.55,0,41],[.60,-4,37],[.67,-4,28],[.73,-2,14],[.79,-5,7],[.855,-9,2],[.92,-17,-3],[.98,-17,-2],[.04,-19,0],[.105,-19,8],[.165,-8,14],[.225,0,25]]
# phase, how far to the outside elbow and wrist lie, in metres
const RUN_OUT := [[.87,.12,.10],[.07,.115,.12],[.2,.10,.0],[.35,.075,-.12],[.55,.075,-.16],[.69,.09,.0]]
const WALK_OUT := [[.97,.12,.115],[.13,.12,.11],[.3,.115,.12],[.5,.12,.145],[.72,.105,.1]]

func solve(m: Array, v: Array) -> Array:
	var n := v.size()
	for i in n:
		var top := i
		for j in range(i,n): if absf(m[j][i])>absf(m[top][i]): top = j
		var t = m[i]; m[i] = m[top]; m[top] = t; t = v[i]; v[i] = v[top]; v[top] = t
		for j in range(i+1,n):
			var f: float = m[j][i]/m[i][i]
			for k in range(i,n): m[j][k] -= f*m[i][k]
			v[j] -= f*v[i]
	for i in range(n-1,-1,-1):
		for k in range(i+1,n): v[i] -= m[i][k]*v[k]
		v[i] /= m[i][i]
	return v
func basis_of(p: float, k: int) -> Array:
	var out := [1.]
	for h in range(1,k+1): out.append_array([cos(TAU*h*p),sin(TAU*h*p)])
	return out
# closed curve through points [phase,value,weight]
func fit(points: Array, k: int, ridge := .02) -> Array:
	var n := 2*k+1; var m := []; var v := []
	for i in n:
		m.append([]); v.append(0.)
		for j in n: m[i].append(0.)
	for q in points:
		var b := basis_of(q[0],k)
		for i in n:
			v[i] += b[i]*q[1]*q[2]
			for j in n: m[i][j] += b[i]*b[j]*q[2]
	for i in range(1,n): var h := (i+1)/2; m[i][i] += ridge*h*h*.25
	var c := solve(m,v); var line := []
	for i in N:
		var b := basis_of(float(i)/N,k); var s := 0.
		for j in n: s += b[j]*c[j]
		line.append(s)
	return line
func pick(list: Array, i: int) -> Array: return list.map(func(q): return [q[0],q[i],1.])
func roll(tilt: float) -> Vector2: # y, z of the ankle when the shoe tips over its ball or heel
	var pivot := Vector3(0.,-.2,lerpf(-.09,.064,smoothstep(-.12,.12,tilt)))
	var d := pivot-pivot.rotated(Vector3.RIGHT,tilt)
	return Vector2(d.y,d.z)
func at(line: Array, p: float) -> float:
	var u := fposmod(p,1.)*N; var i := int(u)
	return lerpf(line[i%N],line[(i+1)%N],u-i)

func hop(o: Dictionary, p: float) -> float:
	if o.has("high"): return at(o.high,p*2.)
	return o.height-o.bob*(cos(TAU*2.*(p-o.low))+.12*cos(TAU*4.*(p-o.low)))
# In a run hip and floor give the leg its direction, the film gives the bend of the knee.
# Both are smooth, so the knee is as well.
func bend(o: Dictionary, pitch: Array, step: float, zs: Array, ys: Array, z: Array, y: Array):
	const A := .457; const B := .4757
	var arc := []
	for s in o.stance: # hips over a foot that stands, from the bend of its knee
		var r := roll(at(pitch,s[0])); var v: float = o.land-s[0]*step+r.y
		var l := A*A+B*B+2.*A*B*cos(deg_to_rad(s[1]))
		arc.append([s[0]*2.,REST+r.x+sqrt(l-v*v)-1.1257,2.])
	for s in o.top: arc.append([s[0]*2.,s[1],1.])
	o.high = fit(arc,3,.002)
	var high := func(p: float) -> float: return 1.1257+hop(o,p)
	var flat := func(p: float) -> Vector2: # hip to ankle while the foot stands
		var r := roll(at(pitch,p)); return Vector2(o.land-p*step+r.y,high.call(p)-REST-r.x)
	var knee := func(v: Vector2) -> float: return rad_to_deg(PI-acos(clampf((A*A+B*B-v.length_squared())/(2.*A*B),-1.,1.)))
	var off: Vector2 = flat.call(o.stand); var down := roll(at(pitch,0.)); var on := Vector2(o.land+down.y,high.call(0.)-REST-down.x)
	var dirs := []
	for i in zs.size(): if zs[i][2]<1.5: dirs.append([zs[i][0],atan2(zs[i][1],high.call(zs[i][0])-ys[i][1]),1.])
	for i in 7: var v: Vector2 = flat.call(o.stand*i/6.); dirs.append([o.stand*i/6.,atan2(v.x,v.y),5.])
	var way := fit(dirs,5,.004)
	var e0 := atan2(off.x,off.y)-at(way,o.stand); var e1 := atan2(on.x,on.y)-at(way,0.)
	var pts: Array = [[o.stand,knee.call(off)]]+o.flex+[[1.,knee.call(on)]]
	var slope := []
	for i in pts.size():
		var a: Array = pts[maxi(0,i-1)]; var b: Array = pts[mini(pts.size()-1,i+1)]; slope.append((b[1]-a[1])/(b[0]-a[0]))
	slope[0] = (knee.call(flat.call(o.stand+.01))-knee.call(flat.call(o.stand-.01)))/.02; slope[-1] = (knee.call(flat.call(.01))-knee.call(on))/.01
	for i in N:
		var p := float(i)/N
		if p<=o.stand: var v: Vector2 = flat.call(p); z[i] = v.x; y[i] = high.call(p)-v.y; continue
		var j := 0
		while pts[j+1][0]<p: j += 1
		var w: float = pts[j+1][0]-pts[j][0]; var u: float = (p-pts[j][0])/w
		var f := deg_to_rad((2.*u*u*u-3.*u*u+1.)*pts[j][1]+(u*u*u-2.*u*u+u)*w*slope[j]+(-2.*u*u*u+3.*u*u)*pts[j+1][1]+(u*u*u-u*u)*w*slope[j+1])
		var long := sqrt(A*A+B*B+2.*A*B*cos(f))
		var a := at(way,p)+e0*(1.-smoothstep(0.,.12,p-o.stand))+e1*smoothstep(.85,1.,p)
		z[i] = sin(a)*long; y[i] = high.call(p)-cos(a)*long
func gait(name: String, o: Dictionary) -> String:
	var zs := []; var ys := []; var ps := []
	for s in o.legs:
		var p := fposmod((s[0]-o.lands[s[1]])/o.period,1.)
		var a := deg_to_rad(s[5]); var hip: float = o.hip[s[0]] if o.hip is Dictionary else o.hip
		var x: float = s[2]+lerpf(BACK,32.,maxf(0.,sin(a)))*-sin(a); var y: float = s[3]+BACK*cos(a)
		ps.append([p,deg_to_rad(s[4]),1.])
		if p>.03 and p<o.stand-.03: continue
		zs.append([p,(x-hip)/o.scale,1.]); ys.append([p,(o.floor-y)/o.scale,1.])
	for i in 7: ps.append([lerpf(.045,o.stand*o.flat,i/6.),0.,1.5])
	var pitch := fit(ps,o.k,.01)
	var step: float = o.speed*o.time
	for i in 9: # on the floor the foot goes back as fast as she goes forth
		var p: float = o.stand*i/8.; var r := roll(at(pitch,p))
		zs.append([p,o.land-p*step+r.y,2.]); ys.append([p,REST+r.x,2.])
	var z := fit(zs,o.k,.004); var y := fit(ys,o.k,.004)
	if o.has("flex"): bend(o,pitch,step,zs,ys,z,y)
	var t := {"speed":o.speed/LEG,"time":o.time,"stand":o.stand,"leg":LEG}
	for k in ["hips","chest","head","hip_x","hip_y","hip_z","pitch","lift","shoulder","upper","lower","palm","knee","travel","side_way","roll_y","roll_z"]: t[k] = []
	var upper := fit(pick(o.arms,1),4); var lower := fit(pick(o.arms,2),4); var out_u := fit(pick(o.out,1),2); var out_l := fit(pick(o.out,2),2)
	var place := []
	for i in N:
		var p := float(i)/N
		var wave := func(size: float, top: float, n := 1) -> float: return size*cos(TAU*n*(p-top))
		var hips := Quaternion.from_euler(Vector3(wave.call(o.nod*.5,o.low+.25,2),wave.call(o.hip_turn,.95),wave.call(o.hip_roll,o.stand*.5)))
		var chest := Quaternion.from_euler(Vector3(wave.call(o.nod,o.low+.05,2),wave.call(o.chest_turn,o.turn_at),wave.call(-o.chest_roll,o.stand*.5)))
		var head := Quaternion.from_euler(Vector3(wave.call(o.nod*.6,o.low+.12,2),wave.call(o.chest_turn*.12,o.turn_at),wave.call(-o.chest_roll*.6,o.stand*.5+.06)))
		for q in [["hips",hips],["chest",chest],["head",head]]: t[q[0]].append_array([q[1].x,q[1].y,q[1].z,q[1].w])
		t.hip_x.append(wave.call(o.sway,o.stand*.5)/LEG)
		t.hip_y.append(1.+hop(o,p)/LEG)
		t.hip_z.append(wave.call(o.surge,o.low+.3,2)/LEG)
		var r := roll(pitch[i])
		t.pitch.append(pitch[i]); t.roll_y.append(r.x/LEG); t.roll_z.append(r.y/LEG)
		place.append(z[i]-r.y)
		t.lift.append((y[i]-REST-r.x)/LEG*(smoothstep(0.,.05,minf(absf(p-o.stand),1.-p)) if not o.has("flex") else 1.) if p>o.stand else 0.)
		t.shoulder.append_array([0.,0.,0.])
		for q in [["upper",upper,out_u,.269],["lower",lower,out_l,.25]]:
			var side: float = clampf(q[2][i]/q[3],-.8,.8); var a := deg_to_rad(q[1][i]); var rest := sqrt(1.-side*side)
			var d := Vector3(side,-cos(a)*rest,sin(a)*rest); t[q[0]].append_array([d.x,d.y,d.z])
			if q[0]=="lower":
				d = d.lerp(Vector3(0.,-1.,.0),o.hand).normalized(); t.palm.append_array([d.x,d.y,d.z])
		t.knee.append_array([-.006,0.,.12])
	var first: float = at(place,o.stand)+o.stand*step; var last: float = at(place,0.)+step
	for i in N+1:
		var u := i/float(N); var p := lerpf(o.stand,1.,u)
		var w := at(place,p)+p*step
		t.travel.append((w-first)/(last-first)); t.side_way.append(o.around*pow(sin(PI*u),2.)/LEG)
	t["width"] = .05; t["ahead"] = (at(place,0.)+.028)/(step*o.stand); t["lean"] = o.lean
	print(name," ahead %.3f stance %.3f lift max %.3f z %.2f..%.2f"%[t.ahead,step*o.stand,t.lift.max(),z.min(),z.max()])
	var s := "const %s := {\n"%name
	for k in t:
		if t[k] is Array: s += "\t\"%s\":[%s],\n"%[k,",".join(t[k].map(func(v): return String.num(v,4)))]
		else: s += "\t\"%s\":%s,\n"%[k,String.num(t[k],4)]
	return s+"}\n"

func _initialize():
	var walk := {"legs":WALK_LEGS,"hip":WALK_HIP,"lands":[4.22,4.755],"period":1.07,"floor":557.,"scale":268.,"k":6,"stand":.53,"flat":.72,"land":.28,
		"speed":1.22,"time":1.07,"arms":WALK_ARMS,"out":WALK_OUT,"hand":.1,"nod":.01,"low":.06,"hip_turn":-.09,"hip_roll":.045,"chest_turn":-.08,"turn_at":.45,"chest_roll":.02,
		"sway":.011,"height":-.03,"bob":.011,"surge":.0,"around":.036,"lean":.02}
	var run := {"legs":RUN_LEGS,"hip":297.,"lands":[2.215,2.58],"period":.73,"floor":547.,"scale":268.,"k":7,"stand":.17,"flat":.5,"land":.15,
		"speed":3.7,"time":.73,"arms":RUN_ARMS,"out":RUN_OUT,"hand":.12,"nod":.03,"low":.085,"hip_turn":-.17,"hip_roll":.06,"chest_turn":-.36,"turn_at":.33,"chest_roll":.05,
		"sway":.012,"stance":[[0.,28.],[.035,36.],[.07,40.],[.11,37.],[.145,31.],[.17,27.]],"top":[[.25,.004],[.3,.02],[.35,.022],[.4,.012],[.45,-.012]],"flex":[[.2,26.5],[.23,32.],[.26,41.5],[.3,57.],[.35,77.],[.4,93.],[.45,104.],[.5,111.],[.55,112.],[.6,105.],[.65,91.],[.7,72.],[.75,53.],[.8,38.],[.85,28.],[.9,24.],[.95,25.]],"surge":.0,"around":.02,"lean":.27}
	var fast := run.duplicate(); fast.merge({"speed":4.3,"time":.685,"lean":.25,"land":.165},true)
	var f := FileAccess.open("res://living/strides.gd",FileAccess.WRITE)
	f.store_string(HEAD+gait("WALK",walk)+gait("JOG",run)+gait("RUN",fast)); f.close(); quit()
