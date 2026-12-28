extends "world.gd"

func start_sandbox(code:String,players:int,map_seed:int,ai_seed:int):
	if not SandboxAI.valid_rules(sandbox_rules):
		last_map_error="沙盒性格配置无效，保留了原存档"
		return false
	if not start_regions(code,players,map_seed,ai_seed,true): return false
	SandboxAI.deal(parties,player,campaign_seed)
	return true

func personality(side):
	var id=parties[side].get("sandbox_role","")
	return sandbox_rules.roles[id] if id!="" else {}

func can_invite(side):
	if side<0 or side>=parties.size() or side==turn or living()<3: return false
	var p=parties[turn]
	var other=parties[side]
	return not p.out and not p.invited and p.counter<0 and p.ally<0 and not other.out and other.counter<0 and other.ally<0

func pact(side):
	var p=parties[turn]
	if side<0 or side>=parties.size(): return false
	if p.ally==side and side>=0:
		p.ally=-1
		parties[side].ally=-1
		_recall_visitors()
		p.invited=true
		note(cfg.races[turn]+" 解除与 "+cfg.races[side]+" 的盟约")
		return true
	if not can_invite(side): return false
	p.invited=true
	var accept=side==player
	if parties[side].has("sandbox_role"):
		accept=SandboxAI.willing(self,side,turn,false)
	else:
		for i in parties.size():
			if i not in [turn,side] and lands(i).size()>=lands(side).size() and not parties[i].out: accept=true
	if accept:
		p.ally=side
		parties[side].ally=turn
		for i in [turn,side]:
			if parties[i].has("sandbox_role"): parties[i].pact_round=cycle
	note(cfg.races[side]+(" 接受了 " if accept else " 拒绝了 ")+cfg.races[turn]+" 的盟约")
	return accept

func power(army):
	var n=0.0
	for g in army: n+=Legion.strength(g,db)
	return n

func routes():
	if duel: return roads.weighted_paths(parties[turn].king,turn,cities,roads.supply_prices(turn,cities))
	return roads.travel_paths(parties[turn].king,turn,cities,parties[turn].ally)

func expedition_power(reverse=false):
	var p=parties[turn]
	var strength=power(p.army)
	for code in card_slice(turn,ai_attack_cards(reverse),protected_cards(turn)):
		strength+=db.units[code].price
	return strength

func reverse_siege(k):
	return player>=0 and cities[k].owner==player

