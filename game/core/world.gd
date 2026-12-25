extends RefCounted

const Legion = preload("legion.gd")
const Board = preload("board.gd")
const Roads = preload("map/roads.gd")
const Legacy = preload("map/legacy.gd")
const Validator = preload("map/validator.gd")
const Generator = preload("map/generator.gd")
var save_name = "campaign"
var b = Board.new()
var db = b.db
var cfg = db.world
var cities = []
var parties = []
var player = 0
var turn = 0
var cycle = 1
var attack = {}
var logbook = []
var ended = -1
var autosave = false
var pending_city = -1
var last_report = {}
var last_save_error = ""
var next_battle_id = 1
var campaign_seed = 0
var seats = "HOUE"
var map_snapshot={}
var economy={}
var roads=Roads.new(0,[])
var first_seat=0
var last_map_error=""
var loaded_backup=false
var trusted_save=""
var round_history=[]
var first_tier_v=[]

# Seed per decision, so saving, replaying or changing a previous battle cannot consume
# another turn's draw. Seat order is fixed NW/NE/SE/SW even in rotation experiments.
func decision_rng(stream:int):
	var rng=RandomNumberGenerator.new()
	rng.seed=(campaign_seed*1000003+cycle*524287+turn*8191+stream*127)&0x7fffffffffffffff
	return rng

func configure(preset):
	if not db.select(preset): return false
	b.dt=1.0/db.rules.ticks
	cfg=db.world.duplicate(true)
	return true

func set_seats(layout):
	seats=layout
	cfg=db.world.duplicate(true)
	for i in 4:
		var index=db.world.codes.find(seats[i])
		for key in ["codes","guards","races"]:
			cfg[key][i]=db.world[key][index]

func install_map(snapshot):
	map_snapshot=snapshot.duplicate(true)
	set_seats(map_snapshot.seats)
	economy=map_snapshot.economy
	cfg.start=[]
	for id in map_snapshot.starts: cfg.start.append(int(id))
	cfg.cities=[]
	cfg.local=[]
	for node in map_snapshot.nodes:
		cfg.cities.append(node.name)
		cfg.local.append(node.race)
	cfg.gold=int(economy.gold)
	cfg.ap=int(economy.ap)
	cfg.income=int(economy.per_city)
	cfg.upgrade=economy.upgrade.duplicate()
	roads=Roads.new(map_snapshot.nodes.size(),map_snapshot.edges)

func income_for(count:int)->int:
	if count<=0: return 0
	return int(economy.base)+count*int(economy.per_city)

func income(side:int)->int:
	return income_for(lands(side).size())

func note(message):
	logbook.push_front(message)
	if logbook.size()>6: logbook.pop_back()

func ledger():
	return {income=0,recruit=0,upgrade=0,supply=0,stationed=0,attacks=0,conquests=0,defenses=0,holds=0,bought={}}

func start_continent(code:String,map_seed:int,ai_seed:int,layout:String="",generator=null):
	var g=Generator.new(db) if generator==null else generator
	if layout.is_empty(): layout=Generator.seats_for(map_seed)
	var snapshot=g.generate(map_seed,1,layout)
	if snapshot.is_empty() or code.length()!=1 or not layout.contains(code):
		last_map_error="地图未通过校验，原存档保留"
		if not g.failures.is_empty(): last_map_error+=" · "+g.failures.back()
		return false
	return start(layout.find(code),ai_seed,layout,snapshot)

