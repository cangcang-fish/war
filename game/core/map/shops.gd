extends RefCounted

# Specialties are a deterministic projection of the saved region, independent
# of ownership, layout, upgrades and AI random streams. Never reroll on load.
const REVISION=1
const TYPES=["兵营","军械所","空港"]

static func assign(snapshot,rules,units):
	if snapshot.get("map_version")!=2 or not rules is Dictionary: return []
	if not rules.get("shops") is Dictionary or not rules.get("order") is Array or rules.order.size()!=4: return []
	for row in rules.order:
		if not row is Array or row.size()!=3: return []
		for kind in TYPES:
			if kind not in row: return []
	for race in "HOUE":
		var shops=rules.shops.get(race)
		if not shops is Dictionary: return []
		var advanced={}
		for kind in TYPES:
			var offer=shops.get(kind)
			if not offer is Array: return []
			var seen={}
			var totals=[0,0,0,0,0]
			for id in offer:
				var u=units.get(id)
				if u==null or id[0]!=race or seen.has(id) or u.tier<1 or u.tier>5: return []
				if u.get("airborne",false) and kind!="空港": return []
				if u.tier>1:
					if advanced.has(id): return []
					advanced[id]=true
				seen[id]=true
				for i in range(int(u.tier)-1,5): totals[i]+=1
			if totals!=([4,6,8,11,11] if kind=="空港" else [4,7,10,12,13]): return []
	var result=[]
	result.resize(snapshot.nodes.size())
	for start in range(0,snapshot.nodes.size(),12):
		for race in "HOUE":
			var ids=[]
			for i in 12:
				if snapshot.nodes[start+i].race==race: ids.append(start+i)
			if ids.size()!=3 or ids[0]-start>=4: return []
			for j in 3: result[ids[j]]=rules.order[ids[0]-start][j]
	return result
