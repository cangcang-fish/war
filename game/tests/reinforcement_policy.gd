extends SceneTree
# §25. Each fixture plays in both directions. Board.drop controls only team 0,
# so team 1 always has the complete opposing formation at deployment.
const Board=preload("res://core/board.gd")
const Legion=preload("res://core/legion.gd")
const PAIRS=["HO","HE","HU","OE","OU","EU"]
const POLICIES=["deploy","reserve","replace"]
const TIMES=[8,16]
const LIMIT=300
const SLOTS=[18,26,11,35,19,27] # C3 C4 D2 D5, then D3 D4
var b=Board.new()
var pool={}

func roster(race,rng):
	# C3/C4 are trained tier-II groups one fight from promotion. The rest
	# start with zero XP. The paired fixture keeps roles and all slots fixed.
	var plan=[]
	var rear=rng.randi_range(0,1)
	var hand=rng.randi_range(0,1)
	var ranged=[rear,1-rear,0,0,hand,1-hand]
	for i in SLOTS.size():
		var tier=2 if i<2 else 3
		var options=pool[race+str(tier)+str(ranged[i])]
		var code=options[rng.randi_range(0,options.size()-1)]
		plan.append([code,SLOTS[i],2 if i<2 else 0])
	return plan

func fixture(number,base_seed):
	var rng=RandomNumberGenerator.new()
	rng.seed=base_seed+number*10007
	var pair=PAIRS[(number+base_seed)%PAIRS.size()]
	return [roster(pair[0],rng),roster(pair[1],rng)]

func attempt(e,old,policy):
	var before=b.hand[e.card]
	var expected=old.id if policy=="replace" else -1
	var target=e.old_slot if policy=="replace" else e.planned_slot
	if policy=="reserve": target=48+(e.planned_slot>>3)
	e.tick=b.tick
	e.drop_slot=target
	e.expected=expected
	e.owner=b.owner(target)
	e.old_live=old.live
	e.old_fought=old.fought
	# A lost target is a real rejected order. Do not retarget it or retry.
	var accepted=b.drop(e.card,target,expected)
	assert(b.hand[e.card]==before-int(accepted))
	if not accepted:
		e.status="target_changed" if e.owner!=expected else "rejected"
		return null
	var added=b.groups.back()
	e.status="accepted"
	e.replaced=old.removed
	e.spawn_slot=added.slot
	e.new_id=added.id
	assert(added.code==e.card and added.team==0 and b.owner(added.slot)==added.id)
	assert(added.slot==(e.old_slot if policy=="replace" else e.planned_slot))
	assert(old.removed==(policy=="replace"))
	return added

func play(plans,flip,policy):
	var teams=[[],[]]
	var hand={}
	var prices=[0,0]
	for team in 2:
		for i in SLOTS.size():
			var spec=plans[team^flip][i]
			var code=spec[0]
			prices[team]+=int(b.db.units[code].price)
			if team==0 and i>=4:
				hand[code]=hand.get(code,0)+1
				continue
			var g=b.make_group(code)
			g.slot=spec[1] if team==0 else spec[1]+8-2*(spec[1]%8)
			g.xp=spec[2]
			assert(b.legal(g.slot,team))
			teams[team].append(g)
	assert(prices[0]==1280 and prices[1]==prices[0])
	b.setup(teams[0],teams[1],hand)
	var events=[]
	var additions=[null,null]
	for i in 2:
		var old=teams[0][i]
		var card=plans[flip][i+4][0]
		var e={card=card,price=int(b.db.units[card].price),planned_slot=SLOTS[i+4],
			due=0 if policy=="deploy" else TIMES[i]*b.tps,tick=-1,status="ended_early",
			old_slot=old.slot,old_id=old.id,old_code=old.code,old_xp=old.xp,old_start=old.live,
			old_live=null,replaced=false,entered=false,fought=false,lost_promotion=null,old_promoted=null}
		events.append(e)
		if policy=="deploy": additions[i]=attempt(e,old,policy)
	if not b.begin() or b.rate()!=1.0: return {}
	var next=2 if policy=="deploy" else 0
	while b.winner<0 and b.tick<LIMIT*b.tps:
		if next<2 and b.tick==events[next].due:
			additions[next]=attempt(events[next],teams[0][next],policy)
			next+=1
		b.step()
	var retained={}
	var promotions=0
	if b.winner>=0:
		var before={}
		for g in b.groups: before[g.id]=g.code
		for g in Legion.resolve(b)[0]:
			retained[g.id]=g.code
			promotions+=int(g.code!=before[g.id])
	for i in 2:
		var e=events[i]
		var old=teams[0][i]
		e.old_end_live=old.live
		e.old_end_fought=old.fought
		if additions[i]!=null:
			e.entered=additions[i].entered
			e.fought=additions[i].fought
		if b.winner<0: continue
		e.old_promoted=retained.has(old.id) and retained[old.id]!=e.old_code
		if e.replaced:
			assert(not retained.has(old.id))
			# Read-only proxy. Apply the real advancement rule to an isolated
			# survivor copy with this battle's observed contact and remaining men.
			e.lost_promotion=false
			if old.live>0:
				var copy=old.duplicate(true)
				Legion.advance(copy,b.db)
				e.lost_promotion=copy.code!=old.code
	var unused=0
	for code in hand: unused+=hand[code]*int(b.db.units[code].price)
	return {profile=b.db.profile,flip=flip,policy=policy,budget=prices[0],unused_value=unused,
		winner=b.winner,ticks=b.tick,hz=b.tps,seconds=b.tick*b.dt,left_live=b.counts[0],right_live=b.counts[1],
		promotions=promotions if b.winner>=0 else null,events=events}

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()!=4 or not args[1].is_valid_int() or not args[2].is_valid_int():
		printerr("Expected profile samples seed new_output.jsonl")
		quit(2)
		return
	var samples=int(args[1])
	var base_seed=int(args[2])
	if samples<=0 or base_seed<0 or base_seed>2147483647 or not b.db.select(args[0]) or FileAccess.file_exists(args[3]):
		printerr("Invalid profile, samples, seed or existing output")
		quit(2)
		return
	if b.tps!=b.db.rules.ticks or b.dt!=1.0/b.tps:
		printerr("Unexpected simulation frequency")
		quit(2)
		return
	# Choose units from the immutable roster so profiles use identical inputs.
	for u in b.db.read("baseline/units"):
		if int(u.tier) not in [2,3]: continue
		var key=u.id[0]+str(int(u.tier))+str(int(u.range>=2))
		if not pool.has(key): pool[key]=[]
		pool[key].append(u.id)
	var out=FileAccess.open(args[3],FileAccess.WRITE)
	if not out:
		quit(3)
		return
	for index in samples:
		var plans=fixture(index,base_seed)
		for flip in 2:
			for policy in POLICIES:
				var row=play(plans,flip,policy)
				if not row or row.is_empty():
					quit(4)
					return
				row.sample=index
				row.seed=base_seed
				row.formations=plans
				out.store_line(JSON.stringify(row))
		out.flush()
		if out.get_error()!=OK:
			quit(3)
			return
	out.close()
	print("Completed ",samples*6," reinforcement policy battles for ",args[0])
	quit()