func start(side,match_seed=0,layout="HOUE",snapshot=null,opening=0):
	last_map_error=""
	if not Validator.valid_seats(layout) or not integer_between(opening,0,3) or not integer_between(side,-1,3) or not integer_between(match_seed,0,1073741823):
		last_map_error="无效的座次、先手或种子"
		return false
	if snapshot==null:
		snapshot=Legacy.make(db.world,layout)
	elif snapshot is Dictionary and snapshot.get("variant")=="legacy":
		# Development control: swap just the economy on the unchanged old graph.
		var standard=Legacy.make(db.world,layout)
		var formula=snapshot.get("economy")
		if not autosave and Validator.economy_valid(formula):
			standard.economy=formula
			standard.rules_id="control-20-150-80"
		if snapshot!=standard:
			last_map_error="旧图快照无效"
			return false
	else:
		var issues=Validator.validate_map(snapshot,db)
		if not issues.is_empty() or snapshot.seats!=layout:
			last_map_error="地图未通过校验 "+", ".join(issues)
			return false
	install_map(snapshot)
	first_seat=opening
	campaign_seed=match_seed
	player=side
	turn=0
	cycle=1
	pending_city=-1
	last_report={}
	next_battle_id=1
	ended=-1
	attack={}
	loaded_backup=false
	round_history=[]
	first_tier_v=[]
	b.serial=0
	cities.clear()
	parties.clear()
	logbook.clear()
	for i in 4:
		var army = []
		for u in db.units.values():
			if u.tier==1 and u.id[0]==cfg.codes[i]: army.append(b.make_group(u.id))
		if campaign_seed:
			var rng=decision_rng(40+i)
			for j in range(army.size()-1,0,-1):
				var target=rng.randi_range(0,j)
				var temp=army[j]
				army[j]=army[target]
				army[target]=temp
		parties.append({army=army,hand={},gold=cfg.gold,ledger=ledger(),tax_base=0,tax_lands=0,taken={},repeat_count=0,king=int(cfg.start[i]),king_slot=-1,ally=-1,invited=false,ap=0,out=false,counter=-1,losses=0})
	for node in map_snapshot.nodes:
		var i=int(node.id)
		var owner=cfg.start.find(i)
		cities.append({id=i,owner=owner,local=cfg.codes.find(node.race),name=node.name,
			level=int(node.level),fixed=[],extra=[],sold={},up=-1})
	turn=first_seat
	refresh()
	open_turn()
	return true

func refresh():
	for c in cities:
		c.fixed=[]
		for i in int(c.level):
			c.fixed.append(b.make_group(cfg.guards[c.local][i],"fixed"))
		c.sold={}

func lands(side):
	var list=[]
	for c in cities:
		if c.owner==side: list.append(c.id)
	return list

func neighbors(k):
	return roads.neighbors(k)

func open_turn():
	var p = parties[turn]
	p.ap=cfg.ap
	p.invited=false
	var count=lands(turn).size()
	var tax=income_for(count)
	p.tax_base=int(economy.base) if count else 0
	p.tax_lands=tax-p.tax_base
	p.gold+=tax
	p.ledger.income+=tax

func record_round():
	if not round_history.is_empty() and round_history.back().cycle==cycle: return
	var row={cycle=cycle,lands=[],five=[],net=[],threat=[]}
	var prior=round_history[round_history.size()-3] if round_history.size()>=3 else null
	for side in 4:
		var owned=lands(side)
		row.lands.append(owned.size())
		row.net.append(owned.size()-(int(prior.lands[side]) if prior else 1))
		var tier_v=0
		for k in owned:
			if cities[k].level==5: tier_v+=1
		row.five.append(tier_v)
		var visible=0.0
		for k in neighbors(cfg.start[side]):
			var c=cities[k]
			if c.owner<0 or c.owner==side or c.owner==parties[side].ally: continue
			for g in defense(c): visible+=Legion.strength(g,db)
		row.threat.append(roundi(visible))
	round_history.append(row)

func next():
	if not attack.is_empty() or ended>=0: return
	parties[turn].ap=0
	if parties[turn].counter>=0: eliminate(turn)
	check_end()
	if ended>=0:
		record_round()
		save()
		return
	for i in 4:
		turn=(turn+1)%4
		if turn==first_seat:
			record_round()
			cycle+=1
			refresh()
		if not parties[turn].out:
			open_turn()
			save()
			return

func can_manage(k):
	return ended<0 and attack.is_empty() and k>=0 and k<cities.size() and parties[turn].counter<0 and cities[k].owner==turn

func upgrade(k):
	if not can_manage(k): return false
	var c=cities[k]
	var p=parties[turn]
	if c.owner!=turn or c.up==cycle or c.level>=5 or p.gold<cfg.upgrade[c.level]: return false
	p.ledger.upgrade+=cfg.upgrade[c.level]
	p.gold-=cfg.upgrade[c.level]
	c.up=cycle
	c.level+=1
	if c.level==5 and first_tier_v.is_empty(): first_tier_v=[cycle,k,turn]
	return true

