extends RefCounted

const Ranks=preload("soft_ranks.gd")
const ROWS=[2,3,1,4,0,5]
var team:int
var waves:Array
var cursor=0
# View clock only. A skipped wave never opens the gate.
var gate_tick=-1

static func plan(w,c)->Array:
	var rules=w.hex_rules.city_reinforcement
	var local=w.guard_rules.realm[w.cfg.codes[c.local]]
	var result=[]
	for wave in rules.waves_by_city_level[str(int(c.level))]:
		var code=local[int(wave.tier)-1]
		result.append({seconds=int(wave.seconds),code=code,count=ceili(w.db.units[code].count*wave.fraction)})
	return result

func _init(defender:int,schedule:Array):
	team=defender
	waves=schedule

func _slot(b)->int:
	for x in ([0,1,2,3] if team==0 else [7,6,5,4]):
		for row in ROWS:
			var slot=row*8+x
			if not b.slots.has(slot): return slot
	return -1

# A vacant formation slot does not guarantee a clear landing area. Check
# the actual footprint at the back line before allocating any soldiers.
func _entry(b,wave)->Vector2:
	var u=b.db.units[wave.code]
	b.rebuild()
	for row in ROWS:
		var center=Vector2(.5 if team==0 else b.arena_width-.5,row+.5)
		var clear=true
		for i in wave.count:
			var offset=Ranks.offset(i,wave.count,team,b.db.rules.diameter,Ranks.gap(u.route),u)
			if not b.available(center+offset):
				clear=false
				break
		if clear: return center
	return Vector2.INF

func advance(b):
	while cursor<waves.size() and b.tick>=waves[cursor].seconds*b.tps:
		var wave=waves[cursor]
		cursor+=1
		if b.winner>=0 or b.counts[0]<=0 or b.counts[1]<=0: return
		var slot=_slot(b)
		if slot<0: continue
		var center=_entry(b,wave)
		if center==Vector2.INF: continue
		var g=b.make_group(wave.code,"relief")
		g.hp.resize(wave.count)
		b.register(g,team,slot)
		g.late=true
		gate_tick=b.tick
		g.gate_tick=gate_tick
		g.gate_edge=team*b.arena_width
		b.deploy(g,center)

func report(groups:Array)->Dictionary:
	var result={team=team,waves=0,arrived=0,lost=0}
	for g in groups:
		if g.kind!="relief": continue
		result.waves+=1
		result.arrived+=g.hp.size()
		result.lost+=g.hp.size()-g.live
	return result
