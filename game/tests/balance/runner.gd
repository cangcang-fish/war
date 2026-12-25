extends SceneTree
# Isolated numerical batch: same fixed-step solver, campaign and settlement as the game.
const Board=preload("../../core/board.gd")
const Campaign=preload("../../core/campaign.gd")
const Legion=preload("../../core/legion.gd")
const MAX_SECONDS=300
var board=Board.new()
var preset
var running_key=""

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()!=3:
		printerr("Expected profile input.jsonl output.jsonl")
		quit(2)
		return
	preset=args[0]
	if not board.db.select(preset):
		printerr("Failed to load profile ",preset)
		quit(2)
		return
	board.dt=1.0/board.db.rules.ticks
	var todo=FileAccess.open(args[1],FileAccess.READ)
	var out=FileAccess.open(args[2],FileAccess.WRITE)
	if todo==null or out==null:
		quit(3)
		return
	var done=0
	while not todo.eof_reached():
		var line=todo.get_line()
		if line.strip_edges()=="": continue
		var q=JSON.parse_string(line)
		running_key=q.key
		var result=campaign(q) if q.mode=="war" else pair(q)
		result["key"]=q.key
		out.store_line(JSON.stringify(result))
		out.flush()
		done+=1
	todo.close()
	out.close()
	print("Completed ",done," rows for ",preset)
	quit()

func pair(q):
	var played=[]
	for flip in 2:
		var roster=[[],[]]
		for side in 2:
			var team=side^flip
			for item in q.armies[side]:
				var code=item[0]
				var g=board.make_group(code,"king" if code.ends_with("K") else "army")
				var k=int(item[1])
				g.slot=k if team==0 else k+8-2*(k%8)
				assert(board.legal(g.slot,team))
				roster[team].append(g)
		board.setup(roster[0],roster[1],{})
		if not board.begin(): assert(false,"Missing first team")
		for i in int(MAX_SECONDS*board.db.rules.ticks):
			board.step()
			if board.winner>=0: break
		var rem=[0.0,0.0]
		var initial=[0.0,0.0]
		for s in board.soldiers:
			if s.u.tier==0: continue
			initial[s.team]+=s.u.price/s.u.count
			rem[s.team]+=s.u.price*s.hp/(s.u.hp*s.u.count)
		if q.mode=="promotion": assert(initial[flip]<initial[1-flip])
		else: assert(absf(initial[0]-initial[1])<0.01)
		var details=[board.winner,board.tick,board.counts[0],board.counts[1],
			roundi(10000*rem[0]/initial[0]),roundi(10000*rem[1]/initial[1])]
		played.append(details)
	return {"b":played}

func campaign(q):
	var w=Campaign.new()
	if not w.configure(preset): assert(false,"Invalid profile")
	w.start(-1,int(q.seed),q.seats)
	var fights=0
	var turns=0
	var trace=[]
	var deaths=[]
	var first_five=-1
	var income=[]
	var repair=[]
	var purchases={}
	var used={}
	var alliances=0
	var brawls=0
	var duration=0
	var ticks=[]
	var ties=0
	var reason="round_limit"
	var last_turn=0
	var previous_state=""
	var since_shift=0
	var longest=0
	var eliminated=[false,false,false,false]
	while w.ended<0 and w.cycle<=int(q.limit):
		var p=w.parties[w.turn]
		var side=w.turn
		var before=w.cycle
		var invite=w.invitation()
		if invite>=0 and w.pact(invite): alliances+=1
		var was_allied=p.ally>=0
		var started=w.ai_action()
		if was_allied and p.ally<0: brawls+=1
		if first_five==-1:
			for c in w.cities:
				if c.level>=5: first_five=w.cycle
		if started:
			fights+=1
			var city=w.attack.city
			var enemy=w.attack.defender
			var power=[0.,0.]
			var forces=[0,0]
			var defender_king=false
			var spent_cards=0
			if enemy>=0:
				for n in w.attack.defender_hand.values(): spent_cards+=int(n)
				spent_cards-=w.cards(w.parties[enemy])
				assert(spent_cards>=0)
			for g in w.b.groups:
				if g.team==1 and g.kind=="king": defender_king=true
				if g.kind=="king": continue
				used[g.code]=used.get(g.code,0)+1
				power[g.team]+=Legion.strength(g,w.db)
				forces[g.team]+=1
			if not w.resolve_ai():
				reason="battle_timeout"
				break
			ticks.append(w.b.tick)
			duration+=w.b.tick
			if w.b.winner==2: ties+=1
			trace.append([before,side,enemy,city,w.b.winner,w.b.tick,w.b.counts[0],w.b.counts[1],
				roundi(power[0]),roundi(power[1]),forces[0],forces[1],int(defender_king),spent_cards])
		turns+=1
		w.next()
		for i in 4:
			if w.parties[i].out and not eliminated[i]:
				deaths.append([before,i])
				eliminated[i]=true
		if w.cycle!=before or w.ended>=0:
			var state=""
			for i in 4: state+=str(w.lands(i).size())+" "
			if state==previous_state: since_shift+=1
			else: since_shift=0
			previous_state=state
			longest=maxi(longest,since_shift)
			last_turn=before
		if w.ended>=0:
			reason="unified"
			assert(w.lands(w.ended).size()==20 and w.living()==1)
			break
	var final=[]
	var check={}
	var economy=[]
	for c in w.cities:
		final.append(c.owner)
		check_ids(c.extra+c.fixed,check)
	for p in w.parties:
		check_ids(p.army,check)
		var budget=p.ledger
		assert(p.gold==w.cfg.gold+budget.income-budget.supply-budget.recruit-budget.upgrade)
		assert(p.gold>=0)
		income.append(budget.income)
		repair.append(budget.supply)
		for key in budget.bought: purchases[key]=purchases.get(key,0)+budget.bought[key]
		economy.append([p.gold,budget.recruit,budget.upgrade,budget.stationed,budget.defenses,budget.holds])
		for n in p.hand.values(): assert(n>=0)
	ticks.sort()
	return {"result":reason,"round":last_turn,"winner":w.ended,"turns":turns,"fights":fights,"map":final,
		"five":first_five,"ally":alliances,"betray":brawls,"stale":longest,"draws":ties,"dead":deaths,
		"battle_ticks":duration,"median_ticks":ticks[int(ticks.size()/2)] if ticks.size() else 0,
		"economy":economy,"income":income,"supply":repair,"purchases":purchases,"used":used,"trace":trace}

func check_ids(army,seen):
	for g in army:
		assert(not seen.has(g.id) and not g.hp.is_empty())
		seen[g.id]=true