func buy(k,code):
	if not can_manage(k) or not db.units.has(code): return false
	var c=cities[k]
	var p=parties[turn]
	var u=db.units[code]
	if c.owner!=turn or u.tier<1 or u.tier>c.level or code[0]!=cfg.codes[c.local] or p.gold<u.price: return false
	if u.tier==5:
		if c.sold.has(code): return false
		c.sold[code]=cycle
	p.ledger.recruit+=u.price
	p.ledger.bought[code]=p.ledger.bought.get(code,0)+1
	p.gold-=u.price
	p.hand[code]=p.hand.get(code,0)+1
	return true

func station(k,code):
	if not can_manage(k) or not db.units.has(code) or db.units[code].tier==0: return false
	var p=parties[turn]
	if cities[k].owner!=turn or p.hand.get(code,0)<1: return false
	p.hand[code]-=1
	p.ledger.stationed+=1
	cities[k].extra.append(b.make_group(code,"extra"))
	return true

func transfer(k,g):
	if not can_manage(k): return false
	var p=parties[turn]
	if cities[k].owner!=turn or p.king!=k: return false
	var from = p.army if g.kind=="army" else cities[k].extra
	if not from.has(g): return false
	from.erase(g)
	g.kind="extra" if g.kind=="army" else "army"
	var dest=p.army if g.kind=="army" else cities[k].extra
	dest.append(g)
	return true

func action_at(k:int)->Dictionary:
	var result={kind="none",cost=0,reason="",legal=false}
	if k<0 or k>=cities.size() or ended>=0 or not attack.is_empty():
		result.reason="当前不可行动"
		return result
	var p=parties[turn]
	var c=cities[k]
	if p.counter>=0:
		if k!=p.counter:
			result.reason="仅可反攻末城"
			return result
		result.kind="counter"
		result.cost=2
	elif k==p.king:
		result.reason="国王驻地"
		return result
	elif k not in neighbors(p.king):
		result.reason="未连通"
		return result
	elif c.owner==turn:
		result.kind="march"
		result.cost=1
	else:
		result.kind="invade"
		result.cost=2
	if c.owner>=0 and c.owner==p.ally: result.reason="盟友城池"
	elif p.ap<result.cost: result.reason="行动点不足"
	elif result.cost==2 and p.army.is_empty() and cards(p)==0: result.reason="缺少随军或手牌"
	else: result.legal=true
	return result

func march(k):
	if not can_manage(k): return false
	var p=parties[turn]
	if not action_at(k).legal: return false
	p.king=k
	p.ap-=1
	return true

func cards(p):
	var n=0
	for count in p.hand.values(): n+=count
	return n

func defense(c):
	var army=c.fixed+c.extra
	if c.owner>=0 and parties[c.owner].king==c.id: army+=parties[c.owner].army
	return army

func king(side):
	var g=b.make_group(cfg.codes[side]+"K","king")
	if side==player: g.slot=int(parties[side].get("king_slot",-1))
	return g

func reserve_count(side):
	if living()>2:
		return int(cfg.ai.get("front_reserve",1)) if lands(side).size()>=cfg.ai.get("reserve_threshold",8) else 1
	return clampi(lands(side).size()-int(cfg.ai.reserve_after),1,int(cfg.ai.reserve_cap))

func deploy_ai(side,army,kind,limit):
	var p=parties[side]
	for code in p.hand:
		while p.hand[code]>0 and army.size()<limit:
			p.hand[code]-=1
			army.append(b.make_group(code,kind))

