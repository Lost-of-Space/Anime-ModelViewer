extends RefCounted

# Standing poses as wishes, not as frozen joints: where the hands want to be, how she
# holds her back, her head and her feet, where she looks and what is on her face. The body
# gets there with its own muscles, keeps breathing and balancing, and can still be led by
# the hand.
#
# Lengths are in units of the body, measured from the pelvis of a figure that stands
# straight: x to the side of the arm, y up, z to the front. Shoulders are at (1.2,4.1,-.6),
# the chin at (0,5.5,.5), an arm reaches 5.2. Her left side is on the positive x.
#   wrist  place of the wrist          elbow  where the elbow points
#   on     what the hand rests on: "hip", measured from the pelvis and moving with it, or
#          "chin", measured from the middle of the head
#   palm   direction of the hand       roll   turn of the hand around the forearm
#   curl   index, middle, ring, little finger and thumb, 0 is straight
#   via    place to pass first, when the straight way leads through her body
#   spread index and middle finger apart
#   sway   a waving hand: distance, times per second
#   shrug  shoulder up and to the front
#   wait   seconds before this arm sets off
# "both" is used for the two arms, "left" and "right" for one.
#   hips, back, head  turns around x (forward), y (to her left), z (tilt)
#   weight  -1 on the right foot, 1 on the left      feet, turn  how they are moved
#   heel    how far a heel is lifted                 knee        knee turned inwards
#   tiptoe  lifts her on her toes                    crouch      bends the knees
#   look    where her eyes go, nothing means the viewer
#   face    shapes of the face, see liveliness.gd
# "beats" are small acts within the pose: they come "at" a time, "last", and return
# "every" so many seconds. What they name is added to the pose, "times" repeats it like
# a nod, and a "face" or a "look" of their own replaces the one of the pose.
const ON_HIP := {"on":"hip","wrist":Vector3(1.85,1.6,-.4),"elbow":Vector3(1.,.05,-.6),"palm":Vector3(-.3,-.75,.6),"roll":.3,"curl":[.3,.38,.46,.55,.1],"shrug":Vector2(.07,-.05)}
const LIST := {
	"Руки на поясі": {
		"left":ON_HIP,
		"right":{"on":"hip","wrist":Vector3(1.88,1.52,-.34),"elbow":Vector3(1.,.0,-.55),"palm":Vector3(-.3,-.7,.66),"roll":.3,"curl":[.26,.36,.48,.58,.1],"shrug":Vector2(.04,-.05),"wait":.12},
		"hips":Vector3(0.,-.06,.07),"back":Vector3(-.05,.06,-.05),"head":Vector3(-.03,-.05,.06),
		"weight":.6,"feet":[Vector3(-.2,0.,-.1),Vector3(-.05,0.,.55)],"turn":[.05,-.3],
		"face":{"にやり":.55,"口角上げ左":.45,"怒り":.28,"下眼上":.2},
		"beats":[
			{"at":1.3,"every":5.2,"last":.9,"times":1.,"head":Vector3(.15,0.,0.),"face":{"にやり":.9,"下眼上":.45,"にこり":.4}},
			{"at":4.6,"every":6.8,"last":2.2,"head":Vector3(-.03,.05,-.14),"back":Vector3(0.,-.05,.04),"face":{"にやり":.6,"上":.6,"口角上げ右":.4}}]},
	"Рука на поясі": {
		"right":ON_HIP,
		"left":{"wrist":Vector3(2.35,-.75,.25),"elbow":Vector3(.5,.1,-1.),"palm":Vector3(.25,-1.,.35),"roll":-.15,"curl":[.18,.26,.34,.42,.12],"wait":.1},
		"hips":Vector3(0.,.12,-.1),"back":Vector3(-.03,-.1,.08),"head":Vector3(.02,.03,-.1),
		"weight":-1.,"feet":[Vector3(-.15,0.,.75),Vector3(.25,0.,0.)],"turn":[.32,-.06],"heel":[.35,0.],"knee":[.12,0.],
		"face":{"にやり":.75,"下眼上":.3,"にこり":.35},
		"beats":[
			{"at":2.4,"every":6.0,"last":2.6,"head":Vector3(0.,-.06,.2),"left":{"wrist":Vector3(.25,.3,.2)},"face":{"口角上げ左":.8,"にやり":.4,"じと目":.35,"上":.4}},
			{"at":6.6,"every":8.2,"last":.7,"times":1.,"head":Vector3(.1,0.,-.05),"wink":true}]},
	"Привітання": {
		"right":{"wrist":Vector3(2.75,5.9,1.1),"elbow":Vector3(.75,-1.,.05),"palm":Vector3(.05,1.,.12),"roll":1.2,"curl":[.04,.06,.1,.16,.12],"sway":Vector2(1.,1.45),"shrug":Vector2(.05,0.)},
		"left":{"wrist":Vector3(2.1,.0,.85),"elbow":Vector3(.8,.0,-.8),"palm":Vector3(-.1,-1.,.45),"roll":-.3,"curl":[.22,.3,.38,.46,.12],"wait":.1},
		"hips":Vector3(0.,-.05,.08),"back":Vector3(.02,.05,-.05),"head":Vector3(.02,0.,-.13),
		"weight":.8,"feet":[Vector3(-.25,0.,.1),Vector3(.2,0.,-.35)],"turn":[.12,-.25],"heel":[0.,.6],"knee":[0.,.12],
		"face":{"ワ２":.72,"にやり":.4,"にこり":.6,"下眼上":.35,"上":.25},
		"beats":[
			{"at":.5,"every":5.6,"last":.9,"times":2.,"tiptoe":.32,"edge":.2},
			{"at":1.6,"every":4.1,"last":1.7,"head":Vector3(.05,0.,-.07),"face":{"笑い":1.,"ワ２":.9,"にこり":.8}}]},
	"Задума": {
		"right":{"on":"chin","wrist":Vector3(1.05,-2.5,1.75),"elbow":Vector3(.8,-1.,.1),"palm":Vector3(-.25,1.,-.2),"roll":.4,"curl":[.12,.85,1.,1.05,.25],"shrug":Vector2(.04,.1)},
		"left":{"wrist":Vector3(-.35,1.95,1.85),"elbow":Vector3(1.,-.6,.0),"palm":Vector3(-1.,.12,.1),"roll":.2,"curl":[.3,.34,.4,.46,.1],"wait":.15},
		"hips":Vector3(0.,.08,.08),"back":Vector3(.05,-.08,-.05),"head":Vector3(.05,0.,.12),
		"weight":.85,"feet":[Vector3(-.3,0.,0.),Vector3(.05,0.,.7)],"turn":[.05,-.32],"heel":[0.,.3],"knee":[0.,.1],
		"look":Vector3(.55,.2,1.),
		"face":{"真面目":.55,"口左":.45,"口横狭め左":.4,"口横狭め右":.5,"じと目":.22},
		"beats":[
			{"at":1.1,"every":3.2,"last":1.25,"times":3.,"edge":.1,"right":{"curl":[.42,.06,.0,.0,.0]}},
			{"at":3.4,"every":6.8,"last":1.7,"look":Vector3(-.5,-.18,1.),"head":Vector3(.05,0.,-.16),"face":{"困る":.5,"う":.3,"じと目":.3}},
			{"at":7.2,"every":9.0,"last":1.9,"look":Vector3(0.,.05,1.),"head":Vector3(-.1,0.,-.02),"tiptoe":.12,"face":{"上":.95,"びっくり":.4,"にやり":.7,"お２":.25}}]},
	"Руки за спиною": {
		"left":{"wrist":Vector3(.7,.75,-1.95),"via":Vector3(3.,.6,-2.3),"elbow":Vector3(1.,-.1,-.5),"palm":Vector3(-1.,-.2,-.05),"roll":-.9,"curl":[.5,.55,.6,.6,.2],"shrug":Vector2(.03,-.1)},
		"right":{"wrist":Vector3(.7,.1,-2.05),"via":Vector3(3.,.4,-2.3),"elbow":Vector3(1.,-.1,-.5),"palm":Vector3(-1.,-.1,-.05),"roll":-.9,"curl":[.6,.65,.7,.7,.2],"shrug":Vector2(.03,-.1),"wait":.1},
		"hips":Vector3(0.,.07,-.06),"back":Vector3(.05,-.06,.05),"head":Vector3(-.03,0.,.15),
		"weight":-.6,"feet":[Vector3(-.75,0.,.6),Vector3(.2,0.,0.)],"turn":[.18,-.1],"heel":[.5,0.],"knee":[.12,0.],
		"face":{"にやり":.8,"下眼上":.4,"にこり":.6},
		"beats":[
			{"at":1.2,"every":4.5,"last":1.7,"times":2.,"tiptoe":.4,"edge":.3},
			{"at":3.8,"every":6.0,"last":2.2,"back":Vector3(.1,.05,0.),"head":Vector3(-.08,0.,-.3),"face":{"笑い":.95,"にやり":.95,"にこり":.7}}]},
	"Руки складені": {
		"left":{"on":"hip","wrist":Vector3(1.0,.4,1.75),"elbow":Vector3(1.,-.1,-.35),"palm":Vector3(-1.,-.5,.05),"roll":.1,"curl":[.3,.32,.36,.4,.1],"wait":.12},
		"right":{"on":"hip","wrist":Vector3(1.0,.08,2.),"elbow":Vector3(1.,-.1,-.35),"palm":Vector3(-1.,-.45,.0),"roll":.1,"curl":[.35,.38,.42,.45,.1]},
		"hips":Vector3(0.,.05,.02),"back":Vector3(-.02,-.03,-.01),"head":Vector3(.04,0.,.05),
		"weight":.15,"feet":[Vector3(-.6,0.,0.),Vector3(.6,0.,.25)],"turn":[.1,-.16],"knee":[.08,.08],
		"face":{"にやり":.6,"下眼上":.15,"にこり":.4},
		"beats":[
			{"at":1.2,"every":7.5,"last":2.3,"edge":.8,"back":Vector3(.24,0.,0.),"head":Vector3(.2,0.,0.),"face":{"まばたき":1.,"にやり":.7,"にこり":.5}},
			{"at":5.4,"every":6.0,"last":2.,"head":Vector3(0.,.0,-.13),"face":{"にやり":.9,"下眼上":.45,"にこり":.6}}]},
	"Реверанс": {
		"both":{"wrist":Vector3(3.3,-.15,.7),"elbow":Vector3(.8,.1,-.7),"palm":Vector3(.35,-1.,.1),"roll":-.3,"curl":[.75,.6,.42,.28,.45]},
		"hips":Vector3(.0,-.08,.05),"back":Vector3(.13,.05,-.03),"head":Vector3(.08,0.,.09),"crouch":1.,
		"weight":.55,"feet":[Vector3(-.35,0.,.55),Vector3(1.35,0.,-1.7)],"turn":[.14,-.3],"heel":[0.,.7],"knee":[.1,.1],
		"face":{"にやり":.65,"下眼上":.25,"にこり":.5},
		"beats":[
			{"at":.35,"every":6.0,"last":2.3,"edge":.85,"crouch":.95,"back":Vector3(.13,0.,0.),"head":Vector3(.2,0.,-.04),"both":{"wrist":Vector3(.2,.25,0.)},"face":{"まばたき":1.,"にやり":.6,"にこり":.6}}]},
	"Перемога": {
		"right":{"on":"chin","wrist":Vector3(1.75,-1.35,1.95),"elbow":Vector3(.85,-1.,.0),"palm":Vector3(-.3,1.,.05),"roll":1.2,"curl":[.0,.0,1.25,1.3,.8],"spread":.24,"shrug":Vector2(.08,.05)},
		"left":ON_HIP,
		"hips":Vector3(0.,.12,-.11),"back":Vector3(-.03,-.08,.09),"head":Vector3(.02,.03,-.16),
		"weight":-.85,"feet":[Vector3(-.35,0.,.55),Vector3(.25,0.,0.)],"turn":[.3,-.05],"heel":[.65,0.],"knee":[.2,0.],
		"face":{"ワ２":.85,"にやり":.4,"にこり":.55,"上":.35,"下眼上":.3},
		"beats":[
			{"at":.3,"every":6.8,"last":.45,"times":1.,"edge":.1,"tiptoe":.45},
			{"at":1.1,"every":4.1,"last":.8,"head":Vector3(.04,0.,-.08),"right":{"wrist":Vector3(-.12,.1,.1)},"wink":true},
			{"at":3.6,"every":5.2,"last":1.8,"head":Vector3(0.,0.,.2),"hips":Vector3(0.,-.1,.03),"face":{"笑い":1.,"ワ２":1.,"にこり":.8}}]},
	"Потягнутися": {
		"left":{"wrist":Vector3(.6,7.6,.05),"elbow":Vector3(1.,.1,.15),"palm":Vector3(-.6,1.,.0),"roll":0.,"curl":[.35,.35,.4,.45,.1]},
		"right":{"wrist":Vector3(.6,7.35,.3),"elbow":Vector3(1.,.1,.15),"palm":Vector3(-.6,1.,.0),"roll":0.,"curl":[.35,.35,.4,.45,.1],"wait":.12},
		"hips":Vector3(0.,0.,.03),"back":Vector3(-.05,0.,.0),"head":Vector3(-.02,0.,.05),
		"weight":.2,"feet":[Vector3(-.45,0.,0.),Vector3(.45,0.,.2)],"turn":[.08,-.12],"knee":[.06,.06],
		"face":{"にやり":.55,"じと目":.25,"にこり":.3},
		"beats":[
			{"at":.2,"every":5.6,"last":3.4,"edge":.95,"tiptoe":.55,"back":Vector3(-.13,0.,.05),"head":Vector3(-.16,0.,.06),"both":{"wrist":Vector3(-.05,1.1,-.35),"shrug":Vector2(.12,0.)},"face":{"まばたき":1.,"え":.55,"困る":.35}},
			{"at":4.2,"every":6.0,"last":1.6,"back":Vector3(.03,0.,-.05),"head":Vector3(.06,0.,-.1),"face":{"にやり":.9,"下眼上":.4,"にこり":.6}}]},
	"Т-поза": {
		"both":{"wrist":Vector3(6.4,4.05,-.55),"elbow":Vector3(0.,-.3,-1.),"palm":Vector3(1.,0.,0.),"roll":0.,"curl":[.05,.05,.05,.05,.0]},
		"feet":[Vector3.ZERO,Vector3.ZERO],"turn":[0.,0.],"weight":0.}
}

static func arm(pose: Dictionary, k: int) -> Dictionary:
	return pose.get("left" if k==0 else "right",pose.get("both",{}))
