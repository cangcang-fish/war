extends SceneTree

# Only new campaigns consume these three files. A corrupted proposal must be
# rejected before the old campaign is replaced or a seat is charged.
const Regions=preload("../core/map/regions.gd")
const Catalog=preload("../core/catalog.gd")
class Edit extends RefCounted:
	var source=Catalog.new("original")
	var world=source.world
	var units=source.units
	var proposal={}
	func read(file):
		return proposal[file] if proposal.has(file) else source.read(file)

func run():
	var db=Edit.new()
	var seeds=0
	for seats in [2,3,4]:
		var baseline=Regions.generate(db,917,"HUOE",seats)
		assert(not baseline.is_empty())
		var scales=db.read("maps/campaign_scales")
		var rules=db.read("maps/territory_rules")
		var chart=db.read("maps/region_layout")
		for defect in ["version","ap","tax","price","road","switch","slot","name","levels","bridge",
						"dup","habitats","lair","extent","layout","jitter","key","empty","short","scale"]:
			var s=scales.duplicate(true)
			var r=rules.duplicate(true)
			var v=chart.duplicate(true)
			match defect:
				"version": r.map_version=1
				"ap": r.turn.ap=2.5
				"tax": r.turn.tax_per_city=120
				"price": r.turn.upgrade_costs[1]=-10
				"road": r.region.fixed_local_roads[3]=[1,7]
				"switch": r.region.extra_road_one_per_region_same_variant.AF=[1,5.9]
				"slot": v.slots[2]=[0,3]
				"name": v.names[0][1]=v.names[0][0]
				"levels": r.region.initial_levels[0]=3
				"bridge": r.inter_region_edges_by_players[str(seats)][0]=[1,9]
				"dup": r.region.fixed_local_roads[7]=r.region.fixed_local_roads[0]
				"habitats": r.habitats.host_slots=[]
				"lair": r.lair.global_restock_rounds=2
				"extent": v.axes[str(seats)].x=[67,168]
				"layout": v.south[4]=null
				"jitter": v.axes[str(seats)].jitter=1.5
				"key": v.names[2].pop_back()
				"empty": r={}
				"short": s.campaigns.pop_back()
				"scale": s.campaigns[seats-2].parcels+=1
			db.proposal={"maps/campaign_scales":s,"maps/territory_rules":r,"maps/region_layout":v}
			assert(Regions.generate(db,917,"HUOE",seats).is_empty(),defect)
			assert(Regions.validate_map(baseline,db).is_empty())
			seeds+=1
		chart.names[0][0]="旧都"
		rules.turn.upgrade_costs[1]=269
		db.proposal={"maps/territory_rules":rules,"maps/region_layout":chart}
		var modified=Regions.generate(db,917,"HUOE",seats)
		assert(modified.nodes[0].name=="旧都" and modified.economy.upgrade[1]==269)
		assert(baseline.nodes[0].name!="旧都" and baseline.economy.upgrade[1]==240)
		db.proposal={}
		assert(Regions.validate_map(modified,db).is_empty())
		assert(Regions.generate(db,917,"HUOE",seats)==baseline)
	print("PASS region config | ",seeds," invalid proposals, 3 edited campaigns and 3 preserved snapshots")
	return true

func _initialize():
	quit(0 if run() else 1)
