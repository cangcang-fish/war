extends SceneTree
const Sites=preload("../core/map/sites.gd")

func _initialize():
	check.call_deferred()

func control(panel,kind,text):
	for node in panel.find_children("*",kind,true,false):
		if node.text.replace("\n","")==text: return node
	return null

# The atlas always lists the dragon, but only the two larger maps have a lair.
func check_distribution(atlas):
	for players in [2,3,4]:
		var layout={map_version=2,map_seed=31415,attempt=1,players=players}
		var sites=Sites.create(layout)
		var lair=Sites.supports_lair(layout)
		assert(lair==(players>2))
		assert(players*13+sites.size()+int(lair)==[34,52,69][players-2])
		var available={}
		for sector in players:
			var local={}
			for j in 12:
				var id=str(12*sector+j)
				if not sites.has(id): continue
				var kind=sites[id].kind
				assert(kind not in local)
				local[kind]=true
				for unit in atlas.db.site_defs[kind].units: available[unit]=true
			assert(local.size()==4 and 4 in local)
		assert(available.size()==10 and "N11" not in available)
		if lair: available["N11"]=true
		for k in range(1,12):
			assert(("N%02d"%k in available)==(k<11 or players>2))

func check():
	var game=preload("../main.gd").new()
	root.add_child(game)
	game.set_process(false)
	game.exercise(false)
	game.b.step()
	var source=game.b.db
	var profile=source.profile
	var catalog_ids=source.units.keys()
	var tick=game.b.tick
	var camera=game.field.camera.transform
	assert("N01" not in catalog_ids)
	game.open_atlas()
	var atlas=game.atlas
	var panel=game.ui.panel
	assert(atlas.db!=source and atlas.db.profile==profile and atlas.db.site_defs.size()==6)
	control(panel,"Button","中立").pressed.emit()
	assert(atlas.current=="N01")
	# The map totals moved to the tab hint. Habitat restrictions follow selection.
	assert(control(panel,"Button","中立").tooltip_text=="小图 2 方 34 块   /   中图 3 方 52 块   /   大图 4 方 69 块")
	var seen=[]
	for site in atlas.db.site_defs:
		assert(control(panel,"Label",site.name)!=null)
		assert(site.units.size()==(1 if "N11" in site.units else 2))
		for code in site.units:
			assert(code not in seen and code.begins_with("N"))
			seen.append(code)
			var u=atlas.db.units[code]
			var button=control(panel,"Button",u.name)
			assert(button!=null and button.tooltip_text.contains(u.role))
			assert(game.portraits.cache.has(code))
			assert(button.get_child(0) is TextureRect)
			assert(button.get_child(0).texture==game.portraits.cache[code].get_texture())
			button.pressed.emit()
			assert(atlas.current==code and control(panel,"Label",u.name)!=null)
			for part in u.skill.split("｜"):
				assert(control(panel,"Label",part.strip_edges())!=null)
			assert(control(panel,"Label",u.behavior)!=null)
			var habitat="中图和大图限定" if code=="N11" else ("核心城 · 全尺寸" if site.name=="草原" else "边境城 · 全尺寸")
			assert(control(panel,"Label",habitat)!=null and control(panel,"Label","布阵建议")!=null)
			assert(u.next=="" and control(panel,"Label","晋升路线")==null)
			if code=="N11":
				assert(u.tier==5 and u.count==1 and u.price==540)
				assert(control(panel,"Label","龙巢    /    每方限有一条")!=null)
			assert(game.field.models.used.is_empty())
			control(panel,"Button","动作预览").pressed.emit()
			assert(atlas.gallery and atlas.current==code)
			assert(game.field.models.used.size()==1 and game.field.models.used[0].code==code)
			assert(not game.field.models.manifest[code].has("alias"))
			var model=game.field.models.used[0].node
			assert(model.has_node("Rig/head") and model.has_node("Rig/body"))
			assert(model.basis.z.normalized().is_equal_approx(Vector3(cos(atlas.heading),0,-sin(atlas.heading))))
			if code=="N02":
				assert(model.get_node("Rig/water").get_active_material(0).transparency==BaseMaterial3D.TRANSPARENCY_ALPHA)
				assert(model.get_node("Rig/body").get_active_material(0).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED)
			atlas.toggle_count()
			assert(game.field.models.used.size()==int(u.count))
			for i in 3:
				atlas.choose_action(i)
				game._process(.1)
				assert(game.field.models.used[0].player.current_animation==atlas.CLIPS[i])
			atlas.toggle_count()
			control(panel,"Button","返回介绍").pressed.emit()
			assert(not atlas.gallery and atlas.current==code)
			await process_frame
	assert(seen.size()==11)
	check_distribution(atlas)
	for i in 4:
		control(panel,"Button",atlas.db.world.races[i]).pressed.emit()
		assert(atlas.current==atlas.SIDES[i]+"11" and control(panel,"Label","晋升路线")!=null)
	# A repeated open while a neutral is selected must preserve selection and
	# keep the original non-continent battle's roster and result untouched.
	atlas.choose_race(4)
	atlas.select("N11")
	atlas.close()
	game.open_atlas()
	assert(atlas.current=="N11" and atlas.original.units.has("N11"))
	atlas.close()
	assert(game.b.db==source and source.profile==profile and source.units.keys()==catalog_ids)
	assert(game.mode=="battle" and game.b.tick==tick and game.field.models.used.size()==100)
	assert(game.field.camera.transform.is_equal_approx(camera))
	game.w.autosave=false
	assert(game.w.start_continent("H",123,431,"HOUE"))
	game.proceed()
	var before=JSON.stringify([game.w.parties,game.w.cities,game.w.sites])
	game.open_atlas()
	assert(atlas.db!=game.w.db and atlas.db.profile==game.w.db.profile)
	assert(atlas.db.units.N11==game.w.db.units.N11)
	atlas.select("N02")
	atlas.close()
	assert(game.mode=="map" and before==JSON.stringify([game.w.parties,game.w.cities,game.w.sites]))
	print("Neutral atlas OK: 34/52/69 parcels, 11 creature previews, 3 clips, full squads, battle and campaign isolation")
	quit()