func invade(k):
	var action=action_at(k)
	if not action.legal or action.cost!=2: return false
	var c=cities[k]
	var p=parties[turn]
	if not save(k): return false
	pending_city=-1
	var reverse = player>=0 and c.owner==player
	attack={id=next_battle_id,city=k,attacker=turn,defender=c.owner,reverse=reverse,
		defender_hand=parties[c.owner].hand.duplicate() if c.owner>=0 else {}}
	next_battle_id+=1
	var a=[king(turn)]+p.army.duplicate(true)
	var d=defense(c).duplicate(true)
	if c.owner>=0 and parties[c.owner].king==k: d.push_front(king(c.owner))
	if turn!=player: deploy_ai(turn,a,"army",mini(a.size()+maxi(int(p.army.is_empty()),int(cards(p)-reserve_count(turn))),18 if reverse else 24))
	if c.owner>=0 and c.owner!=player:
		var limit=18
		if living()==2:
			limit=mini(limit,d.size()+reserve_count(c.owner))
		elif cfg.ai.get("front_response",0)>0:
			# A relief force may not consume all the cards being saved for a siege.
			limit=mini(limit,d.size()+int(cfg.ai.front_response))
		deploy_ai(c.owner,d,"extra",limit)
	b.defensive=reverse
	if reverse: b.setup(d,a,parties[player].hand)
	else: b.setup(a,d,p.hand if turn==player else {})
	return true

func retreat_from_formation():
	if attack.is_empty() or turn!=player or b.running: return false
	# A summoned troop remains an army unit. Canceling an order must not discard
	# its paid card or spend a remote defender's cards without a fight.
	var p=parties[player]
	p.army=[]
	for g in b.groups:
		if g.team!=0: continue
		if g.kind=="king": p.king_slot=g.slot
		else: p.army.append(g)
	if attack.defender>=0:
		parties[attack.defender].hand=attack.defender_hand
	attack={}
	save()
	return true

func collect_report():
	var friendly=[]
	var losses=[0,0]
	for g in b.groups:
		if g.kind=="king":
			if g.team==0: parties[player].king_slot=g.slot
			continue
		losses[g.team]+=g.hp.size()-g.live
		if g.team==0:
			friendly.append({id=g.id,code=g.code,start=g.hp.size(),remaining=g.live,
				xp=g.xp,replaced=g.removed,kind=g.kind,fought=g.fought,entered=g.entered})
	last_report={id=attack.id,city=attack.city,cycle=cycle,defense=attack.reverse,winner=b.winner,
		seconds=b.tick*b.dt,losses=losses,groups=friendly}

func complete_report(retained):
	var index={}
	for g in retained: index[g.id]=g
	for line in last_report.groups:
		var g=index.get(line.id)
		if g==null: continue
		line.final=g.code
		line.count=g.hp.size()
		line.new_xp=g.xp
		line.health=Legion.health(g)
		line.cost=0 if g.kind=="fixed" else Legion.cost(g,db)

func finish():
	if attack.is_empty() or b.winner<0: return false
	var c=cities[attack.city]
	var p=parties[turn]
	var old=c.owner
	var participating=player>=0 and (turn==player or attack.reverse)
	if participating: collect_report()
	var results=Legion.resolve(b)
	if participating: complete_report(results[0])
	if attack.reverse: results.reverse()
	p.army=results[0]
	for g in p.army: g.kind="army"
	c.extra=[]
	c.fixed=[]
	if old>=0 and parties[old].king==c.id: parties[old].army=[]
	for g in results[1]:
		if g.kind=="fixed": c.fixed.append(g)
		elif g.kind=="army": parties[old].army.append(g)
		else:
			g.kind="extra"
			c.extra.append(g)
	p.ap-=2
	p.ledger.attacks+=1
	if old>=0: parties[old].ledger.defenses+=1
	if b.winner==int(attack.reverse):
		p.ledger.conquests+=1
		# Stable string keys survive a JSON round trip. Only the faction's
		# own captures are remembered for selecting a different front.
		if not p.has("taken"): p.taken={}
		var gap=cycle-int(p.taken.get(str(c.id),-100))
		p.taken[str(c.id)]=cycle
		p.repeat_count=mini(4,int(p.get("repeat_count",0))+1) if gap<=cfg.ai.get("retake_window",0) else 0
		p.losses=0
		p.king=c.id
		p.counter=-1
		c.owner=turn
		# Upgrade limits are per owner's turn. The V shop quota stays with the
		# city until refresh(), even if this is the second conquest this round.
		c.up=-1
		note(cfg.races[turn]+" 占领 "+c.name)
		if old>=0: retreat(old,c.id)
	else:
		if old>=0: parties[old].ledger.holds+=1
		p.losses=mini(5,int(p.get("losses",0))+1)
		note(c.name+" 守住了进攻")
		if p.counter>=0: eliminate(turn)
	attack={}
	check_end()
	if ended>=0: record_round()
	save()
	return true

