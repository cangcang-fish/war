extends RefCounted
# Immutable location for one deployment. No campaign references survive here.
const Spells=preload("spells.gd")
const FIRST=5.
const INTERVAL=8.
const MAGIC_INTERVAL=16.
const WARD={"E":"M05","U":"M02"}
const FLIGHT=.75
const RADIUS=.68
const LIMIT=4

var land=""
var terrain=""
var keep=""
var defender=-1
var level=0
var shot={}
var spell=""
var cast={}
var next_tick=0

func configure(region:String,tile:String,fort:String,side:int,rank:int,tps:int):
	land=region
	terrain=tile
	keep=fort
	defender=side if keep!="" else -1
	level=clampi(rank,1,5) if defender>=0 else 0
	shot={}
	spell=WARD.get(keep,"")
	cast={}
	next_tick=roundi(FIRST*tps)

func support_name():
	return ("我方" if defender==0 else "敌方")+("法师" if spell!="" else "城炮")

# The wall caster takes its target snapshot at the same boundary as cards.
# Only a successful release generates a link from the staff to the spell.
func prepare_spell(b):
	if spell=="" or b.tick<next_tick: return
	next_tick=b.tick+roundi(MAGIC_INTERVAL*b.tps)
	var plan=b.magic.wall_cast(b,defender,spell)
	if not plan.is_empty(): cast={tick=b.tick,point=plan.point}

func advance(b):
	if defender<0 or spell!="": return
	# A gun covers the most advanced enemy, not a homing spell. Moving out
	# during flight evades it. The projectile is independent of the camera.
	if b.tick>=next_tick:
		next_tick=b.tick+roundi(INTERVAL*b.tps)
		var lead=null
		var sign_x=1.-2.*defender
		for s in b.alive:
			if not Spells._enemy(s,defender): continue
			if lead==null or (s.pos.x-lead.pos.x)*sign_x<0. or (s.pos.x==lead.pos.x and s.id<lead.id):
				lead=s
		if lead!=null:
			shot={start=b.tick,due=b.tick+roundi(FLIGHT*b.tps),point=lead.pos,hits=[]}
	if shot.is_empty() or b.tick!=shot.due: return
	var victims=[]
	for s in b.alive:
		if not Spells._enemy(s,defender) or s.pos.distance_squared_to(shot.point)>RADIUS*RADIUS: continue
		var i=0
		while i<victims.size() and Spells._closer(victims[i],s,shot.point): i+=1
		if i<LIMIT:
			victims.insert(i,s)
			if victims.size()>LIMIT: victims.pop_back()
	for i in victims.size():
		var victim=victims[i]
		victim.pending+=(36+6*level) if i==0 else (18+3*level)
		if not victim.group.is_empty(): victim.group.fought=true
		shot.hits.append({id=victim.id,point=victim.pos})
