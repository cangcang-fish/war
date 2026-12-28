extends RefCounted
# Local GLB mounts from the approved field kit. Units are tiles except for the four character rigs.
const TABLE={
	C01={door=Vector3(0,0,0.24),top=Vector3(0,0.289,0)},
	C02={door=Vector3(0,0,0.25),top=Vector3(0,0.317,0)},
	C03={door=Vector3(0,0,0.315),fire=Vector3(-0.2144,0.06985,0.3969),top=Vector3(0,0.461,0)},
	C04={door=Vector3(0,0,0.3),fire=Vector3(-0.25125,0.06985,0.378),top=Vector3(0,0.496,0)},
	C05={door=Vector3(0,0,0.22),top=Vector3(0,0.342,0)},
	C06={door=Vector3(0,0,0.205),fire=Vector3(0.235,0.4748,0.216),banner=Vector3(0,0.813,0)},
	W01={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0.64,0,0),banner=Vector3(0.514,0.824,0),fire=Vector3(-0.128,0.68947,0)},
	W02={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0.64,0,0),banner=Vector3(0.514,0.824,0),fire=Vector3(-0.512,0.832,0)},
	W03={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0,0,-0.64),banner=Vector3(-0.514,0.824,0),fire=Vector3(0.0,0.81547,0)},
	W04={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0.64,0,0),fire_l=Vector3(-0.272,0.64096,0.317),fire_r=Vector3(0.272,0.64096,0.317),banner=Vector3(0.3255,1.033,0)},
	W05={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0.64,0,0),banner=Vector3(0,1.745,0)},
	W06={snap_l=Vector3(-0.64,0,0),snap_r=Vector3(0.64,0,0),fire=Vector3(0,1.30574,0),banner=Vector3(-0.276,1.223,0)},
	B_H={body="H12",scale=0.093,yaw=0,hit=0.602,seconds={"Attack":1.4,"Death":1.3,"Move":0.8},depth=0.08599998},
	B_O={body="O11",scale=0.093,yaw=0,hit=0.7525,seconds={"Attack":1.75,"Death":1.3,"Move":0.8},depth=0.10499998},
	B_E={body="E31",scale=0.093,yaw=0,hit=0.4515,seconds={"Attack":1.05,"Death":1.3,"Move":0.8},depth=0.09000001},
	B_U={body="U71",scale=0.093,yaw=0,hit=0.602,seconds={"Attack":1.4,"Death":1.3,"Move":0.8},depth=0.06999998},
}