func target(betray=false,available=-1):
	var p=parties[turn]
	var role=personality(turn)
	var full_strength=expedition_power()
	var narrow_strength=expedition_power(true) if player>=0 else full_strength
	var strongest=0
	var weakest=cities.size()+1
	var holdings=[]
	for i in parties.size():
		var count=lands(i).size()
		holdings.append(count)
		if i!=turn and (betray or i!=p.ally or map_snapshot.map_version==0):
			strongest=maxi(strongest,count)
			if count>0: weakest=mini(weakest,count)
	var best={score=-INF,path=[],id=-1,guard=-1,threat=-1.0,guard_path=[]}
	var paths=roads.travel_paths(p.king,turn,cities) if betray and not role.is_empty() else routes()
	# Vary only exact ties in the selected profile. Do not reseed from wall time.
	var rng=decision_rng(14) if map_snapshot.map_version==0 and campaign_seed and cfg.ai.get("target_ties",0)>0 else null
	var tied=0
	var prices=roads.supply_prices(turn,cities) if duel else []
	var best_cost=INF
	for k in paths:
		var path=paths[k]
		var threat=0.0
		var targets=neighbors(k)
		# A neutral host can be besieged in place. Do not route back to it
		# through a neighbour, or march through a target to attack it.
		if k==p.king and cities[k].owner==-1: targets=targets+[k]
		for n in targets:
			if n in path or (n==p.king and k!=p.king): continue
			var c=cities[n]
			if c.owner==turn or (not betray and c.owner>=0 and c.owner==p.ally): continue
			var enemy=power(defense(c))
			var strength=narrow_strength if reverse_siege(n) else full_strength
			if c.owner>=0 or map_snapshot.map_version==0: threat+=enemy
			if enemy>strength or strength<=0: continue
			var margin=int((strength-enemy)/cfg.ai.get("power_divisor",100))
			var score
			if role.is_empty():
				score=cfg.ai.get("level_weight",2)*c.level+margin-path.size()*cfg.ai.get("march_cost",3)
				if c.owner>=0 and holdings[c.owner]==strongest: score+=cfg.ai.get("leader_bonus",6)
			else:
				var owner_size=holdings[c.owner] if c.owner>=0 else 0
				score=SandboxAI.score(self,role,c,owner_size,strongest,weakest,margin,path.size())
			# Optional research setting. The v0.2 four-term score is the default.
			if cfg.ai.get("lair_priority",0)>0:
				if n==lair_gate: score+=5
				elif lair_gate<0 and has_lair() and n in Sites.cores(map_snapshot): score+=2
			var window=cfg.ai.get("retake_window",0) if map_snapshot.map_version==0 else 0
			if window>0:
				if cycle-p.get("taken",{}).get(str(n),-100)<=window: score-=cfg.ai.retake_cost
				# Break repeated exchanges by confronting an exposed opposing
				# commander only when the visible force check already passed.
				if p.get("repeat_count",0)>0 and c.owner>=0 and parties[c.owner].king==n and cfg.ai.intercept>0:
					score+=cfg.ai.intercept+int(power(parties[c.owner].army)/cfg.ai.get("power_divisor",100))
			# Prefer a siege that can be completed with this turn's remaining AP.
			# If none is reachable, keep the best longer route for marching.
			var fare=route_cost(path,prices)+attack_price(c.owner,false,duel)
			if duel and available>=0 and path.is_empty() and fare>available:
				if c.owner>=0 or n==p.king or prices[n]>available: continue
			if duel and available>=0 and not path.is_empty() and prices[path[0]]>available: continue
			if available>=2 and best.id>=0:
				var feasible=fare<=available
				var earlier=best_cost<=available
				if earlier and not feasible: continue
				if feasible and not earlier: best.score=-INF
			var pick=score>best.score or (score==best.score and path.size()<best.path.size())
			if pick: tied=1
			elif score==best.score and path.size()==best.path.size():
				tied+=1
				pick=rng.randi_range(1,tied)==1 if rng else n<best.id
			if pick:
				best.score=score
				best.id=n
				best_cost=fare
				best.path=path
		if cities[k].owner!=turn: continue
		if threat>best.threat or (threat==best.threat and (path.size()<best.guard_path.size() or (path.size()==best.guard_path.size() and k<best.guard))):
			best.threat=threat
			best.guard=k
			best.guard_path=path
	return best

func invitation():
	if parties[turn].get("ai_prepared",false): return -1
	if parties[turn].counter>=0 or living()<3 or parties[turn].ally>=0 or parties[turn].invited: return -1
	if parties[turn].has("sandbox_role"): return SandboxAI.invitation(self)
	var tied=[]
	var low=cities.size()+1
	for i in parties.size():
		if i==turn or parties[i].out or parties[i].counter>=0 or parties[i].ally>=0: continue
		var n=lands(i).size()
		if n<low:
			low=n
			tied.clear()
		if n==low: tied.append(i)
	if tied.is_empty(): return -1
	# Only choose among equal-sized realms. This preference is independent
	# of recruitment and never contributes to an attack score.
	if tied.size()>1 and map_snapshot.map_version>0 and cycle==1 and cfg.ai.get("near_ally",0)>0:
		var nearest=cities.size()+1
		var adjacent=[]
		for i in tied:
			var d=roads.distance(cfg.start[turn],cfg.start[i])
			if d<nearest:
				adjacent.clear()
				nearest=d
			if d==nearest: adjacent.append(i)
		tied=adjacent
	if campaign_seed and cfg.ai.get("invite_ties",0)>0:
		return tied[decision_rng(11).randi_range(0,tied.size()-1)]
	return tied[0]

func find_recruit(owned,ranged,budget,rng):
	var best=0
	var tied=0
	var at=-1
	var code=""
	for k in owned:
		if not can_recruit(k): continue
		var c=cities[k]
		for id in shop_codes(k):
			var u=db.units[id]
			if u.price>budget or c.sold.has(u.id): continue
			var score=u.tier*10+int((u.range>=2)==ranged)
			if score<best: continue
			if score>best: tied=0
			tied+=1
			if score>best or (campaign_seed!=0 and rng.randi_range(1,tied)==1):
				best=score
				at=k
				code=u.id
	# Compare only affordable offers, including the one-off occupation fee.
	# Prefer the limited card on an exact role match, never a lower tier.
	for k in owned:
		if not can_recruit(k): continue
		var offer=site_at(k)
		if offer.is_empty() or offer.sold: continue
		var fee=0 if offer.claimed else site_cost
		for id in offer.units:
			var unit=db.units[id]
			if unit.price+fee>budget: continue
			var matched=(unit.range>=2)==ranged
			var score=unit.tier*10+int(matched)
			var cheaper=code==id and offer.claimed and not site_at(at).claimed
			if score>best or (score==best and (cheaper or (matched and not code.begins_with("N")))):
				best=score
				at=k
				code=id
	return [at,code]

