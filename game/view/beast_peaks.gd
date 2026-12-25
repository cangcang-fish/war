extends RefCounted

# Model space is in voxels, with the ground at y=0 and the muzzle facing +Z.
# Wings, jaws and tails are built at rest around their own hinge points.
static func build(b, code):
	match code:
		"N06": _owl(b)
		"N07": _pangolin(b)
		"N08": _toad(b)
		"N09": _rhino(b)
		"N10": _mammoth(b)
		"N11": _dragon(b)

static func _owl(b):
	# A broad circular face over a compact body, long barred primaries and a fan tail.
	b.box(0,6.2,-0.8,5.9,6.8,6.8,"bbd3df","body",13)
	b.box(0,6.45,1.4,5.1,6.6,3.8,"f2f6ee","body",9)
	b.box(0,5.9,-2.55,4.6,5.8,5.4,"e8f3f5","body",22)
	b.pivot("tail",0,4.3,-3)
	b.box(0,3.85,-5.4,2.15,1.05,5.6,"deedf5","tail",-10)
	b.box(0,3.55,-7.18,2.16,1.1,0.75,"6e8a9e","tail",-10)
	b.pivot("head",0,9,1.1)
	b.box(0,11.05,1.65,7.1,5.25,5.35,"e1edf1","head",-10)
	b.box(0,13.4,1.35,5.6,1.4,4.35,"fffdf4","head",-10)
	b.box(0,11.6,4.4,1.7,3.6,1.25,"f8fff9","head",-10)
	b.box(0,10.7,5.25,1.25,1.25,1.6,"354359","head",28)
	b.box(0,10.18,5.78,0.77,0.95,0.75,"17293b","head",25)
	for side in [-1,1]:
		var wing="wing_l" if side<0 else "wing_r"
		var leg="lf" if side<0 else "rf"
		b.pivot(wing,side*2.4,8.3,-0.3)
		b.pivot(leg,side*1.28,3.9,0.25)
		b.box(side*1.3,2.4,0.5,1.65,2.85,1.95,"a0bac9",leg,8)
		b.box(side*1.3,0.86,1.13,1.72,0.98,2.38,"eeb450",leg)
		for dx in [-0.48,0.48]:
			b.box(side*1.3+dx,0.48,2.32,0.48,0.72,1.08,"314354",leg,12)
		b.box(side*1.3,6.9,3.29,1.05,0.45,0.4,"819bad","body",0,0,side*8)
		b.box(side*0.85,5.58,3.15,0.78,0.39,0.48,"91adbb","body",0,0,side*8)
		b.box(side*1.9,11.36,3.83,3.9,4.1,1.84,"fffef5","head",-14)
		b.box(side*1.68,11.76,4.84,2.46,2.58,0.72,"31455a","head",-18)
		b.box(side*1.68,11.78,5.19,2.12,2.07,0.51,"ffbc20","head",-18)
		b.box(side*1.55,11.88,5.51,1.05,1.47,0.32,"192334","head",-18)
		b.box(side*1.35,12.32,5.58,0.46,0.44,0.29,"fffefb","head",-18)
		b.box(side*1.82,13.04,4.22,3.18,0.75,1.29,"f7fbff","head",-11,0,side*14)
		b.box(side*1.62,14.18,1.98,0.83,0.26,0.71,"8fa4b8","head",-10)
		b.box(side*2.12,3.7,-5.13,2.01,0.93,5.01,"b9d1e3","tail",-11,-side*14)
		b.box(side*2.51,3.44,-6.64,2.02,1,0.74,"718caa","tail",-11,-side*14)
		for i in 5:
			var x=3.89+1.36*i
			var y=8.15+0.43*i
			var z=-2.48-0.32*i
			var length=5.85+i*0.68
			b.box(side*x,y,z,1.49,1.03,length,"e6f2fd" if i%2==0 else "cfdfeb",wing,-8,-side*7,side*10)
			b.box(side*(x+0.38),y-0.45,z-length*0.5+1.07,1.54,1.15,0.89,"536c88",wing,-8,-side*7,side*10)
		b.box(side*6.04,9.55,-0.8,7.9,1.85,3.7,"b6cce0",wing,4,side*3,side*17)
		b.box(side*5.3,10,0.14,6.5,1.8,2.63,"fbfff9",wing,0,side*3,side*17)
		for i in 3:
			b.box(side*(4.12+i*1.77),9.92+i*0.54,-2.18,1.41,0.93,1.15,"f3f8fb",wing,0,0,side*17)