func retreat(side,k):
	var p=parties[side]
	if p.king!=k: return
	var owned=lands(side)
	if owned.is_empty():
		if cards(p)>0 or not p.army.is_empty(): p.counter=k
		else: eliminate(side)
		return
	p.king=roads.closest(k,owned)

func eliminate(side):
	var p=parties[side]
	if p.ally>=0: parties[p.ally].ally=-1
	p.ally=-1
	p.out=true
	p.counter=-1

func living():
	var count=0
	for p in parties:
		if not p.out: count+=1
	return count

func check_end():
	if living()<=2:
		for p in parties: p.ally=-1
	if player>=0 and parties[player].out: ended=4
	for i in 4:
		if lands(i).size()==cities.size() and living()==1 and parties[i].counter<0: ended=i

func save(upcoming=-1):
	if not autosave: return true
	if not attack.is_empty(): return false
	last_save_error=""
	var state={version=2,pending=upcoming,report=last_report,next_battle=next_battle_id,profile=db.profile,seed=campaign_seed,seats=seats,player=player,cycle=cycle,turn=turn,cities=cities,parties=parties,serial=b.serial,logbook=logbook,ended=ended}
	if map_snapshot.map_version>0:
		state.version=3
		state.merge(map_snapshot,true)
		state.history=round_history
		state.first_v=first_tier_v
	var f=FileAccess.open("user://"+save_name+".json.tmp",FileAccess.WRITE)
	if not f:
		last_save_error="存档目录不可写"
		return false
	var content=JSON.stringify(state,"",false,true)
	f.store_string(content)
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	if not ok:
		last_save_error="存档写入失败"
		return false
	var dir=DirAccess.open("user://")
	var main=save_name+".json"
	var old="user://"+main
	if dir.file_exists(main):
		# Never rotate a corrupt primary over the last valid backup.
		var verified=(trusted_save!="" and FileAccess.get_sha256(old)==trusted_save)
		if verified or not read_candidate(old).is_empty():
			if dir.rename(main,save_name+".bak")!=OK:
				last_save_error="存档备份失败"
				return false
	if dir.rename(main+".tmp",main)!=OK:
		last_save_error="保存失败，保留了上一份存档"
		return false
	trusted_save=content.sha256_text()
	loaded_backup=false
	return true

func integer_between(value,low,high=9007199254740991):
	return (value is int or value is float) and is_finite(value) and value==floor(value) and value>=low and value<=high

func valid_inventory(stock,library):
	if not stock is Dictionary: return false
	for code in stock:
		if not library.has(code) or library[code].tier==0 or not integer_between(stock[code],0): return false
	return true

func valid_report(report,library,n):
	if not report is Dictionary: return false
	if report.is_empty(): return true
	if not report.has_all(["id","city","cycle","defense","winner","seconds","losses","groups"]): return false
	if not integer_between(report.city,0,n-1) or not integer_between(report.winner,0,2): return false
	if not integer_between(report.cycle,1) or not integer_between(report.id,1) or not report.defense is bool: return false
	if not (report.seconds is float or report.seconds is int) or report.seconds<0: return false
	if not report.losses is Array or report.losses.size()!=2 or not report.groups is Array: return false
	for amount in report.losses:
		if not integer_between(amount,0): return false
	for row in report.groups:
		if not row is Dictionary or not row.has_all(["id","code","start","remaining","kind","replaced","fought","entered"]): return false
		if not library.has(row.code) or not integer_between(row.id,1): return false
		if not integer_between(row.start,1,library[row.code].count) or not integer_between(row.remaining,0,row.start): return false
		if row.has("final"):
			if not library.has(row.final) or not row.has_all(["count","new_xp","cost"]): return false
			if not integer_between(row.count,1,library[row.final].count) or not integer_between(row.new_xp,0) or not integer_between(row.cost,0): return false
	return true

