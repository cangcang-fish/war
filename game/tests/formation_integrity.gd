extends SceneTree

# Campaign regressions for §§03–12. Each case has its own on-disk slot.
# Run with --headless --script tests/formation_integrity.gd -- original
const Campaign=preload("../core/campaign.gd")
const Generator=preload("../core/map/generator.gd")
var profile="original"
var w
var loads=0

func fresh(tag):
	w=Campaign.new()
	w.save_name="formation_%s_%s_%d_%d"%[profile,tag,OS.get_process_id(),Time.get_ticks_usec()]
	w.autosave=true
	if not w.configure(profile): return false
	var snapshot=Generator.new(w.db).example("HOUE",20261225)
	return w.start(0,114,"HOUE",snapshot)

func reload_slot():
	var restored=Campaign.new()
	restored.save_name=w.save_name
	restored.autosave=true
	if not restored.restore() or restored.loaded_backup or restored.db.profile!=profile: return false
	w=restored
	loads+=1
	return true

func find_group(groups,id):
	for g in groups:
		if g.id==id: return g
	return {}

# The casualty cases use the same pending-damage boundary as acceptance.gd.
# Group ownership, slot refill, winner, XP and the save are handled by the game.
func lethal(b,team,ids=[]):
	for s in b.teams[team]:
		if s.group.kind!="king" and (ids.is_empty() or ids.has(s.group.id)):
			s.pending+=s.hp

func first_soldier(b,id):
	for s in b.alive:
		if s.group.id==id: return s
	return null

func delayed_drop():
	assert(fresh("withdraw"))
	assert(w.buy(0,"H11") and w.buy(0,"H11") and w.invade(1))
	var b=w.b
	assert(b.drop("H11",49,-1))
	var summoned=b.owner(49)
	assert(w.retreat_from_formation())
	var p=w.parties[0]
	assert(p.hand.H11==1 and find_group(p.army,summoned).slot==49 and p.ap==2)
	# An event delivered to a cancelled board cannot spend the remaining card.
	var stale=b.drop("H11",50,-1)
	assert(not stale and p.hand.H11==1,"cancelled formation still spends cards")
	assert(reload_slot() and w.pending_city==-1 and w.invade(1))
	assert(w.b.owner(49)==summoned and w.b.hand.H11==1)
	return true

func saved_positions():
	assert(fresh("positions"))
	# Newly refreshed fixed guards have no preferred square. They should not
	# overwrite a king's army formation when the next fight is at home.
	w.cities[1].owner=1
	w.parties[1].king=1
	assert(w.invade(1))
	assert(w.b.swap(27,11))
	var id=w.b.owner(27)
	assert(id>0 and w.b.slots[27].kind=="army")
	assert(w.retreat_from_formation() and reload_slot())
	w.next()
	assert(w.invade(0) and w.attack.reverse and w.b.defensive)
	assert(w.b.owner(27)==id,"an unplaced guard displaced a saved army slot")
	return true

func open_battle():
	var b=w.b
	assert(w.invade(1) and b.begin())
	for i in 6: b.step()
	var destination=b.reserve_plan(49).get(49,-1)
	assert(b.winner<0 and destination>=0 and b.drop("H11",49,-1))
	assert(b.owner(49)<0 and b.owner(destination)==b.serial)
	assert(b.drop("H11",11,b.owner(11)) and b.hand.H11==0)
	return true