static func _pangolin(b):
	# Domed russet armour. Each scallop slopes towards the broad, tapering tail.
	b.box(0,5.18,-0.28,7.3,5.8,9.5,"6d382d")
	b.box(0,7.04,-0.53,5.87,4.3,7.45,"824733")
	b.box(0,3.35,1.52,5.15,2.44,6.4,"daa461")
	b.pivot("head",0,5.85,3.47)
	b.box(0,5.39,5.05,4.85,4.56,4.15,"b66b3f","head",15)
	b.box(0,6.95,4.74,4.73,1.66,3.77,"dc9852","head",21)
	b.box(0,4.31,7.1,3.58,2.95,2.83,"e7aa66","head",18)
	b.box(0,3.48,8.81,2.18,1.97,2.15,"f2ca85","head",17)
	b.box(0,3.55,9.93,1.71,1.32,1.08,"40282e","head",15)
	b.pivot("tail",0,5.58,-3.9)
	for i in 4:
		var z=-4.64-i*1.91
		var y=5.15-i*0.99
		var width=6.83-i*1.54
		b.box(0,y,z,width,3.21-0.48*i,2.84,"874430","tail",-22)
		b.box(0,y+1.02-i*0.13,z-0.3,width*0.89,2.15-i*0.25,2.35,"cd7a3a" if i%2==0 else "df9546","tail",-33)
	# Stagger the centre row and side rows to expose a dark rim under each plate.
	for i in 4:
		var z=3.04-i*2.41
		var y=[8.86,9.72,9.37,8.44][i]
		b.box(0,y,z,3.52,1.51,3.22,"c67837" if i%2 else "e59343","body",-18,0,0)
		b.box(0,y+0.62,z-0.43,2.72,0.38,1.17,"f7be65","body",-18)
		for side in [-1,1]:
			b.box(side*2.6,y-1,z-0.62,3.2,1.75,3.1,"c77538" if i%2==0 else "ad562d","body",-21,-side*10,-side*34)
			b.box(side*3.78,y-2.85,z-0.13,2.42,1.68,2.96,"d28342" if i%2==0 else "bb6330","body",-22,-side*14,-side*62)
	for side in [-1,1]:
		var front="lf" if side<0 else "rf"
		var back="lb" if side<0 else "rb"
		b.box(side*2.23,5.52,6.14,0.83,1.42,1.22,"37242b","head",16,-side*15)
		b.box(side*2.53,5.84,6.49,0.26,0.54,0.45,"ffecac","head")
		b.box(side*1.97,5.8,4.27,1.14,1.37,1.25,"6a392f","head",8)
		b.pivot(front,side*3.15,5.58,2.12)
		b.pivot(back,side*2.55,4.3,-2.9)
		b.box(side*3.07,3.12,2.73,2.29,3.9,2.63,"743e31",front,-15)
		b.box(side*3.48,1.75,3.82,2.61,1.85,2.46,"a85a37",front,8)
		for j in 3:
			b.box(side*(2.64+j*0.85),0.85,5.15,0.62,0.88,2.51-abs(j-1)*0.53,"ffe3ae",front,18,side*(j-1)*7)
		b.box(side*2.81,2.77,-2.91,2.62,4.21,3.22,"79412f",back,6)
		b.box(side*2.78,0.82,-2.09,2.75,1.64,3.18,"af6a3d",back)
		b.box(side*2.85,0.46,-0.58,2.13,0.87,1.1,"dfb571",back)