func validate_state(state,library,snapshot):
	var n=snapshot.nodes.size()
	var graph=Roads.new(n,snapshot.edges)
	if not state is Dictionary or not integer_between(state.get("version"),1,3): return false
	for key in ["cycle","turn","player","serial","ended","cities","parties","logbook"]:
		if not state.has(key): return false
	if not state.cities is Array or not state.parties is Array or not state.logbook is Array: return false
	if state.cities.size()!=n or state.parties.size()!=4: return false
	if not integer_between(state.turn,0,3) or not integer_between(state.player,0,3): return false
	if not integer_between(state.ended,-1,4) or not integer_between(state.cycle,1) or not integer_between(state.serial,1): return false
	if not integer_between(state.get("seed",0),0,1073741823) or not integer_between(state.get("pending",-1),-1,n-1): return false
	if not integer_between(state.get("next_battle",1),1) or not valid_report(state.get("report",{}),library,n): return false
	for entry in state.logbook:
		if not entry is String: return false
	var order=state.get("seats","HOUE")
	if not order is String or order.length()!=4: return false
	for race in ["H","O","U","E"]:
		if not order.contains(race): return false
	var seen={}
	var lists=[]
	for i in n:
		var c=state.cities[i]
		if not c is Dictionary or not c.has_all(["id","owner","local","level","name","up","sold","extra","fixed"]): return false
		if not integer_between(c.id,i,i) or not integer_between(c.owner,-1,3) or not integer_between(c.level,1,5) or not integer_between(c.local,0,3): return false
		if not integer_between(c.up,-1,state.cycle) or not c.name is String or not valid_inventory(c.sold,library): return false
		if state.version==3:
			var node=snapshot.nodes[i]
			if c.level<node.level or node.name!=c.name or order[int(c.local)]!=node.race: return false
			if not c.fixed is Array or c.fixed.size()>c.level: return false
			for code in c.sold:
				if code[0]!=node.race or library[code].tier!=5 or c.sold[code]!=state.cycle: return false
		lists.append([c.extra,"extra"])
		lists.append([c.fixed,"fixed"])
	for i in 4:
		var p=state.parties[i]
		if not p is Dictionary or not p.has_all(["king","ally","counter","ap","gold","army","hand","out","invited"]): return false
		if not integer_between(p.king,0,n-1) or not integer_between(p.ally,-1,3) or p.ally==i or not integer_between(p.gold,0): return false
		if not integer_between(p.counter,-1,n-1) or not integer_between(p.ap,0,2) or not integer_between(p.get("king_slot",-1),-1,47): return false
		if not p.out is bool or not p.invited is bool or not valid_inventory(p.hand,library): return false
		if not integer_between(p.get("losses",0),0,5) or not integer_between(p.get("repeat_count",0),0,4): return false
		var taken=p.get("taken",{})
		if not taken is Dictionary: return false
		for key in taken:
			if not key.is_valid_int() or not integer_between(key.to_int(),0,n-1) or not integer_between(taken[key],1,state.cycle): return false
		if p.has("ledger"):
			if not p.ledger is Dictionary or not valid_inventory(p.ledger.get("bought"),library): return false
			for item in ledger():
				if item!="bought" and not integer_between(p.ledger.get(item),0): return false
		lists.append([p.army,"army"])
	for i in 4:
		var p=state.parties[i]
		if p.ally>=0 and state.parties[int(p.ally)].ally!=i: return false
		if state.version==3:
			if not integer_between(p.get("tax_base"),0,int(snapshot.economy.base)) or not integer_between(p.get("tax_lands"),0,n*int(snapshot.economy.per_city)): return false
			var owned=0
			for c in state.cities:
				if c.owner==i: owned+=1
			if p.out and (owned or p.counter>=0 or p.ally>=0): return false
			if not p.out and p.counter<0 and state.cities[int(p.king)].owner!=i: return false
			if p.counter>=0 and (owned or p.counter!=p.king): return false
			if not p.out and state.ended>=0 and state.ended!=4 and (state.ended!=i or owned!=n or p.counter>=0): return false
	if state.version==3:
		if state.ended==4 and not state.parties[int(state.player)].out: return false
		if state.ended<0 and state.parties[int(state.turn)].out: return false
		if not state.get("report",{}).is_empty() and state.report.id>=state.next_battle: return false
		if not valid_history(state,n): return false
	if state.get("pending",-1)>=0:
		var p=state.parties[int(state.turn)]
		var k=int(state.pending)
		var city=state.cities[k]
		if not p.army is Array or (p.army.is_empty() and cards(p)==0): return false
		if city.owner==state.turn or (city.owner>=0 and p.ally==city.owner) or p.ap<2 or p.out or state.ended>=0: return false
		if (p.counter>=0 and k!=p.counter) or (p.counter<0 and k not in graph.neighbors(int(p.king))): return false
	for entry in lists:
		var army=entry[0]
		if not army is Array: return false
		for g in army:
			if not g is Dictionary or not g.has_all(["id","code","kind","xp","hp","slot"]): return false
			if not library.has(g.code) or not integer_between(g.id,1,state.serial) or seen.has(g.id) or g.kind!=entry[1]: return false
			if not integer_between(g.slot,-1,53) or not integer_between(g.xp,0,5): return false
			seen[g.id]=true
			var u=library[g.code]
			if u.tier<=0 or not g.hp is Array or g.hp.is_empty() or g.hp.size()>u.count: return false
			for hp in g.hp:
				if not integer_between(hp,1,u.hp): return false
	return true

