extends RefCounted
# Local units are voxels. +Z points towards prey, with the ground at Y = 0.
static func build(b,code):
	match code:
		"N01": crab(b)
		"N02": archerfish(b)
		"N03": scorpion(b)
		"N04": maned_wolf(b)
		"N05": moose(b)

# Span two joints with an oriented block. A little overlap hides seams at bends.
static func span(b,part,color,width,depth,start:Vector3,end:Vector3):
	var p=(start+end)*0.5
	var d=end-start
	var pitch=-rad_to_deg(asin(d.y/d.length()))
	var yaw=rad_to_deg(atan2(d.x,d.z))
	b.box(p.x,p.y,p.z,width,depth,d.length()+0.12,color,part,pitch,yaw)

# Four paired walking legs. Alternate their swing without splitting a joint.
static func legs(b,s,wide,upper,lower):
	for i in 4:
		var part=("l" if s<0 else "r")+("f" if i%2==0 else "b")
		var root=Vector3((3.6 if wide else 1.7)*s,3.15,0.85-i*1.5)
		var arch=Vector3(((6.66 if wide else 5.35)-absf(i-1.5)*0.6)*s,3.65,1.8-i*2.5)
		var tip=Vector3(arch.x+1.4*s,0.29,2.5-i*3.1)
		span(b,part,upper,1.04,1.25,root,arch)
		span(b,part,lower,0.78,0.93,arch,tip)

static func crab(b):
	# Three shell plates surround the pale coral ridge.
	b.box(0,3.2,-1.25,8.8,2.1,6.8,"113848")
	b.box(0,4.6,-1.55,10.6,2.35,6.4,"147273")
	b.box(0,4.9,-1.7,8.65,2.7,8.5,"1b9d92")
	b.box(0,6.27,-1.7,7.6,1.42,6.66,"32c2a9")
	b.box(0,7.1,-1.9,4.85,0.75,4.72,"70e6c4")
	b.box(0,7.55,-2.3,2.6,0.5,2.6,"16898d","body",0,45)
	b.box(0,8.82,-2.3,1.4,2.67,1.4,"ffa171","body",0,45)
	b.box(0,10.04,-2.3,1.31,0.73,1.31,"ffe6a2","body",0,45)
	b.box(0,3.82,2.2,5.55,1.8,1.62,"e39561","head")
	b.box(0,3.45,3.18,2.62,0.72,0.86,"ffe1ac","jaw")
	for s in [-1,1]:
		legs(b,s,true,"198d88","103f54")
		b.box(s*1.22,8.42,-2.41,0.78,1.86,0.78,"ffa171","body",0,45,-46*s)
		b.box(s*1.88,9.26,-2.41,0.76,1.12,0.76,"ffe6a2","body",0,45)
		b.box(s*4.1,6.36,-2.26,1.04,1.1,2.65,"9ef4cc","body",0,11*s,25*s)
		b.box(s*2.6,6,2.44,1.04,3.14,1.04,"15374a","head",0,0,-12*s)
		b.box(s*2.9,7.75,2.55,1.88,1.74,1.8,"ffbc53","head")
		b.box(s*2.9,7.87,3.37,1.25,1.45,0.55,"101e37","head")
		b.box(s*2.6,8.25,3.68,0.53,0.52,0.16,"faffef","head")
		b.box(s*1.2,4.33,3.3,0.82,1.15,0.8,"fff2c9","head",0,0,-22*s)
		# A wide split through each pincer reads clearly from overhead.
		var claw="wing_l" if s<0 else "wing_r"
		b.pivot(claw,4*s,3.5,0.55)
		span(b,claw,"135361",2.05,1.85,Vector3(4*s,3.5,0.55),Vector3(6.35*s,4.85,3.86))
		b.box(6.2*s,5.2,4.75,4.2,3.95,3.55,"0d8b89",claw)
		b.box(6.28*s,6.94,4.73,3.72,1.36,3.16,"43d0b0",claw)
		b.box(7.32*s,5.91,7.18,1.84,2.38,3.45,"31bda3",claw,0,-13*s)
		b.box(6.63*s,6.05,8.92,1.43,1.85,1.72,"ffe4ac",claw,0,-39*s)
		b.box(4.56*s,5.04,6.98,1.4,2.02,2.84,"e99560",claw,0,8*s)
		b.box(4.91*s,5.13,8.42,1.19,1.46,1.24,"fff4c6",claw,0,29*s)