static func _toad(b):
	# The bright gular sac, broken basalt plates and long folded legs read from above.
	b.box(0,4.67,-1.24,10.54,6.27,9.72,"462d3c")
	b.box(0,3,-0.37,8.68,4.35,9.8,"bd4021")
	b.box(0,7.11,-1.25,8.98,1.91,7.71,"ff6319")
	b.box(0,8.07,-1.21,3.72,1.43,6.44,"352d3e","body",6,5)
	b.box(0,7.83,-5.05,5.48,1.64,2.58,"534052","body",-15)
	b.pivot("head",0,6.29,2.05)
	b.pivot("jaw",0,4.94,2.38)
	b.box(0,6.74,4.82,11.45,3.73,5.28,"4f3540","head",7)
	b.box(0,6.67,7.08,10.4,1.87,1.92,"372436","head",6)
	b.box(0,5.56,7.29,10.19,0.84,1.42,"ff701c","head")
	b.box(0,4.59,5.47,10.91,1.31,5.32,"301f2c","jaw")
	b.box(0,3.53,5.53,8.71,2.47,4.84,"ff741c","jaw")
	b.box(0,2.43,5.54,6.4,1.51,3.53,"ffb829","jaw")
	b.box(0,3.56,7.86,4.85,0.93,0.43,"ffd553","jaw")
	for side in [-1,1]:
		var front="lf" if side<0 else "rf"
		var back="lb" if side<0 else "rb"
		b.pivot(front,side*4.45,4.47,2.5)
		b.pivot(back,side*4.33,5.21,-2.66)
		b.box(side*3.63,8.51,4.94,3.71,4.08,3.85,"362637","head",-7)
		b.box(side*3.8,8.68,6.37,2.97,2.43,1.96,"ff981e","head",-17,side*16)
		b.box(side*3.98,8.89,7.08,2.56,1.67,0.98,"ffdd42","head",-17,side*16)
		b.box(side*4.12,9.05,7.49,0.85,1.68,0.64,"2d1923","head",-17,side*16)
		b.box(side*3.71,9.56,7.6,0.51,0.46,0.39,"fff5c2","head",-17)
		b.box(side*1.28,8.03,6.83,0.88,0.72,1.35,"281e2b","head",9)
		b.box(side*3.16,8.01,-0.91,2.57,1.39,4.36,"493444","body",-8,-side*5,side*6)
		b.box(side*3.19,7.92,-4.17,2.72,1.56,1.75,"624353","body",-18,side*9)
		b.box(side*4.38,7.44,1.66,1.84,1.92,2.73,"673b42")
		b.box(side*4.68,8.49,1.42,1.03,0.63,1.19,"ff9d24")
		b.box(side*5.75,4.17,-3.16,4.66,5.81,7.32,"5b3945",back,12,side*16,side*16)
		b.box(side*6.18,6.76,-3.45,2.48,1.38,4.55,"331e2c",back,16,side*17)
		b.box(side*6.27,7.37,-3.87,1.31,0.41,2.1,"fd6516",back,16,side*17)
		b.box(side*6.94,1.91,-4.94,2.63,2.63,6.17,"3b2537",back,9,-side*28)
		b.box(side*6.61,0.75,-6.8,3.4,1.42,4.86,"d24823",back,0,side*38)
		b.box(side*5.91,3.48,2.16,2.65,4.82,2.48,"533041",front,-23,0,side*16)
		b.box(side*6.74,1.92,3.97,2.62,2.48,4.8,"7c392c",front,18,-side*5)
		for i in 3:
			b.box(side*(5.49+i*1.2),0.59,6.58-abs(i-1)*0.46,0.97,1.12,2.96,"f66123",front,0,side*(i-1)*15)