func purchase_selection(selection):
	var k=selection[0]
	var code=selection[1]
	if k<0: return false
	if code.begins_with("N"):
		var offer=site_at(k)
		if offer.is_empty() or offer.sold or code not in offer.units: return false
		if not offer.claimed:
			if parties[turn].gold<db.units[code].price+site_cost or not claim_site(k): return false
	return buy(k,code)

# Spend only remaining gold. A stationed army is bought from an owned shop at
# normal price, is permanently committed, and cannot also be used for offense.
func fortify(owned,departing=false):
	var cap=int(cfg.ai.get("front_garrison",0))
	if cap<=0: return
	var p=parties[turn]
	var budget=p.gold-cfg.ai.defense_floor
	if budget<100: return
	var rng=decision_rng(12)
	var vulnerable=[]
	for k in owned:
		var city=cities[k]
		if city.extra.size()>=cap: continue
		if k==p.king and (not departing or not cfg.ai.get("cover_exit",0)): continue
		var danger=0.0
		for j in neighbors(k):
			var enemy=cities[j].owner
			if enemy<0 or enemy==turn or enemy==p.ally or parties[enemy].king!=j: continue
			# An adjacent king and their visible army are public. Hidden cards are never read.
			danger+=power(parties[enemy].army)
		var staying=city.fixed+city.extra
		var deficit=danger*guard_ratio()-power(staying)
		if deficit>0: vulnerable.append([deficit,k])
	vulnerable.sort_custom(func(a,b): return a[0]>b[0] or (a[0]==b[0] and a[1]<b[1]))
	for item in vulnerable:
		var city=cities[item[1]]
		while item[0]>0 and budget>=100 and city.extra.size()<cap:
			var selection=find_recruit(owned,city.extra.size()%2==0,budget,rng)
			var before=p.gold
			if not purchase_selection(selection): return
			if not station(city.id,selection[1]): return
			var cost=db.units[selection[1]].price
			budget-=before-p.gold
			item[0]-=cost

func guard_ratio():
	return cfg.ai.get("fortify_ratio",.8)*(int(personality(turn).get("guard_pct",100))/100.0)

# A departing king may leave real accompanying troops behind using exactly the
# same transfer command as the player. Do not count the same group both ways.
# This changes the troops available to fight, never the target's four weights.
func leave_guard(choice):
	var limit=int(cfg.ai.get("detach_limit",0))
	if limit<=0 or choice.id<0 or not choice.path.is_empty(): return 0
	var p=parties[turn]
	var home=cities[p.king]
	if home.owner!=turn: return 0
	var risk=0.0
	var threshold=int(cfg.ai.get("detach_repeats",0))
	if p.get("repeat_count",0)<threshold: return 0
	var radius=int(cfg.ai.get("detach_radius",1))
	for foe in parties.size():
		var other=parties[foe]
		if foe==turn or foe==p.ally or other.out or other.counter>=0 or other.king==choice.id: continue
		var steps=roads.distance(p.king,other.king)
		if steps<1 or steps>radius or cities[other.king].owner!=foe: continue
		# A distant king is only a planning risk. Never inspect hidden hands,
		# change the score, or move a detachment beyond its current city.
		if radius>1: risk=maxf(risk,power(other.army))
		else: risk+=power(other.army)
	if risk<=0: return 0
	var gap=risk*guard_ratio()-power(home.fixed)-power(home.extra)
	var spare=expedition_power(reverse_siege(choice.id))-power(defense(cities[choice.id]))
	var left=0
	while gap>0 and spare>0 and p.army.size()>1 and left<limit:
		var unit=null
		var strength=0.0
		for g in p.army:
			var value=Legion.strength(g,db)
			if value<=spare and value>strength:
				strength=value
				unit=g
		if unit==null or not transfer(home.id,unit): break
		left+=1
		spare-=strength
		gap-=strength
	return left