static func archerfish(b):
	# Shallow water lens, glints and trailing bubbles under a striped deep body.
	# Isolate transparency so the fish itself remains an opaque, depth-writing mesh.
	b.box(0,0.35,-0.5,7.2,0.7,10.3,"287ebd8b","water")
	b.box(0,1.35,-0.4,5.8,1.3,8.08,"41b9ef9a","water")
	b.box(0,2.35,-0.25,4.2,1.03,6.8,"6ce5fbac","water")
	b.box(0,6.9,-0.2,5.3,6.45,9.92,"1750a6")
	b.box(0,7.45,-0.32,4.65,7.52,8.12,"2386de")
	b.box(0,4.45,0.41,4.9,3.58,8.18,"e4fbf6")
	b.box(0,5.95,0.9,5.72,2.17,7.92,"68d9ee")
	b.box(0,7.15,-5.3,3.76,4.66,3.02,"2275c9")
	# Dorsal rays step up towards the swept trailing fin.
	for i in 4:
		b.box(0,11.05+i*0.28,1.6-1.42*i,1.2,2.3+i*0.72,1.58,"72ebf7" if i%2==0 else "26bfdc","body",-20)
		b.box(0,12.3+i*0.61,1.14-1.42*i,1.26,0.6,1.53,"ffdb70","body",-20)
	b.pivot("tail",0,7,-5.4)
	b.box(0,7,-7.04,2.3,3.34,3.16,"103779","tail")
	for s in [-1,1]:
		b.box(0,7+s*1.53,-8.37,1.53,2.32,3.87,"27b4e0","tail",s*32)
		b.box(0,7+s*2.64,-9.46,1.59,1.82,1.55,"ffcf5f","tail",s*32)
		b.box(s*3.1,0.81,s*2.03,0.92,0.45,2.09,"bbffff")
		b.box(s*3.6,2.08,-2.7*s,0.91,0.91,0.91,"88e9f4b8","water",0,28)
		b.box(s*2.82,3.16,-4.14*s,0.56,0.56,0.56,"d5ffff")
		for i in 3:
			b.box(s*2.34,9.05,2-i*2.69,0.96,3.22-i*0.35,1.04,"102d64","body",-13)
		var fin="wing_l" if s<0 else "wing_r"
		b.pivot(fin,s*2.7,6.3,2)
		span(b,fin,"2ebbd9",2.36,0.88,Vector3(s*2.55,6.35,2.1),Vector3(s*5.1,5.58,-1.38))
		span(b,fin,"ffca4a",1.66,0.91,Vector3(s*5.02,5.58,-1.32),Vector3(s*5.8,5.5,-2.26))
	# Upturned barrel mouth, with the dark opening facing up and forward.
	b.box(0,7.47,4.77,4.15,5.3,3.78,"216bcc","head",-9)
	b.box(0,6.01,5.1,4.27,2.27,3.6,"c1f3ec","head",-9)
	b.box(0,8.16,6.98,2.55,2.42,2.97,"61ddf6","head",-25)
	b.box(0,8.82,8.25,2.97,2.11,1.26,"ffbc56","head",-25)
	b.box(0,9.14,8.84,1.96,1.19,0.23,"281d3c","head",-25)
	b.box(0,7.43,7.42,2.83,0.86,2.92,"ffe097","jaw",-23)
	for s in [-1,1]:
		b.box(s*2.01,8.84,5.28,1.21,2.44,2.48,"f8be37","head")
		b.box(s*2.36,8.93,5.6,0.84,1.69,1.85,"081b39","head")
		b.box(s*2.74,9.35,5.97,0.3,0.62,0.64,"fcfff6","head")