static func _rhino(b):
	# Short, powerful legs under a heavy iron mantle with a meteor ore inlay.
	b.box(0,6.95,-1.7,9.72,7.08,12.18,"585470")
	b.box(0,8.12,1.95,10.24,8.06,6.64,"333849")
	b.box(0,7.43,-5.71,8.71,6.18,5.17,"737084")
	b.box(0,10.67,-5.26,7.31,1.36,4.53,"817b96","body",-9)
	b.box(0,11.58,1.43,8.87,2.64,5.45,"343c52","body",9)
	b.box(0,12.83,1.41,6.52,0.59,4.5,"ba8147","body",9)
	b.box(0,13.24,1.04,3.24,0.91,3.24,"302e44","body",9,45)
	b.box(0,13.84,1.04,1.94,0.57,1.94,"78fce7","body",9,45)
	b.pivot("tail",0,8.6,-7.1)
	b.box(0,6.84,-8.39,0.86,4.8,0.93,"373350","tail",-14)
	b.box(0,4.44,-9.12,1.46,1.84,1.57,"27283b","tail",-14)
	b.pivot("head",0,7.64,3.98)
	b.box(0,7.43,5.81,7.33,6.48,5.49,"68677e","head",18)
	b.box(0,5.83,8.27,5.76,4.7,4.43,"878399","head",8)
	b.box(0,4.19,8.68,5.53,1.44,3.85,"3e394b","head",5)
	b.box(0,5.51,10.34,5.13,1.77,1.12,"685e70","head")
	# Closely set nasal horns, the front one taller and swept forward.
	b.box(0,9.17,8.96,3.23,2.94,3.04,"b0a494","head",14)
	b.box(0,11.19,9.61,2.35,2.95,2.37,"e7dfbf","head",22)
	b.box(0,13.46,10.77,1.39,2.66,1.36,"fff2cd","head",32)
	b.box(0,10.91,6.38,2.27,2.66,1.86,"b9b3a2","head",17)
	b.box(0,12.59,6.95,1.19,1.74,1.09,"ffeecc","head",21)
	for side in [-1,1]:
		b.box(side*1.66,6.23,10.83,1.02,0.96,0.62,"332939","head")
		b.box(side*3.35,8.52,7.32,1.13,1.13,1.81,"241e2d","head",24,side*15)
		b.box(side*3.69,8.61,7.69,0.67,0.57,1.14,"ffc339","head",19,side*15)
		b.box(side*3.14,9.48,6.94,1.58,1.37,3.75,"3a3a51","head",22,0,-side*9)
		b.box(side*3.35,10.67,4.58,1.93,3.86,1.68,"706e86","head",-16,0,-side*26)
		b.box(side*3.53,11.06,5.37,1.15,2.1,0.42,"41354c","head",-16,0,-side*26)
		b.box(side*4.32,10.81,1.66,4.71,3.27,5.61,"525a79","body",9,0,-side*41)
		b.box(side*4.89,10.93,3.62,5.02,3.07,0.76,"ce9650","body",9,0,-side*41)
		b.box(side*5.53,10.02,1.45,2.88,2.7,2.56,"272f49","body",0,0,-side*41)
		b.box(side*6.23,10.68,1.45,1.82,1.14,1.82,"57cfce","body",0,45,-side*41)
		for i in 2:
			b.box(side*4.38,8.19,-2.33-i*2.36,2.32,4.37,2.14,"444562","body",-9,0,side*18)
		for front in [true,false]:
			var leg=("lf" if side<0 else "rf") if front else ("lb" if side<0 else "rb")
			var x=side*(3.66 if front else 3.27)
			var z=2.81 if front else -5.17
			b.pivot(leg,x,6.5,z)
			b.box(x,4.6,z,3.64,5.69,4.09,"5e5872",leg)
			b.box(x,2.48,z,3.53,1.41,3.48,"30334b",leg)
			b.box(x,1.1,z+0.19,3.81,2.2,4.11,"454354",leg)
			for dx in [-0.91,0.91]: b.box(x+dx,0.64,z+2,1.47,1.28,1.07,"b6a5a2",leg)

