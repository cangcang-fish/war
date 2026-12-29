extends Node
# Static catalog. Portraits use a separate single-frame cache from the battle viewport.
signal closed
const Book=preload("atlas_book.gd")
const Catalog=preload("../core/catalog.gd")
const SIDES="HOUE"
var field
var ui
var db
var original=Catalog.new("original")
var show_sites=false
var current="H11"
var last_unit={}
var last_spell="M01"
var book=Book.new()
var compare=false
var baseline=false
var spell=""

func open(stage,hud,catalog):
	field=stage
	ui=hud
	# The atlas can show continent-only recruits even in a legacy campaign.
	# Keep both comparison catalogs private to avoid changing battle rosters.
	db=Catalog.new(catalog.profile)
	compare=false
	baseline=false
	show_sites=db.enable_neutrals() and original.enable_neutrals()
	if catalog.combat_v2: db.enable_combat()
	if not show_sites and current.begins_with("N"): current="H11"
	field.set_gallery(true)
	field.models.clear()
	if spell!="": choose_spell(spell)
	else: select(current)

func close():
	field.set_gallery(false)
	closed.emit()

func select(code):
	spell=""
	current=code
	last_unit[code[0]]=code
	make_ui()

func choose_race(index):
	if index==4 and not show_sites: return
	var side="N" if index==4 else SIDES[index]
	var fallback=db.site_defs[0].units[0] if index==4 else side+"11"
	var code=last_unit.get(side,fallback)
	select(code if db.units.has(code) else fallback)

func choose_spell(code):
	spell=code
	last_spell=code
	compare=false
	make_ui()

func toggle_compare():
	compare=not compare
	baseline=false
	make_ui()

func toggle_baseline():
	baseline=not baseline
	make_ui()

func make_ui():
	ui.clean()
	book.render(self)

func handle(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		if compare: toggle_compare()
		else: close()