static func scorpion(b):
	# Chitin scales and a sequence of knuckles fold the stinger over the back.
	b.box(0,3.4,-0.82,4.89,2.62,9.45,"492c44")
	for i in 4:
		b.box(0,4.39-i*0.15,0.86-i*1.62,5.65-0.46*i,2.12,1.38,"f4a635" if i%2==0 else "c66829")
		b.box(0,5.39-i*0.15,0.86-i*1.62,2.61-i*0.38,0.54,1.04,"ffde71")
	b.box(0,4.65,2.81,5.42,3.46,3.18,"b84f20","head")
	b.box(0,5.96,2.88,4.35,1.46,3.12,"f8ae2c","head")
	b.pivot("tail",0,3.3,-4.36)
	var joints=[Vector3(0,3.3,-4.36),Vector3(0,4.25,-7.1),Vector3(0,6.87,-8.45),
		Vector3(0,9.6,-8.03),Vector3(0,11.67,-6.19),Vector3(0,12.46,-3.05),Vector3(0,12.23,-0.55)]
	for i in range(1,joints.size()):
		var point=joints[i]
		span(b,"tail","ffb842" if i%2 else "e78823",2.25,2.01,joints[i-1],point)
		b.box(0,point.y,point.z,2.36,1.6,1.6,"723634","tail",16*i)
	b.box(0,12.1,0.55,3.11,2.69,3.6,"84344b","tail",12)
	b.box(0,12.92,0.81,2.26,1.47,2.68,"ea6154","tail",12)
	b.box(0,11.57,2.88,1.63,1.43,2.24,"392439","tail",22)
	b.box(0,10.6,4.57,0.76,0.79,2.36,"ffeb8c","tail",36)
	for s in [-1,1]:
		legs(b,s,false,"bd5b28","5a3041")
		b.box(1.65*s,5.25,4.25,1.67,1.39,0.78,"3d2034","head",0,0,19*s)
		b.box(1.65*s,5.26,4.69,1.24,0.62,0.26,"abf8a7","head",0,0,19*s)
		b.box(0.71*s,3.68,4.76,1.14,1.28,1.88,"552439","jaw",9,-15*s)
		var claw="wing_l" if s<0 else "wing_r"
		b.pivot(claw,2*s,3.4,2.1)
		span(b,claw,"995028",1.44,1.5,Vector3(2*s,3.4,2.1),Vector3(5.4*s,3.65,3.7))
		b.box(5.68*s,3.89,5.07,2.89,2.26,3.33,"e98526",claw)
		b.box(5.54*s,4.97,5.13,2.34,0.78,2.58,"ffca4c",claw)
		b.box(s*6.5,3.95,7.21,1.03,1.5,3.21,"f7b231",claw,0,-14*s)
		b.box(s*5.76,3.97,8.94,0.87,1.05,1.51,"3d2136",claw,0,-39*s)
		b.box(s*4.57,3.87,7.41,0.93,1.34,2.4,"723140",claw,0,13*s)

static func maned_wolf(b):
	# High shoulders, low hindquarters, a dark sawtooth mane and a heavy brush.
	b.box(0,6.14,-0.61,4.29,4.14,9.23,"b44326","body",-8)
	b.box(0,5.29,1.57,4.9,3.94,4.43,"e77737")
	b.box(0,4.55,1.72,2.99,2.28,4.12,"f5c778")
	b.box(0,7.4,2.66,4.5,4.87,4.11,"be4923","body",-24)
	for i in 5:
		b.box(0,9.78-i*0.67,2.73-1.43*i,2.72-0.3*i,2.48,1.99,"4b2330" if i%2 else "301f2b","body",-35)
	b.pivot("tail",0,6.21,-4.23)
	span(b,"tail","aa3b24",2.04,2.09,Vector3(0,6.21,-4.23),Vector3(0,4.99,-7.42))
	span(b,"tail","452337",2.72,2.74,Vector3(0,5.28,-6.57),Vector3(0,3.63,-8.35))
	b.box(0,3.41,-8.6,1.81,1.63,1.89,"ffd287","tail",-27)
	b.pivot("head",0,8.03,3.04)
	b.box(0,8.22,5.42,5.41,4.02,4.45,"d45929","head")
	b.box(0,8.47,6.01,3.73,3.9,3.81,"f68639","head")
	b.box(0,7.29,8.03,3.01,1.9,3.21,"6e3331","head")
	b.box(0,7.84,9.51,2.53,1.28,1.23,"201a2a","head")
	b.box(0,6.28,8.04,2.77,0.84,2.9,"411e28","jaw")
	b.box(0,5.88,7.81,2.82,0.63,3.13,"ffe3a0","jaw")
	for s in [-1,1]:
		# Wide expressive ears with a dark rim and amber inner plane.
		b.box(1.92*s,10.47,4.6,1.97,3.59,1.55,"3f2028","head",8,0,-18*s)
		b.box(2.43*s,12.22,4.38,1.09,1.35,1.17,"281c25","head",8,0,-18*s)
		b.box(1.97*s,10.87,5.43,1.05,2.21,0.45,"ed9060","head",8,0,-18*s)
		b.box(2.06*s,8.51,7.53,1.81,1.51,0.82,"49202a","head",0,-12*s,17*s)
		b.box(2.06*s,8.51,8,1.15,0.63,0.43,"ffe35b","head",0,-12*s,17*s)
		b.box(2.62*s,7.14,6.2,2.04,1.54,3.43,"fac378","head",13,-12*s,-8*s)
		b.box(1.36*s,6.36,8.79,0.49,1.08,0.62,"fff4cc","head",7)
		for j in 3:
			b.box(2.13*s,6.98-j*0.38,0.21-1.41*j,0.42,1.86-j*0.18,0.67,"672834","body",22)
		var front="lf" if s<0 else "rf"
		var back="lb" if s<0 else "rb"
		b.pivot(front,1.8*s,6.38,2.36)
		b.pivot(back,1.64*s,5.71,-3.63)
		b.box(1.96*s,5.11,2.19,1.96,3.88,2.65,"c24e26",front,8)
		b.box(2*s,2.36,2.42,1.39,3.72,1.47,"552432",front,-10)
		b.box(2*s,0.61,3.04,1.78,1.22,2.37,"2c1b2a",front)
		b.box(1.74*s,4.8,-3.21,2.54,4.4,3.58,"af4228",back,-18)
		span(b,back,"783031",1.58,1.44,Vector3(1.86*s,3.95,-2.65),Vector3(1.86*s,2.28,-4.65))
		b.box(1.86*s,1.72,-4.42,1.4,2.49,1.31,"462330",back,-8)
		b.box(1.86*s,0.54,-3.95,1.72,1.08,2.24,"2b1828",back)