static func _mammoth(b):
	# Shaggy, high-shouldered mammoth. Each tusk sweeps outwards before hooking up.
	b.box(0,9.37,-2.39,11.52,9.34,13.1,"463943")
	b.box(0,11.17,-1.73,10.44,8.49,10.29,"514052")
	b.box(0,8.5,-7.1,10.03,7.21,5.62,"604550")
	b.box(0,13.62,-2.47,10.63,2.94,9.28,"1b3b59")
	b.box(0,15.31,-2.43,5.4,0.87,8.42,"9b673d")
	b.box(0,15.74,-2.43,3.83,0.64,8.16,"16314a")
	for i in 3:
		var h=[4.66,3.53,2.29][i]
		var z=0.37-i*2.93
		b.box(0,15.45+h*0.42,z,2.7,h,2.44,"1f9ddd","body",-21)
		b.box(0,15.6+h*0.69,z-h*0.17,1.63,h*0.79,1.67,"9df4ff","body",-21)
		b.box(0,16.22+h*0.87,z-h*0.26,0.76,h*0.66,0.68,"e1fffc","body",-21)
	b.pivot("tail",0,10.85,-9.07)
	b.box(0,7.62,-10.09,1,6.71,1.1,"403442","tail",11)
	b.box(0,4.56,-10.58,1.9,2.41,1.95,"282338","tail",11)
	b.pivot("head",0,11.53,2.8)
	b.box(0,10.95,5.45,9.3,8.42,6.66,"79524c","head",6)
	b.box(0,14.58,4.95,8.23,3.01,5.68,"543845","head",10)
	b.box(0,15.06,6.41,4.31,2.89,5.3,"264d6c","head",17)
	b.box(0,14.4,8.68,3.07,3.27,1.13,"e1ae5a","head",18,0,45)
	b.box(0,14.6,9.42,1.92,1.92,0.68,"78efff","head",18,0,45)
	b.pivot("jaw",0,10.83,8.22)
	for i in 4:
		var width=3.22-i*0.33
		var z=8.87+i*0.23
		b.box(0,9.84-i*2.18,z,width,2.58,width,"8b5d52" if i%2==0 else "72494a","jaw",-7)
	b.box(0,2.18,10.64,2.14,2.03,3.67,"98685b","jaw",6)
	b.box(0,2.29,12.32,1.95,2.33,1.49,"b77960","jaw",16)
	b.box(0,2.53,12.96,1.27,1.24,0.6,"56353f","jaw",16)
	for side in [-1,1]:
		b.box(side*5.5,11.39,4.07,4.6,7.31,1.93,"443143","head",-5,side*15,-side*11)
		b.box(side*5.87,11.75,4.91,3.19,4.9,1.11,"b56f59","head",-5,side*15,-side*11)
		b.box(side*3.14,11.68,8.44,2.16,1.48,1.24,"2b2231","head",0,side*20,side*11)
		b.box(side*3.16,11.76,8.96,1.23,0.82,0.73,"86f6ff","head",0,side*20,side*11)
		b.box(side*3.07,12.99,8.47,3.65,1.29,1.23,"4c3240","head",0,side*20,side*18)
		b.box(side*3.42,8.05,8.41,3.12,3.16,2.71,"d69a45","head",24,side*22)
		b.box(side*4.02,7.13,9.65,2.38,2.35,3.85,"f6d798","head",18,side*24)
		b.box(side*5.47,6.59,11.67,2.11,2.01,3.03,"ffe8b8","head",0,side*50)
		b.box(side*7.07,7.66,12.27,1.69,3.52,1.67,"fff0cc","head",12,0,-side*21)
		b.box(side*7.37,9.71,12.67,1.2,2.44,1.23,"fff9e7","head",10,0,side*12)
		b.box(side*5.25,12.36,-1.19,2.64,4.82,7.37,"2c5478","body",0,0,side*19)
		b.box(side*5.82,12.38,-1.19,2.57,4.43,1.83,"d69438","body",0,0,side*19)
		b.box(side*4.37,15.84,-1.55,1.77,4.43,2.19,"49c2f0","body",-20,0,-side*23)
		b.box(side*5.12,17.76,-2.28,1.22,2.72,1.29,"b1fbff","body",-20,0,-side*23)
		for i in 4:
			b.box(side*5.62,6.43,-6.85+i*2.55,1.6,5.97-(i%2)*1.47,2.4,"68444a" if i%2==0 else "4e3745","body",-9)
		for front in [true,false]:
			var leg=("lf" if side<0 else "rf") if front else ("lb" if side<0 else "rb")
			var x=side*(3.72 if front else 3.47)
			var z=2.62 if front else -6.39
			b.pivot(leg,x,8.1,z)
			b.box(x,5.38,z,4.19,7.14,4.44,"543843",leg)
			b.box(x,2.93,z,4.51,1.98,4.78,"204059",leg)
			b.box(x,3.72,z,4.55,0.61,4.82,"ce8f45",leg)
			b.box(x,1.11,z+0.24,4.38,2.22,4.75,"725454",leg)
			for dx in [-1,1]: b.box(x+dx,0.7,z+2.51,1.59,1.39,0.98,"cfa887",leg)

