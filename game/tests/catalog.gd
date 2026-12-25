extends SceneTree
const Catalog=preload("../core/catalog.gd")

func _initialize():
	var path="res://data/baseline/"
	var count=0
	for line in FileAccess.get_file_as_string(path+"SHA256SUMS.txt").split("\n",false):
		var pieces=line.strip_edges().split("  ",false)
		assert(pieces.size()==2 and pieces[0]==FileAccess.get_sha256(path+pieces[1]))
		count+=1
	assert(count==5)
	var db=Catalog.new()
	var profiles=["original"]
	if db.profile!="original": profiles.append(db.profile)
	for key in OS.get_cmdline_user_args():
		if not profiles.has(key): profiles.append(key)
	var source=Catalog.new("original")
	var fixed=["name","line","price","tier","count","next","role","skill","behavior"]
	for profile in profiles:
		assert(db.select(profile) and db.units.size()==112)
		assert(not db.select("../baseline/units") and db.profile==profile)
		assert(db.world.cities.size()==20 and db.world.local.size()==20 and db.rules.ticks==20)
		var costs=[0,100,160,240,360,540]
		var tiers=[0,0,0,0,0,0]
		var links=0
		for u in db.units.values():
			tiers[int(u.tier)]+=1
			assert(u.price==costs[int(u.tier)])
			if u.tier==0:
				assert(u.next.is_empty() and u.id.ends_with("K"))
				continue
			for key in fixed:
				assert(u[key]==source.units[u.id][key],u.id+" "+key)
			assert((u.range>=2)==(source.units[u.id].range>=2))
			if not u.next.is_empty():
				var child=db.units[u.next]
				assert(child.hp>u.hp and child.atk>u.atk,u.id)
				links+=1
		assert(links==76 and tiers==[4,16,32,32,20,8])
		for i in 4:
			assert(db.world.local.count(db.world.codes[i])==5)
			for tier in 5:
				var u=db.units[db.world.guards[i][tier]]
				assert(u.tier==tier+1 and u.id[0]==db.world.codes[i])
		print("Data OK ",profile," frozen baseline, prices, roles, city guards and all 76 promotions")
	quit()