func prepare():
	var p=parties[turn]
	for g in p.army: Legion.supply([g],p,db)
	var owned=lands(turn)
	if has_lair() and not dragon_owned(turn) and p.gold>=db.units[DRAGON].price:
		if lair_gate<0 and p.king in Sites.cores(map_snapshot) and cycle>=dragon_ready and claim_lair():
			buy(lair_gate,DRAGON)
			return false
		if lair_owner()==turn and cycle>=dragon_ready: buy(lair_gate,DRAGON)
	var rng=decision_rng(10)
	var minimum=int(cfg.ai.attack_groups)+reserve_count(turn)+int(cfg.ai.get("siege_retries",2))*int(p.get("losses",0))
	minimum+=int(personality(turn).get("groups",0))
	minimum+=int(cfg.ai.get("escalation",0))*int(p.get("repeat_count",0))
	minimum=mini(23,minimum)
	var goal=minimum if target().id>=0 else maxi(minimum,p.army.size()+cards(p)+2)
	if cfg.ai.get("retake_window",0)>0: goal=mini(23+reserve_count(turn),goal)
	# A large marching army cannot answer a distant siege. In the final
	# duel, buy a genuine defensive reserve if treasury and stocks allow.
	# Optional multi-front reserve. After supply, use normal shop inventory
	# and keep the existing reserve cap. No scouting or extra income.
	var trigger=int(cfg.ai.get("reserve_gold",0)) if living()==2 else 0
	if living()>2 and map_snapshot.map_version==2:
		trigger=int(cfg.ai.get("multifront_gold",0))
	if trigger>0 and p.gold>=trigger:
		goal=maxi(goal,p.army.size()+reserve_count(turn))
	while p.army.size()+cards(p)<goal:
		var selection=find_recruit(owned,(p.army.size()+cards(p))%2==1,p.gold,rng)
		if not purchase_selection(selection): break
	if p.ally>=0:
		var styled=p.has("sandbox_role")
		var consider=SandboxAI.may_break(self,owned.size()) if styled else owned.size()*2>=cities.size()
		if consider:
			var trial=target(true,p.ap if styled else -1)
			if trial.id>=0 and cities[trial.id].owner==p.ally and (not styled or trial.path.size()+2<=p.ap):
				pact(p.ally)
	if (living()==2 or cfg.ai.get("prepare_siege",0)>0) and p.get("losses",0)>0 and p.army.size()+cards(p)<minimum:
		# A king who borrowed a road cannot recruit there. Regroup at the
		# closest reachable home instead of repeatedly waiting on foreign land.
		if not can_recruit(p.king):
			var paths=routes()
			for destination in paths:
				if can_recruit(destination):
					for step in paths[destination]:
						if not march_and_shop(step) or duel: break
					break
		return false
	var choice=target(false,p.ap)
	if leave_guard(choice)>0: choice=target(false,p.ap)
	if choice.id>=0:
		if cfg.ai.get("defense_first",0): fortify(owned,true)
		# A newly captured airport must actually reach IV before offering planes.
		if specialty(p.king)=="空港" and cities[p.king].level<4 and can_manage(p.king):
			upgrade(p.king)
		else: upgrade(choice.guard)
		if not cfg.ai.get("defense_first",0): fortify(owned,true)
	return execute_order(choice)

# No hidden information or random draws. Reserve the cost of a basic unit,
# then fill empty slots only while physically alongside a public stall.
func restock_spells():
	var p=parties[turn]
	var zone=shop_zone(p.king)
	if zone<0 or not can_buy_spell(zone) or (p.army.is_empty() and cards(p)==0): return
	var codes=SpellBook.CARDS.keys()
	while p.spells.size()<4:
		var choice=""
		for i in codes.size():
			var code=codes[(cycle+turn*3+p.spells.size()*3+i)%codes.size()]
			if p.gold>=100+SpellBook.CARDS[code].price:
				choice=code
				break
		if choice=="" or not buy_spell(zone,choice): break

func march_and_shop(id):
	if not march(id): return false
	restock_spells()
	return true