static func _dragon(b):
	# Long serpentine spine, banked crimson membranes and a bone-crowned head.
	b.box(0,8.28,-0.73,7.86,7.54,11.07,"3a2338","body",11)
	b.box(0,9.5,2.94,8.21,7.13,5.67,"802131","body",17)
	b.box(0,6.48,1.42,5.73,4.83,7.61,"dc4720","body",15)
	b.box(0,11.55,5.4,5.94,8.93,5.52,"492237","body",35)
	for i in 4:
		b.box(0,8.02+i*1.67,5.63+i*1.16,4.17,1.55,2.81,"ff9135" if i%2 else "eb5622","body",29)
		b.box(0,13.33-i*0.89,3.63-i*2.65,1.57,4.28-i*0.45,2.59,"ce3222","body",-37)
		b.box(0,14.71-i*0.98,2.48-i*2.52,0.95,1.83,1.55,"ffaf39","body",-37)
	b.pivot("head",0,14.41,7.28)
	b.box(0,15.22,9.11,7.41,5.49,5.78,"6b1c2b","head",10)
	b.box(0,14.19,12.97,5.61,2.72,5.38,"ab2d21","head",6)
	b.box(0,14.13,15.17,5.97,2.36,2.54,"522131","head",4)
	b.box(0,13.11,12.76,4.33,1.59,6.25,"ff600f","head")
	b.pivot("jaw",0,12.52,8.94)
	b.box(0,11.93,12.72,5.12,1.79,7.13,"69202e","jaw",6)
	b.box(0,12.41,14.76,4.75,0.77,3.1,"ffbd3d","jaw",6)
	b.box(0,17.63,8.96,2.92,1.59,5.06,"261a2c","head",17)
	b.box(0,18.43,9.13,1.52,0.42,3.56,"ff8220","head",17)
	b.pivot("tail",0,7.9,-4.33)
	for i in 5:
		var z=-6.05-i*2.71
		var y=[7.86,6.62,5.67,5.52,6.42][i]
		var tilt=[-23,-23,-13,4,24][i]
		var w=5.74-0.96*i
		b.box(0,y,z,w,w*0.82,3.63,"572137" if i%2==0 else "842735","tail",tilt)
		b.box(0,y+w*0.42,z-0.29,w*0.42,2.28-i*0.23,2.2,"dc4222","tail",-36)
	b.box(0,7.42,-18.77,2.52,2.58,3.24,"fb531b","tail",34,0,45)
	b.box(0,8.84,-20.4,1.27,1.52,2.82,"ffca44","tail",40,0,45)
	for side in [-1,1]:
		b.box(side*1.77,15.05,15.5,1.01,0.81,1.47,"201428","head",16)
		b.box(side*3.31,15.43,10.89,1.47,1.57,2.63,"201628","head",17,side*11)
		b.box(side*3.65,15.71,11.14,1.24,0.75,2.01,"ffda35","head",17,side*11)
		b.box(side*3.99,15.73,11.45,0.56,0.87,0.55,"f03c12","head",17,side*11)
		b.box(side*3.27,16.72,10.57,2.04,1.46,4.47,"32182d","head",24,side*6)
		b.box(side*3.69,15.81,7.33,2.08,2.73,5.49,"ae2822","head",22,-side*32)
		b.box(side*3,17.73,7.23,2.46,2.5,4.49,"472036","head",33,-side*21)
		b.box(side*3.89,19.12,5.11,1.94,1.87,3.85,"dda358","head",31,-side*16)
		b.box(side*4.41,20.44,2.86,1.08,1.21,2.54,"fff1c7","head",27,-side*9)
		for i in 2:
			b.box(side*2.41,12.58,14.29-i*2.55,0.78,2.04-i*0.52,0.88,"ffefc1","head",9)
		var wing="wing_l" if side<0 else "wing_r"
		b.pivot(wing,side*3.1,11.44,2.14)
		# Two strong leading spars meet at the wrist. The stepped trailing
		# contour forms three distinct scallops between the black finger bones.
		b.box(side*6.67,13.6,4.27,10.13,2.61,2.79,"2a1b30",wing,0,-side*26,side*31)
		b.box(side*10.58,16.28,6.46,2.28,2.82,3.02,"8a202b",wing)
		b.box(side*11.11,17.52,7.44,1.26,3.39,1.46,"ffc26a",wing,33,0,-side*19)
		b.box(side*14.14,15.61,3.55,10.98,1.86,1.93,"271729",wing,0,side*43,-side*9)
		for i in 7:
			var x=5.06+i*1.87
			var y=[11.82,12.94,14.03,15.19,14.91,14.49,14.08][i]
			var front=[3.63,4.4,5.19,6.12,4.96,3.24,1.31][i]
			var back=[-5.63,-9.61,-7.71,-8.53,-11.93,-7.86,-8.87][i]
			var pitch=-12
			var d=front-back
			var z=(front+back)*0.5
			var mid=y-0.102*d
			b.box(side*x,mid,z,2.32,1.25,d*1.025,"b61925" if i%2==0 else "e33620",wing,pitch,0,side*(28 if i<3 else -10))
			b.box(side*x,mid-0.098*d,back+1.28,2.29,1.38,2.81,"ff671d" if i%2 else "e03715",wing,pitch)
			if i in [1,4,6]:
				b.box(side*x,mid+0.4,z-0.78,0.84,1.76,d+2.4,"341529",wing,pitch)
			else:
				b.box(side*x,mid+0.53,z,0.59,0.47,d*0.68,"ff7b1b",wing,pitch)
		for front in [true,false]:
			var leg=("lf" if side<0 else "rf") if front else ("lb" if side<0 else "rb")
			var z=3.61 if front else -3.99
			b.pivot(leg,side*3.21,7.98,z)
			b.box(side*3.56,6.28,z,3.24,5.65,4.61,"762034",leg,19 if front else -22)
			b.box(side*4.01,3.31,z,2.59,5.29,2.69,"361b2c",leg,-23 if front else 21)
			b.box(side*4.12,1.38,z+1.31,3.42,2.73,4.39,"5e2132",leg)
			for j in [-1,0,1]:
				b.box(side*(4.12+j*1.15),0.73,z+3.51,0.77,1.04,1.99,"ffcf8a",leg,10,side*j*11)
