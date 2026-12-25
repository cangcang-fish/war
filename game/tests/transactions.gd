extends SceneTree
const Campaign=preload("../core/campaign.gd")

func _initialize():
	var w=Campaign.new()
	w.save_name="test_transactions"
	w.autosave=true
	w.start(0,98221)
	var p=w.parties[0]
	assert(w.buy(0,"H11"))
	var target=w.cities[1]
	target.owner=1
	w.parties[1].hand={"O22":1}
	assert(w.invade(1) and w.parties[1].hand.O22==0)
	assert(w.b.drop("H11",2,-1))
	var summoned_id=w.b.owner(2)
	assert(w.b.swap(19,9))
	assert(w.retreat_from_formation())
	assert(p.army.size()==5 and p.hand.H11==0 and p.ap==2 and p.king_slot==9)
	assert(w.parties[1].hand.O22==1)
	assert(w.restore() and w.campaign_seed==98221 and w.parties[0].army.size()==5)
	assert(w.invade(1) and w.b.owner(2)==summoned_id)
	assert(w.b.slots[9].kind=="king")
	var serial=w.b.serial
	assert(w.restore() and w.pending_city==1)
	assert(w.invade(w.pending_city) and w.b.serial==serial)
	assert(w.resolve_ai() and w.last_report.groups.size()==5)
	var report=JSON.stringify(w.last_report)
	assert(w.restore() and w.pending_city<0)
	assert(w.last_report.groups.size()==5 and w.last_report.city==1)
	assert(w.parties[1].hand.O22==0)
	# A damaged primary file must fall back to the last full commit.
	w.save()
	var bad=FileAccess.open("user://test_transactions.json",FileAccess.WRITE)
	bad.store_string("{")
	bad.close()
	assert(w.restore() and w.last_report.groups.size()==5)
	# Legacy saves have no profile. They must never silently switch to the new stats.
	assert(w.configure("original"))
	w.start(0)
	w.save()
	var old=JSON.parse_string(FileAccess.get_file_as_string("user://test_transactions.json"))
	old.version=1
	old.erase("profile")
	old.erase("seed")
	old.erase("seats")
	bad=FileAccess.open("user://test_transactions.json",FileAccess.WRITE)
	bad.store_string(JSON.stringify(old))
	bad.close()
	assert(w.restore() and w.db.profile=="original" and w.campaign_seed==0)
	print("formation withdrawal, pre-battle restore, casualty report, backup and v1 save migration OK")
	quit()
