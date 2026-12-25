extends SceneTree
# Exercise public menu actions and a real siege without sending pointer events
# to the OS. Saves use their own name and the test command's isolated user dir.
var game

func _initialize():
	seed(419502)
	check.call_deferred()

func next_player():
	for i in 4000:
		if game.mode=="map": return true
		if game.mode=="invite": game.answer(false)
		elif game.mode=="battle": game.fast_forward()
		elif game.mode in ["resolving","ai"]: game._process(.016)
		else: return false
	return false

func check():
	game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game.w.save_name="menu_v3_flow"
	for run_id in 12:
		var players=2+run_id/4
		var side=run_id%4
		game.menu()
		var scale=game.ui.panel.get_node("Scale%d"%players)
		scale.pressed.emit()
		assert(game.campaign_players==players and game.mode=="menu")
		game.new_game(side)
		if not next_player():
			var issue=game.menu_message.text if game.mode=="menu" else game.w.last_save_error
			push_error("Failed to start side %d, mode %s, reason %s"%[side,game.mode,issue])
			quit(2)
			return
		var w=game.w
		var p=w.parties[w.player]
		assert(w.cities.size()==12*players and w.seats[w.player]=="HOUE"[side])
		assert(w.parties.size()==players and w.sites.size()==4*players)
		assert(w.has_lair()==(players>2) and w.map_snapshot.map_version==2)
		assert(p.king==12*w.player and p.gold==530 and w.turn==w.player)
		if w.has_lair():
			game.map_view.lair_pressed.emit()
			assert(game.tab==4)
			game.select(p.king,0)
		var front=12*w.player+3
		game.map_view.site_pressed.emit(front)
		assert(game.selected==front and game.tab==3)
		game.select(p.king,0)
		var home=p.king
		assert(game.map_view.links==[home+1,home+2])
		game.locate_king()
		assert(game.map_view.zoom>1)
		game.toggle_terrain()
		assert(not game.map_view.terrain.detailed)
		game.map_view.city_pressed.emit(home+3)
		assert(game.selected==home+3 and game.map_status.text.contains("未连通"))
		game.select(home,1)
		assert(not game.map_view.terrain.detailed and game.map_view.zoom>1)
		var recruit=w.cfg.guards[w.player][0]
		game.recruit(recruit)
		assert(p.hand[recruit]==1 and p.gold==430)
		game.select(home+1,0)
		await process_frame
		assert(game.map_status.text.contains("攻城 2 点"))
		var battle_id=w.next_battle_id
		game.invade()
		assert(game.mode=="battle")
		game.menu()
		game.resume()
		assert(game.mode=="battle" and w.attack.city==home+1 and w.attack.id==battle_id)
		game.fast_forward()
		assert(next_player() and w.last_report.city==home+1)
		assert(w.parties[w.player].king==home+1 and w.parties[w.player].ap==0)
		var path="user://"+w.save_name+".json"
		var baseline=FileAccess.get_sha256(path)
		game.show_ledger()
		game.map_ui()
		game.open_atlas()
		game.atlas.close()
		game.exercise(false)
		game._process(.06)
		game.menu()
		game.choose_side(side)
		assert(game.mode=="confirm" and FileAccess.get_sha256(path)==baseline)
		game.menu()
		game.resume()
		assert(game.mode=="map" and w.map_snapshot.nodes.size()==12*players and FileAccess.get_sha256(path)==baseline)
		assert(w.parties[w.player].gold==430 and w.last_report.id==battle_id and w.next_battle_id==battle_id+1)
		print("Menu flow ",players," players ",w.seats," human seat ",w.player," siege ",battle_id)
		await process_frame
	print("Menu campaign OK | 3 sizes x 4 kings / 530 gold / 24, 36, 48 cities / habitats / lair / purchase / battle reload / atlas and training isolated")
	quit()