func resolve_in_progress():
	# Two natural runs from the very same pre-battle save. The uninterrupted
	# reference advances one tick at a time. The replay delegates mid-battle.
	assert(fresh("resolve"))
	assert(w.buy(0,"H11") and w.buy(0,"H11") and open_battle())
	var reference=w
	reference.autosave=false
	assert(reload_slot() and w.pending_city==1 and w.parties[0].hand.H11==2)
	assert(open_battle() and w.b.serial==reference.b.serial)
	for i in 12000:
		if reference.b.winner>=0: break
		reference.b.step()
	assert(reference.finish())
	var current_tick=w.b.tick
	assert(w.resolve_ai() and w.b.tick>current_tick,"auto resolution overwrote an active battle")
	assert(w.b.tick==reference.b.tick and w.last_report==reference.last_report)
	assert(w.parties[0].army==reference.parties[0].army and w.parties[0].ap==0)
	assert(w.cities[1].owner==reference.cities[1].owner and w.parties[0].hand.H11==0)
	print("FORMATION_REPLAY ticks=",w.b.tick," winner=",w.b.winner," losses=",w.last_report.losses)
	assert(reload_slot() and w.pending_city==-1 and w.parties[0].hand.H11==0)
	assert(w.parties[0].ap==0 and w.parties[0].ledger.attacks==1)
	return true

func chained_replacements():
	assert(fresh("queue"))
	var p=w.parties[0]
	p.army=[]
	# 23 left troops plus the king, six reserves and two queued. On the
	# right, one fixed and nineteen extra troops leave two queued as well.
	for i in 31:
		var g=w.b.make_group("H11")
		g.hp=[1]
		g.xp=1
		p.army.append(g)
	w.cities[1].owner=1
	w.cities[1].fixed[0].hp=[1]
	for i in 19:
		var g=w.b.make_group("O11","extra")
		g.hp=[1]
		w.cities[1].extra.append(g)
	for i in 3: assert(w.buy(0,"H11"))
	assert(w.invade(1))
	var b=w.b
	assert(b.queues[0].size()==2 and b.queues[1].size()==2)
	var left=b.queues[0].duplicate()
	var right=b.queues[1].duplicate()
	var old=b.slots[11]
	var retained=b.slots[35]
	var first=b.owner(49)
	var second=b.owner(51)
	var gone=b.owner(27)
	assert(b.begin() and not w.retreat_from_formation())
	b.paused=true
	b.dragging=true
	b.speed=2.0
	assert(b.rate()==0 and not b.drop("H11",49,first) and not b.drop("H11",19,b.owner(19)))
	assert(b.drop("H11",11,old.id))
	var middle=b.slots[11]
	assert(not b.drop("H11",11,old.id) and p.hand.H11==2)
	assert(b.drop("H11",11,middle.id) and p.hand.H11==1)
	var current=b.owner(11)
	assert(old.removed and middle.removed and old.slot==-1 and middle.slot==-1)
	b.paused=false
	assert(b.rate()==.5)
	b.dragging=false
	assert(b.rate()==2.0)
	var target=first_soldier(b,b.owner(21))
	# Both groups earn a real hit. Only the retained group may promote.
	for g in [old,retained]:
		var s=first_soldier(b,g.id)
		b.hit(s,target,s.pos.distance_to(target.pos),1.0)
	lethal(b,0,[current,gone])
	lethal(b,1,[b.owner(21),b.owner(29)])
	b.step()
	assert(b.winner<0 and b.queues==[[],[]])
	assert(b.owner(11)==first and b.owner(27)==second)
	assert(b.owner(49)==left[0].id and b.owner(51)==left[1].id)
	assert(b.owner(21)==right[0].id and b.owner(29)==right[1].id)
	assert(not b.drop("H11",11,current) and b.owner(11)==first and p.hand.H11==1)
	lethal(b,1)
	b.step()
	assert(b.winner==0 and not b.drop("H11",11,first) and w.finish() and not w.finish())
	assert(w.last_report.losses[0]==w.db.units.H11.count+1 and w.last_report.groups.size()==33)
	assert(p.army.size()==29 and p.ap==0 and p.hand.H11==1 and p.ledger.attacks==1)
	assert(reload_slot() and w.pending_city==-1 and w.cities[1].owner==0)
	p=w.parties[0]
	for id in [old.id,middle.id]:
		var row=find_group(w.last_report.groups,id)
		assert(row.replaced and row.remaining>0 and not row.has("final"))
		assert(find_group(p.army,id).is_empty())
	for id in [current,gone]:
		var row=find_group(w.last_report.groups,id)
		assert(not row.replaced and row.remaining==0 and not row.has("final"))
	for g in left:
		var row=find_group(w.last_report.groups,g.id)
		assert(not row.entered and row.new_xp==1 and row.remaining==1)
	var promoted=find_group(p.army,retained.id)
	assert(promoted.code==w.db.units.H11.next and promoted.xp==0)
	assert(promoted.hp.size()==w.db.units[promoted.code].count)
	assert(find_group(w.last_report.groups,old.id).fought and p.hand.H11==1)
	return true

