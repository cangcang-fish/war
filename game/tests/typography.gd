extends SceneTree

# Inspect the native font's shaped metrics at actual window scales. The
# default 64px headless viewport cannot measure game text reliably.
var game
var issues={}
var checked=0
var screens=0

func _initialize():
	run.call_deferred()

func issue(item,what):
	var key=game.mode+" "+item.text.left(48)
	issues[key]=str(what," in ",item.size)

func scan():
	screens+=1
	for item in game.ui.panel.find_children("*","Control",true,false):
		if not (item is Label or item is Button) or item.text=="" or not item.is_visible_in_tree(): continue
		checked+=1
		var font=item.get_theme_font("font")
		var px=item.get_theme_font_size("font_size")
		if item is Label:
			# Querying total lines first shapes a label created during this frame.
			var total=item.get_line_count()
			var shown=item.get_visible_line_count()
			if shown<total:
				issue(item,"lines %d / %d"%[shown,total])
				continue
			if item.autowrap_mode!=TextServer.AUTOWRAP_OFF: continue
		var padding=Vector2.ZERO
		if item is Button: padding=item.get_theme_stylebox("normal").get_minimum_size()
		for line in item.text.split("\n"):
			var width=font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
			if width+padding.x>item.size.x+.501: issue(item,"width %.1f"%(width+padding.x))

func run():
	game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game.w.autosave=false
	for size in [Vector2i(960,600),Vector2i(1152,720),Vector2i(1440,900),Vector2i(1920,1080)]:
		root.size=size
		await process_frame
		for n in [2,3,4]:
			game.campaign_players=n
			game.menu()
			scan()
		game.show_guide()
		for i in 4:
			game.guide.show_page(i)
			scan()
			game.guide.flip()
			scan()
		game.guide.close()
		game.exercise(false,true)
		scan()
		game.begin()
		scan()
		assert(game.b.db.enable_neutrals())
		for code in game.b.db.units:
			var u=game.b.db.units[code]
			var g=game.b.make_group(code,"king" if u.tier==0 else "army")
			game.b.setup([g],[],{})
			game.observed=g.slot
			game.update_observation()
			assert(game.hint.text.contains("生命 ") and game.hint.text.contains(u.name))
			scan()
		game.w.autosave=false
		for count in [2,3,4]:
			assert(game.w.start_regions("H",count,20261225,114))
			game.w.player=game.w.turn
			game.proceed()
			for i in [0,1,2,3,4,5,7,8,11]:
				game.select(i,0)
				scan()
				if i in [3,4,8,11]:
					game.select(i,3)
					scan()
			var site=game.w.sites["3"]
			var original=game.w.cities[3].owner
			site.sold=true
			game.w.cities[3].owner=game.w.player
			game.select(3,3)
			var labels=game.ui.panel.find_children("*","Button",true,false)
			assert(labels.any(func(item): return item.text.contains("下轮起招募") and not item.disabled))
			scan()
			site.sold=false
			game.w.cities[3].owner=original
			for tab in [1,2]:
				game.select(0,tab)
				scan()
			if count>2:
				game.open_lair()
				scan()
			game.show_ledger()
			scan()
			await process_frame
		game.map_ui()
		game.open_atlas()
		for i in 5:
			game.atlas.choose_race(i)
			scan()
			if i<4:
				game.atlas.select("HOUE"[i]+"K")
				scan()
		game.atlas.select("N11")
		scan()
		game.atlas.close()
		await process_frame
	for key in issues: printerr(key," | ",issues[key])
	print("Font metrics screens=",screens," checks=",checked," issues=",issues.size())
	quit(int(not issues.is_empty()))
