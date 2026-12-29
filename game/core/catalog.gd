extends RefCounted

const ATTRS = ["hp","atk","armor","speed","range","interval","damage"]
var units = {}
var rules = {}
var world = {}
var profile = ""
var profile_name = ""
var multiplier = 1.0
var site_defs = []
var combat_v2=false

# Convert only after profile tuning and neutral peer scaling. Keep the old
# roster entirely intact for legacy saves, tutorials and raw simulations.
func enable_combat()->bool:
	if combat_v2: return true
	var data=read("combat_v2")
	if not data is Dictionary or site_defs.is_empty(): return false
	for key in ["tier_range","tier_visual"]:
		if not data.get(key) is Array or data[key].size()!=5: return false
		for i in 5:
			var value=data[key][i]
			if not value is float or not is_finite(value) or value<1. or value>2.: return false
			if i>0 and value<=data[key][i-1]: return false
	for u in units.values():
		if not data.sizes.has(u.id) or not (data.skills.has(u.id) or data.skills.has(u.route)): return false
	for u in units.values():
		var size=data.sizes[u.id]
		var ratio=float(u.count)/size[0]
		u.count=float(size[0])
		u.hp=maxf(1.,roundf(u.hp*ratio))
		u.atk*=ratio
		u.stature=size[1]
		u.body_height=data.body_heights[u.id]
		# Route templates are shared. Scale a private copy exactly once,
		# including on save restore. Kings have no tier progression.
		u.active=data.skills.get(u.id,data.skills.get(u.route)).duplicate()
		var move=u.active
		var tier=clampi(int(u.tier)-1,0,4)
		move.span=data.tier_range[tier]
		move.visual=data.tier_visual[tier] if u.tier>0 else 1.42
		move.length*=move.span
		# Fan width is an angle. Changing the radius already scales its arc.
		if move.shape in ["线","冲"]: move.width*=move.span
		var seconds={"重":6,"常":5,"龙":7,"冲":4}[move.clock]
		var area={"扇":"扇形","线":"直线","环":"环形","圆":"圆形","链":"连锁","冲":"冲锋"}[move.shape]
		move.extent=String.num(move.length,3)
		if move.shape in ["线","冲"]: move.extent+="×"+String.num(move.width,3)
		u.skill="%s · %d 秒，%s %s 格 · %s"%[move.name,seconds,area,move.extent,move.priority]
		if u.get("airborne",false): u.skill_rule=u.skill
	combat_v2=true
	return true

func read(file):
	var json = JSON.new()
	var path = "res://data/" + file + ".json"
	var error = json.parse(FileAccess.get_file_as_string(path))
	if error != OK:
		push_error("%s:%d %s" % [path,json.get_error_line(),json.get_error_message()])
		return null
	return json.data

func _init(preset=""):
	var selected=preset if preset!="" else read("active").profile
	if not select(selected):
		push_error("数值配置无效，回退到原始策划 " + str(selected))
		select("original")