func change_sides():
	assert(fresh("sides"))
	w.cities[1].owner=1
	w.parties[1].king=1
	for i in 3: assert(w.buy(0,"H11"))
	var p=w.parties[0]
	var treasury=p.gold
	var guard=w.cities[0].fixed[0].id
	var regular=p.army[0].id
	w.next()
	assert(w.buy(6,"O22") and w.invade(0) and w.attack.reverse and w.b.defensive)
	assert(not w.retreat_from_formation() and w.b.begin())
	var reinforcements=[]
	for id in [guard,regular]:
		var k=find_group(w.b.groups,id).slot
		assert(w.b.drop("H11",k,id) and w.b.slots[k].kind=="extra")
		reinforcements.append(w.b.owner(k))
	assert(p.hand.H11==1 and not w.save())
	lethal(w.b,1)
	w.b.step()
	assert(w.finish() and not w.finish() and not w.last_save_error)
	assert(reload_slot() and w.last_report.defense and w.last_report.winner==0)
	p=w.parties[0]
	assert(p.army.size()==3 and p.gold==treasury and p.hand.H11==1)
	assert(w.cities[0].fixed.size()==1 and w.cities[0].extra.size()==2)
	assert(p.ledger.holds==1 and p.ledger.defenses==1 and p.ledger.attacks==0)
	assert(w.parties[1].ap==0 and w.parties[1].ledger.attacks==1)
	for id in reinforcements:
		assert(find_group(w.cities[0].extra,id).kind=="extra" and find_group(p.army,id).is_empty())
	for i in 3: w.next()
	assert(w.turn==0 and w.invade(1) and not w.attack.reverse and not w.b.defensive)
	for id in reinforcements: assert(find_group(w.b.groups,id).is_empty())
	assert(w.b.drop("H11",49,-1))
	var joined=w.b.owner(49)
	assert(w.b.slots[49].kind=="army" and w.b.begin())
	lethal(w.b,1)
	w.b.step()
	assert(w.finish() and reload_slot() and not w.last_report.defense)
	p=w.parties[0]
	assert(p.king==1 and p.ap==0 and p.army.size()==4 and p.hand.H11==0)
	assert(find_group(p.army,joined).kind=="army" and w.cities[0].extra.size()==2)
	assert(w.cities[1].extra.is_empty() and w.cities[1].fixed.is_empty())
	assert(p.ledger.attacks==1 and p.ledger.conquests==1 and p.ledger.bought.H11==3)
	return true

func remote_defense():
	# One city was just taken. Its fixed defenders won't respawn this round.
	for mode in ["empty","card","reserve"]:
		assert(fresh(mode))
		w.cities[1].owner=0
		w.cities[1].fixed=[]
		w.cities[3].owner=1
		w.parties[1].king=3
		w.parties[0].king_slot=2
		var army=w.parties[0].army.duplicate(true)
		if mode!="empty": assert(w.buy(0,"H11"))
		if mode=="reserve":
			assert(w.station(1,"H11"))
			w.cities[1].extra[0].slot=48
		w.next()
		assert(w.invade(1) and w.attack.reverse and w.undefended()==(mode=="empty"))
		assert(reload_slot() and w.pending_city==1 and w.invade(w.pending_city))
		assert(w.undefended()==(mode=="empty") and w.b.aura[0]=="")
		if mode=="card":
			assert(not w.resolve_ai() and not w.b.running and w.b.winner<0)
			assert(w.b.hand.H11==1 and w.b.drop("H11",48,-1))
		if mode!="empty":
			assert(not w.undefended() and w.cards(w.parties[0])==0)
			var reinforcement=w.b.owner(48)
			assert(w.b.begin() and w.b.owner(3)==reinforcement)
			lethal(w.b,1)
			w.b.step()
			assert(w.b.winner==0)
		# Resolve an empty defense or collect a battle that already has a winner.
		assert(w.resolve_ai() and not w.resolve_ai() and not w.undefended())
		assert(reload_slot() and w.pending_city==-1 and w.last_report.defense)
		var p=w.parties[0]
		assert(p.king==0 and p.king_slot==2 and p.army==army)
		assert(p.ledger.defenses==1 and w.parties[1].ap==0)
		if mode=="empty":
			assert(w.cities[1].owner==1 and w.last_report.winner==1)
			assert(w.last_report.seconds==0 and w.last_report.groups.is_empty())
		else:
			assert(w.cities[1].owner==0 and w.last_report.winner==0)
			assert(w.cities[1].extra.size()==1 and p.hand.H11==0)
			assert(w.last_report.groups[0].id==w.cities[1].extra[0].id)
	return true

