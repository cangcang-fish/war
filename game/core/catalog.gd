extends RefCounted

const ATTRS = ["hp","atk","armor","speed","range","interval","damage"]
var units = {}
var rules = {}
var world = {}
var profile = ""
var profile_name = ""
var multiplier = 1.0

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
	rules=read(prefix+"battle")
	world=economy
	profile=preset
	profile_name=spec.name
	multiplier=factor
	return true