func execute_order(choice):
	var p=parties[turn]
	if choice.id>=0 and choice.path.is_empty():
		if action_at(choice.id).legal: return invade(choice.id)
		# One remaining point can put the king in a neutral town for tomorrow.
		if choice.id!=p.king and cities[choice.id].owner==-1: march_and_shop(choice.id)
		return false
	for k in (choice.path if choice.id>=0 else choice.guard_path):
		if not march_and_shop(k) or duel: break
	return false

func can_continue():
	return ended<0 and attack.is_empty() and not parties[turn].out and parties[turn].ap>0

func defense_estimate(point:int,paths:Dictionary)->float:
	var p=parties[turn]
	var troops=defense(cities[point])
	var present=p.king==point
	if not present and paths.has(point) and route_cost(paths[point])<=p.ap:
		troops=troops+p.army
		present=true
	var slots=troops.size()+int(present)
	var value=power(troops)
	for code in card_slice(turn,relief_count(turn,point,slots)):
		value+=db.units[code].price
	return value

func reinforce_home():
	var p=parties[turn]
	if not can_recruit(p.king): return
	var rng=decision_rng(10)
	# Pay for genuine stock before optional spending. No attempt to buy remotely.
	var desired=reserve_count(turn)
	while cards(p)<desired:
		var selection=find_recruit([p.king],cards(p)%2==1,p.gold,rng)
		if not purchase_selection(selection): break

func defend_home(point:int,prepared:bool):
	var p=parties[turn]
	var foe=parties[1-turn]
	var paths=routes()
	var last=lands(turn).size()==1
	var enemy=power(foe.army)
	if not prepared:
		reinforce_home()
		for g in p.army: Legion.supply([g],p,db)
		restock_spells()
	var strength=defense_estimate(point,paths)
	var home_path=paths.get(point,[])
	if not last and enemy>0:
		if strength>=enemy*1.2:
			var target_id=foe.king
			if cities[target_id].owner==1-turn and expedition_power(reverse_siege(target_id))>=power(defense(cities[target_id])):
				var launch=-1
				var best=INF
				for k in neighbors(target_id):
					if not paths.has(k): continue
					var cost=route_cost(paths[k])+attack_price(1-turn,false,duel)
					if cost<=p.ap and cost<best:
						launch=k
						best=cost
				if launch>=0:
					return execute_order({id=target_id,path=paths[launch]})
		elif strength<enemy*0.70:
			# A different owned city is already a safe stopping point. Don't
			# shuttle between it and the capital as the budget changes.
			if p.king!=point and cities[p.king].owner==turn: return false
			for k in paths:
				if k!=point and cities[k].owner==turn:
					if not paths[k].is_empty(): march_and_shop(paths[k][0])
					return false
			return false
		elif strength<enemy*0.90 and not prepared and can_recruit(p.king):
			# Normal reserve may exceed two. Only shop once per turn; future
			# steps and resumed orders cannot enter this preparation phase.
			for g in cities[p.king].extra:
				if p.king==point: Legion.supply([g],p,db)
	# Last city, zero enemy army, comparable strength or no legal interception.
	if not home_path.is_empty(): march_and_shop(home_path[0])
	return false

func ai_action():
	blocked_order=-1
	if not can_continue(): return false
	var p=parties[turn]
	# Persist the opening phase before invade() checkpoints the order. Subsequent
	# decisions (including a resumed save) spend only the remaining points.
	var prepared=p.get("ai_prepared",false)
	p.ai_prepared=true
	var point=threatened_city(turn)
	if point>=0: return defend_home(point,prepared)
	if not prepared: restock_spells()
	if p.counter>=0:
		if p.ap<attack_price(cities[p.counter].owner,true,duel): return false
		# This is the only legal attack. Do not hold cards back for a future
		# city, or charge blindly against visibly superior defenders.
		var strength=expedition_power(reverse_siege(p.counter))
		if strength<=0 or strength<power(defense(cities[p.counter])): return false
		if p.ally>=0 and cities[p.counter].owner==p.ally: pact(p.ally)
		return invade(p.counter)
	if prepared or p.ap<2: return execute_order(target(false,p.ap))
	return prepare()

func resolve_ai(step_limit=12000):
	if attack.is_empty(): return false
	if b.winner<0 and not b.running and not b.begin():
		if not undefended(): return false
		b.winner=1
	for i in step_limit:
		if b.winner>=0: break
		b.step()
	# A lethal hit on the last permitted tick is a completed siege.
	return b.winner>=0 and finish()




