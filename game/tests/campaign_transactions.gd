extends SceneTree

# Exercise the real turn controller outside the scene tree. No rendered map,
# models, input or frame timers. Every interruption starts a fresh controller.
const Regions=preload("../core/map/regions.gd")
class Flow extends "../main.gd":
	func _init():
		# _ready is deliberately never called. Parent preallocated nodes so
		# one free() releases the controller and all of its unused views.
		for node in [field,ui,atlas,portraits]: add_child(node)
		for node in [field.models,field.ox_wave,field.road,field.camera]: field.add_child(node)
		ui.add_child(ui.panel)
	func map_ui(): mode="map"
	func battle_ui(): mode="battle"
	func menu_error(message):
		printerr("Resume failure ",message)
		mode="error"

var profile="guard_i"
var game
var errors=[]
var loads=0
var comparisons=0

func controller(slot):
	if is_instance_valid(game): game.free()
	game=Flow.new()
	game.w.save_name=slot
	game.w.autosave=true

func fresh(count,number,tag,opening=1):
	controller("ai_tx_%s_%d_%s_%d_%d"%[profile,count,tag,OS.get_process_id(),Time.get_ticks_usec()])
	var w=game.w
	if not w.configure(profile): return false
	var map=Regions.generate(w.db,20261225+number,"HOUE",count)
	return w.start(0,number,"HOUE",map,opening)

func resume_slot():
	controller(game.w.save_name)
	game.resume()
	loads+=1
	return game.mode!="error" and not game.w.loaded_backup and game.w.db.profile==profile

func check(ok,reason):
	if not ok:
		errors.append(reason)
		printerr("FAIL ",reason)
	return ok

func state(w,include_battle=false):
	# Compare complete campaign data using the same numeric representation
	# on both sides of a JSON round trip. A completed board is transient.
	var data={
		cycle=w.cycle,turn=w.turn,first=w.first_seat,player=w.player,outcome=w.ended,
		factions=w.parties,cities=w.cities,sites=w.sites,lair=[w.lair_gate,w.dragon_ready],
		history=w.round_history,first_v=w.first_tier_v,logbook=w.logbook,
		serial=w.b.serial,pending=w.pending_city,blocked=w.blocked_order,attack=w.attack,
		next_battle=w.next_battle_id,report=w.last_report
	}
	if include_battle:
		data.board=[w.b.tick,w.b.running,w.b.defensive,w.b.winner,w.b.counts,w.b.hand,w.b.groups]
	return JSON.parse_string(JSON.stringify(data,"",false,true))

func matches(expected,tag):
	var actual=state(game.w,expected.has("board"))
	for key in expected:
		if not check(actual[key]==expected[key],"%s changed %s"%[tag,key]): return false
	comparisons+=1
	return true

func settle_tick(team):
	# Only casualty timing is controlled. The real board determines victory,
	# reserve promotion, transfers, AP, the report and the on-disk commit.
	var b=game.b
	for s in b.alive:
		if s.group.kind!="king" and (team==2 or s.team==team): s.pending+=s.hp
	b.step()
	return b.winner>=0

