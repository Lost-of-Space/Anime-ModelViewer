extends RefCounted

# How a whole body walks, jogs and runs, read from strides taken off film (see strides.gd).
# The phase is 0 when a foot touches the floor and 1 when it does so again. Everything
# between the three gaits is a mixture, so she changes from one into another without a seam.
const Strides = preload("res://living/strides.gd")
const DATA := [Strides.WALK,Strides.JOG,Strides.RUN]
const SPEEDS := [1.22,3.7,4.3]  # metres per second she takes them at
const STEP := [.535,.365,.3425] # seconds from one foot to the other
const LEAN := [.02,.36,.41]      # of the chest to the front
const SAMPLES := 64
static var tables := {}

# 0 walking, 1 jogging, 2 running.
static func style(speed: float) -> float:
	return smoothstep(SPEEDS[0]+.2,2.6,speed)+smoothstep(SPEEDS[1],SPEEDS[2],speed)

static func mix(values: Array, style: float) -> float:
	var i := clampi(int(style),0,1)
	return lerpf(values[i],values[i+1],style-i)

# Share of the stride a foot stands, where it lands and so on.
static func value(name: String, style: float) -> float:
	var i := clampi(int(style),0,1)
	return lerpf(DATA[i][name],DATA[i+1][name],style-i)

static func table(name: String, i: int) -> PackedFloat32Array:
	var id := name+str(i)
	if not tables.has(id): tables[id] = PackedFloat32Array(DATA[i][name])
	return tables[id]

# A number somewhere on the closed curve of a stride.
static func read(line: PackedFloat32Array, p: float, wide: int, part: int) -> float:
	var at := fposmod(p,1.)*SAMPLES
	var i := int(at)
	return cubic_interpolate(line[(i%SAMPLES)*wide+part],line[((i+1)%SAMPLES)*wide+part],line[posmod(i-1,SAMPLES)*wide+part],line[((i+2)%SAMPLES)*wide+part],at-i)

static func number(name: String, p: float, style: float) -> float:
	var i := clampi(int(style),0,1)
	return lerpf(read(table(name,i),p,1,0),read(table(name,i+1),p,1,0),style-i)

static func vector(name: String, p: float, style: float) -> Vector3:
	var i := clampi(int(style),0,1)
	var out := Vector3.ZERO
	for k in 3: out[k] = lerpf(read(table(name,i),p,3,k),read(table(name,i+1),p,3,k),style-i)
	return out

static func turn(name: String, p: float, style: float) -> Quaternion:
	var i := clampi(int(style),0,1)
	var out := Vector4.ZERO
	for k in 4: out[k] = lerpf(read(table(name,i),p,4,k),read(table(name,i+1),p,4,k),style-i)
	return Quaternion(out.x,out.y,out.z,out.w).normalized()

# A curve over the time a foot is in the air, 0 to 1.
static func flight(name: String, t: float, style: float) -> float:
	var i := clampi(int(style),0,1)
	var sum := 0.
	for n in 2:
		var line := table(name,i+n)
		var at := clampf(t,0.,1.)*SAMPLES
		var k := mini(int(at),SAMPLES-1)
		sum += cubic_interpolate(line[k],line[k+1],line[maxi(0,k-1)],line[mini(SAMPLES,k+2)],at-k)*(1.-absf(style-i-n))
	return sum

# A running stride lifts off at 17%, a walking stride at 53%. Blend like
# events, not samples where one recording still has its foot on the floor.
# Negative time denotes stance (-1..0), positive time denotes swing (0..1).
static func foot_sample(name: String, event: float, style: float, width := 1, part := 0) -> float:
	var i := clampi(int(style),0,1)
	var result := 0.
	for n in 2:
		var contact: float = DATA[i+n].stand
		var p := contact+event*(contact if event<0. else 1.-contact)
		result += read(table(name,i+n),p,width,part)*(1.-absf(style-i-n))
	return result

static func knee(event: float, style: float) -> Vector3:
	return Vector3(foot_sample("knee",event,style,3,0),foot_sample("knee",event,style,3,1),foot_sample("knee",event,style,3,2))

static func pitch(p: float, style: float) -> float:
	return number("pitch",p,style)

# How far the hips are below or above those of a standing body. Shorter steps than the
# recorded ones, given as a share of them, need less of it.
static func drop(p: float, style: float, long: float) -> float:
	return (number("hip_y",p,style)-1.)*clampf(long*long,.3,1.15)

static func natural(style: float) -> float: # length of a stride in legs
	return lerpf(DATA[clampi(int(style),0,1)].speed*DATA[clampi(int(style),0,1)].time,DATA[clampi(int(style),0,1)+1].speed*DATA[clampi(int(style),0,1)+1].time,style-clampi(int(style),0,1))

static func lift(p: float, style: float) -> float:
	return maxf(0.,number("lift",p,style))