static func moose(b):
	# Long lower legs, shoulder hump, a pendulous bell and a blunt muzzle.
	b.box(0,7.8,-1.08,5.52,4.82,10.52,"32587a")
	b.box(0,9.46,-1.11,5.05,2.54,9.22,"548dae")
	b.box(0,9.76,2.03,5.81,4.14,4.89,"90cbd7","body",-14)
	b.box(0,6.08,-0.09,4.02,2.35,8.38,"a6dee1")
	b.box(0,9.83,3.73,4.63,6.19,3.73,"397498","body",22)
	b.box(0,8.92,5.39,3.12,4.46,1.82,"e6fcf3","body",19)
	b.box(0,7.98,5.77,1.73,3.3,1.63,"1a394f","body",11)
	b.box(0,9.21,-6.5,1.94,1.73,2.48,"e8fdff","tail",20)
	b.pivot("head",0,11.49,4.12)
	b.box(0,11.86,5.63,4.46,4.04,4.04,"5fa3c6","head")
	b.box(0,11.36,7.7,3.42,3.24,3.08,"bce6e8","head",18)
	b.box(0,10.46,9.12,3.84,2.36,2.44,"254460","head",8)
	b.box(0,9.41,8.33,3.09,1.31,3.17,"93c1d2","jaw",11)
	b.box(0,13.5,6.61,1.42,1.79,1.49,"ddffff","head",26,0,45)
	for s in [-1,1]:
		b.box(1.01*s,10.68,10.22,0.75,0.71,0.33,"0c223b","head",0,0,13*s)
		b.box(2.04*s,12.12,7.16,1.07,1.21,1.69,"133554","head",0,-14*s,7*s)
		b.box(2.16*s,12.19,7.91,0.59,0.52,0.56,"fff7aa","head")
		b.box(2.96*s,12.36,4.4,2.49,1.07,1.61,"374f7c","head",0,16*s,22*s)
		b.box(3.19*s,12.8,4.39,1.65,0.5,1.13,"b3f1f4","head",0,16*s,22*s)
		# Broad palmate antlers branch up and back. The tips flare out in plan.
		span(b,"head","259dbb",1.21,1.31,Vector3(1.23*s,13.01,5.33),Vector3(4.79*s,14.77,4.93))
		b.box(5.47*s,15.03,4.36,3.83,1.32,4.97,"45c6df","head",7,-15*s,27*s)
		b.box(5.52*s,15.58,4.31,3.08,0.68,4.32,"96f5f9","head",7,-15*s,27*s)
		for j in 3:
			var base=Vector3((5.29+j*0.69)*s,15.14,6.18-j*1.92)
			var tip=Vector3((5.38+j*1.01)*s,16.71+(0.49 if j==1 else 0.0),6.94-j*2.92)
			span(b,"head","8de7fe",1.02,1.19,base,tip)
			b.box(tip.x,tip.y,tip.z,0.94,1.28,0.9,"ecfffc","head",0,0,-19*s)
		b.box(2.8*s,8.93,-1.24,0.29,1.03,1.09,"96d5e3","body",45)
		b.box(2.8*s,8.46,-3.11,0.3,0.86,0.9,"96d5e3","body",45)
		for front in [true,false]:
			var part=("l" if s<0 else "r")+("f" if front else "b")
			var z=2.42 if front else -4.68
			var x=2.01*s
			b.pivot(part,x,7.28,z)
			b.box(x,6.4,z,2.01,4.12,2.34,"568ab0" if front else "40688c",part,5 if front else -11)
			b.box(x,3.9,z,1.51,2.53,1.64,"bbebec",part)
			b.box(x,2.04,z,1.21,2.6,1.37,"213552",part)
			b.box(x,0.54,z+0.21,1.67,1.08,1.96,"10213d",part)