func diplomacy(count,accept):
	assert(fresh(count,38,"answer"))
	var w=game.w
	# Give the other AI factions a second city. The player is the only
	# eligible kingdom tied for the smallest territory.
	for i in range(2,count): w.cities[i*12+1].owner=i
	assert(w.save() and w.invitation()==0)
	game.proceed()
	game.run_ai()
	assert(game.mode=="invite" and w.turn==1)
	var dir=DirAccess.open("user://")
	var temp=w.save_name+".json.tmp"
	var main="user://"+w.save_name+".json"
	var before=FileAccess.get_sha256(main)
	# Block only this run's temporary filename with an empty directory.
	if count==4: assert(dir.make_dir(temp)==OK)
	game.answer(accept)
	if count==4:
		assert(game.mode=="save_reply" and not w.last_save_error.is_empty())
		var pending=state(w)
		game.answer(true)
		game._process(.016)
		game.save_reply()
		assert(game.mode=="save_reply" and matches(pending,"retry while blocked"))
		assert(FileAccess.get_sha256(main)==before and dir.remove(temp)==OK)
		game.save_reply()
	assert(game.mode=="ai" and w.parties[1].invited)
	assert(w.parties[0].ally==(1 if accept else -1))
	var answered=state(w)
	game.answer(true)
	game.save_reply()
	assert(matches(answered,"duplicate answer") and FileAccess.get_sha256(main)!=before)
	assert(resume_slot())
	w=game.w
	assert(w.turn==1 and w.parties[1].ap==w.cfg.ap and w.parties[1].gold==530)
	if not check(w.parties[1].invited and w.invitation()==-1 and w.parties[0].ally==(1 if accept else -1),
		"answer lost after cold load, seats=%d accepted=%s invited=%s ally=%d invitation=%d"%[
			count,accept,w.parties[1].invited,w.parties[0].ally,w.invitation()]): return false
	assert(matches(answered,"diplomacy"))
	game.run_ai()
	assert(game.mode=="resolving" and w.attack.attacker==1 and w.attack.defender!=0)
	return true

func independent_siege(count):
	assert(fresh(count,41+count,"ai",0))
	var w=game.w
	game.proceed()
	game.selected=1
	game.invade()
	assert(game.mode=="battle" and game.b.begin() and settle_tick(1))
	game.finish()
	assert(game.mode=="map" and w.last_report.id==1 and w.cities[1].owner==0)
	# Make the AI pay for a repair as well as reinforcements.
	w.parties[1].army[0].hp[0]-=1
	game.confirm_turn()
	var opening=state(w)
	assert(resume_slot() and game.mode=="ai" and matches(opening,"AI opening"))
	game.run_ai()
	w=game.w
	assert(game.mode=="resolving" and w.attack.id==2 and w.attack.attacker==1)
	assert(w.attack.defender!=0 and w.parties[1].ledger.supply>0 and w.parties[1].ledger.recruit>0)
	var formation=state(w,true)
	game.b.step()
	assert(not w.save() and resume_slot() and game.mode=="resolving")
	assert(matches(formation,"AI pending replay"))
	w=game.w
	assert(settle_tick(count%3) and w.finish() and not w.finish())
	var committed=state(w)
	assert(w.parties[1].ap==w.cfg.ap-2 and w.can_continue() and w.parties[1].ledger.attacks==1)
	assert(committed.report==opening.report and w.next_battle_id==3 and w.turn==1)
	# Compare an interrupted second decision with an uninterrupted one.
	w.autosave=false
	game.proceed()
	game.run_ai()
	var expected=state(w,true)
	var expected_mode=game.mode
	assert(resume_slot() and game.mode=="ai" and matches(committed,"AI settlement"))
	game.run_ai()
	assert(game.mode==expected_mode and matches(expected,"AI second order"))
	return true

func empty_city(count):
	assert(fresh(count,71+count,"empty"))
	var w=game.w
	w.cities[13].owner=0
	w.cities[13].fixed=[]
	w.cities[13].neutral=[]
	w.parties[1].invited=true
	game.proceed()
	assert(w.ai_action() and w.attack.city==13 and w.undefended())
	# The pending commit already contains the invader's paid recruits.
	w.autosave=false
	game.concede()
	var continuous=state(w)
	assert(w.cities[13].owner==1 and w.parties[1].ledger.conquests==1)
	assert(w.last_report.defense and w.last_report.winner==1 and w.last_report.seconds==0)
	assert(resume_slot() and matches(continuous,"auto-concede on resume"))
	assert(game.mode=="ai" and game.w.turn==1 and game.w.parties[1].ap==game.w.cfg.ap-2)
	assert(resume_slot() and matches(continuous,"repeated empty city load"))
	return true

