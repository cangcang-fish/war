extends SceneTree
const Campaign=preload("../core/campaign.gd")
func _initialize():
	var w=Campaign.new()
	w.save_name="test_reload"
	w.autosave=true
	w.start(0)
	w.buy(0,"H11")
	w.parties[0].army[0].xp=1
	w.save()
	for i in 2:
		assert(w.restore())
		assert(w.parties[0].gold==320 and w.parties[0].hand.H11==1 and w.parties[0].army[0].xp==1)
		w.save()
	assert(w.invade(1))
	w.b.begin()
	assert(w.b.drop("H11",2,-1))
	assert(w.restore() and w.parties[0].hand.H11==1)
	assert(w.invade(1) and w.resolve_ai())
	var gold=w.parties[0].gold
	var size=w.parties[0].army.size()
	for i in 2:
		assert(w.restore() and w.parties[0].gold==gold and w.parties[0].army.size()==size)
	assert(w.march(0)==false)
	print("reload, interrupted combat and single settlement OK")
	quit()