func last_city_counter():
	assert(fresh("counter"))
	w.cities[1].owner=1
	w.parties[1].king=1
	for i in 3: assert(w.buy(0,"H11"))
	var gold=w.parties[0].gold
	w.next()
	assert(w.invade(0) and w.attack.reverse and w.b.begin())
	assert(w.b.drop("H11",8,-1) and w.b.slots[8].kind=="extra")
	lethal(w.b,0)
	w.b.step()
	assert(w.finish() and reload_slot() and w.parties[0].counter==0)
	for i in 3: w.next()
	var p=w.parties[0]
	assert(w.turn==0 and p.army.is_empty() and p.hand.H11==2)
	assert(p.ap==2 and p.gold==gold and p.tax_base==0 and p.tax_lands==0)
	assert(not w.buy(0,"H11") and not w.invade(1) and w.invade(0))
	assert(not w.undefended() and not w.resolve_ai() and w.b.winner<0)
	assert(w.b.drop("H11",48,-1) and w.b.slots[48].kind=="army")
	var paid=w.b.owner(48)
	assert(w.retreat_from_formation() and reload_slot() and w.pending_city==-1)
	p=w.parties[0]
	assert(p.counter==0 and p.hand.H11==1 and p.army.size()==1 and p.ap==2)
	assert(p.gold==gold and p.army[0].id==paid and p.army[0].slot==48)
	assert(w.invade(0) and w.b.begin() and w.b.owner(3)==paid)
	assert(w.b.drop("H11",3,paid))
	var replacement=w.b.owner(3)
	lethal(w.b,0,[replacement])
	w.b.step()
	assert(w.b.winner<0 and w.b.owner(3)==-1)
	lethal(w.b,1)
	w.b.step()
	assert(w.b.winner==0 and w.finish() and not w.finish())
	assert(reload_slot() and w.pending_city==-1 and w.cities[0].owner==0)
	p=w.parties[0]
	assert(p.ap==0 and p.king==0 and p.counter==-1 and not p.out)
	assert(p.army.is_empty() and p.hand.H11==0 and p.gold==gold)
	assert(p.ledger.bought.H11==3 and p.ledger.attacks==1 and p.ledger.conquests==1)
	assert(w.cities[0].extra.is_empty() and w.cities[0].fixed.is_empty())
	var row=find_group(w.last_report.groups,paid)
	assert(row.replaced and row.remaining>0 and not row.has("final"))
	assert(find_group(w.last_report.groups,replacement).remaining==0)
	return true

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size(): profile=args[0]
	var cases=[delayed_drop,saved_positions,resolve_in_progress,chained_replacements,
		change_sides,remote_defense,last_city_counter]
	var failed=[]
	for scenario in cases:
		if scenario.call()!=true:
			failed.append(scenario.get_method())
			printerr("FAIL ",scenario.get_method()," ",w.last_save_error)
	if not failed.is_empty():
		quit(1)
		return
	print("FORMATION_OK profile=",profile," cases=",cases.size()," cold_loads=",loads)
	quit()