func select(preset:String)->bool:
	if preset.is_empty() or preset.get_file()!=preset or not FileAccess.file_exists("res://data/profiles/"+preset+".json"):
		return false
	var spec=read("profiles/"+preset)
	if not spec is Dictionary or not spec.get("units",{}) is Dictionary or not spec.get("ai",{}) is Dictionary:
		return false
	var factor=spec.get("damage",1.0)
	if not factor is float or factor<0.2 or factor>3.0: return false
	var prefix="baseline/" if preset=="original" else ""
	var roster=read(prefix+"units")+read(prefix+"kings")
	var economy=read(prefix+"world")
	var defs={}
	for u in roster:
		if defs.has(u.id): return false
		u.route=u.id.left(2)
		u.damage=1.0
		defs[u.id]=u
	# Air stats are the supplied per-soldier base values, before the profile multiplier.
	var fleet=read("profiles/campaign/air_v2")
	if not fleet is Array or fleet.size()!=8: return false
	for u in fleet:
		if u.id not in ["H94","HA4","O94","OA4","E94","EA4","U94","UA4"] or defs.has(u.id): return false
		if not u.airborne or u.tier!=4 or u.next!="" or u.price!=360 or u.range<2 or u.route!=u.id.left(2): return false
		u.damage=1.0
		defs[u.id]=u
	for id in spec.get("units",{}):
		if not defs.has(id) or not spec.units[id] is Dictionary: return false
		for key in spec.units[id]:
			var v=spec.units[id][key]
			if key not in ATTRS or not v is float or v<0 or (v==0 and key!="armor"): return false
			if key=="hp" and v!=floor(v): return false
			defs[id][key]=v
	for u in defs.values():
		if u.count<=0 or u.hp<=0 or u.range<=0 or u.interval<=0 or u.speed<=0 or u.atk<=0: return false
		if u.next!="":
			var n=defs.get(u.next)
			if n==null or n.route!=u.route or n.tier!=u.tier+1: return false
		u.damage*=factor
	for key in spec.get("ai",{}):
		if not economy.ai.has(key) or not spec.ai[key] is float: return false
		economy.ai[key]=spec.ai[key]
	units=defs
	combat_v2=false
	site_defs=[]
	rules=read(prefix+"battle")
	world=economy
	profile=preset
	profile_name=spec.name
	multiplier=factor
	return true

# A tuned roster may move an entire price tier. Match the median change for
# HP and attack separately, excluding kings, neutrals and the global damage factor.
func _peer_scales():
	var ratios={}
	for ref in read("baseline/units"):
		var peer=units[ref.id]
		var key=int(ref.tier)*2+int(ref.range>=2)
		if not ratios.has(key): ratios[key]={"hp":[],"atk":[]}
		for stat in ["hp","atk"]:
			ratios[key][stat].append(float(peer[stat])/ref[stat])
	for key in ratios:
		for stat in ["hp","atk"]:
			var seq=ratios[key][stat]
			seq.sort()
			ratios[key][stat]=(seq[(seq.size()-1)>>1]+seq[seq.size()>>1])*0.5
	return ratios

# The frozen four-faction catalog remains the input for classic saves and balance runs.
func enable_neutrals()->bool:
	if not site_defs.is_empty(): return true
	var expansion=read("neutrals")
	if not expansion is Dictionary or not expansion.get("sites") is Array or not expansion.get("units") is Array: return false
	if expansion.sites.size()!=6 or expansion.units.size()!=11: return false
	var additions={}
	var scales=_peer_scales()
	for i in 11:
		var u=expansion.units[i]
		var site=expansion.sites[i>>1]
		var id="N%02d"%(i+1)
		var tier=5 if i==10 else (4 if i>=8 else 2+i%2)
		if not u is Dictionary or not site is Dictionary or units.has(id) or u.get("id")!=id: return false
		if not site.get("units") is Array or site.units.size()!=(1 if i==10 else 2) or site.units[i%2]!=id: return false
		if u.get("line")!=site.get("name") or u.get("race")!="中立" or u.get("next")!="": return false
		if u.get("tier")!=tier or u.get("price")!=[0,100,160,240,360,540][tier]: return false
		for field in ["name","line","skill","behavior","role"]:
			if not u.get(field) is String or u[field].is_empty(): return false
		for field in ["count","hp","atk","armor","range","speed","interval"]:
			if not u.get(field) is float or not is_finite(u[field]) or u[field]<=0: return false
		if floor(u.hp)!=u.hp or floor(u.count)!=u.count: return false
		var scale=scales[tier*2+int(u.range>=2)]
		u.hp=maxi(1,roundi(u.hp*scale.hp))
		u.atk=maxf(0.01,roundf(u.atk*scale.atk*100.0)/100.0)
		u.route=id
		u.damage=multiplier
		additions[id]=u
	units.merge(additions)
	rules.splash["N08"]=[2,0.5,2,0.35]
	site_defs=expansion.sites
	return true
