extends RefCounted
# Historical five-by-four map. Only version 1/2 saves and control experiments
# use these coordinates. No map seed or new generator is consulted.
static func make(cfg:Dictionary,layout:String)->Dictionary:
	var starts=[]
	for k in cfg.start: starts.append(int(k))
	var nodes=[]
	var edges=[]
	for i in 20:
		var q=starts.find(i)
		var race=layout[q] if q>=0 else cfg.local[i]
		nodes.append({id=i,x=86+(i%5)*207,y=130+(i/5)*246,name=cfg.cities[i],
			race=race,level=2 if q>=0 else 1})
		if i%5<4: edges.append([i,i+1])
		if i<15: edges.append([i,i+5])
	return {map_version=0,map_seed=0,seats=layout,attempt=0,variant="legacy",starts=starts,
		nodes=nodes,edges=edges,rules_id="legacy-120",
		economy={gold=int(cfg.gold),ap=int(cfg.ap),base=0,per_city=int(cfg.income),upgrade=cfg.upgrade.duplicate()}}
