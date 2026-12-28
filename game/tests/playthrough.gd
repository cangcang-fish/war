extends SceneTree
# Numeric player-path test. Uses the public AI planner, then places cards through
# the same board.drop() as a player. Never sets a winner, HP, money or ownership.
const Campaign=preload("../core/campaign.gd")
var w=Campaign.new()
var player=0
var checks=0
var results={}
var defenses=0
var attacks=0
var cards_used=0
var total_ticks=0
var path=""

func fingerprint():
	var roster=[]
	for g in w.b.groups:
		roster.append([int(g.id),g.code,g.kind,int(g.team),int(g.slot),int(g.xp),int(g.hp.size()),int(w.Legion.health(g))])
	var budgets=[]
	for p in w.parties:
		budgets.append([int(p.gold),int(p.king),int(p.ap),int(w.cards(p)),int(p.ledger.income)])
	return JSON.stringify([int(w.attack.id),int(w.attack.city),roster,budgets])

func resume_pending():
	var expected=fingerprint()
	var id=w.attack.city
	if not w.restore() or w.loaded_backup or w.pending_city!=id: return false
	if not w.invade(w.pending_city) or fingerprint()!=expected: return false
	checks+=1
	return true

func deploy():
	var p=w.parties[player]
	var b=w.b
	var keep=0 if w.attack.reverse else mini(w.reserve_count(player),maxi(0,w.cards(p)-int(p.army.is_empty())))
	var free=[]
	for k in b.order(0):
		if not b.slots.has(k) and k<48: free.append(k)
	for code in p.hand.keys():
		while p.hand[code]>0 and w.cards(p)>keep and not free.is_empty():
			var best=-1
			var delta=9
			var column=1 if w.db.units[code].range>=2 else 3
			for k in free:
				var gap=absi(k%8-column)
				if gap<delta:
					delta=gap
					best=k
			if best<0 or not b.drop(code,best,-1): return false
			free.erase(best)
			cards_used+=1
	return true

func play(limit):
	while w.cycle<=limit and w.ended<0:
		var invite=w.invitation()
		if invite>=0: w.pact(invite)
		var points_before=w.parties[w.turn].ap
		if w.ai_action():
			var ours=w.turn==player or w.attack.reverse
			if ours:
				if w.attack.reverse: defenses+=1
				else: attacks+=1
				if (w.attack.reverse and defenses==1) or (not w.attack.reverse and attacks==1):
					if not resume_pending(): return "reload_pending"
				if not deploy(): return "deployment"
			if not w.resolve_ai(): return "battle_timeout"
			if ours:
				total_ticks+=w.b.tick
				if w.last_report.id!=w.next_battle_id-1: return "report"
				for row in w.last_report.groups:
					if row.has("final") and row.code!=row.final: results.promotions+=1
				for i in 2:
					var gold=w.parties[player].gold
					var battle=w.last_report.id
					if not w.restore() or w.loaded_backup or w.pending_city>=0: return "reload_post"
					if gold!=w.parties[player].gold or battle!=w.last_report.id: return "duplicate_settlement"
					checks+=1
			results.fights+=1
		for p in w.parties:
			if p.gold!=w.cfg.gold+p.ledger.income-p.ledger.supply-p.ledger.recruit-p.ledger.upgrade-p.ledger.get("site",0)-p.ledger.get("magic",0) or p.gold<0:
				return "ledger"
		if w.last_save_error!="": return "write"
		if w.can_continue() and w.parties[w.turn].ap<points_before: continue
		w.next()
		if results.turns%20==0:
			var prior=[w.cycle,w.turn,int(w.parties[player].gold)]
			if not w.restore() or w.loaded_backup or prior!=[w.cycle,w.turn,int(w.parties[player].gold)]: return "reload_map"
			checks+=1
		results.turns+=1
	if w.ended<0: return "round_limit"
	if w.ended==player and w.living()==1: return "unified"
	if w.parties[player].out: return "eliminated"
	return "invalid_outcome"

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()<3 or not w.configure(args[0]):
		printerr("Expected profile, player index, seed, [round cap] and [output path]")
		quit(2)
		return
	player=int(args[1])
	var seed_value=int(args[2])
	var limit=int(args[3]) if args.size()>=4 else 150
	if player<0 or player>=4 or seed_value<1 or seed_value>1073741823 or limit<1:
		quit(2)
		return
	w.save_name="pilot_%s_%d_%d"%[args[0],player,seed_value]
	path=args[4] if args.size()>=5 else "res://.logs/"+w.save_name+".json"
	w.autosave=true
	var map_seed=int(args[5]) if args.size()>=6 else seed_value
	if not w.start_continent("HOUE"[player],map_seed,seed_value) or not w.save():
		printerr("Start failed ",w.last_map_error," ",w.last_save_error)
		quit(2)
		return
	player=w.player
	results={profile=w.db.profile,player=player,seed=seed_value,map_seed=map_seed,seats=w.seats,variant=w.map_snapshot.variant,turns=0,fights=0,promotions=0}
	var reason=play(limit)
	if not reason is String: reason="script_error"
	var p=w.parties[player]
	results.merge({status=reason,round=w.cycle,attacks=attacks,defenses=defenses,lands=w.lands(player).size(),
		reloads=checks,played_seconds=total_ticks/20.,cards_used=cards_used,income=p.ledger.income,
		purchases=p.ledger.recruit,upgrades=p.ledger.upgrade,supply=p.ledger.supply,site_fees=p.ledger.get("site",0),spells=p.ledger.get("magic",0),balance=p.gold})
	print("Player simulation ",JSON.stringify(results))
	var f=FileAccess.open(path,FileAccess.WRITE)
	if f:
		f.store_line(JSON.stringify(results))
		f.close()
	quit(0 if f and reason in ["unified","eliminated","round_limit"] else 1)