func valid_history(state,n:int):
	var history=state.get("history",[])
	if not history is Array or history.size()>state.cycle: return false
	var previous=0
	for row in history:
		if not row is Dictionary or not integer_between(row.get("cycle"),previous+1,state.cycle): return false
		previous=row.cycle
		for key in ["lands","five","net","threat"]:
			if not row.get(key) is Array or row[key].size()!=4: return false
			for v in row[key]:
				if not integer_between(v,-n if key=="net" else 0,99999999 if key=="threat" else n): return false
	var first=state.get("first_v",[])
	return first is Array and (first.is_empty() or (first.size()==3 and integer_between(first[0],1,state.cycle) and integer_between(first[1],0,n-1) and integer_between(first[2],0,3)))

func read_candidate(path:String)->Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser=JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK: return {}
	var state=parser.data
	if not state is Dictionary or not integer_between(state.get("version"),1,3): return {}
	var profile=state.get("profile","original")
	if not profile is String: return {}
	var candidate=preload("catalog.gd").new("original")
	if not candidate.select(profile): return {}
	var layout=state.get("seats","HOUE")
	if not Validator.valid_seats(layout): return {}
	var snapshot={}
	if state.version==3:
		if not state.has_all(Validator.FIELDS) or not state.has_all(["profile","seed","next_battle","pending","report"]): return {}
		for field in Validator.FIELDS: snapshot[field]=state[field]
		if not Validator.validate_map(snapshot,candidate).is_empty(): return {}
	else:
		snapshot=Legacy.make(candidate.world,layout)
	if not validate_state(state,candidate.units,snapshot): return {}
	return {state=state,snapshot=snapshot,profile=profile}

func restore():
	for path in ["user://"+save_name+".json","user://"+save_name+".bak"]:
		var valid=read_candidate(path)
		if valid.is_empty(): continue
		var state=valid.state
		var profile=valid.profile
		var snapshot=valid.snapshot
		if not configure(profile): continue
		install_map(snapshot)
		first_seat=0
		loaded_backup=path.ends_with(".bak")
		trusted_save="" if loaded_backup else FileAccess.get_sha256(path)
		last_save_error=""
		round_history=state.get("history",[]) if state.version==3 else []
		first_tier_v=state.get("first_v",[]) if state.version==3 else []
		campaign_seed=int(state.get("seed",0))
		pending_city=int(state.get("pending",-1))
		last_report=state.get("report",{})
		next_battle_id=int(state.get("next_battle",1))
		player=int(state.player)
		cycle=int(state.cycle)
		turn=int(state.turn)
		cities=state.cities
		parties=state.parties
		b.serial=int(state.serial)
		ended=int(state.ended)
		logbook=state.logbook
		for c in cities:
			for key in ["id","owner","local","level","up"]: c[key]=int(c[key])
		for p in parties:
			if not p.has("ledger"): p.ledger=ledger()
			for key in ["king","ap","ally","counter","gold"]: p[key]=int(p[key])
		attack={}
		if loaded_backup: note("已从上一次完整存档恢复")
		return true
	last_save_error="主档和备份均不可用，恢复失败"
	return false