func player_counter(count):
	assert(fresh(count,91+count,"counter",0))
	var w=game.w
	var enemy=count-1
	# The player has a card but no stationed troops. The last seat moves
	# first in this encounter, immediately before the player's next turn.
	w.cities[1].owner=enemy
	w.cities[1].neutral=[]
	w.parties[enemy].king=1
	w.cities[0].fixed.clear()
	w.parties[0].army.clear()
	assert(w.buy(0,"H11"))
	var gold=w.parties[0].gold
	w.autosave=false
	for i in enemy: w.next()
	w.autosave=true
	w.parties[enemy].invited=true
	game.proceed()
	game.run_ai()
	assert(game.mode=="battle" and w.attack.reverse and w.attack.city==0)
	var defense=state(w,true)
	assert(resume_slot() and game.mode=="battle" and matches(defense,"card defense"))
	game.concede()
	w=game.w
	assert(game.mode=="ai" and w.turn==enemy and w.can_continue())
	# End the remaining orders explicitly to isolate the counter prompt.
	game.next_faction()
	assert(game.mode=="map" and w.turn==0 and w.cycle==2 and w.ended==-1)
	assert(w.last_report.defense and w.last_report.id==1 and w.parties[0].counter==0)
	assert(w.parties[0].gold==gold and w.parties[0].ap==w.cfg.ap and w.parties[0].hand.H11==1)
	var choice=state(w)
	game.end_turn()
	assert(game.mode=="surrender" and resume_slot() and matches(choice,"unconfirmed surrender"))
	if count==2:
		game.end_turn()
		game.confirm_turn()
		assert(game.w.last_report.id==1 and game.w.parties[0].ledger.attacks==0)
	else:
		game.invade()
		assert(game.mode=="battle" and not game.w.attack.reverse)
		var counter=state(game.w,true)
		assert(game.b.drop("H11",3,-1) and game.b.begin())
		game.b.step()
		assert(resume_slot() and matches(counter,"counter interrupted"))
		assert(game.b.drop("H11",3,-1) and game.b.begin())
		assert(settle_tick(2 if count==3 else 1))
		game.finish()
		assert(game.w.last_report.id==2 and not game.w.last_report.defense)
		assert(game.w.parties[0].ledger.attacks==1 and game.w.parties[0].hand.H11==0)
	w=game.w
	assert(w.ended==(-1 if count==4 else 4) and w.parties[0].counter==-1)
	assert(w.parties[0].gold==gold and w.cities[0].owner==(0 if count==4 else enemy))
	var settled=state(w)
	assert(resume_slot() and matches(settled,"player counter result"))
	assert(game.mode==("map" if count==4 else "end"))
	game.show_report()
	game.proceed()
	assert(matches(settled,"viewing final report"))
	return true

func prepare_counter(count):
	assert(fresh(count,111+count,"retaliation",0))
	var w=game.w
	# One bought card survives a lost capital. One garrison is a fair fight,
	# two make the AI decline. No neutral city is silently awarded on defeat.
	var enemy=w.parties[1]
	enemy.army.clear()
	enemy.counter=12
	enemy.gold-=100
	enemy.ledger.recruit=100
	enemy.ledger.bought.O11=1
	enemy.hand.O11=1
	w.cities[12].owner=0
	w.cities[12].fixed.clear()
	for i in (2 if count==3 else 1):
		assert(w.buy(0,"H11") and w.station(12,"H11"))
	game.proceed()
	game.confirm_turn()
	assert(w.turn==1 and enemy.gold==w.cfg.gold-100 and enemy.tax_base==0 and enemy.tax_lands==0)
	return true

func ai_counter(count):
	assert(prepare_counter(count))
	assert(resume_slot() and game.mode=="ai")
	game.run_ai()
	var w=game.w
	if count==3:
		assert(w.turn==2 and w.parties[1].out and w.last_report.is_empty())
		assert(w.parties[1].ledger.attacks==0 and w.parties[1].hand.O11==1)
	else:
		assert(game.mode=="battle" and w.attack.reverse and w.parties[1].hand.O11==0)
		assert(game.b.begin() and settle_tick(1) and w.finish())
		assert(w.turn==1 and w.parties[1].out and w.ended==-1)
		var defeated=state(w)
		assert(resume_slot() and game.mode=="ai" and matches(defeated,"eliminated AI before next"))
		game.run_ai()
		w=game.w
		assert(w.turn==2%count and w.parties[1].ledger.attacks==1 and w.last_report.winner==0)
	assert(w.parties[1].gold==w.cfg.gold-100 and w.parties[1].counter==-1 and w.ended==-1)
	var handoff=state(w)
	assert(resume_slot() and matches(handoff,"eliminated AI handoff"))
	return true

