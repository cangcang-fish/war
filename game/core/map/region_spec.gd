extends RefCounted
# Authoring data only. Old games keep their own names, positions, roads,
# economy and unit stocks even after edits to the new-game configuration.
const Validator=preload("validator.gd")
const VARIANTS=["AB","AF","FH","EF"]

# JSON numbers arrive as floats. Reject fractional IDs instead of truncating.
static func matches(value,rule)->bool:
	if rule is int: return Validator.number(value,rule,rule)
	if rule is Dictionary:
		if not value is Dictionary or not value.has_all(rule.keys()): return false
		for key in rule:
			if not matches(value[key],rule[key]): return false
		return true
	if rule is Array:
		if not value is Array or value.size()!=rule.size(): return false
		for j in rule.size():
			if not matches(value[j],rule[j]): return false
		return true
	return typeof(value)==typeof(rule) and value==rule

static func vector_ok(values,n,lo,hi):
	if not values is Array or values.size()!=n: return false
	for item in values:
		if not Validator.number(item,lo,hi): return false
	return true

static func layout_ok(chart,players):
	if not matches(chart,{map_version=2,axes={}}): return false
	var axes=chart.axes.get(str(players))
	if not axes is Dictionary or not Validator.number(axes.get("jitter"),0,10): return false
	if not vector_ok(axes.get("x"),4,0,500) or not vector_ok(axes.get("y"),3,0,650): return false
	for key in ["slots","south","names"]:
		if not chart.get(key) is Array or chart[key].size()!=(4 if key=="names" else 12): return false
	for i in 12:
		var cell=chart.slots[i]
		if not vector_ok(cell,2,0,3) or cell[1]>2: return false
		if not vector_ok(chart.south[i],2,0,1000) or chart.south[i][1]>650: return false
	var used={}
	for row in chart.names:
		if not row is Array or row.size()!=12: return false
		for name in row:
			if not name is String or name.strip_edges().is_empty() or name.length()>4 or used.has(name): return false
			used[name]=true
	return true

static func build(players:int,scales,rules,chart)->Dictionary:
	if players<2 or players>4 or not layout_ok(chart,players): return {}
	if not matches(scales,{map_version=2,mode="pve"}) or not scales.get("campaigns") is Array or scales.campaigns.size()!=3: return {}
	var group=scales.campaigns[players-2]
	var lair=int(players>=3)
	if not matches(group,{players=players,cities=12*players,roads=[35,54,72][players-2],human=1,ai=players-1,
			start_cities=players,neutral_cities=11*players,habitats=4*players,lairs=lair,spell_shops=players,parcels=17*players+lair,max_allies=lair}): return {}
	if not matches(rules,{map_version=2,region={city_count=12,capital=0,core=11},inter_region_edges_by_players={},
			turn={starting_legions=4,move_ap=1,attack_ap=2,no_city_tax=0},habitats={host_slots=[3,4,8,11],claim_gold=80,claim_ap=0},
			lair={min_players=3,unit="N11",claim_ap=2,recruit_gold=540,global_restock_rounds=3,cap_per_side=1}}): return {}
	var turn=rules.turn
	var economy={ap=turn.get("ap"),gold=turn.get("start_gold"),base=turn.get("tax_base"),
		per_city=turn.get("tax_per_city"),upgrade=turn.get("upgrade_costs")}
	if not Validator.economy_valid(economy): return {}
	var region=rules.region
	var levels=region.get("initial_levels")
	if not vector_ok(levels,12,1,5) or not group.get("starting_levels") is Dictionary: return {}
	for level in range(1,6):
		var count=0
		for n in levels: count+=int(n==level)
		if not matches(group.starting_levels.get(str(level)),count*players): return {}
	var local=region.get("fixed_local_roads")
	var extra=region.get("extra_road_one_per_region_same_variant")
	var bridges=rules.inter_region_edges_by_players.get(str(players))
	if not local is Array or local.size()!=15 or not bridges is Array: return {}
	if not extra is Dictionary or extra.size()!=4 or not extra.has_all(VARIANTS): return {}
	for pair in local+extra.values():
		if not vector_ok(pair,2,0,11): return {}
	if 16*players+bridges.size()!=group.roads: return {}
	for pair in bridges:
		if not vector_ok(pair,2,0,12*players-1): return {}
	return {chart=chart,axes=chart.axes[str(players)],economy=economy,levels=levels,
		local=local,extra=extra,bridges=bridges}

static func read(db,players:int)->Dictionary:
	return build(players,db.read("maps/campaign_scales"),db.read("maps/territory_rules"),db.read("maps/region_layout"))

static func edges(spec,players:int,variant:String)->Array:
	var roads=[]
	for q in players:
		for pair in spec.local+[spec.extra[variant]]:
			roads.append([12*q+int(pair[0]),12*q+int(pair[1])])
	for bridge in spec.bridges:
		roads.append([int(bridge[0]),int(bridge[1])])
	return roads
