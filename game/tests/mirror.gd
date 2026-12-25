extends SceneTree
const Board = preload("../core/board.gd")
const PAIRS=[[0,1],[0,2],[0,3],[1,2],[1,3],[2,3]]
func _initialize():
	var b=Board.new()
	assert(b.db.select("original"))
	var cfg=b.db.world
	var rng=RandomNumberGenerator.new()
	var args=OS.get_cmdline_user_args()
	var rounds=maxi(1,int(args[0])) if args.size() else 10
	rng.seed=int(args[1]) if args.size()>1 else 20261225
	var profile="mirror"
	if args.size()>2 and args[2]=="experiment":
		b.tuning=b.db.read("balance_test")
		profile="experiment"
	var out=FileAccess.open("res://.logs/"+profile+".csv",FileAccess.WRITE)
	out.store_csv_line(["round","kings","left","right","left_army","right_army","seconds","winner","left_live","right_live"])
	var wins=[0,0,0,0]
	var times=[]
	var stalls=0
	var seen={}
	for i in rounds:
		for pair in PAIRS:
			var rosters=[[],[]]
			var spots=[[],[]]
			for side in 2:
				for y in 6:
					for x in [1,2,3]: spots[side].append(8*y+x)
				if i%2==0:
					rosters[side].append([cfg.codes[pair[side]]+"K",spots[side].pop_at(8)])
			for j in rng.randi_range(4,7):
				var tier=rng.randi_range(1,5)
				for side in 2:
					var list=[]
					for u in b.db.units.values():
						if u.id[0]==cfg.codes[pair[side]] and u.tier==tier: list.append(u.id)
					var code=list[rng.randi_range(0,list.size()-1)]
					seen[code]=true
					rosters[side].append([code,spots[side].pop_at(rng.randi_range(0,spots[side].size()-1))])
			for flip in 2:
				var armies=[[],[]]
				var desc=["",""]
				for side in 2:
					var team=side^flip
					for item in rosters[side]:
						var g=b.make_group(item[0],"king" if item[0].ends_with("K") else "army")
						g.slot=item[1] if team==0 else item[1]+8-2*(item[1]%8)
						armies[team].append(g)
						desc[team]+=g.code+"@"+str(g.slot)+" "
				b.setup(armies[0],armies[1],{})
				b.begin()
				for j in 6000:
					b.step()
					if b.winner>=0: break
				if b.winner<0: stalls+=1
				elif b.winner<2: wins[pair[b.winner^flip]]+=1
				times.append(b.tick*b.dt)
				out.store_csv_line([str(i),str(i%2==0),cfg.codes[pair[flip]],cfg.codes[pair[1-flip]],desc[0],desc[1],str(times.back()),str(b.winner),str(b.counts[0]),str(b.counts[1])])
				out.flush()
	times.sort()
	var mid=int(times.size()/2)
	print("mirror N=",times.size()," covered=",seen.size()," wins H O U E=",wins," timeout=",stalls," median=",(times[mid-1]+times[mid])/2)
	out.close()
	quit(int(stalls>0))