func prepare_order(kind):
	if kind=="counter": return prepare_counter(2)
	assert(fresh(2,52,kind))
	if kind=="empty":
		game.w.cities[13].owner=0
		game.w.cities[13].fixed=[]
		game.w.cities[13].neutral=[]
	assert(game.w.save())
	game.proceed()
	return true

func blocked_order(kind):
	# Compare an interrupted order to an identical, uninterrupted one. An AI
	# already paid for preparation; a counter must not be forfeited on I/O error.
	assert(prepare_order(kind))
	game.run_ai()
	var mode=game.mode
	var target=game.w.last_report.city if kind=="empty" else game.w.attack.city
	assert(mode=={"ordinary":"resolving","counter":"battle","empty":"ai"}[kind])
	var control=state(game.w,kind!="empty")
	assert(prepare_order(kind))
	var w=game.w
	var dir=DirAccess.open("user://")
	var main="user://"+w.save_name+".json"
	var temp=w.save_name+".json.tmp"
	var before=FileAccess.get_sha256(main)
	assert(dir.make_dir(temp)==OK)
	game.run_ai()
	assert(game.mode=="save_order" and w.blocked_order==target and not w.last_save_error.is_empty())
	assert(w.turn==1 and w.parties[1].ap==w.cfg.ap and w.parties[1].ledger.attacks==0)
	assert(not w.parties[1].out and w.attack.is_empty() and w.pending_city<0)
	if kind=="counter": assert(w.parties[1].counter==12 and w.parties[1].hand.O11==1)
	var prepared=state(w)
	game._process(.016)
	game.retry_order()
	assert(game.mode=="save_order" and w.blocked_order==target and matches(prepared,"blocked "+kind))
	assert(dir.remove(temp)==OK and FileAccess.get_sha256(main)==before)
	game.retry_order()
	assert(game.mode==mode and w.blocked_order==-1 and w.last_save_error.is_empty())
	assert(matches(control,"retry "+kind))
	game.retry_order()
	assert(game.mode==mode and matches(control,"duplicate retry "+kind))
	assert(resume_slot() and game.mode==mode and matches(control,"resume after retry "+kind))
	return true

func cancelled_player_order():
	assert(fresh(2,53,"cancel",0))
	var w=game.w
	# The AI has no viable siege. It must not inherit an aborted human attack.
	for k in [13,14]: w.cities[k].level=5
	w.refresh()
	assert(w.save())
	game.proceed()
	game.selected=1
	var dir=DirAccess.open("user://")
	var temp=w.save_name+".json.tmp"
	assert(dir.make_dir(temp)==OK)
	game.invade()
	assert(dir.remove(temp)==OK)
	assert(game.mode=="map" and w.attack.is_empty() and w.parties[0].ap==w.cfg.ap)
	game.confirm_turn()
	game.run_ai()
	return check(game.mode=="map" and w.turn==0 and w.blocked_order==-1,
		"failed player order leaked into idle AI, mode=%s turn=%d target=%d"%[
			game.mode,w.turn,w.blocked_order])

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size()>0: profile=args[0]
	if cancelled_player_order()==null: check(false,"cancelled player order assertion")
	for kind in ["ordinary","counter","empty"]:
		if blocked_order(kind)!=true: check(false,"blocked order "+kind)
	for count in [2,3,4]:
		if count>2:
			for accept in [false,true]:
				if diplomacy(count,accept)==null: check(false,"diplomacy assertion")
		for scenario in [independent_siege,empty_city,player_counter,ai_counter]:
			if scenario.call(count)!=true:
				check(false,"%s seats=%d error=%s"%[scenario.get_method(),count,game.w.last_save_error])
	if is_instance_valid(game): game.free()
	print("CAMPAIGN_TX profile=",profile," cold_loads=",loads," comparisons=",comparisons," failures=",errors.size())
	quit(int(not errors.is_empty()))
